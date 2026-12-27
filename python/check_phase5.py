# python/check_phase5.py -- phase5: independent check of the export (numpy; torch only opens the checkpoint files)
#   python python/check_phase5.py      then python/check_stagec.py checks every layer of the golden dumps (see phase5.md)
# 1. from the float checkpoints: weights, activation scales, M, S, B worked out again with numpy == vivado_nn24/web_phase5/model.js
# 2. FC memory files replayed as the two cores read them, from the dumped FC inputs == scores; labels, predictions
# 3. limits of rtl_nn/requant_pool.v for the new M and S, and its arithmetic (25-bit saturation, 40-bit product) against the exact formula
import json, os, sys
import numpy as np, torch
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MEM, GOLD, P5 = "board/mem_phase5/", "vivado_nn24/stagec_phase5/", "data/phase5/"
t = open("vivado_nn24/web_phase5/model.js", encoding="utf-8").read(); J = json.loads(t[t.index("=") + 1:].strip().rstrip(";"))
fails = 0
def check(name, ok):
    global fails
    fails += not ok; print("  %-100s %s" % (name, "OK" if ok else "WRONG"))
conv = lambda x, w: np.einsum("ocij,ncyxij->noyx", w, np.lib.stride_tricks.sliding_window_view(x, (3, 3), axis=(2, 3)), optimize=True)
def pool(x):
    h = x.shape[2] // 2; return x[:, :, :2 * h, :2 * h].reshape(x.shape[0], x.shape[1], h, 2, h, 2).max(axis=(3, 5))
hexs = lambda f: open(MEM + f).read().split()
s32 = lambda v: np.array([int(h, 16) for h in v], np.uint32).astype(np.int32).astype(np.int64)
lanes = lambda f: np.array([[int(h[14 - 2 * i:16 - 2 * i], 16) for i in range(8)] for h in hexs(f)], np.uint8).astype(np.int8).astype(np.int64)
cal = np.load(P5 + "calib_2000.npy").astype(np.float64)

print("1. checkpoints -> integers")
RQ = {}
for m, f in (("dense", "M_B_s0_dense_last.pt"), ("s24", "M_B_s0_s24_last.pt")):
    sd = {k: v.double().numpy() for k, v in torch.load(P5 + f, weights_only=False)["model"].items()}
    q = lambda w: (np.clip(np.round(w / (np.abs(w).max() / 127)), -127, 127).astype(np.int64), np.abs(w).max() / 127)
    pct = lambda a: np.quantile(a.reshape(-1)[:200000], 0.9999) / 127
    W, s_in, a = {}, 1 / 127, cal
    for l in ("conv1", "conv2"):
        a = pool(np.maximum(conv(a, sd[l + ".weight"]) + sd[l + ".bias"][None, :, None, None], 0))
        s_out = pct(a); w, sw = q(sd[l + ".weight"]); mul = s_in * sw / s_out
        S = int(np.floor(14 - np.log2(mul))); M = int(round(mul * 2.0 ** S)); B = np.round(sd[l + ".bias"] / (s_in * sw)).astype(np.int64)
        check("%s %s: %d weights, B, M=%d, S=%d" % (m, l, w.size, M, S), w.reshape(-1).tolist() == J[m][l]["w"] and B.tolist() == J[m][l]["B"] and (M, S) == (J[m][l]["M"], J[m][l]["S"]))
        RQ[m, l] = (M, S, B, w); s_in = s_out
    w, sw = q(sd["fc.weight"]); B = np.round(sd["fc.bias"] / (s_in * sw)).astype(np.int64)
    check("%s fc: %d weights, B" % (m, w.size), w.reshape(-1).tolist() == J[m]["fc"]["w"] and B.tolist() == J[m]["fc"]["B"])
    if m == "s24":
        check("2:4 pattern: conv2 and fc have at most 2 weights other than 0 in every group of 4",
              all(((np.array(J[m][l]["w"]).reshape(-1, 4) != 0).sum(1) <= 2).all() for l in ("conv2", "fc")))

print("2. FC memory files, read as the cores read them")
sc = s32(hexs("scores.mem")).reshape(20, 2, 20); ex = [(int(h[:2], 16), int(h[2:4], 16), int(h[4:], 16)) for h in hexs("expect.mem")]
act = {m: np.array([int(h, 16) for h in open(GOLD + "board/%s/q2.mem" % m).read().split()], np.int64).reshape(20, 400) for m in ("dense", "s24")}
wd, w24 = lanes("wd.mem"), lanes("w24.mem"); idx = np.array([[(int(h, 16) >> (2 * i)) & 3 for i in range(8)] for h in hexs("idx24.mem")])
check("rows: wd %d, w24 %d, idx24 %d" % (len(wd), len(w24), len(idx)), (len(wd), len(w24), len(idx)) == (1200, 600, 600))
d = np.concatenate([act["dense"] @ wd[400 * p:400 * p + 400] for p in range(3)], 1)[:, :20] + s32(hexs("biasd.mem"))[:20]
b = np.arange(200) // 2 * 4
s = np.concatenate([(act["s24"][:, b[:, None] + idx[200 * p:200 * p + 200]] * w24[200 * p:200 * p + 200]).sum(1) for p in range(3)], 1)[:, :20] + s32(hexs("biass.mem"))[:20]
check("dense: 400 scores == scores.mem", (d == sc[:, 0]).all()); check("2:4: 400 scores == scores.mem", (s == sc[:, 1]).all())
check("first highest score == expect.mem, and image k is class k for both models", all(e == (k, d[k].argmax(), s[k].argmax()) == (k, k, k) for k, e in enumerate(ex)))
for m, f in (("dense", "actd.mem"), ("s24", "acts.mem")):
    check("%s == FC inputs of the 20 images" % f, (np.array([int(h, 16) for h in hexs(f)]).reshape(32, 512)[:20, :400] == act[m]).all())

print("3. requant_pool.v (needs 2^13 <= M <= 2^14, 1 <= S <= 30)")
for (m, l), (M, S, B, w) in RQ.items():
    lim = 127 * np.abs(w).reshape(len(B), -1).sum(1)                                  # largest possible |acc| per channel
    worst = int((lim + np.abs(B)).max())
    acc = np.arange(-worst, worst + 1, dtype=np.int64)                                # every sum acc + B that can occur
    exact = np.clip((acc * M + (1 << (S - 1))) >> S, 0, 127)
    sat = np.clip(acc, -(1 << 24), (1 << 24) - 1); v = sat * M
    hw = np.clip((v + (1 << (S - 1))) >> S, 0, 127)
    check("%-5s %s: M=%d S=%d in range; B %d..%d; largest possible |acc+B| = %d < 2^24; every sum exact, product fits 40 bits"
          % (m, l, M, S, B.min(), B.max(), worst), 1 << 13 <= M <= 1 << 14 and 1 <= S <= 30 and worst < 1 << 24 and (exact == hw).all() and np.abs(v).max() < 1 << 39)
    rq = s32(hexs("sc_rq_%s.mem" % m[0])); bi = s32(hexs("sc_bias_%s.mem" % m[0])); o = 0 if l == "conv1" else 1
    check("      same M, S, B in the sc_ memory files", (rq[2 * o], rq[2 * o + 1]) == (M, S) and (bi[8 * o:8 * o + len(B)] == B).all())
print("CHECK_PHASE5: %s (%d wrong)" % ("PASS" if not fails else "FAIL", fails)); sys.exit(fails != 0)
