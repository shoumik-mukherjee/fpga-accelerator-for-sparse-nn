# python/exp_replay.py -- accuracy study: builds the replay set "human strokes replayed through the dashboard pen" (no model is run here)
#
# These are pen strokes of real people from two public datasets, replayed through the dashboard's own pad, pen and 28x28 conversion
# (dashboard/js/demo.js, unchanged, driven by scripts/replay_strokes.js). They are NOT drawings made on the dashboard.
#   python python/exp_replay.py doodles    Quick, Draw! simplified strokes, streamed (files are not kept)  -> data/exp4/doodles.json
#   python python/exp_replay.py digits     UCI Pen-Based Digits, original files                            -> data/exp4/digits.json
#   python python/exp_replay.py strokes    sizes, scaling to the pad                                       -> data/exp4/strokes.json
#   python python/exp_replay.py replay     the replay itself (scripts/replay_strokes.js): everything twice, plus 400 random drawings a third time
#   python python/exp_replay.py freeze     compares both replays, picture grid, -> results/evidence/exp_accuracy/step4_replay_set.npz
#   python python/exp_replay.py overlap    proves by image comparison that no picture is one of our training, validation or test images
# Choices fixed before any model was run: results/evidence/exp_accuracy/step4_real.md (commit 836f6b0).
# Sources: Quick, Draw! dataset, Google, CC BY 4.0. Pen-Based Recognition of Handwritten Digits, E. Alpaydin and F. Alimoglu, UCI, doi 10.24432/C5MG6K.
import hashlib, json, os, subprocess, sys, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
import numpy as np
DOODLES = ["house", "sun", "fish", "car", "star", "clock", "tree", "apple", "flower", "smiley face"]
CLASSES = [str(d) for d in range(10)] + DOODLES
D4, OUT = os.path.join("data", "exp4"), os.path.join("results", "evidence", "exp_accuracy")
QD = "https://storage.googleapis.com/quickdraw_dataset/full/simplified/%s.ndjson"
UCI = "https://archive.ics.uci.edu/ml/machine-learning-databases/pendigits/pendigits-orig.%s.Z"
FIRST_ROW, PER_CLASS, SEED = 100000, 1000, 2027
CONTROL = range(0, 17000, 850)                                 # 20 rows per class that WE USED: they must be found by the overlap test
PAD, SHARES = 560, (.5, .7, .9)                                # longest side of the pen path as a share of the pad
USED = 17000                                                   # rows 0..16999 of every doodle class: training, test, validation

def doodles():
    def one(name):
        got, control, row, skipped, tail = [], [], 0, 0, b""
        with urllib.request.urlopen(QD % urllib.parse.quote(name), timeout=60) as r:
            while len(got) < PER_CLASS:
                b = r.read(1 << 20)
                assert b, "file ended early"
                lines = (tail + b).split(b"\n"); tail = lines.pop()
                if row + len(lines) <= FIRST_ROW and row > CONTROL[-1]:
                    row += len(lines); continue                # only counted
                for l in lines:
                    if row in CONTROL or row >= FIRST_ROW and len(got) < PER_CLASS:
                        j = json.loads(l); assert j["word"] == name
                        rec = {"row": row, "id": j["key_id"], "strokes": j["drawing"]}
                        if row in CONTROL: control.append(rec)
                        elif j["recognized"]: got.append(rec)
                        else: skipped += 1
                    row += 1
        print("%-12s rows %d to %d, %d not recognised and left out" % (name, got[0]["row"], got[-1]["row"], skipped), flush=True)
        return got, control
    with ThreadPoolExecutor(5) as p:
        r = list(p.map(one, DOODLES))
    json.dump({"set": {n: a for n, (a, _) in zip(DOODLES, r)}, "control": {n: b for n, (_, b) in zip(DOODLES, r)}}, open(os.path.join(D4, "doodles.json"), "w"))

