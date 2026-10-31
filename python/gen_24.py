# python/gen_24.py -- test data for the 2:4 structured-sparse accelerator (Phase 3, Step 3b)
# Usage (from the project root):  python python/gen_24.py [out_dir]      default out_dir = vivado_nn/mem24
#
# One network layer slice: 8 lanes, each lane = one dot product of LEN dense positions.
#   weights     : random signed INT8 (never 0), then 2:4 pruned per lane -- in every group of 4
#                 positions keep the 2 with the largest |w|, set the other 2 to 0 (done ONCE, offline)
#   activations : post-ReLU style, 0..127; a fraction `sp` of them is 0. Stored as-is (never compressed).
#
# For every activation sparsity sp in SPARSITY it writes  <out_dir>/a<sp>/ :
#   Dense files (same format as gen_sparse.py, for the existing accel_top base/gated designs):
#     w.mem      LEN rows x 16 hex   pruned weights incl. zeros, lane 0 in the lowest byte
#     d.mem      LEN rows x 16 hex   activations,               lane 0 in the lowest byte
#     exp.mem    8 acc + 8 skip (8 hex each); skip = beats with w==0 or d==0
#   2:4 files (for accel24_top):
#     w24.mem    LEN/2 rows x 16 hex  kept weights, 2 per group, in ascending position order
#     idx24.mem  LEN/2 rows x 4 hex   2-bit position (0..3) of each kept weight, lane i at bits [2i+1:2i]
#     (activations: the same d.mem -- row r = dense position r; lane i loads byte i into its own memory)
#     exp24.mem  8 acc + 8 skip; acc identical to exp.mem, skip = kept beats whose activation is 0
#   stats.txt
# Both designs compute exactly the same pruned network, so acc must match bit for bit.
import numpy as np, os, sys

LEN, N = 512, 8
SPARSITY = [0, 25, 50, 75, 90]          # activation sparsity, %
SEED = 2024
out = sys.argv[1] if len(sys.argv) > 1 else os.path.join("vivado_nn", "mem24")
assert LEN % 4 == 0

def pack8(a):    # rows of N signed bytes -> hex, lane 0 in the lowest byte
    return ["".join("%02x" % (int(v) & 0xFF) for v in reversed(row)) for row in a]

def pack2(a):    # rows of N 2-bit values -> 4 hex digits, lane 0 in bits [1:0]
    return ["%04x" % sum((int(v) & 3) << (2 * i) for i, v in enumerate(row)) for row in a]

def prune_24(w):
    """w: (LEN, N). Returns dense pruned weights, kept weights (LEN/2, N), indices (LEN/2, N)."""
    g = w.reshape(LEN // 4, 4, N)                         # [group, pos, lane]
    order = np.argsort(-np.abs(g), axis=1, kind="stable")  # largest |w| first
    keep = np.sort(order[:, :2, :], axis=1)              # 2 kept positions, ascending
    kw = np.take_along_axis(g, keep, axis=1)             # [group, 2, lane]
    dense = np.zeros_like(g)
    np.put_along_axis(dense, keep, kw, axis=1)
    return dense.reshape(LEN, N), kw.reshape(LEN // 2, N), keep.reshape(LEN // 2, N)

def write(path, lines):
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")

rng = np.random.default_rng(SEED)
w_raw = rng.integers(1, 128, size=(LEN, N)) * rng.choice([-1, 1], size=(LEN, N))
w_dense, w_kept, idx = prune_24(w_raw)                    # same weights for every sweep point

# structural checks on the pruning
assert (np.count_nonzero(w_dense.reshape(LEN // 4, 4, N), axis=1) == 2).all()
assert (idx[0::2] < idx[1::2]).all()

for sp in SPARSITY:
    a = rng.integers(1, 128, size=(LEN, N))
    a[rng.random((LEN, N)) < sp / 100.0] = 0

    # dense reference (what base/gated compute) and 2:4 model (what accel24 computes)
    acc_dense = (w_dense.astype(np.int64) * a).sum(axis=0)
    beat = np.arange(LEN // 2)
    a_sel = a[(beat // 2)[:, None] * 4 + idx, np.arange(N)[None, :]]   # activation at {group, idx}
    acc_24 = (w_kept.astype(np.int64) * a_sel).sum(axis=0)
    assert (acc_dense == acc_24).all(), "2:4 model != dense pruned model"

    skip_dense = ((w_dense == 0) | (a == 0)).sum(axis=0)
    skip_24 = ((w_kept == 0) | (a_sel == 0)).sum(axis=0)
    acc32 = [int(x) & 0xFFFFFFFF for x in acc_dense]

    p = os.path.join(out, "a%d" % sp)
    os.makedirs(p, exist_ok=True)
    write(os.path.join(p, "w.mem"), pack8(w_dense))
    write(os.path.join(p, "d.mem"), pack8(a))
    write(os.path.join(p, "exp.mem"), ["%08x" % x for x in acc32 + [int(s) for s in skip_dense]])
    write(os.path.join(p, "w24.mem"), pack8(w_kept))
    write(os.path.join(p, "idx24.mem"), pack2(idx))
    write(os.path.join(p, "exp24.mem"), ["%08x" % x for x in acc32 + [int(s) for s in skip_24]])
    act_zero = (a == 0).mean()
    write(os.path.join(p, "stats.txt"), [
        "act_sparsity=%.4f" % act_zero,
        "weight_sparsity=%.4f" % (w_dense == 0).mean(),
        "dense_beats=%d dense_skip_rate=%.4f" % (LEN, skip_dense.sum() / float(LEN * N)),
        "sparse24_beats=%d sparse24_skip_rate=%.4f" % (LEN // 2, skip_24.sum() / float(LEN // 2 * N)),
    ])
    print("a%-3d act zeros %.3f | dense: %d beats, skip %.3f | 2:4: %d beats, skip %.3f | acc match OK"
          % (sp, act_zero, LEN, skip_dense.sum() / float(LEN * N),
             LEN // 2, skip_24.sum() / float(LEN // 2 * N)))
print("written to", os.path.abspath(out))