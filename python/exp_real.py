# python/exp_real.py -- accuracy study, step 8: score real drawings collected with collect.html (Python only, no training, no test images)
#
# Usage (project root, venv with torch; needs the checkpoints in data/exp2):
#   python python/exp_real.py                    score every *.json in data/real/ (git-ignored), report also saved as data/real/score.txt
#   python python/exp_real.py <folder>           another folder
#   ... --same-person <name>                     only if ONE person really drew in two browsers under the same name
#   python python/exp_real.py selftest           made-up files, marked FAKE, in a temporary folder that is deleted afterwards
# Models: the current checkpoints (one of each, no seeds) and B, messy B, W3, messy W3 with seeds 0 1 2; dense and 2:4; integer-only.
# RULES, fixed by the user on 2026-12-27 before any drawing was collected; 2:4 models, mean of 3 seeds, all drawings pooled:
#   valid only with at least 200 real drawings from at least 2 people
#   adopt messy B                       if it beats plain B by at least 5 points
#   consider hardware for W3 only       if messy W3 beats messy B by at least 3 points
# The rules use the difference itself. The 95% range is reported next to it and does not change the outcome.
import glob, hashlib, json, os, shutil, sys, tempfile
import numpy as np
import torch
ARGS, SAME = sys.argv[1:], None
if "--same-person" in ARGS[:-1]:
    _i = ARGS.index("--same-person"); SAME = ARGS[_i + 1].strip().lower(); del ARGS[_i:_i + 2]
HERE = os.path.dirname(os.path.abspath(__file__))
SRC3 = os.path.join(HERE, "exp_messy.py")
sys.argv = [SRC3]
X = {"__name__": "exp_messy_defs", "__file__": SRC3}
_t = open(SRC3, encoding="utf-8").read()
MARK = "# ---------------------------------------------------------------- commands\n"
assert _t.count(MARK) == 1
exec(compile(_t.split(MARK)[0], SRC3, "exec"), X)              # definitions only, no command
E, CLASSES, RUNS, D = (X[k] for k in ("E", "CLASSES", "RUNS", "D"))
SEEDS = (0, 1, 2)
NETS = [("current", "current", ""), ("B", "", "B"), ("messy B", "M_", "B"), ("W3", "", "W3"), ("messy W3", "M_", "W3")]
MIN_DRAWINGS, MIN_PEOPLE = 200, 2
RULES = [("adopt messy B", "messy B", "B", 5.0), ("consider hardware for W3", "messy W3", "messy B", 3.0)]
PAIRS = [("messy B", "B"), ("messy W3", "messy B"), ("messy W3", "W3"), ("W3", "B"), ("messy B", "current"), ("messy W3", "current")]
BOOT = 10000
FINGERPRINT = "d093a08d978183cc"                                 # fixed before any drawing was collected; see fingerprint()

def bad(f, why):
    sys.exit("STOP: %s: %s" % (os.path.basename(f), why))

