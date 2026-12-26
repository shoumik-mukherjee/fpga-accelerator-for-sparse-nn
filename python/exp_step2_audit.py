# python/exp_step2_audit.py -- is the step 2 training (exp_deeper.py) the same training as cnn_24.py? No test images are used.
# Usage (project root, venv with torch):  python python/exp_step2_audit.py same | speed | current
#   same     cnn_24.py's own train() and exp_deeper.py's phase() on 12,800 training images, same seed: weights must be bit-identical;
#            also shows that shuffling and augmentation are drawn again in every epoch, and the update counts in the checkpoints
#   speed    one full epoch (200,000 images) with cnn_24.py's own train(), 14 and 4 threads
#   current  the current checkpoints and run A on the doodle half of the validation set
import hashlib, json, os, sys, tempfile, time
import numpy as np
cmd = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
SRC2 = os.path.join(HERE, "exp_deeper.py")
sys.argv = [SRC2]
E = {"__name__": "exp_deeper_defs", "__file__": SRC2}
t = open(SRC2, encoding="utf-8").read()
MARK = "# ---------------------------------------------------------------- commands\n"
assert t.count(MARK) == 1
exec(compile(t.split(MARK)[0], SRC2, "exec"), E)              # all definitions of exp_deeper.py, none of its commands
import torch
C, D, Net, say = E["C"], E["D"], E["Net"], E["say"]
mm = lambda n: torch.from_numpy(np.load(os.path.join(D, n + ".npy"), mmap_mode="c"))      # shares memory with the running training
x, y, xv, yv = (mm(n) for n in ("x_train", "y_train", "x_val", "y_val"))
h = lambda v: hashlib.sha256(v.detach().contiguous().numpy().tobytes()).hexdigest()[:12]
sd = lambda m: " ".join(h(v) for v in m.values())

if cmd == "same":
    N, EP, FT = 12800, 3, 2
    xs, ys = x[:N].clone(), y[:N].clone()
    C["xtr"], C["ytr"], C["xte"], C["yte"] = xs, ys, xv[::20], yv[::20]     # its "test" set is replaced by validation images
    seen = []
    aug = C["augment"]
    def spy(b):
        out = aug(b); seen.append((h(b), h(out))); return out
    say("--- cnn_24.py train(): dense %d epochs lr 1e-3, then pruned, %d epochs lr 5e-4; %d images" % (EP, FT, N))
    C["augment"] = spy
    torch.manual_seed(0); m = Net(); C["train"](m, EP); a_d = {k: v.clone() for k, v in m.state_dict().items()}
    n1 = len(seen)
    torch.manual_seed(0); m = Net(); m.load_state_dict(a_d)
    masks = [(m.conv2.weight, C["mask_24"](m.conv2.weight)), (m.fc.weight, C["mask_24"](m.fc.weight))]
    with torch.no_grad():
        for p, k in masks:
            p.mul_(k)
    C["train"](m, FT, masks=masks, lr=5e-4); a_s = m.state_dict()
    s1 = list(seen); seen.clear()
    say("--- exp_deeper.py phase(): the same, from the same seed")
    E["augment"] = spy; E["RUNS"]["T"] = ("3-layer", EP, FT); E["D"] = tempfile.mkdtemp()
    b_d = E["phase"]("T", 0, "dense", xs, ys, xv[::20], yv[::20])
    b_s = E["phase"]("T", 0, "s24", xs, ys, xv[::20], yv[::20], start=b_d)
    same = all(torch.equal(p[k], q[k]) for p, q in ((a_d, b_d), (a_s, b_s)) for k in p)
    say("dense weights  cnn_24 %s\n               step 2 %s\n2:4 weights    cnn_24 %s\n               step 2 %s" % (sd(a_d), sd(b_d), sd(a_s), sd(b_s)))
    say("weights bit-identical after %d updates: %s; all %d augmented batches identical: %s" % (len(s1), same, len(s1), s1 == seen))
    b = N // 128
    say("batches per epoch %d; different augmented batches over the %d dense epochs: %d of %d" % (b, EP, len({o for _, o in s1[:n1]}), n1))
    one = xs[:128]; torch.manual_seed(0)
    say("the same 128 images augmented 3 times: %s" % " ".join(h(aug(one)) for _ in range(3)))
    assert same and s1 == seen and len({o for _, o in s1[:n1]}) == n1
    for f in sorted(os.listdir(D)):
        if f.endswith("_last.pt") and not f.startswith("resume"):
            s = torch.load(os.path.join(D, f), weights_only=False)
            st = {int(v["step"]) for v in s["opt"]["state"].values()}
            say("%-20s %2d of %d epochs, Adam updates %s = %d per epoch, start lr %g" % (f, len(s["hist"]), s["epochs"], st, next(iter(st)) // len(s["hist"]), s["lr"]))
    say("SAME: PASS")
elif cmd == "speed":
    C["xtr"], C["ytr"], C["xte"], C["yte"] = x, y, xv, yv
    for th in (14, 4):
        torch.set_num_threads(th); torch.manual_seed(0); m = Net(); t0 = time.time()
        C["train"](m, 1)
        say("cnn_24.py train(), 1 full epoch, %d images, %d threads: %.0f s" % (len(y), th, time.time() - t0))
elif cmd == "current":
    dv = yv >= 10
    X, Y = xv[dv], yv[dv]
    js = open(os.path.join("dashboard", "data", "model.js"), encoding="utf-8").read()
    js = json.loads(js[js.index("{"):js.rindex("}") + 1])
    say("doodle half of the validation set: %d images, never used to train any of these models; integer-only" % len(Y))
    P = {}
    for name, key in (("dense", "dense"), ("s24", "s24")):
        r, n = js[key], object.__new__(C["IntNet"])                          # = the current checkpoints (mistakes.log:8-9)
        n.w1, n.w2, n.w3 = (torch.tensor(r[l]["w"]).reshape(s) for l, s in (("conv1", (8, 1, 3, 3)), ("conv2", (16, 8, 3, 3)), ("fc", (20, 400))))
        n.B1, n.B2, n.B3 = (torch.tensor(r[l]["B"]) for l in ("conv1", "conv2", "fc"))
        n.M1, n.S1, n.M2, n.S2 = r["conv1"]["M"], r["conv1"]["S"], r["conv2"]["M"], r["conv2"]["S"]
        P["current", name] = torch.cat([n.scores(n.fc_input_pix(C["pixels"](X[i:i + 1000]))).argmax(1) for i in range(0, len(X), 1000)])
        m = Net(); m.load_state_dict(torch.load(E["ck_path"]("A", 0, name), weights_only=False)["model"])
        P["run A", name] = E["DeepInt"](m, "3-layer", x[:2000]).predict(X)
        a, b = P["current", name] == Y, P["run A", name] == Y
        say("%-5s current %.2f%%  run A %.2f%%  difference %+.2f points (only current right %d, only A right %d)"
            % (name, E["pct"](a), E["pct"](b), E["pct"](b) - E["pct"](a), int((a & ~b).sum()), int((b & ~a).sum())))
    for c in range(10, 20):
        s = Y == c
        say("  %-12s " % C["CLASSES"][c] + "  ".join("%s %s %.1f%%" % (k + (E["pct"](p[s] == c),)) for k, p in P.items()))
