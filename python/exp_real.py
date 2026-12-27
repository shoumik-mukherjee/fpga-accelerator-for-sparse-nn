# python/exp_real.py -- accuracy study, step 4: score real human strokes with the fixed models (Python only, no training, no test images)
#
# Usage (project root, venv with torch; needs the checkpoints in data/exp2):
#   python python/exp_real.py replay             the replay set "human strokes replayed through the dashboard pen" (python/exp_replay.py)
#   python python/exp_real.py                    the hand-drawn check: every *.json of collect.html in data/real/ (git-ignored); also saved as data/real/score.txt
#   python python/exp_real.py <folder>           another folder
#   ... --same-person <name>                     only if ONE person really drew in two browsers under the same name
#   python python/exp_real.py selftest           made-up files, marked FAKE, in a temporary folder that is deleted afterwards
# Models: the current checkpoints (one of each, no seeds) and B, messy B, W3, messy W3 with seeds 0 1 2; dense and 2:4; integer-only.
# RULES, set by the user on 2026-12-27 before any stroke or drawing was scored (step4_real.md, commit 836f6b0); 2:4 models, mean of 3 seeds,
# digits and doodles weighted equally:
#   adopt messy B                       if it beats plain B by at least 5 points on the replay set AND is not worse than plain B on the hand-drawn check
#   consider hardware for W3 only       if messy W3 beats messy B by at least 3 points on the replay set
#   the hand-drawn check needs at least 80 drawings from at least 2 people; partly finished sessions count
# The rules use the difference itself ("not worse" = 0 or more). The 95% range is reported next to it and does not change the outcome.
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
MIN_DRAWINGS, MIN_PEOPLE = 80, 2
REPLAY = os.path.join("results", "evidence", "exp_accuracy", "step4_replay_set.npz")
SCORE = os.path.join("results", "evidence", "exp_accuracy", "step4_replay_score.json")       # written by "replay", read for the final decision
SET_HASH = "3b8fa055587aafdf"                                           # the frozen replay set, see exp_replay.py load_set()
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

def decide(replay, hand):
    """the user's rules. replay: {(a, b): difference in points}; hand: messy B minus B, or None while there are not enough drawings"""
    b, w = replay["messy B", "B"], replay["messy W3", "messy B"]
    first = "NO" if b < 5 - 1e-9 else "WAITING FOR THE HAND-DRAWN CHECK" if hand is None else "YES" if hand >= -1e-9 else "NO"
    return {"adopt messy B": first, "consider hardware for W3": "YES" if w >= 3 - 1e-9 else "NO"}

def show_rules(head, replay, hand):
    out = decide(replay, hand)
    print("\n%sRULES (2:4, mean of 3 seeds, digits and doodles weighted equally)" % head)
    print("  %sadopt messy B: replay set, messy B minus B = %+.3f points, limit +5.0; hand-drawn check, messy B minus B = %s, limit 0 -> %s"
          % (head, replay["messy B", "B"], "%+.3f points" % hand if hand is not None else "not available", out["adopt messy B"]))
    print("  %sconsider hardware for W3: replay set, messy W3 minus messy B = %+.3f points, limit +3.0 -> %s" % (head, replay["messy W3", "messy B"], out["consider hardware for W3"]))
    return out

def predict_all(px):
    if fingerprint() != FINGERPRINT:
        sys.exit("STOP: the models are not the ones fixed before collecting (fingerprint %s, expected %s)" % (fingerprint(), FINGERPRINT))
    p = px.long().view(-1, 1, 28, 28)
    run = lambda f: torch.cat([f(p[i:i + 1000]).argmax(1) for i in range(0, len(p), 1000)]).numpy()
    return {(lab, k): np.stack([run(model(tag, r, s, k)) for s in (SEEDS if r else (0,))]) for lab, tag, r in NETS for k in ("dense", "s24")}

def weights(y):
    """one weight per drawing: digits together 1/2, doodles together 1/2 (if there is only one kind, that kind counts fully)"""
    dg = y < 10; kinds = [m for m in (dg, ~dg) if m.any()]; w = np.zeros(len(y))
    for m in kinds:
        w[m] = 1 / m.sum() / len(kinds)
    return w

