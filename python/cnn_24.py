# python/cnn_24.py -- Phase 3, Step 5: a real quantized CNN on MNIST, 2:4 pruned, exported for the hardware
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
import argparse, os, sys
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

ap = argparse.ArgumentParser()
ap.add_argument("--retrain", action="store_true")
ap.add_argument("--offline", action="store_true", help="scikit-learn digits instead of MNIST (no download)")
ap.add_argument("--nimg", type=int, default=5, help="test images to export for the hardware")
ap.add_argument("--out", default=os.path.join("vivado_nn24", "cnn"))
a = ap.parse_args()

torch.manual_seed(0)
np.random.seed(0)
torch.set_num_threads(max(1, os.cpu_count() or 1))
DATA = "data"
os.makedirs(DATA, exist_ok=True)
tag = "_offline" if a.offline else ""
P_DENSE = os.path.join(DATA, "cnn24_dense%s.pt" % tag)
P_24 = os.path.join(DATA, "cnn24_24%s.pt" % tag)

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

(xtr, ytr), (xte, yte) = load_data()
print("data: train %d, test %d images%s" % (len(ytr), len(yte), "  (OFFLINE stand-in, not MNIST)" if a.offline else ""))

# ---------------------------------------------------------------- model
class Net(nn.Module):
    def __init__(self):
        super().__init__()
        self.conv1 = nn.Conv2d(1, 8, 3)
        self.conv2 = nn.Conv2d(8, 16, 3)
        self.fc = nn.Linear(400, 10)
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

def train(model, epochs, masks=None, lr=1e-3):
    opt = torch.optim.Adam(model.parameters(), lr=lr)
    n = len(ytr)
    for ep in range(epochs):
        model.train()
        perm = torch.randperm(n)
        tot = 0.0
        for i in range(0, n, 128):
            idx = perm[i:i + 128]
            loss = F.cross_entropy(model(xtr[idx]), ytr[idx])
            opt.zero_grad(); loss.backward(); opt.step()
            if masks:
                with torch.no_grad():
                    for p, m in masks:
                        p.mul_(m)
            tot += loss.item() * len(idx)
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

# ---------------------------------------------------------------- 1. dense FP32
dense = Net()
if os.path.exists(P_DENSE) and not a.retrain:
    dense.load_state_dict(torch.load(P_DENSE)); print("1. dense FP32: loaded", P_DENSE)
else:
    print("1. training dense FP32 (3 epochs)")
    train(dense, 3)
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
    print("2. 2:4 pruned conv2 + fc, before fine-tune: %.2f%%; fine-tuning 2 epochs" % acc_fp32(sp))
    train(sp, 2, masks=masks, lr=5e-4)
    torch.save(sp.state_dict(), P_24)

# structural check: every group of 4 inputs has <= 2 non-zero weights
for name, w in (("conv2", sp.conv2.weight), ("fc", sp.fc.weight)):
    nz = (w.detach().reshape(w.shape[0], -1, 4) != 0).sum(2)
    assert nz.max().item() <= 2, name + " is not 2:4"

# ---------------------------------------------------------------- 3/4. INT8 + accuracy table
qd, qs = QNet(dense), QNet(sp)
assert ((qs.w3.reshape(10, -1, 4) != 0).sum(2) <= 2).all(), "INT8 fc lost the 2:4 pattern"
acc = {("FP32", "dense"): acc_fp32(dense), ("FP32", "2:4"): acc_fp32(sp),
       ("INT8", "dense"): qd.accuracy(), ("INT8", "2:4"): qs.accuracy()}
print("")
print("=== Accuracy on %d test images ===" % len(yte))
print("            dense      2:4 (conv2+fc)")
for p in ("FP32", "INT8"):
    print("  %-6s   %6.2f%%    %6.2f%%" % (p, acc[(p, "dense")], acc[(p, "2:4")]))
print("  INT8 2:4 vs FP32 dense: %+.2f points" % (acc[("INT8", "2:4")] - acc[("FP32", "dense")]))

# ---------------------------------------------------------------- 5. export the FC layer for the hardware
N, LEN = 8, 400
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
print("written to", os.path.abspath(a.out))
