# python/exp_deeper.py -- accuracy study, step 2: longer training, then a deeper network (Python only, no test-set accuracy)
#
# Usage (project root, venv with torch; needs data/MNIST/raw and data/quickdraw/*.npy):
#   python python/exp_deeper.py data            build data/exp2/*.npy, prove that train / validation / test do not overlap
#   python python/exp_deeper.py check           weight + MAC counts, integer model DeepInt == IntNet on the 3-layer network
#   python python/exp_deeper.py bench           training speed for several thread counts (no checkpoint)
#   python python/exp_deeper.py run A 0         one run: dense, then 2:4 fine-tune (resumes after its last finished epoch)
#   python python/exp_deeper.py report          tables, rules and plots of every finished run
# Runs: A = 3 layers 6+3 epochs, B = 3 layers 30+10, C = 5 layers 30+10; L4, L6 = 4 and 6 layers, W3 = wider 3 layers, all 30+10.
# Rules and results: results/evidence/exp_accuracy/step2.md
#
# Definitions of cnn_24.py (fit20, Net, mask_24, augment, QNet, IntNet, pixels) are executed from its source as they are, see
# exp_mistakes.py. Its train() reports TEST accuracy and cannot resume, so epoch() below repeats its loop: Adam, batch 128,
# cosine rate per epoch to 5%, augment(), mask held after every step, lr 1e-3 dense and 5e-4 fine-tune.
# Nothing is chosen by accuracy: each phase ends with its LAST epoch, as in cnn_24.py.
import hashlib, json, os, sys, time
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.dirname(HERE))
SRC = os.path.join(HERE, "cnn_24.py")
D = os.path.join("data", "exp2")
OUT = os.path.join("results", "evidence", "exp_accuracy")
os.makedirs(D, exist_ok=True)
ARGS = sys.argv[1:]
RUNS = {"A": ("3-layer", 6, 3), "B": ("3-layer", 30, 10), "C": ("5-layer", 30, 10),
        "L4": ("4-layer", 30, 10), "L6": ("6-layer", 30, 10), "W3": ("3-layer-wide", 30, 10)}
LR, LR_FT, BATCH = 1e-3, 5e-4, 128
THREADS = int(os.environ.get("EXP_THREADS", "4"))
VAL_QD, VAL_MNIST = (16000, 17000), 10000

M_LOAD = "(xtr, ytr), (xte, yte) = load_data()\n"
M_MODEL = "# ---------------------------------------------------------------- model\n"
M_TRAIN = "# ---------------------------------------------------------------- 1. dense FP32\n"
text = open(SRC, encoding="utf-8").read()
assert all(text.count(m) == 1 for m in (M_LOAD, M_MODEL, M_TRAIN)), "marker not found once in cnn_24.py"
sys.argv = [SRC, "--task", "mix20"]
C = {"__name__": "cnn_24_defs", "__file__": SRC}
exec(compile(text.split(M_LOAD)[0], SRC, "exec"), C)
exec(compile(text[text.index(M_MODEL):text.index(M_TRAIN)], SRC, "exec"), C)
torch.set_num_threads(THREADS)
CLASSES, DOODLES, NCLS, QD_TRAIN, QD_TEST = (C[k] for k in ("CLASSES", "DOODLES", "NCLS", "QD_TRAIN", "QD_TEST"))
Net, mask_24, augment, qw, fixmul, pixels, IntNet, QNet = (C[k] for k in
    ("Net", "mask_24", "augment", "qw", "fixmul", "pixels", "IntNet", "QNet"))
assert (C["EPOCHS_DENSE"], C["EPOCHS_FT"]) == RUNS["A"][1:]

def say(s=""):
    print(s, flush=True)

