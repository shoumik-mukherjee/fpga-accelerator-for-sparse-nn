#!/usr/bin/env python3
# python/check_stagec.py -- Stage C step 1 done-check: reload the golden dumps of python/cnn_24.py --stagec and
# recompute every layer independently (numpy int64 only, no torch), using the weights in dashboard/data/model.js.
#   1. each layer from the previous DUMPED layer must equal the next dump        (layer-by-layer bit-exact)
#   2. the full chain from pix.mem alone must equal every dump                   (end-to-end bit-exact)
#   3. scores must equal the earlier, separate exports: board/mem/scores.mem + expect.mem (board set),
#      dashboard/data/selftest.js sc_*/fc_*/pix/pred_* (selftest set)
# Step 2 (--step 2): replay every core job of option C from the exported core layouts (board/mem/sc_*.mem), with the
#   arithmetic of the two cores (dense: sum w[base_w+r]*d[r]; 2:4: lane i reads activation (base_g + b//2)*4 + idx),
#   and compare with the step-1 conv1/conv2 dumps of the 20 board images; also bias, M/S and pixels vs model.js / dumps.
# Usage (project root):  python python/check_stagec.py [stagec_dir] [--step 2] [--mem board/mem] [--web dashboard/data]
# Exit code 0 = every check passed.
import argparse, json, os, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument("stagec_dir", nargs="?", default=os.path.join(ROOT, "vivado_nn24", "stagec"))
ap.add_argument("--step", type=int, choices=[1, 2], default=1)
ap.add_argument("--mem", default=os.path.join(ROOT, "board", "mem"))
ap.add_argument("--web", default=os.path.join(ROOT, "dashboard", "data"), help="folder with model.js + selftest.js")
args = ap.parse_args()
SC = args.stagec_dir
MEMN, WEBN = (os.path.relpath(p, ROOT).replace(os.sep, "/") for p in (args.mem, args.web))


def load_js(path):
    t = open(path, encoding="utf-8").read()
    return json.loads(t[t.index("=") + 1:].strip().rstrip(";"))


def rd(path, bits, n_per):
    v = np.array([int(l, 16) for l in open(path).read().split()], dtype=np.int64)
    if bits == 32:
        v = np.where(v >= 1 << 31, v - (1 << 32), v)
    assert len(v) % n_per == 0, path
    return v.reshape(-1, n_per)


def conv(x, w):                       # x (C,H,W), w (O,C,3,3) -> (O,H-2,W-2), valid, int64
    win = np.lib.stride_tricks.sliding_window_view(x, (3, 3), axis=(1, 2))
    return np.einsum("ocij,cyxij->oyx", w, win)


def requant(acc, B, M, S):
    v = (acc + B[:, None, None]) * M + (1 << (S - 1))
    return np.clip(v >> S, 0, 127)    # >> on int64 = floor division by 2^S


