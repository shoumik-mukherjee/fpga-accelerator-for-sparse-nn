# python/exp_test_once.py -- accuracy study: the ONE test-set run of the chosen model, messy B seed 0, integer-only, dense and 2:4
#
#   python python/exp_test_once.py        (project root, venv with torch) -> results/evidence/exp_accuracy/step4_test_once.log
# Refuses to run if that file exists. The checkpoints are fixed by their SHA-256. Before the test set is touched, the same code must rebuild the
# validation images exactly and give the known validation accuracy. Python results, not xsim or board results.
import hashlib, os, sys, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "exp_deeper.py")
sys.argv = [SRC]
E = {"__name__": "exp_deeper_defs", "__file__": SRC}
exec(compile(open(SRC, encoding="utf-8").read().split("# ---------------------------------------------------------------- commands\n")[0], SRC, "exec"), E)
import torch, torchvision
C, D, OUT, CLASSES, DOODLES = (E[k] for k in ("C", "D", "OUT", "CLASSES", "DOODLES"))
LOG = os.path.join(OUT, "step4_test_once.log")
MODELS = [("dense", "M_B_s0_dense_last.pt", "5761d4acdaf79d6189d4499ec7717d90e7dd9216cf317525231371ce02a71d19", 18963),      # last: right on validation (step3_runs.log)
          ("2:4", "M_B_s0_s24_last.pt", "9a0d068a3a5efaf372c75b229968d765e184104c5b6811c0dcf6009fd9596f07", 18871)]

def build(train, digit_rows, doodle_rows):
    """images and labels as cnn_24.py builds them"""
    m = torchvision.datasets.MNIST(C["DATA"], train=train)
    x, y = [m.data[slice(*digit_rows)].float().unsqueeze(1) / 255.0], [m.targets[slice(*digit_rows)].clone()]
    for c, n in enumerate(DOODLES):
        a = np.array(np.load(os.path.join("data", "quickdraw", n.replace(" ", "_") + ".npy"), mmap_mode="r")[slice(*doodle_rows)])
        x.append(C["fit20"](torch.tensor(a, dtype=torch.float32).view(-1, 1, 28, 28) / 255.0)); y.append(torch.full((len(a),), 10 + c))
    return torch.cat(x), torch.cat(y)

if os.path.exists(LOG):
    sys.exit("STOP: the test set has already been run once: " + LOG)
cal = torch.from_numpy(np.load(os.path.join(D, "x_train.npy"), mmap_mode="c")[:2000].copy()); nets = []
for name, f, h, _ in MODELS:
    p = os.path.join(D, f); assert hashlib.sha256(open(p, "rb").read()).hexdigest() == h, "other checkpoint: " + p
    st = torch.load(p, weights_only=False); assert len(st["hist"]) == (30 if name == "dense" else 10)
    m = E["ARCH"]["3-layer"][0](); m.load_state_dict(st["model"]); nets.append(E["DeepInt"](m, "3-layer", cal))
x, y = build(True, (50000, 60000), (16000, 17000))
assert np.array_equal(x.numpy(), np.load(os.path.join(D, "x_val.npy"))) and np.array_equal(y.numpy(), np.load(os.path.join(D, "y_val.npy"))), "validation images differ"
for (name, _, _, right), net in zip(MODELS, nets):
    n = int((net.predict(x) == y).sum()); assert n == right, "validation: %d, expected %d" % (n, right)
    print("check on validation, %s: images rebuilt exactly, %d of 20000 right, as before" % (name, n), flush=True)

with open(LOG, "x", encoding="utf-8") as log:                  # from here on the test set counts as used
    def say(s): print(s, flush=True); log.write(s + "\n"); log.flush()
    say("TEST SET, one run, %s. Messy B, seed 0, integer-only (Python, not xsim or board results)" % time.strftime("%Y-%m-%d %H:%M:%S"))
    say("10,000 MNIST test images + 1,000 Quick, Draw! drawings per doodle class (rows 15000 to 15999); before it, the same code gave the known validation figures")
    x, y = build(False, (0, 10000), (15000, 16000)); assert len(y) == 20000
    P = {}
    for (name, f, h, _), net in zip(MODELS, nets):
        p = P[name] = net.predict(x); ok = p == y; dg = y < 10; a = lambda t: 100 * t.double().mean().item()
        say("%-5s data/exp2/%s  sha256 %s" % (name, f, h))
        say("%-5s test accuracy %.3f%% (%d / 20000) | digits %.2f%% doodles %.2f%% | doodle called digit %.2f%%, digit called doodle %.2f%% | smiley -> clock %d of 1000"
            % (name, a(ok), int(ok.sum()), a(ok[dg]), a(ok[~dg]), a(p[~dg] < 10), a(p[dg] >= 10), int((p[y == 19] == 15).sum())))
    say("per class, %            dense     2:4")
    for c in range(20):
        say("  %-18s %8.2f %8.2f" % (CLASSES[c], *(100 * (P[k][y == c] == c).double().mean().item() for k in P)))
