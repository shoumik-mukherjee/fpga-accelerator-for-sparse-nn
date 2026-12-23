# python/exp_conv1_24.py -- Phase 4, step 2: can conv1 of the mix20 2:4 model be pruned as well? (accuracy experiment)
#
# Usage (project root, venv with torch):   python python/exp_conv1_24.py
#   Resumable: a finished checkpoint data/exp_conv1_<variant>_s<seed>.pt is reused, only missing runs are trained.
#
# Variants, each fine-tuned from data/cnn20_dense.pt with cnn_24.py's own mix20 settings (3 epochs, lr 5e-4, cosine):
#   A (control)  conv2 + fc pruned with mask_24, as today
#   B            conv1 + conv2 + fc pruned
# conv1 rule: the 9 taps of a filter in [kh][kw] order, padded to 12 with zeros -> groups {0-3} {4-7} {8 + 3 pads}; keep the
# 2 largest |w| of each full group and tap 8 of the last: 5 of 9 weights per filter, 6 beats on the 2:4 core.
# Decision rule (fixed before running): accept if the mean integer-only drop, A minus B over seeds 0 1 2, is <= 0.3 points.
#
# cnn_24.py is a script without a main guard, so importing it would also evaluate and export. Instead the part of its
# source in front of "1. dense FP32" (arguments, data, Net, mask_24, augment, train, QNet, IntNet) is executed as it is.
import hashlib, os, sys, time
import torch

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.dirname(HERE))
SRC = os.path.join(HERE, "cnn_24.py")
MARK = "# ---------------------------------------------------------------- 1. dense FP32\n"
VARIANTS, SEEDS, LR, MAX_DROP = ("A", "B"), (0, 1, 2), 5e-4, 0.3
PROTECTED = [os.path.join("data", n) for n in ("cnn20_dense.pt", "cnn20_24.pt")]

def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()

def say(s=""):
    print(s, flush=True)

say("=== exp_conv1_24.py start %s ===" % time.strftime("%Y-%m-%d %H:%M:%S"))
before = {p: sha(p) for p in PROTECTED}
for p, h in before.items():
    say("sha256 before  %s  %s" % (h, p))
text = open(SRC, encoding="utf-8").read()
assert text.count(MARK) == 1, "marker not found once in cnn_24.py"
sys.argv = [SRC, "--task", "mix20"]
C = {"__name__": "cnn_24_defs", "__file__": SRC}
exec(compile(text.split(MARK)[0], SRC, "exec"), C)
Net, mask_24, QNet, IntNet, pixels = (C[k] for k in ("Net", "mask_24", "QNet", "IntNet", "pixels"))
xte, yte, NCLS, DOODLES, EPOCHS = C["xte"], C["yte"], C["NCLS"], C["DOODLES"], C["EPOCHS_FT"]
NT = len(yte)
assert C["MIX"] and EPOCHS == 3 and NT == 20000 and NCLS == 20

# train() calls acc_fp32 once at the end of each epoch: wrap it to get epoch times
_acc, marks = C["acc_fp32"], []
def timed_acc(model):
    marks.append(time.time())
    return _acc(model)
C["acc_fp32"] = timed_acc

def mask_conv1(w):
    p = torch.zeros(w.shape[0], 12)
    p[:, :9] = w.detach().reshape(w.shape[0], 9)
    m = mask_24(p)[:, :9].clone()
    m[:, 8] = 1.0
    assert (m.sum(1) == 5).all()
    return m.reshape(w.shape)

def pattern_ok(w, conv1=False):
    """at most 2 non-zero weights in every group of 4 inputs (conv1: padded to 12)"""
    f = w.detach().reshape(w.shape[0], -1)
    if conv1:
        f = torch.cat([f, torch.zeros(f.shape[0], 3, dtype=f.dtype)], 1)
    return bool(((f.reshape(f.shape[0], -1, 4) != 0).sum(2) <= 2).all())

