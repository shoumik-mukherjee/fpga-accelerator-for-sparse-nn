# python/exp_mistakes.py -- accuracy study, step 1: which test images do the current mix20 models get wrong?
#
# Usage (project root, venv with torch; needs data/ with cnn20_*.pt, MNIST/raw, quickdraw/*.npy):
#   python python/exp_mistakes.py [--blind <png>]
# No training. Writes PNG grids to results/evidence/exp_accuracy/ and prints every table (keep the output as mistakes.log).
# --blind: also save the random-mistake grid of the 2:4 model WITHOUT labels (numbers only), to judge the drawings first.
#
# cnn_24.py is a script without a main guard, so parts of its source are executed as they are (nothing is rewritten):
#   part 1  start .. in front of "(xtr, ytr), (xte, yte) = load_data()"     settings, loaders, fit20
#   part 2  "model" .. in front of "1. dense FP32"                          Net, QNet, IntNet, pixels
# Between them this file loads only the images it needs: the 20,000 test images and the 2,000 calibration images
# (the first 2,000 of the same shuffled training order). The full 210,000 training images would need about 2 GB.
# The resulting integer networks are compared with dashboard/data/model.js: they must be identical.
import argparse, hashlib, json, os, sys, time
import numpy as np
import torch
from PIL import Image, ImageDraw, ImageFont

T0 = time.time()
ap = argparse.ArgumentParser()
ap.add_argument("--blind")
opt = ap.parse_args()

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.dirname(HERE))
SRC = os.path.join(HERE, "cnn_24.py")
OUT = os.path.join("results", "evidence", "exp_accuracy")
CKPT = {"dense": os.path.join("data", "cnn20_dense.pt"), "2:4": os.path.join("data", "cnn20_24.pt")}
EXPECT = {"dense": "94.64", "2:4": "94.45"}          # results/evidence/mix20_eval.log:10
SEED, BATCH = 2026, 500
CLOSE, SURE = 1.0, 3.0      # score gap in logit units: 1st choice < 2.7x / >= 20x as likely as the 2nd (softmax ratio e^gap)
os.makedirs(OUT, exist_ok=True)

def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()

before = {p: sha(p) for p in CKPT.values()}
for p, h in before.items():
    print("sha256 before  %s  %s" % (h, p))