# ---------------------------------------------------------------- data
def build_data():
    import torchvision
    raw = {"train": [], "val": [], "test": []}                 # sha of every raw 28x28 image, per split
    pix = {"train": [], "val": [], "test": []}                 # sha of the pixels the network gets
    src = {"train": set(), "val": set(), "test": set()}        # (file, row) of every image
    xs, ys = {"train": [], "val": []}, {"train": [], "val": []}
    sha = lambda a: [hashlib.sha256(r.tobytes()).digest() for r in a]
    def add(split, file, rows, a, x, lab):
        raw[split] += sha(a); src[split] |= {(file, i) for i in rows}
        pix[split] += sha(pixels(x).to(torch.uint8).numpy())
        if split != "test":                                    # test images are only hashed, never saved or run
            xs[split].append(x.numpy()); ys[split].append(lab)
    tr, te = (torchvision.datasets.MNIST(C["DATA"], train=t) for t in (True, False))
    n = len(tr.data) - VAL_MNIST
    f = lambda t: t.float().unsqueeze(1) / 255.0
    add("train", "mnist-train", range(0, n), tr.data[:n].numpy(), f(tr.data[:n]), tr.targets[:n].numpy())
    add("val", "mnist-train", range(n, n + VAL_MNIST), tr.data[n:].numpy(), f(tr.data[n:]), tr.targets[n:].numpy())
    add("test", "mnist-t10k", range(len(te.data)), te.data.numpy(), f(te.data), None)
    for c, name in enumerate(DOODLES):
        arr = np.load(os.path.join("data", "quickdraw", name.replace(" ", "_") + ".npy"), mmap_mode="r")
        for split, (lo, hi) in (("train", (0, QD_TRAIN)), ("test", (QD_TRAIN, QD_TRAIN + QD_TEST)), ("val", VAL_QD)):
            a = np.array(arr[lo:hi])
            x = C["fit20"](torch.tensor(a, dtype=torch.float32).view(-1, 1, 28, 28) / 255.0)
            add(split, name, range(lo, hi), a, x, np.full(hi - lo, 10 + c))
    say("images by source row: train %d, validation %d, test %d" % tuple(len(src[s]) for s in ("train", "val", "test")))
    pairs = (("train", "val"), ("train", "test"), ("val", "test"))
    for a_, b_ in pairs:
        say("  same source row in %s and %s: %d" % (a_, b_, len(src[a_] & src[b_])))
        assert not src[a_] & src[b_]
    def common(a_, b_):
        A, B = set(raw[a_]), set(raw[b_]); P, Q = set(pix[a_]), set(pix[b_])
        return (sum(r in B for r in raw[a_]), sum(r in A for r in raw[b_]), sum(r in Q for r in pix[a_]), sum(r in P for r in pix[b_]))
    say("identical pictures although the rows differ (raw images | pixels the network gets):")
    for a_, b_ in pairs:
        say("  %s/%s: %d / %d | %d / %d" % ((a_, b_) + common(a_, b_)))
    # a picture that also occurs in the test set leaves train and validation; one that occurs in validation leaves train
    bad = {"val": set(pix["test"]), "train": set(pix["test"]) | set(pix["val"])}
    badr = {"val": set(raw["test"]), "train": set(raw["test"]) | set(raw["val"])}
    for s in ("val", "train"):
        keep = np.array([p not in bad[s] and r not in badr[s] for p, r in zip(pix[s], raw[s])])
        x, y = np.concatenate(xs[s])[keep], np.concatenate(ys[s])[keep]
        xs[s] = None
        pix[s] = [p for p, k in zip(pix[s], keep) if k]; raw[s] = [r for r, k in zip(raw[s], keep) if k]
        if s == "train":                                       # mixed order, as in cnn_24.py (calibration = the first 2000)
            o = torch.randperm(len(y), generator=torch.Generator().manual_seed(1)).numpy()
            x, y = x[o], y[o]
        np.save(os.path.join(D, "x_%s.npy" % s), x); np.save(os.path.join(D, "y_%s.npy" % s), y.astype(np.int64))
        say("%s: removed %d, kept %d; per class %s" % (s, int((~keep).sum()), len(y), np.bincount(y, minlength=NCLS).tolist()))
    for a_, b_ in pairs:
        n4 = common(a_, b_)
        say("after removal, identical pictures %s/%s: %d / %d | %d / %d" % ((a_, b_) + n4))
        assert n4 == (0, 0, 0, 0)
    for f_ in ("x_train", "y_train", "x_val", "y_val"):
        say("sha256 %s  %s.npy" % (hashlib.sha256(open(os.path.join(D, f_ + ".npy"), "rb").read()).hexdigest(), f_))
    say("NO OVERLAP between train, validation and test")

