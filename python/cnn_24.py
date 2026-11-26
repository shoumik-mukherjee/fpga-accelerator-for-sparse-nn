# python/cnn_24.py -- Phase 3, Step 5: a real quantized CNN on MNIST, 2:4 pruned, exported for the hardware
#
# Tasks: --task mnist (default) = the 10-digit benchmark behind every reported power/energy number.
#        --task mix20 = the live-demo network: 10 digits + 10 Quick, Draw! doodles in ONE 20-class network,
#        so the demo tells digits and doodles apart by itself. Its models are separate (data/cnn20_*.pt).
#
# Usage (from the project root, with the venv that has torch):
#   <venv python> python/cnn_24.py               # train (or reuse data/cnn24_*.pt), evaluate, export
#   <venv python> python/cnn_24.py --retrain     # force training again
#   <venv python> python/cnn_24.py --offline     # no download: scikit-learn 8x8 digits upscaled (plumbing test only)
#
# Network (all layers ReLU, max-pool 2):
#   conv1 1->8 3x3 -> pool -> conv2 8->16 3x3 -> pool -> flatten 400 -> fc 400->10
# Steps
#   1. train FP32 dense (3 epochs)                                  -> data/cnn24_dense.pt
#   2. 2:4 prune conv2 + fc by magnitude (groups of 4 along the input dimension; conv1 stays dense,
#      its dot length 9 is not a multiple of 4 -- standard practice keeps the first layer dense),
#      then fine-tune 2 epochs with the mask held                   -> data/cnn24_24.pt
#   3. INT8 post-training quantization, integer-exact emulation of the hardware arithmetic:
#      weights   symmetric per layer, int8 in [-127, 127]
#      activations post-ReLU, unsigned in [0, 127] (fits the accelerator's signed INT8 port)
#      accumulate in int32, rescale to float, + bias, ReLU, requantize for the next layer
#   4. accuracy table: FP32/INT8 x dense/2:4
#   5. export the FC layer (400 -> 10, neurons 0..7 = the 8 hardware lanes) for NIMG test images:
#      vivado_nn24/cnn/img<k>/  w.mem d.mem exp.mem      2:4-pruned weights stored dense (zeros incl.)
#                               w24.mem idx24.mem exp24.mem  2:4 compressed (accel24_top)
#                               wfull.mem expfull.mem    the UNPRUNED INT8 network (true dense reference)
#                               stats.txt
#      Each lane gets the same 400 input activations (one FC input vector), so every d.mem row holds
#      one activation repeated in all 8 bytes. exp* = int32 dot products the hardware must reproduce.
#   6. IntNet: the INTEGER-ONLY version of the same INT8 network (fixed-point requantisation, no floats at
#      inference time). It is the single reference for the board (--board), the dashboard (--web, the
#      browser runs exactly this arithmetic) and the later on-chip CNN (Stage C).
#   7. --board: ROM images for the Basys-3 demo (board/rtl/basys3_top.v), 16 test images, full FC layer
#      (10 neurons = 2 passes of 8 lanes), see the section at the end of this file.
import argparse, os, sys
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

ap = argparse.ArgumentParser()
ap.add_argument("--task", choices=["mnist", "mix20"], default="mnist")
ap.add_argument("--retrain", action="store_true")
ap.add_argument("--offline", action="store_true", help="scikit-learn digits instead of MNIST (no download)")
ap.add_argument("--nimg", type=int, default=5, help="test images to export for the hardware")
ap.add_argument("--out", default=os.path.join("vivado_nn24", "cnn"))
ap.add_argument("--board", action="store_true", help="also export the Basys-3 demo ROMs to board/mem/")
ap.add_argument("--board_out", default=os.path.join("board", "mem"))
ap.add_argument("--web", action="store_true", help="export the model + self-test vectors for the dashboard")
ap.add_argument("--web_out", default=os.path.join("dashboard", "data"))
ap.add_argument("--stagec", action="store_true", help="Stage C golden dumps (every layer) for the board + self-test images")
ap.add_argument("--stagec_out", default=os.path.join("vivado_nn24", "stagec"))
a = ap.parse_args()

torch.manual_seed(0)
np.random.seed(0)
torch.set_num_threads(max(1, os.cpu_count() or 1))
DATA = "data"
os.makedirs(DATA, exist_ok=True)
tag = "_offline" if a.offline else ""
MIX = a.task == "mix20"
pre = "cnn20" if MIX else "cnn24"
P_DENSE = os.path.join(DATA, "%s_dense%s.pt" % (pre, tag))
P_24 = os.path.join(DATA, "%s_24%s.pt" % (pre, tag))
DOODLES = ["house", "sun", "fish", "car", "star", "clock", "tree", "apple", "flower", "smiley face"]
CLASSES = [str(d) for d in range(10)] + (DOODLES if MIX else [])
NCLS = len(CLASSES)
QD_TRAIN, QD_TEST = (15000, 1000) if not a.offline else (150, 30)   # drawings per doodle class
EPOCHS_DENSE, EPOCHS_FT = (6, 3) if MIX else (3, 2)                  # mix20 trains longer (round doodles)

# ---------------------------------------------------------------- data
def load_data():
    if a.offline:
        from sklearn.datasets import load_digits
        d = load_digits()
        x = torch.tensor(d.images, dtype=torch.float32).unsqueeze(1) / 16.0          # 8x8, 0..1
        x = F.interpolate(x, size=(28, 28), mode="bilinear", align_corners=False)
        y = torch.tensor(d.target)
        n = int(0.8 * len(y))
        return (x[:n], y[:n]), (x[n:], y[n:])
    import torchvision
    tr = torchvision.datasets.MNIST(DATA, train=True, download=True)
    te = torchvision.datasets.MNIST(DATA, train=False, download=True)
    f = lambda ds: (ds.data.float().unsqueeze(1) / 255.0, ds.targets.clone())
    return f(tr), f(te)

def fit20(x):
    """(N,1,28,28) 0..1 -> drawing scaled into the central 20x20 box, MNIST style (4 px border)."""
    return F.pad(F.interpolate(x, size=(20, 20), mode="bilinear", align_corners=False, antialias=True), (4, 4, 4, 4))

