#!/usr/bin/env python3
# python/gen_patch_ref.py -- Stage C step 4: expected patch_gen streams + im2col of the step-1 dumps.
# Usage (project root):  python python/gen_patch_ref.py <out_dir> [stagec_dir]      (plain Python, no numpy/torch)
# Layout rules (docs/STAGE_C_PLAN.md step 4, option C):
#   positions in 2x2-pool-window order: windows (wy, wx) row-major, then (dy, dx) = (0,0) (0,1) (1,0) (1,1);
#   conv1: 13 x 13 windows (output 26 x 26), conv2: 5 x 5 windows (positions 0..9; row/col 10 dropped by the pool)
#   patch rows [c][ky][kx]; feature maps stored [c][y][x]: conv1 28 x 28 x 1, conv2 13 x 13 x 8
# Writes:
#   seq_conv1.mem / seq_conv2.mem   one 32-bit hex word per patch row:
#       [10:0] addr  [17:11] row  [22:18] x  [27:23] y  [28] row is last of patch  [29] win_first  [30] win_last
#       [31] last position of the layer
#   im2col_c1.mem            per board image: the 676 x 9 patch bytes from q0 (index [y+ky][x+kx], not via addr)
#   im2col_c2_d/_s.mem       per board image: the 100 x 72 patch bytes from q1 of each model (index [c][y+ky][x+kx])
import os, sys

out = sys.argv[1]
sc = sys.argv[2] if len(sys.argv) > 2 else None
os.makedirs(out, exist_ok=True)
LAYERS = {1: dict(nw=13, C=1, W=28), 2: dict(nw=5, C=8, W=13)}


def positions(L):
    nw = LAYERS[L]["nw"]
    for wy in range(nw):
        for wx in range(nw):
            for dy, dx in ((0, 0), (0, 1), (1, 0), (1, 1)):
                yield 2 * wy + dy, 2 * wx + dx, (dy, dx) == (0, 0), (dy, dx) == (1, 1), (wy, wx) == (nw - 1, nw - 1) and (dy, dx) == (1, 1)


def patch(L):
    C = LAYERS[L]["C"]
    return [(c, ky, kx) for c in range(C) for ky in range(3) for kx in range(3)]


def write(name, lines):
    with open(os.path.join(out, name), "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


for L in (1, 2):
    W, rows = LAYERS[L]["W"], []
    pr = patch(L)
    for y, x, wf, wl, ll in positions(L):
        for r, (c, ky, kx) in enumerate(pr):
            addr = c * W * W + (y + ky) * W + (x + kx)
            word = addr | r << 11 | x << 18 | y << 23 | (r == len(pr) - 1) << 28 | wf << 29 | wl << 30 | ll << 31
            rows.append("%08x" % word)
    write("seq_conv%d.mem" % L, rows)
    print("seq_conv%d.mem: %d positions x %d rows = %d words" % (L, len(rows) // len(pr), len(pr), len(rows)))

if sc:
    def rd8(p, n):
        v = [int(l, 16) for l in open(p).read().split()]
        assert len(v) % n == 0, p
        return [v[i:i + n] for i in range(0, len(v), n)]
    board = os.path.join(sc, "board")
    q0 = rd8(os.path.join(board, "q0.mem"), 784)
    lines = []
    for img in q0:
        g = [[img[y * 28 + x] for x in range(28)] for y in range(28)]
        for y, x, *_ in positions(1):
            lines += ["%02x" % g[y + ky][x + kx] for _, ky, kx in patch(1)]
    write("im2col_c1.mem", lines)
    print("im2col_c1.mem: %d images, %d bytes" % (len(q0), len(lines)))
    for tag, m in (("d", "dense"), ("s", "s24")):
        q1 = rd8(os.path.join(board, m, "q1.mem"), 1352)
        lines = []
        for img in q1:
            g = [[[img[c * 169 + y * 13 + x] for x in range(13)] for y in range(13)] for c in range(8)]
            for y, x, *_ in positions(2):
                lines += ["%02x" % g[c][y + ky][x + kx] for c, ky, kx in patch(2)]
        write("im2col_c2_%s.mem" % tag, lines)
        print("im2col_c2_%s.mem: %d images, %d bytes" % (tag, len(q1), len(lines)))