def spread(d, y, group):
    """95% range of the equally weighted mean of d: drawings redrawn at random BOOT times, digits and doodles of every group separately"""
    rng = np.random.default_rng(2026); tot = np.zeros(BOOT); v_ = d * weights(y); key = group * 2 + (y >= 10)
    for k in np.unique(key):
        v = v_[key == k]
        for i in range(0, BOOT, 500):
            tot[i:i + 500] += v[rng.integers(0, len(v), (500, len(v)), dtype=np.int32)].sum(1)
    return np.percentile(tot, [2.5, 97.5])

def report(pred, y, who, names, skipped, title, fake=False, kind="person"):
    """prints everything; returns the paired differences {(a, b, 'dense' | 's24'): points}, digits and doodles weighted equally"""
    ok = {k: (p == y) for k, p in pred.items()}                # (seeds, drawings)
    per = {k: 100.0 * v.mean(0) for k, v in ok.items()}        # per drawing: % of the seeds that are right
    doodle, w = y >= 10, weights(y)
    print("\n%s%s: %d drawings (%d digits, %d doodles). Integer-only Python models, not xsim or board results." % ("FAKE DATA, NOT A RESULT. " if fake else "", title, len(y), (~doodle).sum(), doodle.sum()))
    print("Models: fingerprint %s, as fixed before collecting" % FINGERPRINT)
    print("Mean of seeds 0 1 2 [min, max of the seeds]; 'current' is one model each. Accuracy = average of the digit and the doodle accuracy.")
    pc = lambda a: "%6.2f" % (100 * a.mean()) if a.size else "     -"
    print("\n%-9s %-5s  %-24s  digits  doodles  doodle called digit  digit called doodle  smiley -> clock" % ("model", "", "accuracy %"))
    for (lab, k), v in ok.items():
        s, p = 100 * (v * w).sum(1), pred[lab, k]
        print("%-9s %-5s  %6.2f [%6.2f, %6.2f]   %s  %s   %s              %s               %s"
              % (lab, {"s24": "2:4"}.get(k, k), s.mean(), s.min(), s.max(), pc(v[:, ~doodle]), pc(v[:, doodle]), pc(p[:, doodle] < 10), pc(p[:, ~doodle] >= 10), pc(p[:, y == 19] == 15)))
    for k in ("s24", "dense"):
        lab = [l for l, _, _ in NETS]; row = lambda m: "".join("%10s" % (pc(ok[l, k][:, m])) for l in lab)
        print("\n%-23s %4s%s" % ("accuracy %, " + {"s24": "2:4"}.get(k, k), "n", "".join("%10s" % l for l in lab)))
        for i, name in enumerate(names):
            for t, m in (("digits", ~doodle), ("doodles", doodle)):
                print("  %-21s %4d%s%s" % ("%s %s %s" % (kind, name, t), (m & (who == i)).sum(), row(m & (who == i)), "   (%d skipped)" % skipped[i] if kind == "person" and t == "digits" else ""))
        for c in range(len(CLASSES)):
            print("  %-21s %4d%s" % (CLASSES[c], (y == c).sum(), row(y == c)))
    print("\npaired differences in points: the same drawings, mean of the seeds, digits and doodles weighted equally.")
    print("95% range over drawings; it does not cover other people or other training runs. In brackets: every seed by itself")
    diff = {}
    for k in ("s24", "dense"):
        for a, b in PAIRS:
            d = per[a, k] - per[b, k]; lo, hi = spread(d, y, who); diff[a, b, k] = float((d * w).sum())
            seeds = "" if b == "current" else "  (%s)" % " ".join("%+.2f" % (100 * ((ok[a, k][s].astype(float) - ok[b, k][s]) * w).sum()) for s in range(len(ok[a, k])))
            part = "  ".join("%s %+.2f" % (t, d[m].mean()) for t, m in (("digits", ~doodle), ("doodles", doodle)) if m.any())
            each = "  ".join("%s %s %+.2f" % (kind, names[i], (d[who == i] * weights(y[who == i])).sum()) for i in range(len(names)) if (who == i).any())
            print("  %-5s %-9s minus %-9s %+7.2f  95%% range [%+.2f, %+.2f]%s  %s  |  %s" % ({"s24": "2:4"}.get(k, k), a, b, diff[a, b, k], lo, hi, seeds, part, each))
    return diff

def write_score(diff, path, set_hash):
    json.dump({"what": "human strokes replayed through the dashboard pen; differences in points, digits and doodles weighted equally", "set": set_hash, "models": FINGERPRINT,
               "2:4": {"%s minus %s" % (a, b): diff[a, b, "s24"] for a, b in PAIRS}}, open(path, "w"), indent=1)