def load():
    g = lambda n: torch.from_numpy(np.load(os.path.join(D, n + ".npy")))
    C["xtr"], C["ytr"] = g("x_train"), g("y_train")
    return C["xtr"], C["ytr"], g("x_val"), g("y_val")

# ---------------------------------------------------------------- networks
class Deep(nn.Module):
    """conv 8, conv 8, pool, conv 16, conv 16, pool, fc 256 -> 20; 3x3, no padding, ReLU after every conv"""
    def __init__(self):
        super().__init__()
        self.conv1 = nn.Conv2d(1, 8, 3)
        self.conv2 = nn.Conv2d(8, 8, 3)
        self.conv3 = nn.Conv2d(8, 16, 3)
        self.conv4 = nn.Conv2d(16, 16, 3)
        self.fc = nn.Linear(256, NCLS)
    def forward(self, x):
        x = F.max_pool2d(F.relu(self.conv2(F.relu(self.conv1(x)))), 2)
        x = F.max_pool2d(F.relu(self.conv4(F.relu(self.conv3(x)))), 2)
        return self.fc(x.flatten(1))

ARCH = {"3-layer": (Net, [("conv1", True), ("conv2", True)]),            # (conv layer, 2x2 max-pool after it)
        "5-layer": (Deep, [("conv1", False), ("conv2", True), ("conv3", False), ("conv4", True)])}

class Chain(nn.Module):
    """3x3 convs without padding, ReLU after each, 2x2 max-pool where given, then fc -> 20; spec = [(channels, pool), ...]"""
    def __init__(self, spec, nfc):
        super().__init__()
        self.pools, ch = [p for _, p in spec], 1
        for i, (c, _) in enumerate(spec):
            setattr(self, "conv%d" % (i + 1), nn.Conv2d(ch, c, 3)); ch = c
        self.fc = nn.Linear(nfc, NCLS)
    def forward(self, x):
        for i, pool in enumerate(self.pools):
            x = F.relu(getattr(self, "conv%d" % (i + 1))(x))
            x = F.max_pool2d(x, 2) if pool else x
        return self.fc(x.flatten(1))

def chain(name, spec, nfc):
    ARCH[name] = (lambda: Chain(spec, nfc), [("conv%d" % (i + 1), p) for i, (_, p) in enumerate(spec)])
chain("4-layer", [(8, True), (16, False), (16, True)], 256)
chain("6-layer", [(8, False), (8, True), (16, False), (16, False), (16, True)], 144)
chain("3-layer-wide", [(16, True), (32, True)], 800)
# worked out by hand, compared with the code before every training: weights and MACs per layer, conv output side before its pool
EXPECT = {"3-layer":      ([72, 1152, 8000], [48672, 115200, 8000], [26, 11]),
          "4-layer":      ([72, 1152, 2304, 5120], [48672, 139392, 147456, 5120], [26, 11, 9]),
          "5-layer":      ([72, 576, 1152, 2304, 5120], [48672, 331776, 115200, 147456, 5120], [26, 24, 10, 8]),
          "6-layer":      ([72, 576, 1152, 2304, 2304, 2880], [48672, 331776, 115200, 147456, 82944, 2880], [26, 24, 10, 8, 6]),
          "3-layer-wide": ([144, 4608, 16000], [97344, 460800, 16000], [26, 11])}

def pruned_layers(arch):                                                 # everything except conv1
    return [n for n, _ in ARCH[arch][1][1:]] + ["fc"]