# ---------------------------------------------------------------- definitions from cnn_24.py
M_LOAD = "(xtr, ytr), (xte, yte) = load_data()\n"
M_MODEL = "# ---------------------------------------------------------------- model\n"
M_TRAIN = "# ---------------------------------------------------------------- 1. dense FP32\n"
text = open(SRC, encoding="utf-8").read()
assert all(text.count(m) == 1 for m in (M_LOAD, M_MODEL, M_TRAIN)), "marker not found once in cnn_24.py"
sys.argv = [SRC, "--task", "mix20"]
C = {"__name__": "cnn_24_defs", "__file__": SRC}
exec(compile(text.split(M_LOAD)[0], SRC, "exec"), C)
torch.set_num_threads(max(1, (os.cpu_count() or 2) // 2))   # leave half of the machine to the other jobs
CLASSES, DOODLES, NCLS, QD_TRAIN, QD_TEST = (C[k] for k in ("CLASSES", "DOODLES", "NCLS", "QD_TRAIN", "QD_TEST"))

import torchvision
mtr = torchvision.datasets.MNIST(C["DATA"], train=True)
mte = torchvision.datasets.MNIST(C["DATA"], train=False)
QD = [np.load(os.path.join("data", "quickdraw", n.replace(" ", "_") + ".npy"), mmap_mode="r") for n in DOODLES]

def digits(ds, idx):
    return ds.data[idx].float().unsqueeze(1) / 255.0
def doodles(c, idx):                                  # same steps as load_doodles() in cnn_24.py
    return C["fit20"](torch.tensor(np.array(QD[c][idx]), dtype=torch.float32).view(-1, 1, 28, 28) / 255.0)

NM = len(mtr.data)
order = torch.randperm(NM + 10 * QD_TRAIN, generator=torch.Generator().manual_seed(1))[:2000].tolist()
cal = [digits(mtr, [i]) if i < NM else doodles((i - NM) // QD_TRAIN, [(i - NM) % QD_TRAIN]) for i in order]
C["xtr"] = torch.cat(cal)
exec(compile(text[text.index(M_MODEL):text.index(M_TRAIN)], SRC, "exec"), C)
pixels = C["pixels"]

def testlike(ds, lo, n):
    """10,000 digits + n drawings per doodle class from lo on, as uint8 pixels (what the network gets)"""
    x = [pixels(digits(ds, slice(0, 10000))).to(torch.uint8)]
    y = [ds.targets[:10000]]
    for c in range(10):
        x.append(pixels(doodles(c, slice(lo, lo + n))).to(torch.uint8))
        y.append(torch.full((n,), 10 + c))
    return torch.cat(x), torch.cat(y)

xte, yte = testlike(mte, QD_TRAIN, QD_TEST)
xsm, ysm = testlike(mtr, 0, QD_TEST)                  # 20,000 images the models WERE trained on, same class mix
print("test images %d, training sample %d, calibration %d" % (len(yte), len(ysm), len(C["xtr"])))

def ink(x, lab):
    """stroke width = 2 * area / outline length of the ink (pixels >= 128), longest side of the drawing (pixels >= 32)"""
    b = (x[:, 0] >= 128).numpy()
    p = np.pad(b, ((0, 0), (1, 1), (1, 1)))
    edge = (p[:, 1:] != p[:, :-1]).sum((1, 2)) + (p[:, :, 1:] != p[:, :, :-1]).sum((1, 2))
    w = 2 * b.sum((1, 2))[edge > 0] / edge[edge > 0]
    s = (x[:, 0] >= 32).numpy()
    side = np.maximum(*(28 - s.any(a).argmax(1) - s.any(a)[:, ::-1].argmax(1) for a in (1, 2)))
    print("  %-8s stroke width p10/50/90 = %s px | longest side p10/50/90 = %s px"
          % (lab, " ".join("%.2f" % v for v in np.percentile(w, [10, 50, 90])), " ".join("%.0f" % v for v in np.percentile(side, [10, 50, 90]))))
print("ink of the test images as the network gets them:")
ink(xte[yte < 10], "digits")
ink(xte[yte >= 10], "doodles")
print("drawings per doodle file: " + " ".join("%s %d" % (n, len(q)) for n, q in zip(DOODLES, QD)))

js = open(os.path.join("dashboard", "data", "model.js"), encoding="utf-8").read()
js = json.loads(js[js.index("{"):js.rindex("}") + 1])

def net_of(name):
    m = C["Net"]()
    m.load_state_dict(torch.load(CKPT[name]))
    q = C["QNet"](m)
    n = C["IntNet"](q, m)
    ref = js[{"dense": "dense", "2:4": "s24"}[name]]
    same = all(n_.reshape(-1).tolist() == r for n_, r in (
        (n.w1, ref["conv1"]["w"]), (n.w2, ref["conv2"]["w"]), (n.w3, ref["fc"]["w"]),
        (n.B1, ref["conv1"]["B"]), (n.B2, ref["conv2"]["B"]), (n.B3, ref["fc"]["B"])))
    same &= [n.M1, n.S1, n.M2, n.S2] == [ref["conv1"]["M"], ref["conv1"]["S"], ref["conv2"]["M"], ref["conv2"]["S"]]
    assert same, name + ": integer network differs from dashboard/data/model.js"
    return n, q.sa[2] * q.s3                          # real logit = integer score * scale

def run(n, x):
    return torch.cat([n.scores(n.fc_input_pix(x[i:i + BATCH].long())) for i in range(0, len(x), BATCH)])

R = {}
for name in CKPT:
    n, scale = net_of(name)
    sc = run(n, xte)
    pred = sc.argmax(1)                               # first argmax, as in cnn_24.py and the hardware
    ok = pred == yte
    top = sc.topk(2, dim=1)
    gap = (top.values[:, 0] - top.values[:, 1]).double() * scale
    second = torch.where(top.indices[:, 0] == pred, top.indices[:, 1], top.indices[:, 0])
    rank = (sc > sc.gather(1, yte[:, None])).sum(1)   # 0 = the true class has the best score
    R[name] = dict(pred=pred, ok=ok, gap=gap, second=second, rank=rank, sm=run(n, xsm).argmax(1) == ysm)
    acc = "%.2f" % (100 * ok.double().mean())
    print("%s: integer network == dashboard/data/model.js; integer-only accuracy %s%% (%d / %d), expected %s%%"
          % (name, acc, int(ok.sum()), len(yte), EXPECT[name]))
    if acc != EXPECT[name]:
        sys.exit("STOP: the known accuracy is not reproduced")

pct = lambda t: 100 * t.double().mean().item()
# ---------------------------------------------------------------- tables
for name, r in R.items():
    ok, pred, gap = r["ok"], r["pred"], r["gap"]
    wrong = ~ok
    nw = int(wrong.sum())
    print("\n=== %s: accuracy per class, worst first (%d mistakes: %d digits, %d doodles) ==="
          % (name, nw, int((wrong & (yte < 10)).sum()), int((wrong & (yte >= 10)).sum())))
    per = sorted((pct(ok[yte == c]), c) for c in range(NCLS))
    r["worst"] = [c for _, c in per[:3]]
    for v, c in per:
        sel = yte == c
        print("  %-12s %6.2f%%  wrong %4d of %4d   (precision %6.2f%%, training sample %6.2f%%)"
              % (CLASSES[c], v, int(wrong[sel].sum()), int(sel.sum()), pct(yte[pred == c] == c), pct(r["sm"][ysm == c])))
    print("--- %s: 10 most common mix-ups (true -> predicted)" % name)
    cm = torch.bincount(yte * NCLS + pred, minlength=NCLS * NCLS).reshape(NCLS, NCLS)
    cm.fill_diagonal_(0)
    tot = 0
    for i in cm.flatten().argsort(descending=True, stable=True)[:10].tolist():
        tot += int(cm.flatten()[i])
        print("  %-12s -> %-12s %4d" % (CLASSES[i // NCLS], CLASSES[i % NCLS], int(cm.flatten()[i])))
    print("  together %d = %.1f%% of all mistakes" % (tot, 100 * tot / nw))
    print("--- %s: score gap 1st - 2nd choice, logit units" % name)
    qs = torch.tensor([.1, .25, .5, .75, .9], dtype=torch.float64)
    for lab, s in (("right", ok), ("wrong", wrong)):
        g = gap[s]
        close, sure = int((g < CLOSE).sum()), int((g >= SURE).sum())
        print("  %s answers %5d: p10/25/50/75/90 = %s | close (< %g) %d = %.1f%% | middle %d = %.1f%% | confident (>= %g) %d = %.1f%%"
              % (lab, len(g), " ".join("%.2f" % v for v in torch.quantile(g, qs)), CLOSE, close, 100 * close / len(g),
                 len(g) - close - sure, 100 * (len(g) - close - sure) / len(g), SURE, sure, 100 * sure / len(g)))
    print("  true class was the 2nd choice in %d of %d mistakes = %.1f%%; in the first 3: %.1f%%"
          % (int((r["rank"][wrong] == 1).sum()), nw, pct(r["rank"][wrong] == 1), pct(r["rank"][wrong] <= 2)))
    print("--- %s: training sample (seen in training, not augmented) %.2f%% vs test %.2f%% | digits %.2f / %.2f | doodles %.2f / %.2f"
          % (name, pct(r["sm"]), pct(ok), pct(r["sm"][ysm < 10]), pct(ok[yte < 10]), pct(r["sm"][ysm >= 10]), pct(ok[yte >= 10])))

d, s = R["dense"], R["2:4"]
both = ~d["ok"] & ~s["ok"]
print("\n=== Both models ===")
print("  both wrong %d (same wrong answer %d) | only dense wrong %d | only 2:4 wrong %d | at least one wrong %d"
      % (int(both.sum()), int((both & (d["pred"] == s["pred"])).sum()), int((~d["ok"] & s["ok"]).sum()),
         int((d["ok"] & ~s["ok"]).sum()), int((~d["ok"] | ~s["ok"]).sum())))

# ---------------------------------------------------------------- picture grids
FONT = ImageFont.load_default(15)
Z, PADX, TXT = 6, 12, 58                              # 28x28 pixels shown 6x, exactly what the network gets

def grid(path, idx, r, title, cols=8, blind=False):
    rows = -(-len(idx) // cols)
    w, h = 28 * Z + PADX, 28 * Z + TXT
    im = Image.new("RGB", (cols * w + PADX, rows * h + 34), "white")
    dr = ImageDraw.Draw(im)
    dr.text((PADX, 8), title, fill="black", font=FONT)
    for k, i in enumerate(idx):
        x, y = PADX + (k % cols) * w, 34 + (k // cols) * h
        im.paste(Image.fromarray(xte[i, 0].numpy()).resize((28 * Z, 28 * Z), Image.NEAREST).convert("RGB"), (x, y))
        if blind:
            dr.text((x, y + 28 * Z + 2), "%d" % (k + 1), fill="black", font=FONT)
        else:
            dr.text((x, y + 28 * Z + 2), "%d. true: %s" % (k + 1, CLASSES[yte[i]]), fill=(0, 100, 0), font=FONT)
            dr.text((x, y + 28 * Z + 18), "said: %s" % CLASSES[r["pred"][i]], fill=(180, 0, 0), font=FONT)
            dr.text((x, y + 28 * Z + 34), "gap %.2f" % r["gap"][i], fill="black", font=FONT)
    im.save(path, optimize=True)

def listing(path, idx, r):
    print("\n%s  (tile: test index, true -> predicted, gap)" % path.replace("\\", "/"))
    for k, i in enumerate(idx):
        print("  %2d: #%-5d %s -> %s  %.2f" % (k + 1, i, CLASSES[yte[i]], CLASSES[r["pred"][i]], r["gap"][i]))

for name, r in R.items():
    tag = {"dense": "dense", "2:4": "s24"}[name]
    bad = (~r["ok"]).nonzero().view(-1).numpy()
    rng = np.random.default_rng(SEED)
    rnd = rng.choice(bad, 40, replace=False).tolist()
    sure = bad[np.argsort(-r["gap"][bad].numpy(), kind="stable")[:40]].tolist()
    worst = sum((rng.choice(bad[yte[bad].numpy() == c], 10, replace=False).tolist() for c in r["worst"]), [])
    for kind, idx, title, cols in (
            ("random40", rnd, "%s model: 40 random mistakes of %d (seed %d)" % (name, len(bad), SEED), 8),
            ("confident40", sure, "%s model: the 40 most confident mistakes" % name, 8),
            ("worst3", worst, "%s model: 10 random mistakes from each of the 3 worst classes (%s)"
             % (name, ", ".join(CLASSES[c] for c in r["worst"])), 10)):
        path = os.path.join(OUT, "%s_%s.png" % (kind, tag))
        grid(path, idx, r, title, cols)
        listing(path, idx, r)
    if opt.blind and name == "2:4":
        grid(opt.blind, rnd, r, "unlabelled", 8, blind=True)

print()
for p, h in before.items():
    assert sha(p) == h, p + " changed"
    print("sha256 after   %s  %s  unchanged" % (h, p))
print("run time %.0f s" % (time.time() - T0))