def evaluate(model, variant):
    """all figures of one model; variant None = unpruned. Batches of 2000: every image is independent, same result."""
    pruned = {None: (), "A": ("conv2", "fc"), "B": ("conv1", "conv2", "fc")}[variant]
    q = QNet(model)
    n = IntNet(q, model)
    iw = {"conv1": q.w1, "conv2": q.w2, "fc": q.w3}
    for l in pruned:
        fw = getattr(model, l).weight
        assert pattern_ok(fw, l == "conv1"), l + ": FP32 weights are not 2:4"
        assert pattern_ok(iw[l], l == "conv1"), l + ": INT8 weights are not 2:4"
        assert not ((iw[l] != 0) & (fw == 0)).any(), l + ": INT8 non-zero where FP32 is zero"
    r = {"fp32": _acc(model)}
    ok8, pred = 0, []
    for i in range(0, NT, 2000):
        C["xte"], C["yte"] = xte[i:i + 2000], yte[i:i + 2000]
        ok8 += round(q.accuracy() * len(C["yte"]) / 100)
        pred.append(n.scores(n.fc_input_pix(pixels(C["xte"]))).argmax(1))
    C["xte"], C["yte"] = xte, yte
    p = torch.cat(pred)
    hit, dig = p == yte, yte < 10
    pct = lambda t: 100.0 * t.double().mean().item()
    r.update(int8=100.0 * ok8 / NT, correct=int(hit.sum()), intonly=pct(hit), digits=pct(hit[dig]), doodles=pct(hit[~dig]),
             kind=pct((p < 10) == dig), per=[pct(hit[yte == 10 + c]) for c in range(10)],
             nz1=int((q.w1 != 0).sum()), MS=[(n.M1, n.S1), (n.M2, n.S2)], pruned=pruned)
    r["pre_ok"] = all(2 ** 13 <= M <= 2 ** 14 and 1 <= S <= 30 for M, S in r["MS"])
    return r

def show(name, r):
    say("%s: FP32 %.2f%%  INT8 %.2f%%  integer-only %.3f%% (%d / %d)" % (name, r["fp32"], r["int8"], r["intonly"], r["correct"], NT))
    say("   integer-only: digits %.2f%% | doodles %.2f%% | digit-or-doodle %.2f%%" % (r["digits"], r["doodles"], r["kind"]))
    say("   per doodle: " + "  ".join("%s %.1f%%" % (d, v) for d, v in zip(DOODLES, r["per"])))
    say("   2:4 pattern held in FP32 and INT8: %s | conv1 INT8 non-zero %d of 72" % (" + ".join(r["pruned"]) or "(not pruned)", r["nz1"]))
    say("   requant: conv1 M=%d S=%d | conv2 M=%d S=%d | fc none | precondition %s"
        % (*r["MS"][0], *r["MS"][1], "OK" if r["pre_ok"] else "VIOLATED"))

def fine_tune(variant, seed, path):
    m = Net()
    m.load_state_dict(torch.load(PROTECTED[0]))
    masks = [(m.conv2.weight, mask_24(m.conv2.weight)), (m.fc.weight, mask_24(m.fc.weight))]
    if variant == "B":
        masks.insert(0, (m.conv1.weight, mask_conv1(m.conv1.weight)))
    with torch.no_grad():
        for p, k in masks:
            p.mul_(k)
    say("%s seed %d: before fine-tune FP32 %.2f%%; %d epochs, lr %g" % (variant, seed, _acc(m), EPOCHS, LR))
    marks.clear()
    torch.manual_seed(seed)                     # right before the fine-tune: same batches + augmentation for A and B
    t0 = time.time()
    C["train"](m, EPOCHS, masks=masks, lr=LR)
    rng = hashlib.sha256(torch.get_rng_state().numpy().tobytes()).hexdigest()[:16]
    for p, k in masks:
        assert not (p.detach()[k == 0] != 0).any(), "mask not held"
    ep = [b - a for a, b in zip([t0] + marks, marks)]
    meta = {"variant": variant, "seed": seed, "epochs": EPOCHS, "lr": LR, "start": before[PROTECTED[0]],
            "seconds": time.time() - t0, "epoch_s": ep, "rng_end": rng}
    torch.save({"state": m.state_dict(), "meta": meta}, path + ".part")
    os.replace(path + ".part", path)            # a checkpoint exists only when its run is complete