def read(folder, fake=False):
    """-> pixels (n,784), class (n,), person index (n,), names, skipped per person. Any problem stops the run: nothing is dropped silently."""
    files = sorted(glob.glob(os.path.join(folder, "*.json")))
    if not files:
        sys.exit("no .json files in " + folder)
    by = {}
    for f in files:
        try:
            j = json.load(open(f, encoding="utf-8"))
        except ValueError as e:
            bad(f, "not a JSON file (%s)" % e)
        if not isinstance(j, dict) or j.get("format") != "gk-real-drawings" or j.get("version") != 1:
            bad(f, "not a file of collect.html")
        if bool(j.get("fake")) != fake:
            bad(f, "marked as FAKE; fake drawings are never scored with real ones. Move it away." if not fake else "not marked as fake")
        if j["classes"] != list(CLASSES):
            bad(f, "other classes than the models")
        if len(j["items"]) > len(j["order"]):
            bad(f, "more drawings than were asked for")
        for i, d in enumerate(j["items"]):
            if d["n"] != i or d["class"] != j["order"][i] or d["label"] != CLASSES[d["class"]]:
                bad(f, "drawing %d: class and order do not fit" % (i + 1))
            if d.get("skipped"):
                if "pixels" in d:
                    bad(f, "drawing %d: skipped, but has pixels" % (i + 1))
                continue
            p = d.get("pixels")
            if not isinstance(p, list) or len(p) != 784 or any(type(v) is not int or not 0 <= v <= 255 for v in p) or max(p) == 0:
                bad(f, "drawing %d: needs 784 whole numbers from 0 to 255, not all 0" % (i + 1))
        by.setdefault(j["session"], []).append((j["exported"], len(j["items"]), f, j))
    names, px, y, who, skipped, drew = {}, [], [], [], {}, {}
    print("files:")
    for v in by.values():
        v.sort(key=lambda t: t[:2])
        for t in v[:-1]:
            print("  %s: older export of the same session as %s, not used" % (os.path.basename(t[2]), os.path.basename(v[-1][2])))
        f, j = v[-1][2:]
        name = j["person"].strip()
        if name.lower() in drew and name.lower() != SAME:      # never guess whether two people chose the same name
            bad(f, 'the name "%s" is also used in %s. Two people: change "person" in one of the files. One person: add --same-person "%s"' % (name, drew[name.lower()], name))
        drew[name.lower()] = os.path.basename(f)
        key = names.setdefault(name.lower(), (len(names), name))[0]
        got = [d for d in j["items"] if not d.get("skipped")]
        px += [d["pixels"] for d in got]; y += [d["class"] for d in got]; who += [key] * len(got)
        skipped[key] = skipped.get(key, 0) + len(j["items"]) - len(got)
        print("  %s: %s, %d drawings, %d skipped, %d not reached" % (os.path.basename(f), name, len(got), len(j["items"]) - len(got), len(j["order"]) - len(j["items"])))
    if not y:
        sys.exit("no drawings in these files")
    seen = {}
    for i, p in enumerate(px):                                 # the same picture twice = a copied file, not a new drawing
        if tuple(p) in seen and sum(v > 0 for v in p) > 12 and not fake:
            print("  WARNING: drawings %d and %d (%s) are identical pictures" % (seen[tuple(p)] + 1, i + 1, CLASSES[y[i]]))
        seen.setdefault(tuple(p), i)
    return torch.tensor(px), np.array(y), np.array(who), [n for _, n in sorted(names.values())], skipped

def model(tag, run, seed, name, cal=[]):
    """integer-only scores function, built exactly as in exp_messy.py scores_of()"""
    if tag == "current":
        return X["current"](name)[0]
    st = torch.load(os.path.join(D, "%s%s_s%d_%s_last.pt" % (tag, run, seed, name)), weights_only=False)
    assert len(st["hist"]) == RUNS[run][1 if name == "dense" else 2], "training not finished"
    if not cal:
        cal.append(torch.from_numpy(np.load(os.path.join(D, "x_train.npy"), mmap_mode="c")[:2000].copy()))
    m = E["ARCH"][RUNS[run][0]][0](); m.load_state_dict(st["model"])
    return E["DeepInt"](m, RUNS[run][0], cal[0]).scores

def fingerprint():
    """one hash over the 26 models and the 2,000 training images that set their integer scales, so that the models cannot change unnoticed between fixing the rules and scoring"""
    h = hashlib.sha256(open(os.path.join("dashboard", "data", "model.js"), "rb").read().replace(b"\r\n", b"\n"))
    h.update(np.load(os.path.join(D, "x_train.npy"), mmap_mode="r")[:2000].tobytes())
    for _, tag, r in NETS[1:]:
        for k in ("dense", "s24"):
            for s in SEEDS:
                h.update(open(os.path.join(D, "%s%s_s%d_%s_last.pt" % (tag, r, s, k)), "rb").read())
    return h.hexdigest()[:16]

def predict_all(px):
    if fingerprint() != FINGERPRINT:
        sys.exit("STOP: the models are not the ones fixed before collecting (fingerprint %s, expected %s)" % (fingerprint(), FINGERPRINT))
    p = px.long().view(-1, 1, 28, 28)
    run = lambda f: torch.cat([f(p[i:i + 1000]).argmax(1) for i in range(0, len(p), 1000)]).numpy()
    return {(lab, k): np.stack([run(model(tag, r, s, k)) for s in (SEEDS if r else (0,))]) for lab, tag, r in NETS for k in ("dense", "s24")}