class DeepInt:
    """Integer-only model for any of the networks above, same rules as QNet + IntNet of cnn_24.py:
       q0 = (254p + 255) // 510; every conv: acc = sum q*w, q = clamp(((acc + B) * M + 2^(S-1)) >> S, 0, 127), then the
       2x2 max-pool where the network has one; fc: score = sum q*w + B; prediction = first argmax.
       Weights int8 per layer, activation scale = 99.99th percentile over the first 2000 training images."""
    def __init__(self, model, arch, xcal):
        self.layers = ARCH[arch][1]
        m = model.eval()
        pct = lambda t: max(torch.quantile(t.flatten()[:200000], 0.9999).item(), 1e-8)
        s_in, a, self.p = 1.0 / 127.0, xcal, []
        with torch.no_grad():
            for name, pool in self.layers:
                l = getattr(m, name)
                a = F.relu(l(a))
                a = F.max_pool2d(a, 2) if pool else a
                s_out = pct(a) / 127
                w, sw = qw(l.weight.detach())
                M, S = fixmul(s_in * sw / s_out)
                assert 2 ** 13 <= M <= 2 ** 14 and 1 <= S <= 30, "requant_pool precondition"
                self.p.append((w.long(), torch.round(l.bias.detach().double() / (s_in * sw)).long(), M, S, pool))
                s_in = s_out
            w, sw = qw(m.fc.weight.detach())
            self.scale = s_in * sw                                       # real logit = integer score * scale
            self.w3, self.B3 = w.long(), torch.round(m.fc.bias.detach().double() / (s_in * sw)).long()
    def scores(self, pix):
        q = torch.div(254 * pix + 255, 510, rounding_mode="floor")
        for w, B, M, S, pool in self.p:
            q = IntNet.requant(F.conv2d(q.double(), w.double()).round().long(), B, M, S)
            q = F.max_pool2d(q.double(), 2).long() if pool else q
        return q.flatten(1) @ self.w3.t() + self.B3
    def predict(self, x):
        return torch.cat([self.scores(pixels(x[i:i + 1000])).argmax(1) for i in range(0, len(x), 1000)])