def replay_diffs(path=SCORE, set_hash=SET_HASH):
    """the scored replay set, for the final decision; refuses scores of other models or another set"""
    j = json.load(open(path))
    if (j["set"], j["models"]) != (set_hash, FINGERPRINT):
        sys.exit("STOP: %s belongs to another set or other models; run 'replay' again" % path)
    return {tuple(k.split(" minus ")): v for k, v in j["2:4"].items()}

def score_hand(pred, y, who, names, skipped, replay, fake=False):
    head = "FAKE DATA, NOT A RESULT. " if fake else ""
    diff = report(pred, y, who, names, skipped, "Hand-drawn check, %d people" % len(names), fake)
    people = len(np.unique(who)); enough = len(y) >= MIN_DRAWINGS and people >= MIN_PEOPLE
    print("\n%shand-drawn check needs at least %d drawings from at least %d people: %d drawings, %d people -> %s"
          % (head, MIN_DRAWINGS, MIN_PEOPLE, len(y), people, "enough" if enough else "NOT ENOUGH"))
    return show_rules(head, replay, diff["messy B", "B", "s24"] if enough else None)

def score_replay():
    z = np.load(REPLAY); px, y, share = z["pixels"], z["y"].astype(np.int64), z["share"]
    h = hashlib.sha256(px.tobytes() + y.tobytes()).hexdigest()[:16]
    if h != SET_HASH:
        sys.exit("STOP: the replay set is not the frozen one (%s, expected %s)" % (h, SET_HASH))
    sizes = sorted(set(share.tolist())); who = np.array([sizes.index(v) for v in share])
    diff = report(predict_all(torch.from_numpy(px)), y, who, ["%d%%" % round(100 * v) for v in sizes], None,
                  "Human strokes replayed through the dashboard pen (NOT drawings made on the dashboard), set %s" % h, kind="size")
    write_score(diff, SCORE, h)
    show_rules("", replay_diffs(), None)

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
        out = score_hand(pred, yy, who, names, skipped, {("messy B", "B"): 9.0, ("messy W3", "messy B"): 1.0}, fake=True)     # made-up replay figures
        check(out["adopt messy B"] in ("YES", "NO"), "198 drawings from 2 people are enough")
        t = tempfile.mkdtemp(prefix="FAKE_real_")
        try:                                                  # 2 rounds each, then exported: a partly finished session is valid
            for i, skip in ((1, ()), (2, ())): fake_file(t, "FAKE_%d.json" % i, "FAKE %d" % i, px, y, rng, "p%d" % i, items=40, skip=skip)
            q = read(t, fake=True); c = np.bincount(q[1], minlength=20)
            check(len(q[1]) == 80 and (c == 4).all() and len(q[3]) == 2, "two sessions stopped after 2 of 5 rounds are read: 80 drawings, 4 per class, 2 people")
        finally:
            shutil.rmtree(t)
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
        # known answers, 40 digits and 40 doodles: B right on 20 of each. 2:4: the seeds differ, their mean is the given count; dense: the opposite outcome
        y2 = np.tile(np.arange(20), 4); w2 = np.repeat([0, 1], 40); quietly = open(os.devnull, "w", encoding="utf-8")
        g = lambda ns: np.stack([np.where((np.cumsum(y2 < 10) <= a) & (y2 < 10) | (np.cumsum(y2 >= 10) <= b) & (y2 >= 10), y2, (y2 + 1) % 20) for a, b in ns])
        def made(dg, dd, yy=y2):                              # messy B right on 20 + dg digits and 20 + dd doodles
            v = {"current": [(20, 20)], "B": [(26, 20), (18, 20), (16, 20)], "messy B": [(20 + dg + i, 20 + dd) for i in (-9, 4, 5)], "W3": [(20, 20)] * 3, "messy W3": [(20 + dg + i, 20 + dd + 3) for i in (-9, 4, 5)]}
            other = -1 if dg + dd >= 0 else 1
            u = {**{k: [(20, 20)] * len(v[k]) for k in v}, "messy B": [(20, 20 + 5 * other)] * 3, "messy W3": [(20, 20 - 9 * other)] * 3}
            return {(l, k): g(m[l]) for l, _, _ in NETS for k, m in (("dense", u), ("s24", v))}
        def hand(p_, yy=y2, ww=w2, rep=(5.0, 3.0)):
            sys.stdout = quietly
            try: return score_hand(p_, yy, ww, ["FAKE a", "FAKE b"], {0: 0, 1: 0}, {("messy B", "B"): rep[0], ("messy W3", "messy B"): rep[1]}, True)
            finally: sys.stdout = sys.__stdout__
        A, H, W = "adopt messy B", "consider hardware for W3", "WAITING FOR THE HAND-DRAWN CHECK"
        check(hand(made(0, 0)) == {A: "YES", H: "YES"}, "replay exactly +5.0 and +3.0, hand-drawn check exactly 0: both rules say yes")
        check(hand(made(1, -2)) == {A: "NO", H: "YES"}, "messy B slightly worse on the hand-drawn check: not adopted")
        check(hand(made(0, 0), rep=(4.99, 2.99)) == {A: "NO", H: "NO"}, "replay +4.99 and +2.99: both rules say no")
        t = tempfile.mkdtemp(prefix="FAKE_real_")
        try:                                                  # the replay path: 2:4 says +5 and +3.75, dense and every single seed say something else
            sys.stdout = quietly
            try: rd = report(made(2, 2), y2, w2, ["FAKE a", "FAKE b"], None, "FAKE", True, "size")
            finally: sys.stdout = sys.__stdout__
            write_score(rd, os.path.join(t, "FAKE.json"), "FAKE set"); got = replay_diffs(os.path.join(t, "FAKE.json"), "FAKE set")
            check(abs(got["messy B", "B"] - 5) < 1e-6 and abs(got["messy W3", "messy B"] - 3.75) < 1e-6 and decide(got, 0.0) == {A: "YES", H: "YES"}, "replay figures: the 2:4 means +5.00 and +3.75 reach the rules")
            try: replay_diffs(os.path.join(t, "FAKE.json"), "other set"); msg = ""
            except SystemExit as e: msg = str(e.code)
            check("belongs to another set" in msg, "scores of another replay set are refused")
        finally:
            shutil.rmtree(t)
        cut = {k: v[:, :79] for k, v in made(0, 0).items()}
        check(hand(cut, y2[:79], w2[:79])[A] == W, "79 drawings: waiting for the hand-drawn check")
        check(hand(made(0, 0), ww=w2 * 0)[A] == W, "80 drawings from one person: waiting for the hand-drawn check")
        check(hand(cut, y2[:79], w2[:79], rep=(4.9, 0))[A] == "NO", "replay part failed: not adopted, whatever the hand-drawn check says")
        few = np.r_[np.arange(10), np.repeat(np.arange(10, 20), 7)]    # 10 digits, 70 doodles: the digits still count half
        p_ = {(l, k): np.tile(np.where((few < 10) if l == "messy B" else (few >= 10) if l == "B" else few < 0, few, (few + 1) % 20), (1 if l == "current" else 3, 1)) for l, _, _ in NETS for k in ("dense", "s24")}
        check(hand(p_, few, w2)[A] == "YES", "10 digits all right against 70 doodles all right: equal, because digits and doodles weigh the same")
        d = np.r_[np.full(120, 100.0), np.zeros(80), np.full(30, 100.0), np.zeros(20)]; yd = np.r_[np.zeros(200, int), np.full(50, 12)]
        lo, hi = spread(d, yd, np.zeros(250, int)); se = 196 * (.25 * .24 / 200 + .25 * .24 / 50) ** .5
        check(abs(lo - (60 - se)) < 1 and abs(hi - (60 + se)) < 1, "95%% range for 120 of 200 digits and 30 of 50 doodles: [%.1f, %.1f], textbook [%.1f, %.1f]" % (lo, hi, 60 - se, 60 + se))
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
elif ARGS[:1] == ["replay"]:
    score_replay()
else:
    folder = ARGS[0] if ARGS else os.path.join("data", "real")
    if not os.path.isdir(folder):
        sys.exit("folder not found: " + folder)
    sys.stdout = Tee(os.path.join(folder, "score.txt"))
    px, y, who, names, skipped = read(folder)
    if not os.path.exists(SCORE):
        sys.exit("score the replay set first: python python/exp_real.py replay")
    score_hand(predict_all(px), y, who, names, skipped, replay_diffs())