def spread(d, who):
    """95% range of the mean of d (one value per drawing): drawings redrawn at random 10,000 times, separately for every person"""
    rng = np.random.default_rng(2026); tot = np.zeros(BOOT)
    for w in np.unique(who):
        v = d[who == w]
        tot += v[rng.integers(0, len(v), (BOOT, len(v)))].sum(1)
    return np.percentile(tot / len(d), [2.5, 97.5])

def report(pred, y, who, names, skipped, fake=False):
    """prints everything; returns the outcome of the rules"""
    ok = {k: (p == y) for k, p in pred.items()}                # (seeds, drawings)
    per = {k: 100.0 * v.mean(0) for k, v in ok.items()}        # per drawing: % of the seeds that are right
    head = "FAKE DATA, NOT A RESULT. " if fake else ""
    n, people, doodle = len(y), len(names), y >= 10
    print("\n%s%d drawings (%d digits, %d doodles) from %d people. Integer-only Python models, not xsim or board results." % (head, n, (~doodle).sum(), doodle.sum(), people))
    print("Models: fingerprint %s, as fixed before collecting" % FINGERPRINT)
    print("Mean of seeds 0 1 2 [min, max of the seeds]; 'current' is one model each.")
    pc = lambda a: "%6.2f" % (100 * a.mean()) if a.size else "     -"
    print("\n%-9s %-5s  %-24s  digits  doodles  doodle called digit  digit called doodle  smiley -> clock" % ("model", "", "accuracy %"))
    for (lab, k), v in ok.items():
        s, p = 100 * v.mean(1), pred[lab, k]
        print("%-9s %-5s  %6.2f [%6.2f, %6.2f]   %s  %s   %s              %s               %s"
              % (lab, {"s24": "2:4"}.get(k, k), s.mean(), s.min(), s.max(), pc(v[:, ~doodle]), pc(v[:, doodle]), pc(p[:, doodle] < 10), pc(p[:, ~doodle] >= 10), pc(p[:, y == 19] == 15)))
    for k in ("s24", "dense"):
        lab = [l for l, _, _ in NETS]; row = lambda m: "".join("%10s" % (pc(ok[l, k][:, m])) for l in lab)
        print("\n%-23s %4s%s" % ("accuracy %, " + {"s24": "2:4"}.get(k, k), "n", "".join("%10s" % l for l in lab)))
        for i, name in enumerate(names):
            print("  person %-14s %4d%s   (%d skipped)" % (name, (who == i).sum(), row(who == i), skipped[i]))
        for c in range(len(CLASSES)):
            print("  %-21s %4d%s" % (CLASSES[c], (y == c).sum(), row(y == c)))
    print("\npaired differences in points: the same drawings, mean of the seeds. 95% range over drawings; it does not cover other people or other training runs")
    diff = {}
    for k in ("s24", "dense"):
        for a, b in PAIRS:
            d = per[a, k] - per[b, k]; lo, hi = spread(d, who); diff[a, b, k] = d.mean()
            print("  %-5s %-9s minus %-9s %+7.2f  95%% range [%+.2f, %+.2f]  per person %s" % ({"s24": "2:4"}.get(k, k), a, b, d.mean(), lo, hi, "  ".join("%s %+.2f" % (names[i], d[who == i].mean()) for i in range(people) if (who == i).any())))
    counted = len(np.unique(who))
    enough = n >= MIN_DRAWINGS and counted >= MIN_PEOPLE
    print("\n%sRULES (2:4, mean of 3 seeds; at least %d drawings from at least %d people): %d drawings, %d people -> %s"
          % (head, MIN_DRAWINGS, MIN_PEOPLE, n, counted, "enough" if enough else "NOT ENOUGH, NO DECISION"))
    out = {}
    for what, a, b, lim in RULES:
        out[what] = (bool(diff[a, b, "s24"] >= lim - 1e-9) if enough else None)
        print("  %s%s: %s minus %s = %+.3f points, limit +%.1f -> %s" % (head, what, a, b, diff[a, b, "s24"], lim, {True: "YES", False: "NO", None: "NO DECISION"}[out[what]]))
    return out

class Tee:
    def __init__(self, path): self.f, self.o = open(path, "w", encoding="utf-8"), sys.stdout
    def write(self, t): self.o.write(t); self.f.write(t)
    def flush(self): self.o.flush(); self.f.flush()