# ---------------------------------------------------------------- reference: the existing models (read only)
say("\n=== Reference: existing checkpoints (must match results/evidence/mix20_eval.log) ===")
for name, path, v in (("dense cnn20_dense.pt", PROTECTED[0], None), ("2:4 cnn20_24.pt", PROTECTED[1], "A")):
    m = Net()
    m.load_state_dict(torch.load(path))
    show(name, evaluate(m, v))

# ---------------------------------------------------------------- the 6 runs, one after another
R, M = {}, {}
for s in SEEDS:
    for v in VARIANTS:
        path = os.path.join("data", "exp_conv1_%s_s%d.pt" % (v, s))
        assert path not in PROTECTED
        say("\n=== Run %s seed %d  %s ===" % (v, s, time.strftime("%H:%M:%S")))
        if os.path.exists(path):
            say("reusing finished " + path)
        else:
            fine_tune(v, s, path)
        ck = torch.load(path)
        meta = ck["meta"]
        assert (meta["variant"], meta["seed"], meta["epochs"], meta["lr"], meta["start"]) == (v, s, EPOCHS, LR, before[PROTECTED[0]]), "stale checkpoint " + path
        m = Net()
        m.load_state_dict(ck["state"])
        say("   trained in %.0f s (epochs %s s), rng state after training %s" % (meta["seconds"], " ".join("%.0f" % e for e in meta["epoch_s"]), meta["rng_end"]))
        R[v, s], M[v, s] = evaluate(m, v), meta
        show("%s seed %d" % (v, s), R[v, s])

# ---------------------------------------------------------------- summary
say("\n=== Summary (Python integer-only accuracy on %d test images, not xsim) ===" % NT)
say("run    FP32    INT8    integer-only  digits   doodles  digit-or-doodle")
for (v, s), r in R.items():
    say("%s s%d   %.2f%%  %.2f%%  %.3f%%       %.2f%%   %.2f%%   %.2f%%" % (v, s, r["fp32"], r["int8"], r["intonly"], r["digits"], r["doodles"], r["kind"]))
for v in VARIANTS:
    for key, lab in (("fp32", "FP32"), ("int8", "INT8"), ("intonly", "integer-only"), ("digits", "digits"), ("doodles", "doodles"), ("kind", "digit-or-doodle")):
        x = [R[v, s][key] for s in SEEDS]
        say("%s %-16s mean %.3f%%  min %.3f%%  max %.3f%%" % (v, lab, sum(x) / len(x), min(x), max(x)))
for c, d in enumerate(DOODLES):
    a_, b_ = (sum(R[v, s]["per"][c] for s in SEEDS) / len(SEEDS) for v in VARIANTS)
    say("per doodle, mean of seeds: %-12s A %.2f%%  B %.2f%%  B-A %+.2f" % (d, a_, b_, b_ - a_))
diff = [R["B", s]["correct"] - R["A", s]["correct"] for s in SEEDS]
for s, d in zip(SEEDS, diff):
    say("paired B - A, seed %d: %+d images = %+.3f points (same rng state after training: %s)" % (s, d, 100.0 * d / NT, M["A", s]["rng_end"] == M["B", s]["rng_end"]))
drop = -100.0 * sum(diff) / (len(SEEDS) * NT)
passed = -sum(diff) * 100 * 10 <= round(MAX_DROP * 10) * len(SEEDS) * NT      # integers, no rounding at the limit
say("mean integer-only drop A - B: %.3f points, limit %.1f" % (drop, MAX_DROP))
say("requant_pool precondition on every run: %s" % ("OK" if all(r["pre_ok"] for r in R.values()) else "VIOLATED"))
say("DECISION: conv1 pruning %s" % ("ACCEPTED" if passed else "REJECTED"))
same = True
for p in PROTECTED:
    h = sha(p)
    same &= h == before[p]
    say("sha256 after   %s  %s  %s" % (h, p, "unchanged" if h == before[p] else "CHANGED"))
assert same, "a protected checkpoint changed"
say("total training time %.0f s; end %s" % (sum(m["seconds"] for m in M.values()), time.strftime("%Y-%m-%d %H:%M:%S")))
