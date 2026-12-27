# python/export_phase5.py -- phase5: export the chosen network (messy B, seed 0, dense and 2:4) for the board, the page and xsim
#
#   python python/export_phase5.py        (project root, venv with torch)
# Runs python/cnn_24.py --task mix20 --board --web --stagec as it is, with only these changes made in memory:
#   checkpoints   data/phase5/M_B_s0_{dense,s24}_last.pt, fixed by SHA-256 (accuracy study: branch exp-accuracy, step4_real.md)
#   calibration   data/phase5/calib_2000.npy = the first 2000 training images of the accuracy study. The activation scales, and so
#                 M, S and B, depend on them; with cnn_24.py's own first 2000 images it would be a slightly different network.
#   outputs       NEW folders: board/mem_phase5, vivado_nn24/stagec_phase5, vivado_nn24/web_phase5. It stops if one of them exists.
# No training. The test images are used as cnn_24.py always does: accuracy table, stored images (the first test image of every class
# that both models get right), self-test images. The accuracy must be that of the one test-set run (18986 / 18859 of 20000).
import hashlib, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(os.path.dirname(HERE))
P5 = "data/phase5/"
SHA = {"M_B_s0_dense_last.pt": "5761d4acdaf79d6189d4499ec7717d90e7dd9216cf317525231371ce02a71d19",
       "M_B_s0_s24_last.pt": "9a0d068a3a5efaf372c75b229968d765e184104c5b6811c0dcf6009fd9596f07",
       "calib_2000.npy": "91e2f98282de7fdf38bddfbe5c4f00af2458e5b926e3a5953aea1ba4fe1422a8"}
OUT = {"--board_out": "board/mem_phase5", "--stagec_out": "vivado_nn24/stagec_phase5", "--web_out": "vivado_nn24/web_phase5"}
for f, h in SHA.items():
    got = hashlib.sha256(open(P5 + f, "rb").read()).hexdigest()
    assert got == h, "%s: sha256 %s, expected %s" % (f, got, h)
    print("sha256 %s  %s" % (h, P5 + f))
for d in OUT.values():
    assert not os.path.exists(d), d + " exists: this script never overwrites"

SRC = os.path.join(HERE, "cnn_24.py")
text = open(SRC, encoding="utf-8").read()
def sub(old, new):
    global text
    assert text.count(old) == 1, "not found once in cnn_24.py: " + old
    text = text.replace(old, new)
sub("    xtr, ytr = xtr[perm], ytr[perm]\n",
    "    xtr, ytr = torch.from_numpy(np.load('%scalib_2000.npy')), ytr[perm]\n    assert xtr.shape == (2000, 1, 28, 28)\n" % P5)
sub("dense.load_state_dict(torch.load(P_DENSE))", "dense.load_state_dict(torch.load(P_DENSE, weights_only=False)['model'])")
sub("sp.load_state_dict(torch.load(P_24))", "sp.load_state_dict(torch.load(P_24, weights_only=False)['model'])")
sub('P_DENSE = os.path.join(DATA, "%s_dense%s.pt" % (pre, tag))', "P_DENSE = '%sM_B_s0_dense_last.pt'" % P5)
sub('P_24 = os.path.join(DATA, "%s_24%s.pt" % (pre, tag))', "P_24 = '%sM_B_s0_s24_last.pt'" % P5)
sys.argv = [SRC, "--task", "mix20", "--board", "--web", "--stagec"] + [x for kv in OUT.items() for x in kv]
g = {"__name__": "__main__", "__file__": SRC}
exec(compile(text, SRC, "exec"), g)

import torch
pr = [n.scores(n.fc_input_pix(g["pixels"](g["xte"]))).argmax(1) for n in (g["idn"], g["ids"])]
right = [int((p == g["yte"]).sum()) for p in pr]
print("\nexact counts, integer-only: dense %d, 2:4 %d of %d" % (right[0], right[1], len(g["yte"])))
assert right == [18986, 18859], "not the network of the accuracy study"
print("EXPORT_PHASE5: OK")