def load_doodles():
    """Quick, Draw! numpy bitmaps (28x28, white strokes on black, like MNIST), cached in data/quickdraw/."""
    if a.offline:                                   # plumbing test only: 10 synthetic shape classes
        g = torch.Generator().manual_seed(7)
        yy, xx = torch.meshgrid(torch.arange(28.), torch.arange(28.), indexing="ij")
        def shape(c, n):
            cx = 14 + torch.randint(-2, 3, (n, 1, 1), generator=g); cy = 14 + torch.randint(-2, 3, (n, 1, 1), generator=g)
            r = 6 + torch.randint(0, 4, (n, 1, 1), generator=g).float()
            dx, dy = xx - cx, yy - cy
            d = (dx ** 2 + dy ** 2).sqrt()
            m = [(d - r).abs() < 1.5, (dx.abs() < r) & (dy.abs() < r) & ((dx.abs() > r - 2) | (dy.abs() > r - 2)),
                 dy.abs() < 1.5, dx.abs() < 1.5, (dx - dy).abs() < 1.5, (dx + dy).abs() < 1.5,
                 ((dx - dy).abs() < 1.5) | ((dx + dy).abs() < 1.5), (d < 2.5) | ((d - r).abs() < 1.2),
                 (dx.abs() < 1.5) | (dy.abs() < 1.5), (d < r) & (dy > 0)][c]
            return m.float().unsqueeze(1)
        tr = [shape(c, QD_TRAIN) for c in range(10)]; te = [shape(c, QD_TEST) for c in range(10)]
        lab = lambda xs: torch.cat([torch.full((len(t),), 10 + c) for c, t in enumerate(xs)])
        return (torch.cat(tr), lab(tr)), (torch.cat(te), lab(te))
    import urllib.request, urllib.parse
    qd = os.path.join(DATA, "quickdraw")
    os.makedirs(qd, exist_ok=True)
    xtr_, ytr_, xte_, yte_ = [], [], [], []
    for c, name in enumerate(DOODLES):
        f = os.path.join(qd, name.replace(" ", "_") + ".npy")
        if not os.path.exists(f):
            url = "https://storage.googleapis.com/quickdraw_dataset/full/numpy_bitmap/" + urllib.parse.quote(name) + ".npy"
            print("   downloading Quick, Draw! '%s' (~100 MB, once) ..." % name)
            urllib.request.urlretrieve(url, f + ".part"); os.replace(f + ".part", f)
        arr = np.load(f, mmap_mode="r")
        t = lambda lo, hi: fit20(torch.tensor(np.array(arr[lo:hi]), dtype=torch.float32).view(-1, 1, 28, 28) / 255.0)
        xtr_.append(t(0, QD_TRAIN)); xte_.append(t(QD_TRAIN, QD_TRAIN + QD_TEST))
        ytr_.append(torch.full((QD_TRAIN,), 10 + c)); yte_.append(torch.full((QD_TEST,), 10 + c))
    return (torch.cat(xtr_), torch.cat(ytr_)), (torch.cat(xte_), torch.cat(yte_))

(xtr, ytr), (xte, yte) = load_data()
if MIX:
    (dtr, dytr), (dte, dyte) = load_doodles()
    xtr, ytr = torch.cat([xtr, dtr]), torch.cat([ytr, dytr])
    xte, yte = torch.cat([xte, dte]), torch.cat([yte, dyte])
    perm = torch.randperm(len(ytr), generator=torch.Generator().manual_seed(1))   # mixed order (calibration uses xtr[:2000])
    xtr, ytr = xtr[perm], ytr[perm]
print("data (%s, %d classes): train %d, test %d images%s" % (a.task, NCLS, len(ytr), len(yte),
      "  (OFFLINE stand-in, not MNIST)" if a.offline else ""))

# ---------------------------------------------------------------- model
class Net(nn.Module):
    def __init__(self):
        super().__init__()
        self.conv1 = nn.Conv2d(1, 8, 3)
        self.conv2 = nn.Conv2d(8, 16, 3)
        self.fc = nn.Linear(400, NCLS)
    def features(self, x):                       # everything before the FC layer
        x = F.max_pool2d(F.relu(self.conv1(x)), 2)
        x = F.max_pool2d(F.relu(self.conv2(x)), 2)
        return x.flatten(1)
    def forward(self, x):
        return self.fc(self.features(x))

def mask_24(w):
    """2:4 mask over the flattened input dimension (groups of 4 consecutive inputs per output)."""
    w2 = w.detach().reshape(w.shape[0], -1)
    assert w2.shape[1] % 4 == 0
    g = w2.abs().reshape(w2.shape[0], -1, 4)
    keep = g.argsort(dim=2, descending=True)[:, :, :2]
    m = torch.zeros_like(g)
    m.scatter_(2, keep, 1.0)
    return m.reshape(w.shape)

def augment(x):
    """demo network only: small random rotation / scale / shift, so mouse drawings are read reliably"""
    n = len(x)
    ang = (torch.rand(n) - .5) * (20 * np.pi / 180)
    sc = 0.85 + 0.25 * torch.rand(n)
    tx, ty = (torch.rand(n) - .5) * (4 / 14), (torch.rand(n) - .5) * (4 / 14)
    th = torch.stack([torch.stack([torch.cos(ang) / sc, -torch.sin(ang) / sc, tx], 1),
                      torch.stack([torch.sin(ang) / sc,  torch.cos(ang) / sc, ty], 1)], 1)
    return F.grid_sample(x, F.affine_grid(th, x.shape, align_corners=False), align_corners=False)

def train(model, epochs, masks=None, lr=1e-3):
    opt = torch.optim.Adam(model.parameters(), lr=lr)
    # mix20: cosine learning-rate decay over the run (helps the look-alike round doodles settle)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=epochs, eta_min=lr * 0.05) if MIX else None
    n = len(ytr)
    for ep in range(epochs):
        model.train()
        perm = torch.randperm(n)
        tot = 0.0
        for i in range(0, n, 128):
            idx = perm[i:i + 128]
            xb = augment(xtr[idx]) if MIX else xtr[idx]
            loss = F.cross_entropy(model(xb), ytr[idx])
            opt.zero_grad(); loss.backward(); opt.step()
            if masks:
                with torch.no_grad():
                    for p, m in masks:
                        p.mul_(m)
            tot += loss.item() * len(idx)
        if sched:
            sched.step()
        print("   epoch %d  loss %.4f  test acc %.2f%%" % (ep + 1, tot / n, acc_fp32(model)))

