# python/gen_vectors.py
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from golden_model import sparse_mac_golden  # noqa: E402

N_PE = 8
MAX_BEATS = 32768
MAX_CASES = 1024
OUT = os.path.normpath(os.path.join(HERE, "..", "tb", "vectors"))


def pack8(vals):
    return sum((int(v) & 0xFF) << (8 * i) for i, v in enumerate(vals))


def pack32(vals):
    return sum((int(v) & 0xFFFFFFFF) << (32 * i) for i, v in enumerate(vals))


def rand_case(rng, n, density):
    W = rng.integers(-128, 128, size=(N_PE, n), dtype=np.int8)
    D = rng.integers(-128, 128, size=(N_PE, n), dtype=np.int8)
    W[rng.random((N_PE, n)) < density] = 0
    D[rng.random((N_PE, n)) < density] = 0
    return W, D


def build_cases():
    cases = []

    # Directed: lane 0 expected (16386, 2)
    W = np.zeros((N_PE, 4), dtype=np.int8)
    D = np.zeros((N_PE, 4), dtype=np.int8)
    W[0] = [1, 0, -128, 5];          D[0] = [2, 7, -128, 0]
    W[1] = [-128] * 4;               D[1] = [-128] * 4
    W[2] = [0, 0, 0, 0];             D[2] = [9, 9, 9, 9]
    W[3] = [1, 1, 1, 1];             D[3] = [1, 1, 1, 1]
    W[4] = [127] * 4;                D[4] = [127] * 4
    W[5] = [-1, 2, -3, 4];           D[5] = [4, -3, 2, -1]
    W[6] = [5, 0, 5, 0];             D[6] = [0, 5, 0, 5]
    W[7] = [-128, 127, -128, 127];   D[7] = [127, -128, 127, -128]
    cases.append((W, D))

    # Worst-case magnitude
    cases.append((np.full((N_PE, 16), -128, dtype=np.int8),
                  np.full((N_PE, 16), -128, dtype=np.int8)))

    rng = np.random.default_rng(7)

    # All skipped (zero weights, then zero data)
    n = 32
    cases.append((np.zeros((N_PE, n), dtype=np.int8),
                  rng.integers(-128, 128, size=(N_PE, n), dtype=np.int8)))
    cases.append((rng.integers(-128, 128, size=(N_PE, n), dtype=np.int8),
                  np.zeros((N_PE, n), dtype=np.int8)))

    # Lane isolation: only lane k active
    rng = np.random.default_rng(11)
    n = 24
    for k in range(N_PE):
        W = np.zeros((N_PE, n), dtype=np.int8)
        D = np.zeros((N_PE, n), dtype=np.int8)
        W[k] = rng.integers(1, 128, size=n, dtype=np.int8)
        D[k] = rng.integers(1, 128, size=n, dtype=np.int8)
        cases.append((W, D))

    # Random sparsity sweep
    rng = np.random.default_rng(1234)
    densities = [0.0, 0.25, 0.5, 0.75, 1.0]
    for _ in range(300):
        n = int(rng.integers(1, 65))
        density = float(rng.choice(densities))
        cases.append(rand_case(rng, n, density))

    return cases


def main():
    cases = build_cases()
    total_beats = sum(W.shape[1] for W, _ in cases)
    assert len(cases) <= MAX_CASES, "too many cases"
    assert total_beats <= MAX_BEATS, "too many beats"

    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "w.mem"), "w") as fw, \
         open(os.path.join(OUT, "d.mem"), "w") as fd, \
         open(os.path.join(OUT, "len.mem"), "w") as fl, \
         open(os.path.join(OUT, "exp_acc.mem"), "w") as fa, \
         open(os.path.join(OUT, "exp_skip.mem"), "w") as fs, \
         open(os.path.join(OUT, "ncases.mem"), "w") as fn:
        for W, D in cases:
            n = W.shape[1]
            for t in range(n):
                fw.write(f"{pack8(W[:, t]):016x}\n")
                fd.write(f"{pack8(D[:, t]):016x}\n")
            fl.write(f"{n:08x}\n")
            accs, skips = [], []
            for i in range(N_PE):
                acc, skip = sparse_mac_golden(W[i], D[i])
                accs.append(int(acc))
                skips.append(int(skip))
            fa.write(f"{pack32(accs):064x}\n")
            fs.write(f"{pack32(skips):064x}\n")
        fn.write(f"{len(cases):08x}\n")

    print(f"wrote {len(cases)} cases, {total_beats} beats -> {OUT}")


if __name__ == "__main__":
    main()