def digits():
    """UNIPEN: .SEGMENT DIGIT n ? "label", then .PEN_DOWN, points 'x y' (y points up), .PEN_UP"""
    every = {str(d): [] for d in range(10)}
    for part in ("tra", "tes"):
        f = os.path.join(D4, "pendigits-orig.%s.Z" % part)
        if not os.path.exists(f):
            urllib.request.urlretrieve(UCI % part, f)
        rec = pen = None; n = 0
        for l in subprocess.run(["gzip", "-dc"], stdin=open(f, "rb"), capture_output=True, check=True).stdout.decode("ascii").splitlines():
            w = l.split()
            if not w: continue
            if w[0] == ".SEGMENT":
                rec = {"row": n, "id": "%s:%d" % (part, n), "strokes": []}; every[w[-1].strip('"')].append(rec); n += 1; pen = None
            elif w[0] == ".PEN_DOWN": pen = [[], []]; rec["strokes"].append(pen)
            elif w[0] == ".PEN_UP": pen = None
            elif w[0][0] != "." and pen is not None: pen[0].append(int(w[0])); pen[1].append(-int(w[1]))
        assert n == {"tra": 7494, "tes": 3498}[part], n
    rng = np.random.default_rng(SEED); out = {}
    for d, v in every.items():
        empty = sum(not any(s[0] for s in r["strokes"]) for r in v); assert empty == 0
        out[d] = [v[i] for i in sorted(rng.choice(len(v), PER_CLASS, replace=False))]
        print("digit %s: %d of %d, %d from the training file, %d from the test file" % (d, len(out[d]), len(v), sum(r["id"][:3] == "tra" for r in out[d]), sum(r["id"][:3] == "tes" for r in out[d])))
    json.dump(out, open(os.path.join(D4, "digits.json"), "w"))

def place(strokes, share):
    """pen path -> whole pad units: longest side = share of the pad, centred; whole numbers, like mouse positions"""
    x = np.concatenate([s[0] for s in strokes]).astype(float); y = np.concatenate([s[1] for s in strokes]).astype(float)
    k = share * PAD / max(x.max() - x.min(), y.max() - y.min(), 1)
    cx, cy = (x.max() + x.min()) / 2, (y.max() + y.min()) / 2
    f = lambda v, c: [int(np.floor((a - c) * k + PAD / 2 + .5)) for a in v]
    return [[f(s[0], cx), f(s[1], cy)] for s in strokes if s[0]]

def strokes():
    rng = np.random.default_rng(SEED + 1); g = json.load(open(os.path.join(D4, "digits.json"))); q = json.load(open(os.path.join(D4, "doodles.json")))
    items = []
    for c, name in enumerate(CLASSES):
        rec = (g if c < 10 else q["set"])[name]; assert len(rec) == PER_CLASS
        for r, s in zip(rec, rng.permutation([i % len(SHARES) for i in range(PER_CLASS)])):
            items.append({"class": c, "id": r["id"], "row": r["row"], "share": SHARES[s], "strokes": place(r["strokes"], SHARES[s])})
    control = [{"class": 10 + c, "id": r["id"], "row": r["row"], "share": .7, "strokes": place(r["strokes"], .7)} for c, n in enumerate(DOODLES) for r in q["control"][n]]
    json.dump(items, open(os.path.join(D4, "strokes.json"), "w")); json.dump(control, open(os.path.join(D4, "control.json"), "w"))
    pick = [int(i) for i in np.random.default_rng(SEED + 2).choice(len(items), 400, replace=False)]      # finds drawings that end up at a wrong place
    json.dump(pick, open(os.path.join(D4, "sample_index.json"), "w")); json.dump([items[i] for i in pick], open(os.path.join(D4, "sample.json"), "w"))
    print("%d drawings, %d control drawings (rows we used)" % (len(items), len(control)))

def replay(runs=(1, 2)):
    """4 browsers at a time, 5,000 drawings each"""
    part = PER_CLASS * 20 // 4; s = os.path.join(D4, "strokes.json")
    for jobs in [[(s, "replay%d_%d.bin" % (k, i), i * part, (i + 1) * part) for i in range(4)] for k in runs] + [[(os.path.join(D4, "sample.json"), "sample.bin", 0, 400)]]:
        p = [subprocess.Popen(["node", "scripts/replay_strokes.js", f, os.path.join(D4, o), str(a), str(b)]) for f, o, a, b in jobs]
        assert [q.wait() for q in p] == [0] * len(p)

SET = os.path.join(OUT, "step4_replay_set.npz")
def load_set():
    z = np.load(SET); px, y = z["pixels"], z["y"]
    return px, y, z["share"], z["id"], z["row"], hashlib.sha256(px.tobytes() + y.astype(np.int64).tobytes()).hexdigest()[:16]