@torch.no_grad()
def acc_fp32(model):
    model.eval()
    return 100.0 * (model(xte).argmax(1) == yte).float().mean().item()

# ---------------------------------------------------------------- INT8 emulation (hardware arithmetic)
AMAX = 127                                         # activations 0..127, weights -127..127

def qw(w):
    s = w.abs().max().item() / 127.0
    return torch.clamp(torch.round(w / s), -127, 127), s

class QNet:
    """Integer-exact INT8 inference. Activation scales calibrated on 2000 training images (99.99th pct)."""
    def __init__(self, model):
        m = model.eval()
        self.m = m
        with torch.no_grad():
            xc = xtr[:2000]
            a0 = xc
            a1 = F.max_pool2d(F.relu(m.conv1(a0)), 2)
            a2 = F.max_pool2d(F.relu(m.conv2(a1)), 2).flatten(1)
        pct = lambda t: max(torch.quantile(t.flatten()[:200000], 0.9999).item(), 1e-8)
        self.sa = [pct(a0) / AMAX, pct(a1) / AMAX, pct(a2) / AMAX]
        self.w1, self.s1 = qw(m.conv1.weight.detach())
        self.w2, self.s2 = qw(m.conv2.weight.detach())
        self.w3, self.s3 = qw(m.fc.weight.detach())
    def qa(self, x, i):
        return torch.clamp(torch.round(x / self.sa[i]), 0, AMAX)
    @torch.no_grad()
    def fc_input(self, x):                         # int activations entering the FC layer (0..127)
        m = self.m
        q0 = self.qa(x, 0)
        acc = F.conv2d(q0.double(), self.w1.double())                     # exact integer sums
        y = acc.float() * (self.sa[0] * self.s1) + m.conv1.bias.view(1, -1, 1, 1)
        q1 = self.qa(F.max_pool2d(F.relu(y), 2), 1)
        acc = F.conv2d(q1.double(), self.w2.double())
        y = acc.float() * (self.sa[1] * self.s2) + m.conv2.bias.view(1, -1, 1, 1)
        return self.qa(F.max_pool2d(F.relu(y), 2).flatten(1), 2)
    @torch.no_grad()
    def fc_acc(self, q):                           # int32 accumulators of the FC layer = what the hardware computes
        return (q.double() @ self.w3.double().t()).long()
    @torch.no_grad()
    def accuracy(self):
        q = self.fc_input(xte)
        logits = self.fc_acc(q).float() * (self.sa[2] * self.s3) + self.m.fc.bias
        return 100.0 * (logits.argmax(1) == yte).float().mean().item()

# ---------------------------------------------------------------- integer-only network (board / web / Stage C)
def pixels(x):                                     # float images 0..1 -> uint8 pixels 0..255
    return torch.clamp(torch.round(x * 255.0), 0, 255).long()

def fixmul(m):
    """real multiplier m -> (M, S) with M = round(m * 2^S); m * 2^S is in (2^13, 2^14], so M is in [2^13, 2^14]"""
    S = int(np.floor(14 - np.log2(m)))
    return int(round(m * 2.0 ** S)), S

class IntNet:
    """Integer-only inference, bit-exact in Python, JavaScript and hardware.
       q0 = (254*p + 255) // 510                     pixel 0..255 -> 0..127   (round(p*127/255))
       conv: acc = sum q*w (int) ; q = clamp(((acc + B) * M + 2^(S-1)) >> S, 0, 127) ; 2x2 max-pool
       fc  : score = sum q*w + B (int32) ; prediction = first argmax
       Weights, B and the activation scales come from QNet (same INT8 weights); B = round(b / (s_in*s_w)),
       M/2^S = s_in*s_w / s_out."""
    def __init__(self, q, model):
        self.w1, self.w2, self.w3 = (t.long() for t in (q.w1, q.w2, q.w3))
        s0 = 1.0 / 127.0                               # input scale: q0 = p/255 * 127
        b1, b2, b3 = (l.bias.detach().double() for l in (model.conv1, model.conv2, model.fc))
        self.B1 = torch.round(b1 / (s0 * q.s1)).long()
        self.B2 = torch.round(b2 / (q.sa[1] * q.s2)).long()
        self.B3 = torch.round(b3 / (q.sa[2] * q.s3)).long()
        self.M1, self.S1 = fixmul(s0 * q.s1 / q.sa[1])
        self.M2, self.S2 = fixmul(q.sa[1] * q.s2 / q.sa[2])
    @staticmethod
    def requant(acc, B, M, S):
        v = (acc + B.view(1, -1, 1, 1)) * M + (1 << (S - 1))
        return torch.clamp(torch.div(v, 1 << S, rounding_mode="floor"), 0, AMAX)
    def fc_input_pix(self, pix):                   # pix: (N,1,28,28) int 0..255 -> (N,400) int 0..127
        q0 = torch.div(254 * pix + 255, 510, rounding_mode="floor")
        a1 = F.conv2d(q0.double(), self.w1.double()).round().long()
        q1 = F.max_pool2d(self.requant(a1, self.B1, self.M1, self.S1).double(), 2).long()
        a2 = F.conv2d(q1.double(), self.w2.double()).round().long()
        q2 = F.max_pool2d(self.requant(a2, self.B2, self.M2, self.S2).double(), 2).long()
        return q2.flatten(1)
    def scores(self, q):
        return q @ self.w3.t() + self.B3
    def trace(self, pix):                          # Stage C: every intermediate, same ops as fc_input_pix + scores
        q0 = torch.div(254 * pix + 255, 510, rounding_mode="floor")
        a1 = F.conv2d(q0.double(), self.w1.double()).round().long()
        q1 = F.max_pool2d(self.requant(a1, self.B1, self.M1, self.S1).double(), 2).long()
        a2 = F.conv2d(q1.double(), self.w2.double()).round().long()
        q2 = F.max_pool2d(self.requant(a2, self.B2, self.M2, self.S2).double(), 2).long()
        return {"q0": q0, "c1acc": a1, "q1": q1, "c2acc": a2, "q2": q2, "scores": self.scores(q2.flatten(1))}
    def accuracy(self, x, y):
        sc = self.scores(self.fc_input_pix(pixels(x)))
        return 100.0 * (sc.argmax(1) == y).double().mean().item()

# ---------------------------------------------------------------- 1. dense FP32
dense = Net()
if os.path.exists(P_DENSE) and not a.retrain:
    dense.load_state_dict(torch.load(P_DENSE)); print("1. dense FP32: loaded", P_DENSE)