def pool(x):
    C, H, W = x.shape
    return x[:, :H // 2 * 2, :W // 2 * 2].reshape(C, H // 2, 2, W // 2, 2).max(axis=(2, 4))


model = load_js(os.path.join(args.web, "model.js"))
selft = load_js(os.path.join(args.web, "selftest.js"))
NCLS = len(model["classes"])
NET = {}
for m in ("dense", "s24"):
    L = model[m]
    NET[m] = dict(w1=np.array(L["conv1"]["w"], np.int64).reshape(8, 1, 3, 3), B1=np.array(L["conv1"]["B"], np.int64),
                  M1=L["conv1"]["M"], S1=L["conv1"]["S"],
                  w2=np.array(L["conv2"]["w"], np.int64).reshape(16, 8, 3, 3), B2=np.array(L["conv2"]["B"], np.int64),
                  M2=L["conv2"]["M"], S2=L["conv2"]["S"],
                  w3=np.array(L["fc"]["w"], np.int64).reshape(NCLS, 400), B3=np.array(L["fc"]["B"], np.int64))

fails = 0
def check(name, got, ref):
    global fails
    bad = int((np.asarray(got) != np.asarray(ref)).sum())
    fails += bad != 0
    print("  %-52s %8d values  %s" % (name, np.asarray(ref).size, "OK" if bad == 0 else "MISMATCH (%d)" % bad))

def step2():
    mem = args.mem
    raw = lambda f: [int(l, 16) for l in open(os.path.join(mem, f)).read().split()]   # 64-bit rows as Python ints
    lanes8 = lambda v: np.array([[((int(r) >> (8 * i)) & 0xFF) - (256 if (int(r) >> (8 * i)) & 0x80 else 0)
                                  for i in range(8)] for r in v], np.int64)
    WD = lanes8(raw("sc_wd.mem"))                                                       # (162, 8)
    W24 = lanes8(raw("sc_w24.mem"))          # (72, 8)
    IDX = np.array([[(int(r) >> (2 * i)) & 3 for i in range(8)] for r in raw("sc_idx24.mem")])
    print("Stage C step 2 check: core layouts in %s replayed against the step-1 dumps in %s"
          % (os.path.relpath(mem, ROOT), os.path.relpath(SC, ROOT)))
    print("  sc_wd.mem %d rows, sc_w24.mem %d beats, sc_idx24.mem %d beats" % (len(WD), len(W24), len(IDX)))
    for m, t in (("dense", "d"), ("s24", "s")):
        P = NET[m]
        check("%s sc_bias_%s.mem == model.js B1,B2" % (m, t), rd(os.path.join(mem, "sc_bias_%s.mem" % t), 32, 24)[0],
              np.concatenate([P["B1"], P["B2"]]))
        check("%s sc_rq_%s.mem == model.js M1,S1,M2,S2" % (m, t), rd(os.path.join(mem, "sc_rq_%s.mem" % t), 32, 4)[0],
              [P["M1"], P["S1"], P["M2"], P["S2"]])
    d0 = os.path.join(SC, "board")
    n = len(open(os.path.join(d0, "index.txt")).read().splitlines())
    pix = rd(os.path.join(d0, "pix.mem"), 8, 784)
    check("sc_pix.mem == step-1 board pix.mem", rd(os.path.join(mem, "sc_pix.mem"), 8, 784), pix)
    q0 = rd(os.path.join(d0, "q0.mem"), 8, 784).reshape(n, 28, 28)
    G = {m: dict(c1=rd(os.path.join(d0, m, "c1acc.mem"), 32, 5408).reshape(n, 8, 26, 26),
                 q1=rd(os.path.join(d0, m, "q1.mem"), 8, 1352).reshape(n, 8, 13, 13),
                 c2=rd(os.path.join(d0, m, "c2acc.mem"), 32, 1936).reshape(n, 16, 11, 11)) for m in ("dense", "s24")}

    def dense_job(base_w, patch):                     # accel_top: lane i = sum_r W[base_w+r][i] * d[r]
        return (WD[base_w:base_w + len(patch)] * patch[:, None]).sum(0)

    def s24_job(base_w, base_g, beats, act):          # accel24_top: lane i reads act[(base_g + b//2)*4 + idx]
        b = np.arange(beats)
        a = act[(base_g + b // 2)[:, None] * 4 + IDX[base_w:base_w + beats]]
        return (W24[base_w:base_w + beats] * a).sum(0)

    jobs = {"conv1 dense (dense core, rows 0..8)": 0, "conv1 s24 (dense core, rows 9..17)": 0,
            "conv2 dense (dense core, rows 18..161)": 0, "conv2 s24 (2:4 core, beats 0..71)": 0}
    bad = {k: 0 for k in jobs}
    for k in range(n):
        for m, base, key in (("dense", 0, "conv1 dense (dense core, rows 0..8)"), ("s24", 9, "conv1 s24 (dense core, rows 9..17)")):
            for y in range(26):
                for x in range(26):
                    got = dense_job(base, q0[k, y:y + 3, x:x + 3].reshape(-1))
                    bad[key] += int((got != G[m]["c1"][k, :, y, x]).sum()); jobs[key] += 1
        for y in range(10):
            for x in range(10):
                pd = G["dense"]["q1"][k][:, y:y + 3, x:x + 3].reshape(-1)          # [c][ky][kx]
                ps = G["s24"]["q1"][k][:, y:y + 3, x:x + 3].reshape(-1)
                for p in range(2):
                    key = "conv2 dense (dense core, rows 18..161)"
                    got = dense_job(18 + 72 * p, pd)
                    bad[key] += int((got != G["dense"]["c2"][k, 8 * p:8 * p + 8, y, x]).sum()); jobs[key] += 1
                    key = "conv2 s24 (2:4 core, beats 0..71)"
                    got = s24_job(36 * p, 0, 36, ps)
                    bad[key] += int((got != G["s24"]["c2"][k, 8 * p:8 * p + 8, y, x]).sum()); jobs[key] += 1
    global fails
    for key in jobs:
        fails += bad[key] != 0
        print("  %-52s %6d jobs x 8 lanes = %7d values  %s" % (key, jobs[key], 8 * jobs[key],
              "OK" if bad[key] == 0 else "MISMATCH (%d)" % bad[key]))
    print("  images: %d | total jobs %d, values %d" % (n, sum(jobs.values()), 8 * sum(jobs.values())))
    print("\nRESULT: %s (%d failing checks)" % ("PASS" if fails == 0 else "FAIL", fails))
    sys.exit(1 if fails else 0)

if args.step == 2:
    step2()
print("Stage C step 1 check: dumps in %s, weights from %s/model.js (task %s, %d classes)"
      % (os.path.relpath(SC, ROOT), WEBN, model["task"], NCLS))
for sname in ("board", "selftest"):
    d0 = os.path.join(SC, sname)
    idx = [l.split() for l in open(os.path.join(d0, "index.txt")).read().splitlines()]
    labels = np.array([int(l[1]) for l in idx])
    n = len(idx)
    pix = rd(os.path.join(d0, "pix.mem"), 8, 784)
    q0d = rd(os.path.join(d0, "q0.mem"), 8, 784)
    print("\n[%s] %d images" % (sname, n))
    q0 = (254 * pix + 255) // 510
    check("q0 from pix", q0, q0d)
    for m in ("dense", "s24"):
        P, d = NET[m], os.path.join(d0, m)
        c1 = rd(os.path.join(d, "c1acc.mem"), 32, 8 * 26 * 26).reshape(n, 8, 26, 26)
        q1 = rd(os.path.join(d, "q1.mem"), 8, 8 * 13 * 13).reshape(n, 8, 13, 13)
        c2 = rd(os.path.join(d, "c2acc.mem"), 32, 16 * 11 * 11).reshape(n, 16, 11, 11)
        q2 = rd(os.path.join(d, "q2.mem"), 8, 400)
        sc = rd(os.path.join(d, "scores.mem"), 32, NCLS)
        # 1. layer by layer, each from the previous dump
        check("%s conv1 acc from dumped q0" % m, [conv(q0d[k].reshape(1, 28, 28), P["w1"]) for k in range(n)], c1)
        check("%s q1 from dumped conv1 acc" % m, [pool(requant(c1[k], P["B1"], P["M1"], P["S1"])) for k in range(n)], q1)
        check("%s conv2 acc from dumped q1" % m, [conv(q1[k], P["w2"]) for k in range(n)], c2)
        check("%s q2 from dumped conv2 acc" % m, [pool(requant(c2[k], P["B2"], P["M2"], P["S2"])).reshape(-1) for k in range(n)], q2)
        check("%s conv2 acc rows/cols 0..9 alone give q2" % m,
              [pool(requant(c2[k][:, :10, :10], P["B2"], P["M2"], P["S2"])).reshape(-1) for k in range(n)], q2)
        check("%s scores from dumped q2" % m, q2 @ P["w3"].T + P["B3"], sc)
        # 2. end to end from pixels only
        e2e = []
        for k in range(n):
            a = pool(requant(conv(q0[k].reshape(1, 28, 28), P["w1"]), P["B1"], P["M1"], P["S1"]))
            a = pool(requant(conv(a, P["w2"]), P["B2"], P["M2"], P["S2"])).reshape(-1)
            e2e.append(a @ P["w3"].T + P["B3"])
        check("%s scores end-to-end from pix.mem" % m, np.array(e2e), sc)
        pred = sc.argmax(1)
        print("  %-52s %d/%d correct" % ("%s predictions vs index.txt labels" % m, int((pred == labels).sum()), n))
        # 3. against the earlier exports
        if sname == "board":
            ref = rd(os.path.join(args.mem, "scores.mem"), 32, 2 * NCLS)
            check("%s scores == %s/scores.mem" % (m, MEMN), sc, ref[:n, :NCLS] if m == "dense" else ref[:n, NCLS:])
            exp = [l.strip() for l in open(os.path.join(args.mem, "expect.mem")).read().split()]
            col = 1 if m == "dense" else 2
            check("%s preds/labels == %s/expect.mem" % (m, MEMN),
                  np.stack([labels, pred]), np.array([[int(e[0:2], 16) for e in exp], [int(e[2 * col:2 * col + 2], 16) for e in exp]]))
        else:
            k = "d" if m == "dense" else "s"
            if m == "dense":
                check("pix == selftest.js pix", pix, np.array(selft["pix"]))
                check("labels == selftest.js label", labels, np.array(selft["label"]))
            check("%s q2 == selftest.js fc_%s" % (m, k), q2, np.array(selft["fc_" + k]))
            check("%s scores == selftest.js sc_%s" % (m, k), sc, np.array(selft["sc_" + k]))
            check("%s preds == selftest.js pred_%s" % (m, k), pred, np.array(selft["pred_" + k]))

print("\nRESULT: %s (%d failing checks)" % ("PASS" if fails == 0 else "FAIL", fails))
sys.exit(1 if fails else 0)
