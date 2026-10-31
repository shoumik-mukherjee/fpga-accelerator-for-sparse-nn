# Usage (terminal, venv active): python python/gen_sparse.py vivado_nn/mem
import numpy as np, os, sys
LEN, N = 512, 8
SPARSITY = [0, 25, 50, 75, 90]
out = sys.argv[1] if len(sys.argv) > 1 else "vivado_nn/mem"
rng = np.random.default_rng(1234)

def nonzero():
    return rng.integers(1, 128, size=(LEN, N)) * rng.choice([-1, 1], size=(LEN, N))

def pack(a):  # PE0 in the lowest byte
    return ["".join("%02x" % (int(v) & 0xFF) for v in reversed(row)) for row in a]

for sp in SPARSITY:
    s = sp / 100.0
    pz = 1.0 - np.sqrt(1.0 - s)          # P(w==0)=P(d==0)=pz -> P(pair skipped)=s
    w, d = nonzero(), nonzero()
    w[rng.random((LEN, N)) < pz] = 0
    d[rng.random((LEN, N)) < pz] = 0
    acc  = (w.astype(np.int64) * d).sum(axis=0) & 0xFFFFFFFF
    skip = ((w == 0) | (d == 0)).sum(axis=0)
    p = os.path.join(out, "s%d" % sp)
    os.makedirs(p, exist_ok=True)
    open(os.path.join(p, "w.mem"), "w").write("\n".join(pack(w)) + "\n")
    open(os.path.join(p, "d.mem"), "w").write("\n".join(pack(d)) + "\n")
    open(os.path.join(p, "exp.mem"), "w").write(
        "\n".join(["%08x" % int(x) for x in list(acc) + list(skip)]) + "\n")
    open(os.path.join(p, "stats.txt"), "w").write(
        "skip_rate=%.4f\n" % (skip.sum() / float(LEN * N)))
    print("s%d: actual skip rate %.3f" % (sp, skip.sum() / float(LEN * N)))