else:
    print("1. training dense FP32 (%d epochs)" % EPOCHS_DENSE)
    train(dense, EPOCHS_DENSE)
    torch.save(dense.state_dict(), P_DENSE)

# ---------------------------------------------------------------- 2. 2:4 prune + fine-tune
sp = Net()
if os.path.exists(P_24) and not a.retrain:
    sp.load_state_dict(torch.load(P_24)); print("2. 2:4 model: loaded", P_24)
else:
    sp.load_state_dict(dense.state_dict())
    masks = [(sp.conv2.weight, mask_24(sp.conv2.weight)), (sp.fc.weight, mask_24(sp.fc.weight))]
    with torch.no_grad():
        for p, m in masks:
            p.mul_(m)
    print("2. 2:4 pruned conv2 + fc, before fine-tune: %.2f%%; fine-tuning %d epochs" % (acc_fp32(sp), EPOCHS_FT))
    train(sp, EPOCHS_FT, masks=masks, lr=5e-4)
    torch.save(sp.state_dict(), P_24)

# structural check: every group of 4 inputs has <= 2 non-zero weights
for name, w in (("conv2", sp.conv2.weight), ("fc", sp.fc.weight)):
    nz = (w.detach().reshape(w.shape[0], -1, 4) != 0).sum(2)
    assert nz.max().item() <= 2, name + " is not 2:4"

# ---------------------------------------------------------------- 3/4. INT8 + accuracy table
qd, qs = QNet(dense), QNet(sp)
assert ((qs.w3.reshape(NCLS, -1, 4) != 0).sum(2) <= 2).all(), "INT8 fc lost the 2:4 pattern"
acc = {("FP32", "dense"): acc_fp32(dense), ("FP32", "2:4"): acc_fp32(sp),
       ("INT8", "dense"): qd.accuracy(), ("INT8", "2:4"): qs.accuracy()}
print("")
print("=== Accuracy on %d test images ===" % len(yte))
print("            dense      2:4 (conv2+fc)")
for p in ("FP32", "INT8"):
    print("  %-6s   %6.2f%%    %6.2f%%" % (p, acc[(p, "dense")], acc[(p, "2:4")]))
print("  INT8 2:4 vs FP32 dense: %+.2f points" % (acc[("INT8", "2:4")] - acc[("FP32", "dense")]))
idn, ids = IntNet(qd, dense), IntNet(qs, sp)
print("  integer-only (board / dashboard / Stage C arithmetic):  dense %.2f%%   2:4 %.2f%%"
      % (idn.accuracy(xte, yte), ids.accuracy(xte, yte)))
if MIX:   # 20-class demo network: digits, doodles, and digit-vs-doodle detection separately
    for nm, n_ in (("dense", idn), ("2:4", ids)):
        pr = n_.scores(n_.fc_input_pix(pixels(xte))).argmax(1)
        dg = yte < 10
        print("  %-5s integer: digits %.2f%% | doodles %.2f%% | digit-or-doodle decided right %.2f%%"
              % (nm, 100 * (pr[dg] == yte[dg]).double().mean(), 100 * (pr[~dg] == yte[~dg]).double().mean(),
                 100 * ((pr < 10) == dg).double().mean()))
        print("        per doodle: " + "  ".join("%s %.0f%%" % (DOODLES[c], 100 * (pr[yte == 10 + c] == 10 + c).double().mean())
                                              for c in range(10)))

# ---------------------------------------------------------------- 5. export the FC layer for the hardware
N, LEN = 8, 400
if MIX:
    a.nimg = 0                                      # Step-5 power vectors are MNIST only
def pack8(rows):
    return ["".join("%02x" % (int(v) & 0xFF) for v in reversed(r)) for r in rows]
def pack2(rows):
    return ["%04x" % sum((int(v) & 3) << (2 * i) for i, v in enumerate(r)) for r in rows]
def write(path, lines):
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")