def freeze():
    """two complete replays, made in separate browsers, must be equal; then the set and a picture grid are written"""
    from PIL import Image, ImageDraw, ImageFont
    items = json.load(open(os.path.join(D4, "strokes.json"))); n = len(items)
    r1, r2 = (np.concatenate([np.fromfile(os.path.join(D4, "replay%d_%d.bin" % (k, i)), np.uint8) for i in range(4)]).reshape(-1, 784) for k in (1, 2))
    assert len(r1) == len(r2) == n
    print("two replays of the same strokes: %d of %d drawings have the same 784 values" % ((r1 == r2).all(1).sum(), n)); assert (r1 == r2).all()
    pick = json.load(open(os.path.join(D4, "sample_index.json"))); r3 = np.fromfile(os.path.join(D4, "sample.bin"), np.uint8).reshape(-1, 784)
    print("order: %d of %d drawings picked at random and replayed by themselves are at their own place in the set" % ((r3 == r1[pick]).all(1).sum(), len(pick))); assert len(r3) == 400 and (r3 == r1[pick]).all()
    assert (r1.max(1) > 0).all() and not os.path.exists(SET), "empty picture, or the set is already frozen"
    y = np.array([d["class"] for d in items]); share = np.array([d["share"] for d in items])
    np.savez_compressed(SET, pixels=r1, y=y.astype(np.uint8), share=share, id=np.array([d["id"] for d in items]), row=np.array([d["row"] for d in items]))
    print("%d per class; sizes %s; %d pictures occur more than once in the set" % (n // 20, {s: int((share == s).sum()) for s in SHARES}, n - len({a.tobytes() for a in r1})))
    lit = lambda a: np.median([v[v >= 26].mean() for v in a])
    for nme, m in (("digits", y < 10), ("doodles", y >= 10)):
        print("median brightness of the lit pixels, %s: %.0f of 255" % (nme, lit(r1[m])))
    print("set hash %s, %.1f MB" % (load_set()[-1], os.path.getsize(SET) / 1e6))
    c, lw = 90, 100; im = Image.new("RGB", (2 * (lw + 5 * c) + 20, 60 + 10 * c), "white"); d = ImageDraw.Draw(im); f = ImageFont.load_default(13)
    d.text((6, 6), "Human strokes replayed through the dashboard pen: the first 5 drawings of every class (not picked by hand), 3x enlarged.", fill="black", font=f)
    d.text((6, 26), "Digits: UCI Pen-Based Digits (Alpaydin, Alimoglu). Doodles: Quick, Draw! (Google). Both CC BY 4.0.", fill="black", font=f)
    for k in range(20):
        x0, y0 = (k // 10) * (lw + 5 * c + 20), 56 + (k % 10) * c
        d.text((x0 + 6, y0 + 36), CLASSES[k], fill="black", font=f)
        for i, a in enumerate(r1[y == k][:5]):
            im.paste(Image.fromarray(a.reshape(28, 28)).resize((84, 84), Image.NEAREST).convert("RGB"), (x0 + lw + i * c, y0))
    im.save(os.path.join(OUT, "step4_replay_grid.png"), optimize=True)

def bitmap(strokes):
    """our own drawing of the strokes in the style of the dataset's 28x28 bitmaps (centred, line 16 of 256 wide); only used to find a drawing again"""
    from PIL import Image, ImageDraw
    z = 6; k = 28 * z / 304; im = Image.new("L", (28 * z, 28 * z)); d = ImageDraw.Draw(im); w = 16 * k
    ox, oy = (24 + (256 - max(max(s[a]) for s in strokes)) / 2 for a in (0, 1))
    for xs, ys in strokes:
        p = [((x + ox) * k, (v + oy) * k) for x, v in zip(xs, ys)]
        if len(p) > 1: d.line(p, fill=255, width=round(w))
        for a, b in p: d.ellipse([a - w / 2, b - w / 2, a + w / 2, b + w / 2], fill=255)
    return np.asarray(im.resize((28, 28), Image.BOX)).reshape(784)

def unit(a):
    a = a.astype(np.float32); a = a - a.mean(1, keepdims=True); return a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-6)

def nearest(q, blocks):
    """for every row of q: highest correlation with any picture of the blocks (1 = identical), and where"""
    q = unit(q); best = np.full(len(q), -2.); at = np.zeros(len(q), int); n = 0
    for b in blocks:
        for i in range(0, len(b), 8000):
            c = q @ unit(np.asarray(b[i:i + 8000]).reshape(-1, 784)).T; j = c.argmax(1); v = c[np.arange(len(q)), j]; m = v > best
            best[m] = v[m]; at[m] = n + i + j[m]
        n += len(b)
    return best, at

def u8(a):
    a = np.asarray(a).reshape(-1, 784); return a if a.dtype == np.uint8 else np.round(a * 255.0).astype(np.uint8)      # pixels() of exp_deeper.py

def splits():
    """training and validation as in data/exp2; test = 10,000 MNIST test images + doodle rows 15000 to 15999, only compared, no model sees them here"""
    import torch, torch.nn.functional as F
    yield "training", [np.load(os.path.join("data", "exp2", "x_train.npy"), mmap_mode="r")]
    yield "validation", [np.load(os.path.join("data", "exp2", "x_val.npy"), mmap_mode="r")]
    f = open(os.path.join("data", "MNIST", "raw", "t10k-images-idx3-ubyte"), "rb").read(); t = [np.frombuffer(f, np.uint8, offset=16).reshape(-1, 784)]
    for n in DOODLES:                                          # fit20() of cnn_24.py
        a = np.array(np.load(os.path.join("data", "quickdraw", n.replace(" ", "_") + ".npy"), mmap_mode="r")[15000:16000])
        a = F.interpolate(torch.tensor(a, dtype=torch.float32).view(-1, 1, 28, 28) / 255, size=(20, 20), mode="bilinear", align_corners=False, antialias=True)
        t.append(u8(F.pad(a, (4, 4, 4, 4)).numpy()))
    yield "test", t

def overlap():
    q = json.load(open(os.path.join(D4, "doodles.json"))); px, y, *_ = load_set()
    print("1. Doodles, in the dataset's own 28x28 bitmaps. Used by us: rows 0 to 16999 per class (training, test, validation). Used in the set: rows from 100000 on")
    own = ctl = near = same = tot = 0; worst = []; low = 1.; other = -1.
    for c, name in enumerate(DOODLES):
        npy = np.load(os.path.join("data", "quickdraw", name.replace(" ", "_") + ".npy"), mmap_mode="r"); used = np.asarray(npy[:USED])
        rows = [r["row"] for r in q["set"][name]]; assert min(rows) >= FIRST_ROW
        theirs = np.asarray(npy[rows]); mine = np.stack([bitmap(r["strokes"]) for r in q["set"][name]])
        me = (unit(mine) * unit(theirs)).sum(1); best, _ = nearest(mine, [used]); own += int((me > best).sum()); low = min(low, me.min()); other = max(other, best.max())
        _, at = nearest(np.stack([bitmap(r["strokes"]) for r in q["control"][name]]), [used, theirs]); ctl += int((at == [r["row"] for r in q["control"][name]]).sum())
        b, at = nearest(theirs, [used]); near += int((b > .99).sum()); h = {a.tobytes() for a in used}; same += sum(a.tobytes() in h for a in theirs); tot += len(rows)
        i = int(b.argmax()); worst.append((b[i], name, rows[i], int(at[i])))
    print("   control: %d of 200 drawings from rows that we did use are found again at exactly their row, from the strokes alone" % ctl)
    print("   %d of %d drawings of the set look more like the bitmap of their own row (at or above 100000) than like any used picture (lowest similarity to the own row %.3f)" % (own, tot, low))
    print("   their bitmaps against all used bitmaps of the class: %d identical, %d with a similarity above 0.99; most similar pairs:" % (same, near))
    for v in sorted(worst, reverse=True)[:3]: print("     %.3f  %s row %d / used row %d" % v)
    print("2. The replayed pictures (digits and doodles) against every picture the models were trained, validated or tested on, as the network gets them")
    allh = {a.tobytes() for a in px}
    hits = 0
    for lab, blocks in splits():
        hit = sum(a.tobytes() in allh for b in blocks for i in range(0, len(b), 8000) for a in u8(b[i:i + 8000]))
        b, _ = nearest(px, blocks)
        print("   %-10s %6d pictures: %d identical; highest similarity: digits %.3f, doodles %.3f" % (lab, sum(map(len, blocks)), hit, b[y < 10].max(), b[y >= 10].max()), flush=True); hits += hit
    print("PASS" if same == hits == 0 and ctl == 200 and own == tot else "FAIL"); assert hits == 0 and same == 0 and ctl == 200 and own == tot

if __name__ == "__main__":
    os.makedirs(D4, exist_ok=True)
    {"doodles": doodles, "digits": digits, "strokes": strokes, "replay": replay, "freeze": freeze, "overlap": overlap}[sys.argv[1]]()