def counts(arch):
    """weights and MACs (bias not counted); 2:4: weight slots that remain. Conv positions a floor pool drops are not counted."""
    cls, layers = ARCH[arch]
    m, side, rows = cls(), 28, []
    for name, pool in layers:
        w = getattr(m, name).weight.numel()
        side -= 2
        used = side // 2 * 2 if pool else side
        rows.append((name, w, w * used * used))
        side = side // 2 if pool else side
    rows.append(("fc", m.fc.weight.numel(), m.fc.weight.numel()))
    tot = [sum(r[i] for r in rows) for i in (1, 2)]
    keep = [sum(r[i] if r[0] == "conv1" else r[i] // 2 for r in rows) for i in (1, 2)]
    return rows, tot, keep

def verify(arch):
    """shapes by running the network, weights and MACs against EXPECT, 2:4 groups; raises before any training if something is off"""
    rows, tot, keep = counts(arch)
    m, sides, hooks = ARCH[arch][0](), [], []
    for n, _ in ARCH[arch][1]:
        hooks.append(getattr(m, n).register_forward_hook(lambda l, i, o: sides.append(o.shape[-1])))
    assert m(torch.zeros(2, 1, 28, 28)).shape == (2, NCLS)
    for h_ in hooks:
        h_.remove()
    assert ([r[1] for r in rows], [r[2] for r in rows], sides) == EXPECT[arch], "%s: %s %s" % (arch, rows, sides)
    for l in pruned_layers(arch):
        w = getattr(m, l).weight
        assert w[0].numel() % 4 == 0 and int(mask_24(w).sum()) == w.numel() // 2 and pattern_ok(w.detach() * mask_24(w)), l
    say("%s: conv sides %s, fc %d -> %d; dense %d weights, %d MACs | 2:4 (conv1 dense) %d weights, %d MACs, saving %.1f%% | conv1 = %.1f%% of the dense, %.1f%% of the 2:4 MACs"
        % (arch, sides, m.fc.in_features, NCLS, tot[0], tot[1], keep[0], keep[1], 100 - 100 * keep[1] / tot[1], 100 * rows[0][2] / tot[1], 100 * rows[0][2] / keep[1]))

def pattern_ok(w):
    return bool(((w.reshape(w.shape[0], -1, 4) != 0).sum(2) <= 2).all())

def fp32_pred(m, x):
    m.eval()
    with torch.no_grad():
        return torch.cat([m(x[i:i + 1000]).argmax(1) for i in range(0, len(x), 1000)])

pct = lambda t: 100.0 * t.double().mean().item()

# ---------------------------------------------------------------- training
def epoch(m, opt, x, y, masks, limit=None):
    """one pass of cnn_24.py's train() loop; returns the mean loss"""
    m.train()
    n, tot, seen = len(y), 0.0, 0
    perm = torch.randperm(n)
    for i in range(0, n, BATCH):
        idx = perm[i:i + BATCH]
        loss = F.cross_entropy(m(augment(x[idx])), y[idx])
        opt.zero_grad(); loss.backward(); opt.step()
        if masks:
            with torch.no_grad():
                for p, k in masks:
                    p.mul_(k)
        tot += loss.item() * len(idx); seen += len(idx)
        if limit and seen >= limit * BATCH:
            break
    return tot / seen

def ck_path(run, seed, phase, ep=None):
    return os.path.join(D, os.environ.get("EXP_TAG", "") + "%s_s%d_%s_%s.pt" % (run, seed, phase, "last" if ep is None else "e%02d" % ep))

def save(obj, path):
    torch.save(obj, path + ".part"); os.replace(path + ".part", path)

def phase(run, seed, name, x, y, xv, yv, start=None):
    """dense: from scratch; s24: prune the dense model, then fine-tune. State is saved after every epoch."""
    arch, e_d, e_f = RUNS[run]
    epochs, lr = (e_d, LR) if name == "dense" else (e_f, LR_FT)
    torch.manual_seed(seed)
    m = ARCH[arch][0]()
    masks = None
    if start is not None:
        m.load_state_dict(start)
        masks = [(getattr(m, l).weight, mask_24(getattr(m, l).weight)) for l in pruned_layers(arch)]
        with torch.no_grad():
            for p, k in masks:
                p.mul_(k)
    opt = torch.optim.Adam(m.parameters(), lr=lr)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=epochs, eta_min=lr * 0.05)
    hist, last = [], ck_path(run, seed, name)
    if os.path.exists(last):
        s = torch.load(last, weights_only=False)
        assert s["epochs"] == epochs and s["lr"] == lr and s["n"] == len(y), "stale checkpoint " + last
        m.load_state_dict(s["model"]); opt.load_state_dict(s["opt"]); sched.load_state_dict(s["sched"])
        torch.set_rng_state(s["rng"]); hist = s["hist"]
        say("%s seed %d %s: resumed after epoch %d of %d" % (run, seed, name, len(hist), epochs))
    for ep in range(len(hist) + 1, epochs + 1):
        t0 = time.time()
        loss = epoch(m, opt, x, y, masks)
        sched.step()
        t1 = time.time()
        if masks:
            assert all(pattern_ok(getattr(m, l).weight.detach()) for l in pruned_layers(arch))
        vi = pct(DeepInt(m, arch, x[:2000]).predict(xv) == yv)
        vf = pct(fp32_pred(m, xv) == yv)
        hist.append({"loss": loss, "val_int": vi, "val_fp32": vf, "s": t1 - t0})
        save(m.state_dict(), ck_path(run, seed, name, ep))
        save({"model": m.state_dict(), "opt": opt.state_dict(), "sched": sched.state_dict(), "rng": torch.get_rng_state(),
              "hist": hist, "epochs": epochs, "lr": lr, "n": len(y)}, last)
        say("%s %s seed %d %-5s epoch %2d/%d  loss %.4f  validation integer-only %.2f%%  FP32 %.2f%%  (%.0f s train + %.0f s check)"
            % (time.strftime("%H:%M:%S"), run, seed, name, ep, epochs, loss, vi, vf, t1 - t0, time.time() - t1))
        if ep == 1 and name == "dense":
            say("   ESTIMATE for run %s from its first epoch: %d epochs x %.0f s = %.1f h"
                % (run, e_d + e_f, time.time() - t0, (e_d + e_f) * (time.time() - t0) / 3600))
    return m.state_dict()

# ---------------------------------------------------------------- final figures
SEEDS = (0, 1, 2)
def evaluate(run, seed, name, data):
    """figures of one finished phase (its last epoch), cached with the checkpoint's hash; None if it is not finished"""
    arch, e = RUNS[run][0], RUNS[run][1 if name == "dense" else 2]
    path = ck_path(run, seed, name)
    if not os.path.exists(path):
        return None
    st = torch.load(path, weights_only=False)
    if len(st["hist"]) < e:
        return None
    key = hashlib.sha256(open(path, "rb").read()).hexdigest()
    cache = path.replace("_last.pt", "_result.json")
    if os.path.exists(cache):
        v = json.load(open(cache))
        if v["key"] == key:
            return v
    if not data:
        data += load()
    x, y, xv, yv = data
    m = ARCH[arch][0](); m.load_state_dict(st["model"])
    di = DeepInt(m, arch, x[:2000])
    if name == "s24":
        assert all(pattern_ok(getattr(m, l).weight.detach()) for l in pruned_layers(arch))
        assert all(pattern_ok(w) for w, *_ in di.p[1:]) and pattern_ok(di.w3)
    pv = di.predict(xv); ok = pv == yv
    v = {"key": key, "n": len(yv), "correct": int(ok.sum()), "val": pct(ok), "train": pct(di.predict(x) == y), "fp32": pct(fp32_pred(m, xv) == yv),
         "digits": pct(ok[yv < 10]), "doodles": pct(ok[yv >= 10]), "per": [pct(ok[yv == c]) for c in range(NCLS)],
         "s2c": int(((yv == 19) & (pv == 15)).sum()), "hist": st["hist"], "pred": pv.tolist()}
    assert abs(v["val"] - st["hist"][-1]["val_int"]) < 1e-9
    json.dump(v, open(cache + ".part", "w")); os.replace(cache + ".part", cache)
    return v

def show(run, seed, name, v):
    say("%-2s seed %d %-5s validation %.3f%% (%d / %d) | digits %.2f%% doodles %.2f%% | FP32 %.2f%% | training set %.2f%% | smiley -> clock %d | %.0f s training"
        % (run, seed, name, v["val"], v["correct"], v["n"], v["digits"], v["doodles"], v["fp32"], v["train"], v["s2c"], sum(h["s"] for h in v["hist"])))

def report():
    say("Integer-only validation figures (Python) of the last epoch of every finished run. No test images.")
    data, res = [], {}
    for r in RUNS:
        for s in SEEDS:
            for name in ("dense", "s24"):
                v = evaluate(r, s, name, data)
                if v:
                    res[r, s, name] = v; show(r, s, name, v)
    full = [r for r in RUNS if all((r, s, n) in res for s in SEEDS for n in ("dense", "s24"))]
    for name in ("dense", "s24"):
        say("\n=== %s, mean [min, max] over seeds 0 1 2 ===" % name)
        for r in full:
            g = lambda k: (lambda a: "%.2f [%.2f, %.2f]" % (sum(a) / 3, min(a), max(a)))([res[r, s, name][k] for s in SEEDS])
            rows, tot, keep = counts(RUNS[r][0])
            c = tot if name == "dense" else keep
            say("%-2s %-12s val %s | digits %s | doodles %s | training set %s | smiley -> clock %s | %d weights %d MACs (saving %.1f%%, conv1 %.1f%%)"
                % (r, RUNS[r][0], g("val"), g("digits"), g("doodles"), g("train"), g("s2c"), c[0], c[1], 100 - 100 * c[1] / tot[1], 100 * rows[0][2] / c[1]))
    if full:
        say("\nper class, 2:4, mean of 3 seeds:  " + " ".join("%7s" % r for r in full))
        for c in range(NCLS):
            say("  %-12s                    " % CLASSES[c] + " ".join("%7.2f" % (sum(res[r, s, "s24"]["per"][c] for s in SEEDS) / 3) for r in full))
    say("\nper class, seed 0:  " + " ".join("%8s" % ("%s-%s" % (r, n)) for r in RUNS for n in ("dense", "s24") if (r, 0, n) in res))
    for c in range(NCLS):
        say("  %-12s      " % CLASSES[c] + " ".join("%8.2f" % res[r, 0, n]["per"][c] for r in RUNS for n in ("dense", "s24") if (r, 0, n) in res))
    say()
    cor = lambda r: [res[r, s, "s24"]["correct"] for s in SEEDS]
    if "A" in full and "B" in full:
        d_ = sum(cor("B")) - sum(cor("A")); n = 3 * res["A", 0, "s24"]["n"]
        say("RULE longer training, B vs A, 2:4 mean: %+.3f points, limit +0.5 -> %s" % (100.0 * d_ / n, "PASS" if d_ * 1000 >= 5 * n else "FAIL"))
    passed = []
    for r in ("L4", "C", "L6", "W3"):
        if r in full and "B" in full:
            d_ = sum(cor(r)) - sum(cor("B")); n = 3 * res["B", 0, "s24"]["n"]
            a_, b_ = d_ * 100 >= n, min(cor(r)) > max(cor("B"))
            passed += [r] * (a_ and b_)
            say("RULE bigger network, %-2s vs B, 2:4 mean: %+.3f points, limit +1.0 %s; worst seed %.3f%% vs B's best %.3f%% %s -> %s"
                % (r, 100.0 * d_ / n, "yes" if a_ else "no", 300.0 * min(cor(r)) / n, 300.0 * max(cor("B")) / n, "yes" if b_ else "no", "PASS" if a_ and b_ else "FAIL"))
    if all(r in full for r in RUNS):
        say("RECOMMENDED by the rules: %s" % (min(passed, key=lambda r: counts(RUNS[r][0])[2][1]) if passed else "no bigger network"))
    plots(res, full)

def plots(res, full):
    import matplotlib; matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.ticker import MaxNLocator
    BLUE, ORANGE, AQUA, INK, INK2, GRID = "#257de0", "#f47230", "#00b894", "#191919", "#666666", "#e6e6e6"
    plt.rcParams.update({"text.color": INK, "axes.labelcolor": INK2, "xtick.color": INK2, "ytick.color": INK2, "axes.edgecolor": GRID,
                         "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True, "grid.color": GRID, "axes.axisbelow": True})
    done = {k: v for k, v in res.items() if k[1] == 0 and k[0] in "ABC"}
    if done:
        fig, axs = plt.subplots(1, 2, figsize=(11, 4.4), sharey=True, layout="constrained")
        for ax, name, ttl in zip(axs, ("dense", "s24"), ("Dense training", "2:4 fine-tune (starts from the dense model)")):
            for (r, s, n), v in done.items():
                if n == name:
                    a = [e["val_int"] for e in v["hist"]]
                    ax.plot(range(1, len(a) + 1), a, color={"A": ORANGE, "B": BLUE, "C": AQUA}[r], marker="o", ms=4, lw=2,
                            label="%s: %s, %d + %d epochs, ends at %.2f%%" % ((r,) + RUNS[r] + (a[-1],)))
            ax.set_title(ttl, loc="left", fontsize=11); ax.set_xlabel("epoch"); ax.legend(fontsize=8.5, loc="lower right", frameon=False)
            ax.xaxis.set_major_locator(MaxNLocator(integer=True))
        axs[0].set_ylabel("validation accuracy, integer-only (%)")
        fig.savefig(os.path.join(OUT, "step2_epochs.png"), dpi=130); plt.close(fig)
    val = lambda r, n: [res[r, s, n]["val"] for s in SEEDS]
    def bars(ax, xs, rs, n, color, label):
        v = [val(r, n) for r in rs]; mean = [sum(a) / 3 for a in v]
        ax.errorbar(xs, mean, yerr=[[m - min(a) for m, a in zip(mean, v)], [max(a) - m for m, a in zip(mean, v)]],
                    fmt="o", ms=8, color=color, ecolor=color, elinewidth=2, capsize=5, capthick=2, label=label)
        return mean, v
    depth = [r for r in ("B", "L4", "C", "L6") if r in full]
    if len(depth) == 4:
        fig, ax = plt.subplots(figsize=(7, 4.4), layout="constrained")
        bars(ax, [i + 2.95 for i in range(4)], depth, "dense", ORANGE, "dense"); bars(ax, [i + 3.05 for i in range(4)], depth, "s24", BLUE, "2:4")
        ax.set_xticks(range(3, 7), ["3 (B)", "4 (L4)", "5 (C)", "6 (L6)"]); ax.set_xlabel("layers with weights (convs + fc)"); ax.grid(axis="x", visible=False)
        ax.set_ylabel("validation accuracy, integer-only (%)"); ax.legend(frameon=False, loc="upper left")
        ax.set_title("Accuracy and depth: mean of 3 seeds, bars = min to max", loc="left", fontsize=11)
        fig.savefig(os.path.join(OUT, "step2_depth.png"), dpi=130); plt.close(fig)
    if len(full) == len(RUNS):
        fig, ax = plt.subplots(figsize=(7.6, 4.6), layout="constrained")
        xs = [counts(RUNS[r][0])[2][1] / 1000 for r in full]
        mean, v = bars(ax, xs, full, "s24", BLUE, None)
        for r, x_, m_ in zip(full, xs, mean):
            ax.annotate({"A": "A (short training)", "B": "B", "C": "C (5 layers)", "L4": "L4 (4 layers)", "L6": "L6 (6 layers)", "W3": "W3 (wide 3 layers)"}[r],
                        (x_, m_), xytext=(-9 if r == "C" else 9, 0), textcoords="offset points", va="center", ha="right" if r == "C" else "left", fontsize=9.5)
        ax.set_xlim(min(xs) - 30, max(xs) + 100)
        ax.set_xlabel("2:4 MACs per image (thousands)"); ax.set_ylabel("2:4 validation accuracy, integer-only (%)")
        ax.set_title("Accuracy and work: mean of 3 seeds, bars = min to max", loc="left", fontsize=11)
        fig.savefig(os.path.join(OUT, "step2_macs.png"), dpi=130); plt.close(fig)

# ---------------------------------------------------------------- commands
cmd = ARGS[0]
if cmd == "data":
    build_data()
elif cmd == "check":
    for arch in ARCH:
        rows, tot, keep = counts(arch)
        for r in rows:
            say("  %s %-5s %5d weights %7d MACs" % ((arch,) + r))
        verify(arch)
    assert counts("5-layer")[1] == [9224, 648224]
    x, y, xv, yv = load()
    torch.manual_seed(0); assert Deep()(xv[:2]).shape == (2, NCLS)
    for f in ("cnn20_dense.pt", "cnn20_24.pt"):                # real trained weights: DeepInt must give IntNet's exact scores
        m = Net(); m.load_state_dict(torch.load(os.path.join("data", f)))
        n, g, p = IntNet(QNet(m), m), DeepInt(m, "3-layer", x[:2000]), pixels(xv[::20])
        assert torch.equal(n.scores(n.fc_input_pix(p)), g.scores(p)), "DeepInt != IntNet"
        say("DeepInt == IntNet: %d scores identical with %s" % (len(p) * NCLS, f))
    say("CHECK PASS")
elif cmd == "bench":
    x, y, xv, yv = load()
    for arch in ARCH:
        for t in (1, 2, 4, 6, 8, 14):
            torch.set_num_threads(t); torch.manual_seed(0)
            m = ARCH[arch][0](); opt = torch.optim.Adam(m.parameters(), lr=LR)
            epoch(m, opt, x, y, None, limit=20)
            t0 = time.time(); epoch(m, opt, x, y, None, limit=100)
            say("%s %2d threads: %.1f ms per batch -> %.0f s per epoch" % (arch, t, 10 * (time.time() - t0), (time.time() - t0) / 100 * len(y) / BATCH))
elif cmd == "run":
    run, seed = ARGS[1], int(ARGS[2])
    verify(RUNS[run][0])
    x, y, xv, yv = load()
    say("=== run %s seed %d: %s, %d + %d epochs, %d threads, train %d, validation %d  %s ===" % ((run, seed) + RUNS[run] + (THREADS, len(y), len(yv), time.strftime("%Y-%m-%d %H:%M:%S"))))
    dense = phase(run, seed, "dense", x, y, xv, yv)
    phase(run, seed, "s24", x, y, xv, yv, start=dense)
    for n_ in ("dense", "s24"):
        show(run, seed, n_, evaluate(run, seed, n_, [x, y, xv, yv]))
    say("=== run %s seed %d finished %s ===" % (run, seed, time.strftime("%H:%M:%S")))
elif cmd == "report":
    report()
else:
    sys.exit("unknown command " + cmd)