W24 = qs.w3[:N].long().numpy()          # (8, 400) 2:4 pruned INT8, lanes = output neurons 0..7
WFULL = qd.w3[:N].long().numpy()        # (8, 400) unpruned INT8
# compress: per lane, per group of 4 -> the 2 kept positions (ascending). A kept weight may have
# rounded to 0 in INT8; groups with < 2 non-zeros keep their largest |w| positions (zeros allowed).
g = W24.reshape(N, LEN // 4, 4)
order = np.argsort(-np.abs(g), axis=2, kind="stable")[:, :, :2]
keep = np.sort(order, axis=2)                                   # (8, 100, 2)
kw = np.take_along_axis(g, keep, axis=2)                        # (8, 100, 2)
assert (np.take_along_axis(g, keep, axis=2) != 0).sum() == (g != 0).sum(), "dropped a non-zero weight"
w_kept = kw.reshape(N, LEN // 2).T                              # (200, 8) beats x lanes
idx = keep.reshape(N, LEN // 2).T

q_in = qs.fc_input(xte[:a.nimg]).long().numpy()                 # (nimg, 400), 0..127
q_in_full = qd.fc_input(xte[:a.nimg]).long().numpy()
print("")
if a.nimg:
    print("=== Hardware export: FC layer, lanes = neurons 0..7, LEN = %d -> %s ===" % (LEN, a.out))
for k in range(a.nimg):
    x = q_in[k]
    acc_d = (W24.astype(np.int64) @ x)                          # dense pruned (pbase/pgated)
    beat = np.arange(LEN // 2)
    a_sel = x[(beat // 2)[:, None] * 4 + idx]                   # (200, 8)
    acc_s = (w_kept.astype(np.int64) * a_sel).sum(0)            # what accel24 computes
    assert (acc_d == acc_s).all()
    hw_ref = qs.fc_acc(torch.tensor(q_in[k:k + 1])).numpy()[0, :N]
    assert (hw_ref == acc_d).all(), "export != PyTorch integer model"
    xf = q_in_full[k]
    acc_f = WFULL.astype(np.int64) @ xf
    wd = W24.T                                                  # (400, 8)
    d_rows = np.repeat(x[:, None], N, axis=1)                   # same input for every lane
    df_rows = np.repeat(xf[:, None], N, axis=1)
    skip_d = ((wd == 0) | (d_rows == 0)).sum(0)
    skip_s = ((w_kept == 0) | (a_sel == 0)).sum(0)
    skip_f = ((WFULL.T == 0) | (df_rows == 0)).sum(0)
    h32 = lambda v: ["%08x" % (int(t) & 0xFFFFFFFF) for t in v]
    p = os.path.join(a.out, "img%d" % k)
    os.makedirs(p, exist_ok=True)
    write(os.path.join(p, "w.mem"), pack8(wd))
    write(os.path.join(p, "d.mem"), pack8(d_rows))
    write(os.path.join(p, "exp.mem"), h32(acc_d) + h32(skip_d))
    write(os.path.join(p, "w24.mem"), pack8(w_kept))
    write(os.path.join(p, "idx24.mem"), pack2(idx))
    write(os.path.join(p, "exp24.mem"), h32(acc_d) + h32(skip_s))
    write(os.path.join(p, "wfull.mem"), pack8(WFULL.T))
    write(os.path.join(p, "dfull.mem"), pack8(df_rows))
    write(os.path.join(p, "expfull.mem"), h32(acc_f) + h32(skip_f))
    pred = int((qs.fc_acc(torch.tensor(q_in[k:k + 1])).float() * (qs.sa[2] * qs.s3) + sp.fc.bias).argmax())
    write(os.path.join(p, "stats.txt"), [
        "label=%d pred_int8_24=%d" % (int(yte[k]), pred),
        "act_sparsity=%.4f" % (x == 0).mean(),
        "act_sparsity_full=%.4f" % (xf == 0).mean(),
        "weight_sparsity_24=%.4f" % (W24 == 0).mean(),
        "weight_sparsity_full=%.4f" % (WFULL == 0).mean(),
        "dense_beats=%d sparse24_beats=%d" % (LEN, LEN // 2),
    ])
    print("  img%d: label %d, pred %d | input zeros %4.1f%% | 2:4 model: skip dense %4.1f%%, 2:4 %4.1f%% | acc match OK"
          % (k, int(yte[k]), pred, 100 * (x == 0).mean(), 100 * skip_d.sum() / (LEN * N),
             100 * skip_s.sum() / (LEN // 2 * N)))
if a.nimg:
    print("written to", os.path.abspath(a.out))

# ---------------------------------------------------------------- 6. Basys-3 demo ROMs (--board)
# Both cores on the board classify with the integer rule  pred = argmax_n( score_n ), score = acc + B (IntNet).
# NCLS outputs on 8 lanes = NP = ceil(NCLS/8) passes per core (mnist: 2, mix20: 3).
# Dense core   : accel_top,   UNPRUNED INT8 model. Weight rows p*400 .. p*400+399 = pass p (neurons 8p..8p+7).
# 2:4 core     : accel24_top, 2:4 INT8 model. Beats p*200 .. p*200+199 = pass p.
# Activations  : per stored image, 400 bytes for each model (the two models have different conv layers),
#                at ROM address img*512 + i, 32 image slots (img = SW4..0).
# Files (board/mem/): wd.mem (NP*400 x 16 hex)  w24.mem / idx24.mem (NP*200 rows)  actd.mem / acts.mem (16384 x 2 hex)
#   biasd.mem / biass.mem (32 x 8 hex)  labels.mem (32 x 2 hex)  expect.mem: "<label><pred_d><pred_s>" 2 hex each
#   scores.mem: per image NCLS dense scores then NCLS 2:4 scores (8 hex)   board_info.txt: classes + layout
def board_picks():
    """test-set indices of the stored board images (used by --board and --stagec)"""
    if MIX:   # one test image of every class (SW4..0 = class number): the first that BOTH cores classify
              # correctly, so the stand-alone demo shows clean examples (accuracy is reported separately)
        okd = idn.scores(idn.fc_input_pix(pixels(xte))).argmax(1) == yte
        oks = ids.scores(ids.fc_input_pix(pixels(xte))).argmax(1) == yte
        picks = []
        for c in range(NCLS):
            good = ((yte == c) & okd & oks).nonzero().view(-1)
            picks.append(int(good[0]) if len(good) else int((yte == c).nonzero()[0]))
    else:     # the first example of every digit, then the next 6 unused test images
        picks = [int((yte == d).nonzero()[0]) for d in range(10)]
        picks += [i for i in range(len(yte)) if i not in picks][:6]
    return picks

def selftest_order(NT):
    """test-set indices of the dashboard self-test images, spread over all classes (used by --web and --stagec)"""
    return torch.cat([(yte == c).nonzero().view(-1)[:(NT + NCLS - 1) // NCLS] for c in range(NCLS)])[:NT]

if a.board and not MIX:
    sys.exit("--board is for the demo network: use  --task mix20 --board  (the board RTL is built for 20 classes)")
if a.board:
    NP = (NCLS + 7) // 8
    bo = a.board_out
    os.makedirs(bo, exist_ok=True)
    picks = board_picks()
    NB = len(picks)
    sel = torch.tensor(picks)
    bd, bs = idn.B3.numpy(), ids.B3.numpy()

    def padw(w):                                    # (NCLS, 400) -> (NP*8, 400), extra neurons zero
        out = np.zeros((NP * 8, LEN), dtype=np.int64); out[:NCLS] = w; return out
    WDp, WSp = padw(qd.w3.long().numpy()), padw(qs.w3.long().numpy())
    wd_rows = np.concatenate([WDp[p * 8:(p + 1) * 8].T for p in range(NP)])            # (NP*400, 8)
    w24_rows, idx_rows = [], []
    for p in range(NP):
        gp = WSp[p * 8:(p + 1) * 8].reshape(8, LEN // 4, 4)
        kp = np.sort(np.argsort(-np.abs(gp), axis=2, kind="stable")[:, :, :2], axis=2)
        assert (np.take_along_axis(gp, kp, axis=2) != 0).sum() == (gp != 0).sum()
        w24_rows.append(np.take_along_axis(gp, kp, axis=2).reshape(8, LEN // 2).T)
        idx_rows.append(kp.reshape(8, LEN // 2).T)
    w24_rows = np.concatenate(w24_rows); idx_rows = np.concatenate(idx_rows)         # (NP*200, 8)

    xs = ids.fc_input_pix(pixels(xte[sel])).numpy()
    xd = idn.fc_input_pix(pixels(xte[sel])).numpy()
    actd = np.zeros(32 * 512, dtype=np.int64); acts = np.zeros(32 * 512, dtype=np.int64)
    exp_lines, score_lines = [], []
    for k in range(NB):
        actd[k * 512:k * 512 + LEN] = xd[k]; acts[k * 512:k * 512 + LEN] = xs[k]
        # what each core computes, pass by pass, exactly as the hardware lays it out
        sd = np.concatenate([wd_rows[p * LEN:(p + 1) * LEN].T @ xd[k] for p in range(NP)])[:NCLS] + bd
        ss = []
        for p in range(NP):
            beat = np.arange(LEN // 2)
            a_sel = xs[k][(beat // 2)[:, None] * 4 + idx_rows[p * 200:(p + 1) * 200]]
            ss.append((w24_rows[p * 200:(p + 1) * 200] * a_sel).sum(0))
        ss = np.concatenate(ss)[:NCLS] + bs
        assert (sd == idn.scores(torch.tensor(xd[k:k + 1])).numpy()[0]).all()
        assert (ss == ids.scores(torch.tensor(xs[k:k + 1])).numpy()[0]).all()
        pdn, psn = int(np.argmax(sd)), int(np.argmax(ss))
        exp_lines.append("%02x%02x%02x" % (int(yte[picks[k]]), pdn, psn))
        score_lines += ["%08x" % (int(v) & 0xFFFFFFFF) for v in list(sd) + list(ss)]

    h32 = lambda v: ["%08x" % (int(t) & 0xFFFFFFFF) for t in v]
    write(os.path.join(bo, "wd.mem"), pack8(wd_rows))
    write(os.path.join(bo, "w24.mem"), pack8(w24_rows))
    write(os.path.join(bo, "idx24.mem"), pack2(idx_rows))
    write(os.path.join(bo, "actd.mem"), ["%02x" % int(v) for v in actd])
    write(os.path.join(bo, "acts.mem"), ["%02x" % int(v) for v in acts])
    write(os.path.join(bo, "biasd.mem"), h32(list(bd) + [0] * (32 - NCLS)))
    write(os.path.join(bo, "biass.mem"), h32(list(bs) + [0] * (32 - NCLS)))
    write(os.path.join(bo, "labels.mem"), ["%02x" % int(yte[i]) for i in picks] + ["00"] * (32 - NB))
    write(os.path.join(bo, "expect.mem"), exp_lines)
    write(os.path.join(bo, "scores.mem"), score_lines)
    write(os.path.join(bo, "board_info.txt"), ["task=%s classes=%d passes=%d images=%d" % (a.task, NCLS, NP, NB),
                                               "class names: " + ", ".join("%d=%s" % (i, c) for i, c in enumerate(CLASSES))])

    print("")
    print("=== Basys-3 demo ROMs (%s, %d classes, %d passes) -> %s ===" % (a.task, NCLS, NP, os.path.abspath(bo)))
    print("  board integer arithmetic accuracy on %d test images: dense %.2f%%  2:4 %.2f%%"
          % (len(yte), idn.accuracy(xte, yte), ids.accuracy(xte, yte)))
    for k in range(NB):
        lab, pdn, psn = (int(exp_lines[k][j:j + 2], 16) for j in (0, 2, 4))
        print("  img%-2d (test #%-5d) %-12s | dense %-12s %s | 2:4 %-12s %s | input zeros dense %4.1f%% 2:4 %4.1f%%"
              % (k, picks[k], CLASSES[lab], CLASSES[pdn], "ok " if pdn == lab else "BAD",
                 CLASSES[psn], "ok " if psn == lab else "BAD", 100 * (xd[k] == 0).mean(), 100 * (xs[k] == 0).mean()))

# ---------------------------------------------------------------- 8. dashboard export (--web)
# dashboard/data/model.js     : both integer networks (weights, B, M, S) as a JS global (works from file://)
# dashboard/data/selftest.js  : 64 test images with the expected FC inputs, scores and predictions; the
#                               dashboard's self-test page recomputes them in the browser and must match exactly.
if a.web:
    import json
    wo = a.web_out
    os.makedirs(wo, exist_ok=True)
    def pack(n):
        return {"conv1": {"w": n.w1.reshape(-1).tolist(), "B": n.B1.tolist(), "M": n.M1, "S": n.S1},
                "conv2": {"w": n.w2.reshape(-1).tolist(), "B": n.B2.tolist(), "M": n.M2, "S": n.S2},
                "fc":    {"w": n.w3.reshape(-1).tolist(), "B": n.B3.tolist()}}
    model = {"version": 1,
             "task": a.task, "classes": CLASSES,
             "about": "Integer-only INT8 CNN (python/cnn_24.py IntNet). conv w[out][in][3][3], fc w[classes][400], "
                      "fc input = flatten(16,5,5). q0=(254p+255)//510; requant q=clamp(((acc+B)*M+2^(S-1))>>S,0,127); "
                      "2x2 max-pool; score=sum+B; pred=first argmax.",
             "accuracy": {"dense": round(idn.accuracy(xte, yte), 2), "s24": round(ids.accuracy(xte, yte), 2),
                          "fp32_dense": round(acc[("FP32", "dense")], 2), "test_images": len(yte),
                          "offline_standin": bool(a.offline)},
             # real logit = score * scale (scale = s_act * s_weight of the FC layer): used for confidence bars
             "score_scale": {"dense": qd.sa[2] * qd.s3, "s24": qs.sa[2] * qs.s3},
             "dense": pack(idn), "s24": pack(ids)}
    with open(os.path.join(wo, "model.js"), "w", newline="\n") as f:
        f.write("// generated by python/cnn_24.py --web -- do not edit\nwindow.GK_MODEL = ")
        json.dump(model, f, separators=(",", ":"))
        f.write(";\n")
    NT = min(64, len(yte))
    order = selftest_order(NT)                     # self-test images spread over all classes
    px = pixels(xte[order])
    fd, fs = idn.fc_input_pix(px), ids.fc_input_pix(px)
    sd, ss = idn.scores(fd), ids.scores(fs)
    st = {"n": NT, "pix": px.reshape(NT, -1).tolist(), "label": yte[order].tolist(),
          "fc_d": fd.tolist(), "fc_s": fs.tolist(), "sc_d": sd.tolist(), "sc_s": ss.tolist(),
          "pred_d": sd.argmax(1).tolist(), "pred_s": ss.argmax(1).tolist()}
    with open(os.path.join(wo, "selftest.js"), "w", newline="\n") as f:
        f.write("// generated by python/cnn_24.py --web -- do not edit\nwindow.GK_SELFTEST = ")
        json.dump(st, f, separators=(",", ":"))
        f.write(";\n")
    print("")
    print("=== Dashboard export -> %s ===" % os.path.abspath(wo))
    print("  model.js (%d KB), selftest.js (%d test images)  M/S: dense conv1 %d/%d conv2 %d/%d | 2:4 conv1 %d/%d conv2 %d/%d"
          % (os.path.getsize(os.path.join(wo, "model.js")) // 1024, NT,
             idn.M1, idn.S1, idn.M2, idn.S2, ids.M1, ids.S1, ids.M2, ids.S2))

# ---------------------------------------------------------------- 9. Stage C golden dumps (--stagec)
# Every IntNet intermediate, for checking the on-chip CNN layer by layer (docs/STAGE_C_PLAN.md, section 5 step 1).
# <stagec_out>/<set>/            set = board (the --board images, same order) | selftest (the --web images)
#   index.txt    one line per image: test-set index, label
#   pix.mem      per image 784 x 2 hex   pixels 0..255, [y][x]
#   q0.mem       per image 784 x 2 hex   q0 = (254p+255)//510, [y][x]
# <stagec_out>/<set>/<model>/    model = dense (unpruned, dense core) | s24 (2:4, 2:4 core)
#   c1acc.mem    per image 8x26x26 x 8 hex    conv1 sums (int32, two's complement), [ch][y][x]
#   q1.mem       per image 8x13x13 x 2 hex    requant + ReLU + 2x2 max-pool, [ch][y][x]
#   c2acc.mem    per image 16x11x11 x 8 hex   conv2 sums, [ch][y][x]; pool reads only y,x 0..9
#   q2.mem       per image 16x5x5 x 2 hex     = FC input, flatten order [ch][y][x] (400)
#   scores.mem   per image NCLS x 8 hex       fc sums + B; pred = first argmax
# Images are concatenated: image k starts at line k * (values per image).
if a.stagec:
    so = a.stagec_out
    h8 = lambda v: ["%02x" % int(t) for t in v]
    h32s = lambda v: ["%08x" % (int(t) & 0xFFFFFFFF) for t in v]
    print("")
    print("=== Stage C golden dumps -> %s ===" % os.path.abspath(so))
    for sname, sel in (("board", torch.tensor(board_picks())), ("selftest", selftest_order(min(64, len(yte))))):
        px = pixels(xte[sel])
        d0 = os.path.join(so, sname)
        os.makedirs(d0, exist_ok=True)
        write(os.path.join(d0, "index.txt"), ["%d %d" % (int(i), int(yte[i])) for i in sel])
        write(os.path.join(d0, "pix.mem"), h8(px.reshape(-1).tolist()))
        for mname, net in (("dense", idn), ("s24", ids)):
            t = net.trace(px)
            fc_in = net.fc_input_pix(px)                         # the unchanged IntNet path
            assert (t["q2"].flatten(1) == fc_in).all(), "trace q2 != IntNet.fc_input_pix"
            assert (t["scores"] == net.scores(fc_in)).all(), "trace scores != IntNet.scores"
            if mname == "dense":
                write(os.path.join(d0, "q0.mem"), h8(t["q0"].reshape(-1).tolist()))
            d = os.path.join(d0, mname)
            os.makedirs(d, exist_ok=True)
            for key, fmt in (("c1acc", h32s), ("q1", h8), ("c2acc", h32s), ("q2", h8), ("scores", h32s)):
                write(os.path.join(d, key + ".mem"), fmt(t[key].reshape(-1).tolist()))
            pred = t["scores"].argmax(1)
            print("  %-8s %-5s %2d images | trace == IntNet (q2, scores) OK | correct %d/%d | c1acc %d..%d  c2acc %d..%d"
                  % (sname, mname, len(sel), int((pred == yte[sel]).sum()), len(sel),
                     int(t["c1acc"].min()), int(t["c1acc"].max()), int(t["c2acc"].min()), int(t["c2acc"].max())))

# ---------------------------------------------------------------- 10. Stage C core layouts (--stagec, step 2)
# Conv weights in the memory layouts of the two existing cores, for option C (docs/STAGE_C_PLAN.md):
#   dense core (accel_top) runs conv1 of both models and conv2 of the dense model, one output position per job,
#   lane i = output channel; every lane gets the same patch (activation row = patch byte repeated 8 times).
#   2:4 core (accel24_top) runs conv2 of the 2:4 model; same packer as the FC layer, per group of 4 of [c][ky][kx].
# Written to <board_out> (default board/mem) as NEW files; the Stage A/B files are not touched:
#   sc_wd.mem     162 rows x 16 hex, loaded at dense-core row DROWS (= NP*400, 1200 for mix20):
#                   rows   0..8    conv1 dense model   (row r = tap ky*3+kx)
#                   rows   9..17   conv1 2:4 model
#                   rows  18..89   conv2 dense model, channels 0..7   (row r = c*9+ky*3+kx)
#                   rows  90..161  conv2 dense model, channels 8..15
#   sc_w24.mem / sc_idx24.mem   72 beats, loaded at 2:4-core beat SROWS (= NP*200, 600 for mix20):
#                   beats 0..35 channels 0..7, beats 36..71 channels 8..15; job: base_g 0, length 36
#   sc_bias_d.mem / sc_bias_s.mem   24 x 8 hex: B1[0..7], B2[0..15]      (requant bias, int32)
#   sc_rq_d.mem / sc_rq_s.mem       4 x 8 hex: M1, S1, M2, S2
#   sc_pix.mem    NB*784 x 2 hex   pixels of the --board images, image k at k*784, [y][x]
#   sc_info.txt   the layout above with the offsets
if a.stagec:
    bo = a.board_out
    os.makedirs(bo, exist_ok=True)
    NP = (NCLS + 7) // 8
    DOFF, SOFF = NP * LEN, NP * (LEN // 2)
    c1 = lambda n: n.w1.reshape(8, 9).T.numpy()                       # (9, 8) taps x lanes
    w2d = idn.w2.reshape(16, 72).numpy()
    rows = np.concatenate([c1(idn), c1(ids), w2d[0:8].T, w2d[8:16].T])  # (162, 8)
    w2s = ids.w2.reshape(16, 72).numpy()
    assert ((w2s.reshape(16, 18, 4) != 0).sum(2) <= 2).all(), "INT8 conv2 lost the 2:4 pattern"
    kw_rows, ki_rows = [], []
    for p in range(2):
        gp = w2s[8 * p:8 * p + 8].reshape(8, 18, 4)
        kp = np.sort(np.argsort(-np.abs(gp), axis=2, kind="stable")[:, :, :2], axis=2)
        assert (np.take_along_axis(gp, kp, axis=2) != 0).sum() == (gp != 0).sum(), "dropped a non-zero weight"
        kw_rows.append(np.take_along_axis(gp, kp, axis=2).reshape(8, 36).T)
        ki_rows.append(kp.reshape(8, 36).T)
    kw_rows, ki_rows = np.concatenate(kw_rows), np.concatenate(ki_rows)   # (72, 8)
    write(os.path.join(bo, "sc_wd.mem"), pack8(rows))
    write(os.path.join(bo, "sc_w24.mem"), pack8(kw_rows))
    write(os.path.join(bo, "sc_idx24.mem"), pack2(ki_rows))
    for tag, n in (("d", idn), ("s", ids)):
        for M_, S_ in ((n.M1, n.S1), (n.M2, n.S2)):
            assert S_ <= 30 and (1 << 13) <= M_ <= (1 << 14), (
                "model %s: M=%d S=%d outside 2^13 <= M <= 2^14, S <= 30 -- rtl_nn/requant_pool.v saturates acc+B to "
                "25 bits and is only exact in that range" % (tag, M_, S_))
        write(os.path.join(bo, "sc_bias_%s.mem" % tag), h32s(list(n.B1.tolist()) + list(n.B2.tolist())))
        write(os.path.join(bo, "sc_rq_%s.mem" % tag), h32s([n.M1, n.S1, n.M2, n.S2]))
    bsel = torch.tensor(board_picks())
    write(os.path.join(bo, "sc_pix.mem"), h8(pixels(xte[bsel]).reshape(-1).tolist()))
    write(os.path.join(bo, "sc_info.txt"), [
        "stage C core layouts, task=%s classes=%d images=%d (python/cnn_24.py --stagec, section 10)" % (a.task, NCLS, len(bsel)),
        "sc_wd.mem: 162 rows at dense-core row %d: conv1 dense 0..8, conv1 2:4 9..17, conv2 dense ch0-7 18..89, ch8-15 90..161" % DOFF,
        "sc_w24.mem/sc_idx24.mem: 72 beats at 2:4-core beat %d: conv2 2:4 ch0-7 beats 0..35, ch8-15 36..71 (base_g 0, length 36)" % SOFF,
        "patch order [c][ky][kx]; conv2 positions y,x 0..9 only (floor pool drops row/col 10)",
        "sc_bias_*.mem: B1[0..7], B2[0..15] | sc_rq_*.mem: M1 S1 M2 S2 | sc_pix.mem: image k at k*784"])
    print("  core layouts -> %s: sc_wd.mem %d rows @%d, sc_w24.mem %d beats @%d, sc_pix.mem %d images"
          % (os.path.abspath(bo), len(rows), DOFF, len(kw_rows), SOFF, len(bsel)))

# ---------------------------------------------------------------- 11. Stage C requant edge cases (--stagec, step 3)
# <stagec_out>/edge/requant_edge.mem: one case per line, 24 hex = acc(8) B(8) M(4) S(2) q(2), q = IntNet.requant.
# Per model, conv layer and channel: the step-1 extremes of that layer's sums (board + self-test sets), int32 max/min,
# 0, both sides of every clamp/step boundary q = 0, 1, 127, 128 (unclamped), and the nearest rounding ties
# ((acc+B)*M mod 2^S == 2^(S-1)) above and below zero.
if a.stagec:
    allpx = pixels(torch.cat([xte[torch.tensor(board_picks())], xte[selftest_order(min(64, len(yte)))]]))
    ext = {}
    for n in (idn, ids):
        t = n.trace(allpx)
        for L, key in ((1, "c1acc"), (2, "c2acc")):
            lo, hi = int(t[key].min()), int(t[key].max())
            ext[L] = (min(lo, ext.get(L, (lo, hi))[0]), max(hi, ext.get(L, (lo, hi))[1]))
    cases = []
    for n in (idn, ids):
        for L, B, M, S in ((1, n.B1, n.M1, n.S1), (2, n.B2, n.M2, n.S2)):
            sv = np.arange(-(1 << 21), 1 << 21, dtype=np.int64)
            ties = sv[(sv * M) % (1 << S) == (1 << (S - 1))]
            for ch in range(len(B)):
                b = int(B[ch])
                accs = [ext[L][0], ext[L][1], (1 << 31) - 1, -(1 << 31), 0]
                for tq in (0, 1, 127, 128):
                    at = -((-(tq * (1 << S) - (1 << (S - 1)))) // M) - b          # smallest acc with q_unclamped >= tq
                    accs += [at - 1, at]
                if len(ties):
                    pos, neg = ties[ties > 0], ties[ties < 0]
                    accs += ([int(pos[0]) - b] if len(pos) else []) + ([int(neg[-1]) - b] if len(neg) else [])
                for acc in accs:
                    q = int(IntNet.requant(torch.tensor([[[[acc]]]], dtype=torch.long), torch.tensor([b]), M, S).item())
                    cases.append((acc, b, M, S, q))
    de = os.path.join(a.stagec_out, "edge")
    os.makedirs(de, exist_ok=True)
    write(os.path.join(de, "requant_edge.mem"),
          ["%08x%08x%04x%02x%02x" % (acc & 0xFFFFFFFF, b & 0xFFFFFFFF, M, S, q) for acc, b, M, S, q in cases])
    write(os.path.join(de, "requant_edge.txt"), ["acc B M S q"] + ["%d %d %d %d %d" % c for c in cases])
    qs_ = [c[4] for c in cases]
    print("  requant edge cases -> %s: %d cases (q=0: %d, q=127: %d, other: %d), layer extremes conv1 %d..%d conv2 %d..%d"
          % (os.path.abspath(de), len(cases), qs_.count(0), qs_.count(127), len(cases) - qs_.count(0) - qs_.count(127),
             ext[1][0], ext[1][1], ext[2][0], ext[2][1]))
