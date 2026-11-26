#!/usr/bin/env python3
# python/check_stagec.py -- Stage C step 1 done-check: reload the golden dumps of python/cnn_24.py --stagec and
# recompute every layer independently (numpy int64 only, no torch), using the weights in dashboard/data/model.js.
#   1. each layer from the previous DUMPED layer must equal the next dump        (layer-by-layer bit-exact)
#   2. the full chain from pix.mem alone must equal every dump                   (end-to-end bit-exact)
#   3. scores must equal the earlier, separate exports: board/mem/scores.mem + expect.mem (board set),
#      dashboard/data/selftest.js sc_*/fc_*/pix/pred_* (selftest set)
# Usage (project root):  python python/check_stagec.py [stagec_dir]      default vivado_nn24/stagec
# Exit code 0 = every check passed.
import json, os, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "vivado_nn24", "stagec")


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


model = load_js(os.path.join(ROOT, "dashboard", "data", "model.js"))
selft = load_js(os.path.join(ROOT, "dashboard", "data", "selftest.js"))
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

print("Stage C step 1 check: dumps in %s, weights from dashboard/data/model.js (task %s, %d classes)"
      % (os.path.relpath(SC, ROOT), model["task"], NCLS))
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
            ref = rd(os.path.join(ROOT, "board", "mem", "scores.mem"), 32, 2 * NCLS)
            check("%s scores == board/mem/scores.mem" % m, sc, ref[:n, :NCLS] if m == "dense" else ref[:n, NCLS:])
            exp = [l.strip() for l in open(os.path.join(ROOT, "board", "mem", "expect.mem")).read().split()]
            col = 1 if m == "dense" else 2
            check("%s preds/labels == board/mem/expect.mem" % m,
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