# ---------------------------------------------------------------- self-test on made-up files
def fake_file(folder, name, person, px, y, rng, session, skip=(), fake=True, items=None, edit=None, at=0):
    order = [int(c) for _ in range(5) for c in rng.permutation(20)]
    left = {c: [i for i in range(len(y)) if y[i] == c] for c in range(20)}
    it = []
    for n, c in enumerate(order[:items]):
        d = {"n": n, "round": n // 20 + 1, "class": c, "label": CLASSES[c]}
        d.update({"skipped": True} if n in skip else {"pixels": [int(v) for v in px[left[c].pop()]], "pointer": "mouse", "seconds": 1.0}); it.append(d)
    j = {"format": "gk-real-drawings", "version": 1, "fake": fake, "session": session, "person": person, "started": "", "exported": "2026-01-01T00:00:%02dZ" % at,
         "browser": "", "classes": list(CLASSES), "rounds": 5, "order": order, "items": it}
    if edit:
        edit(j)
    json.dump(j, open(os.path.join(folder, name), "w", encoding="utf-8"))

def selftest():
    rng = np.random.default_rng(1); done = []
    def check(ok, what):
        done.append(ok); print(("PASS  " if ok else "FAIL  ") + what)
    def stops(what, part, as_fake=True, **kw):
        t = tempfile.mkdtemp(prefix="FAKE_real_")
        try:
            fake_file(t, "FAKE_x.json", "FAKE", px, y, rng, "x", **kw)
            try: read(t, as_fake); msg = ""
            except SystemExit as e: msg = str(e.code)
            check(part in msg, "%s is refused: %s" % (what, msg or "NOT REFUSED"))
        finally:
            shutil.rmtree(t)
    y = np.load(os.path.join(D, "y_val.npy")); xv = np.load(os.path.join(D, "x_val.npy"), mmap_mode="r")
    pick = np.concatenate([np.flatnonzero(y == c)[:15] for c in range(20)]); y = y[pick]     # stand-ins: validation images, not drawings
    px = X["pixels"](torch.from_numpy(np.array(xv[pick]))).view(len(pick), 784).numpy()
    folder = tempfile.mkdtemp(prefix="FAKE_real_")
    print("made-up files, marked fake, in " + folder)
    try:
        fake_file(folder, "FAKE_1_old.json", "FAKE one", px, y, np.random.default_rng(5), "s1", items=30, at=1)
        fake_file(folder, "FAKE_1.json", "FAKE one", px, y, np.random.default_rng(5), "s1", at=2)
        fake_file(folder, "FAKE_2.json", "FAKE two", px, y, rng, "s2", skip=(3, 50))
        p, yy, who, names, skipped = read(folder, fake=True)
        check(len(yy) == 198 and names == ["FAKE one", "FAKE two"] and skipped == {0: 0, 1: 2}, "2 people, 198 drawings, 2 skipped; the older export of the same session is not counted")
        pred = predict_all(p)
        out = report(pred, yy, who, names, skipped, fake=True)
        check(set(out.values()) == {None}, "198 drawings: no decision")
        differ = []
        for lab, tag, r in NETS:                              # same predictions as the evaluation of steps 5 and 6, on the same images
            for k in ("dense", "s24"):
                for s in (SEEDS if r else (0,)):
                    e = torch.load(os.path.join("data", "exp3", "eval_%s%s_s%d_%s.pt" % (tag, r, s, k)), weights_only=False)["r"]["clean"][0].numpy()[pick]
                    f = model(tag, r, s, k)(torch.from_numpy(px).long().view(-1, 1, 28, 28)).argmax(1).numpy()
                    if not (e == f).all():
                        differ.append("%s %s seed %d" % (lab, k, s))
        check(not differ, "all 26 models give the saved step 5/6 answers on 300 validation images" + "".join("; differs: " + d for d in differ))
        t = tempfile.mkdtemp(prefix="FAKE_real_")
        try:                                                  # 100 drawings exported, 10 undone, exported again: the later file counts
            fake_file(t, "FAKE_a.json", "FAKE", px, y, np.random.default_rng(5), "s", at=1); fake_file(t, "FAKE_b.json", "FAKE", px, y, np.random.default_rng(5), "s", items=90, at=2)
            check(len(read(t, fake=True)[1]) == 90, "after Undo the later export counts, although it has fewer drawings")
            fake_file(t, "FAKE_c.json", "fake", px, y, rng, "other session")
            try: read(t, fake=True); msg = ""
            except SystemExit as e: msg = str(e.code)
            check("is also used in" in msg, "two sessions with the same name are refused: " + msg)
        finally:
            shutil.rmtree(t)
        # known answers: B right on 100 of 200, messy B on 110 (+5), messy W3 on 116 (+3 more)
        y2 = np.tile(np.arange(20), 10); w2 = np.repeat([0, 1], 100)
        def made(b, mb, mw):                                  # 2:4: seeds differ, their mean is the given count; dense: the opposite outcome
            g = lambda ns: np.stack([np.where(np.arange(200) < n, y2, (y2 + 1) % 20) for n in ns])
            v24 = {"current": [90], "B": [b + 20, b - 5, b - 15], "messy B": [mb - 20, mb + 5, mb + 15], "W3": [100] * 3, "messy W3": [mw - 25, mw + 5, mw + 20]}
            up = mb - b >= 10; vd = {"current": [90], "B": [100] * 3, "messy B": [90 if up else 130] * 3, "W3": [100] * 3, "messy W3": [80 if up else 160] * 3}
            return {(l, k): g(v[l]) for l, _, _ in NETS for k, v in (("dense", vd), ("s24", v24))}
        quiet = lambda *a: (setattr(sys, "stdout", open(os.devnull, "w")), report(*a, ["FAKE a", "FAKE b"], {0: 0, 1: 0}, True), setattr(sys, "stdout", sys.__stdout__))[1]
        check(list(quiet(made(100, 110, 116), y2, w2).values()) == [True, True], "exactly +5.0 and +3.0 points: both rules say yes")
        check(list(quiet(made(100, 109, 114), y2, w2).values()) == [False, False], "+4.5 and +2.5 points: both rules say no")
        check(list(quiet(made(100, 110, 116), y2, w2 * 0).values()) == [None, None], "200 drawings from one person: no decision")
        d = np.r_[np.full(120, 100.0), np.zeros(80)]; lo, hi = spread(d, np.zeros(200, int)); se = 196 * (.6 * .4 / 200) ** .5
        check(abs(lo - (60 - se)) < 1 and abs(hi - (60 + se)) < 1, "95%% range for 120 of 200: [%.1f, %.1f], textbook [%.1f, %.1f]" % (lo, hi, 60 - se, 60 + se))
        stops("a FAKE file among real ones", "never scored with real", as_fake=False)
        stops("a wrong label", "do not fit", edit=lambda j: j["items"][4].update(label="9" if j["items"][4]["label"] != "9" else "8"))
        stops("783 pixels", "784 whole numbers", edit=lambda j: j["items"][0]["pixels"].pop())
        stops("a pixel of 256", "784 whole numbers", edit=lambda j: j["items"][0]["pixels"].__setitem__(5, 256))
        stops("another format", "not a file of collect.html", edit=lambda j: j.update(format="x"))
        for f in ARGS[1:]:                                     # a trial export of the real page (scripts/test_collect.js)
            t = tempfile.mkdtemp(prefix="FAKE_real_")
            try:
                shutil.copy(f, t); q = read(t, fake=True); check(len(q[1]) > 0 and q[0].shape[1] == 784, "a FAKE file exported by collect.html can be read: %d drawings" % len(q[1]))
            finally:
                shutil.rmtree(t)
    finally:
        shutil.rmtree(folder)
    check(not os.path.exists(folder), "the made-up files are deleted")
    print("ALL PASS" if all(done) else "FAILED"); sys.exit(0 if all(done) else 1)

# ---------------------------------------------------------------- commands
if ARGS[:1] == ["selftest"]:
    selftest()
else:
    folder = ARGS[0] if ARGS else os.path.join("data", "real")
    if not os.path.isdir(folder):
        sys.exit("folder not found: " + folder)
    sys.stdout = Tee(os.path.join(folder, "score.txt"))
    px, y, who, names, skipped = read(folder)
    report(predict_all(px), y, who, names, skipped)
