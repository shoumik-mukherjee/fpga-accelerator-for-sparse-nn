# python/exp_messy.py -- accuracy study, steps 5 to 7: messy drawings (Python only, validation set only, no test images)
#
# Usage (project root, venv with torch; after exp_deeper.py data):
#   python python/exp_messy.py pen          the dashboard pen, drawn and scaled as dashboard/js/demo.js does it, line width measured
#   python python/exp_messy.py brightness   peak and mean brightness of training digits, training doodles and simulated dashboard drawings
#   python python/exp_messy.py sets         the fixed stress copies of the validation set -> data/exp3/, and the picture grids
#   python python/exp_messy.py widths       step 6: every training image redrawn with 4 line widths -> data/exp3/
#   python python/exp_messy.py run B 0      step 6: train a network of exp_deeper.py with the extra augmentation (resumable) -> tag "M"
#   python python/exp_messy.py eval         steps 5 and 6: all finished models on clean + stress sets, tables and rule
#   python python/exp_messy.py unsure B     step 7: score-gap limits for the 2:4 models of a run (add "M" for the messy-trained ones)
# Results: results/evidence/exp_accuracy/step3_messy.md. Training loop, integer models and data split are those of exp_deeper.py.
import hashlib, json, os, sys, time
import numpy as np
ARGS = sys.argv[1:]
HERE = os.path.dirname(os.path.abspath(__file__))
SRC2 = os.path.join(HERE, "exp_deeper.py")
sys.argv = [SRC2]
E = {"__name__": "exp_deeper_defs", "__file__": SRC2}
_t = open(SRC2, encoding="utf-8").read()
MARK = "# ---------------------------------------------------------------- commands\n"
assert _t.count(MARK) == 1
exec(compile(_t.split(MARK)[0], SRC2, "exec"), E)              # definitions only, no command
import torch
import torch.nn.functional as F
from PIL import Image, ImageDraw, ImageFont
C, D, OUT, CLASSES, NCLS, RUNS, say, pct, pixels = (E[k] for k in ("C", "D", "OUT", "CLASSES", "NCLS", "RUNS", "say", "pct", "pixels"))
D3 = os.path.join("data", "exp3")
os.makedirs(D3, exist_ok=True)
SEED = 2026
Z = 4                                                          # line work is done at 4x resolution (112 x 112)
PEN, PAD = 40, 560                                             # dashboard/js/demo.js:12-13
val = lambda n: torch.from_numpy(np.load(os.path.join(D, n + "_val.npy")))

# ---------------------------------------------------------------- line width: thin every line to its centre, redraw with one pen
def skeleton(x, thr=0.4):
    """(N,1,28,28) 0..1 -> (N,112,112) bool, one-pixel centre lines (Zhang-Suen thinning)"""
    b = F.interpolate(x, scale_factor=Z, mode="bicubic", align_corners=False)[:, 0]
    b = b > thr * x.amax((1, 2, 3)).clamp(min=0.05)[:, None, None]
    P = F.pad(b.to(torch.uint8), (1, 1, 1, 1))
    while True:
        changed = 0
        for step in (0, 1):
            c = P[:, 1:-1, 1:-1]
            n = [P[:, :-2, 1:-1], P[:, :-2, 2:], P[:, 1:-1, 2:], P[:, 2:, 2:], P[:, 2:, 1:-1], P[:, 2:, :-2], P[:, 1:-1, :-2], P[:, :-2, :-2]]
            tot = sum(n)
            trans = sum((1 - n[i]) * n[(i + 1) % 8] for i in range(8))
            if step == 0:
                k = (n[0] * n[2] * n[4] == 0) & (n[2] * n[4] * n[6] == 0)
            else:
                k = (n[0] * n[2] * n[6] == 0) & (n[0] * n[4] * n[6] == 0)
            kill = (c == 1) & (tot >= 2) & (tot <= 6) & (trans == 1) & k
            changed += int(kill.sum())
            c[kill] = 0
        if not changed:
            return P[:, 1:-1, 1:-1].bool()

def disc(r):
    R = int(np.ceil(r)); g = torch.arange(-R, R + 1).float()
    return ((g[None] ** 2 + g[:, None] ** 2) <= r * r + 1e-6).float()[None, None], R

def redraw(sk, x, width):
    """centre lines -> 28x28 image with lines `width` px wide; the drawing keeps its place and its outer size"""
    n = len(sk)
    def box(b):
        ry, rx = b.any(2), b.any(1); m = b.shape[1]
        f = lambda r: (r.to(torch.uint8).argmax(1), m - 1 - r.flip(1).to(torch.uint8).argmax(1))
        return f(ry) + f(rx)
    y0, y1, x0, x1 = (v.float() for v in box(x[:, 0] > 0.15))  # original ink, in 28x28 pixels
    s0, s1, t0, t1 = (v.float() for v in box(sk))
    side = torch.maximum(y1 - y0, x1 - x0) * Z + Z
    s = ((side - width * Z) / torch.maximum(s1 - s0, t1 - t0).clamp(min=1)).clamp(0.5, 1.25)
    k, py, px = sk.nonzero(as_tuple=True)
    out = torch.zeros(n, 28 * Z, 28 * Z)
    cy, cx = (y0 + y1 + 1) * Z / 2 - .5, (x0 + x1 + 1) * Z / 2 - .5
    for d in ((0, 0), (.5, .5)) :                              # second pass closes the holes that stretching the points could leave
        qy = ((py + d[0] - (s0 + s1)[k] / 2) * s[k] + cy[k]).round().long().clamp(0, 28 * Z - 1)
        qx = ((px + d[1] - (t0 + t1)[k] / 2) * s[k] + cx[k]).round().long().clamp(0, 28 * Z - 1)
        out[k, qy, qx] = 1
        if float(s.max()) <= 1:
            break
    ker, R = disc(width * Z / 2)
    return F.avg_pool2d((F.conv2d(out[:, None], ker, padding=R) > .5).float(), Z)

def line_width(x):
    """mean line width of each image in px: 2 * area / outline of the ink at 4x (area = where the line is above half its peak)"""
    b = (F.interpolate(x, scale_factor=Z, mode="bicubic", align_corners=False)[:, 0] > .5 * x.amax((1, 2, 3))[:, None, None]).numpy()
    p = np.pad(b, ((0, 0), (1, 1), (1, 1)))
    edge = (p[:, 1:] != p[:, :-1]).sum((1, 2)) + (p[:, :, 1:] != p[:, :, :-1]).sum((1, 2))
    return 2 * b.sum((1, 2)) / np.maximum(edge * np.pi / 4, 1) / Z     # pi/4: stair-step outline -> true length, mean over directions

# ---------------------------------------------------------------- the other changes (tensors 0..1 in, 0..1 out)
def warp(x, slant=None, sx=None, sy=None, wob=None):
    """slant: x shift per px of height; sx, sy: size factors; wob: (N,2,28,28) displacement in px"""
    n = len(x); o, z = torch.ones(n), torch.zeros(n)
    slant, sx, sy = (z if slant is None else slant), (o if sx is None else sx), (o if sy is None else sy)
    th = torch.stack([torch.stack([1 / sx, slant / sx, z], 1), torch.stack([z, 1 / sy, z], 1)], 1)
    g = F.affine_grid(th, x.shape, align_corners=False)
    if wob is not None:
        g = g + wob.permute(0, 2, 3, 1) / 14
    return F.grid_sample(x, g, align_corners=False)

def wobble_field(n, rms):
    """smooth random displacement (5x5 random grid, enlarged), rms px in x and in y"""
    return F.interpolate(torch.randn(n, 2, 5, 5), size=(28, 28), mode="bicubic", align_corners=True) * rms

def ink_points(x, k):
    p = torch.multinomial((x[:, 0] > .3).flatten(1).float() + 1e-9, k)
    return torch.stack([p // 28, p % 28], 2).float() + (torch.rand(len(x), k, 2) - .5)

def blobs(c, r):
    """(N,k,2) centres, radius px -> (N,1,28,28) soft discs"""
    g = torch.arange(28.)
    d = ((g[None, None, :, None] - c[..., 0, None, None]) ** 2 + (g[None, None, None, :] - c[..., 1, None, None]) ** 2).sqrt()
    return (r[..., None, None] + .5 - d).clamp(0, 1).amax(1, keepdim=True)

def gain_to_mean(x):
    """brighten each image (values clipped at 1) until its lit pixels (>= 0.1) have the mean brightness of the dashboard pen; never darker"""
    on = x >= .1; lo, hi = torch.ones(len(x)), torch.full((len(x),), 10.)
    for _ in range(20):
        g = (lo + hi) / 2
        m = ((x * g[:, None, None, None]).clamp(max=1) * on).sum((1, 2, 3)) / on.sum((1, 2, 3)).clamp(min=1)
        lo, hi = torch.where(m < PEN_MEAN, g, lo), torch.where(m < PEN_MEAN, hi, g)
    return (x * lo[:, None, None, None]).clamp(max=1)

sign = lambda n: (torch.rand(n) < .5).float() * 2 - 1
# fixed strengths of the stress sets; every random choice comes from one seed per set
WIDTHS = (1.4, 2.0, 2.9)
STRESS = {"thick 1.4": None, "thick 2.0": None, "thick 2.9": None,
          "slant": lambda x: warp(x, slant=.35 * sign(len(x))),
          "stretch": lambda x: (lambda w: warp(x, sx=torch.where(w, .7, 1.), sy=torch.where(w, 1., .7)))(torch.rand(len(x)) < .5),
          "wobble": lambda x: warp(x, wob=wobble_field(len(x), 1.0)),
          "gaps": lambda x: x * (1 - blobs(ink_points(x, 3), torch.full((len(x), 3), 1.3))),
          "dots": lambda x: torch.maximum(x, blobs(3 + 22 * torch.rand(len(x), 3, 2), torch.full((len(x), 3), .8))),
          "bright": lambda x: x * PEN_PEAK / x.amax((1, 2, 3), keepdim=True).clamp(min=.05),
          "bright+": lambda x: gain_to_mean(x)}                # after the random sets, so the other sets keep their seeds
PEN_MEAN = 191 / 255                                           # median of the mean lit brightness of the simulated dashboard drawings
PEN_PEAK = 1.0                                                 # peak of a dashboard drawing (measured by 'brightness': 255 of 255)
# reported but not averaged: 2.9 px fills small doodles until nobody can read them; bright+ is an extra of mine, not one of the agreed sets
RULE_SETS = [s for s in STRESS if s not in ("thick 2.9", "bright+")]

def make(name, x, sk=None):
    if name.startswith("thick"):
        w = float(name.split()[1])
        return torch.cat([redraw(sk[i:i + 500], x[i:i + 500], w) for i in range(0, len(x), 500)])
    torch.manual_seed(SEED + list(STRESS).index(name))
    return STRESS[name](x).clamp(0, 1)

def picture(path, rows, cols, title, z=4):
    """rows: [(label, images)], one column per image"""
    f = ImageFont.load_default(13); lw, c = 92, 28 * z + 6
    im = Image.new("RGB", (lw + cols * c, 44 + len(rows) * c), "white"); d = ImageDraw.Draw(im)
    d.text((6, 6), title, fill="black", font=f)
    for r, (lab, xs) in enumerate(rows):
        d.text((6, 44 + r * c + 48), lab, fill="black", font=f)
        for k in range(cols):
            a = pixels(xs[k, 0]).to(torch.uint8).numpy()
            im.paste(Image.fromarray(a).resize((28 * z, 28 * z), Image.NEAREST).convert("RGB"), (lw + k * c, 44 + r * c))
    return im, d, f, lw, c, path

def pen(keep=None):
    say("dashboard pen: %d units on a %d pad; ink cropped, longest side scaled to 20 px (demo.js:12-13,34-44), drawn here with PIL" % (PEN, PAD))
    rng = np.random.default_rng(SEED)
    for frac in (1.0, .70, .49):
        ws = []
        for shape in range(12):
            im = Image.new("L", (PAD, PAD)); d = ImageDraw.Draw(im); L = PAD * frac - PEN; o = PAD / 2
            t = np.linspace(0, 2 * np.pi, 80); a = rng.uniform(0, np.pi)
            if shape % 3 == 0: pts = [(o + L / 2 * np.cos(v), o + L / 2 * np.sin(v)) for v in t]                       # circle
            elif shape % 3 == 1: pts = [(o - L / 2 * np.cos(a), o - L / 2 * np.sin(a)), (o + L / 2 * np.cos(a), o + L / 2 * np.sin(a))]   # line
            else: pts = [(o + L / 2 * np.cos(v * 2 + a), o + L / 2 * np.sin(v * 2 + a)) for v in np.arange(6) * 2 * np.pi / 5]            # star
            for p, q in zip(pts, pts[1:]):
                d.line([p, q], fill=255, width=PEN)
            for p in pts:
                d.ellipse([p[0] - PEN / 2, p[1] - PEN / 2, p[0] + PEN / 2, p[1] + PEN / 2], fill=255)
            x0, y0, x1, y1 = im.getbbox(); k = 20 / max(x1 - x0, y1 - y0)
            tw, th = max(1, round((x1 - x0) * k)), max(1, round((y1 - y0) * k))
            sm = im.crop((x0, y0, x1, y1)).resize((tw * 8, th * 8), Image.LANCZOS).resize((tw, th), Image.BOX)
            out = Image.new("L", (28, 28)); out.paste(sm, (round((28 - tw) / 2), round((28 - th) / 2)))
            if keep is not None:
                keep.append(np.array(out))
            ws.append(line_width(torch.tensor(np.array(out), dtype=torch.float32)[None, None] / 255)[0])
        say("  drawing fills %3.0f%% of the pad: line = %d x 20 / %.0f = %.2f px, measured on 12 shapes %.2f px (min %.2f, max %.2f)"
            % (100 * frac, PEN, PAD * frac, PEN * 20 / (PAD * frac), np.mean(ws), min(ws), max(ws)))

def lit(x):
    """per image (uint8 pixels): peak, and mean of the lit pixels (>= 26, a tenth of full scale)"""
    f = x.reshape(len(x), -1).float(); on = f >= 26
    return f.amax(1).numpy(), ((f * on).sum(1) / on.sum(1).clamp(min=1)).numpy()

def brightness():
    x, y = (torch.from_numpy(np.load(os.path.join(D, n + "_train.npy"), mmap_mode="c")) for n in "xy")
    keep = []; pen(keep)
    say("brightness per image, 0..255, p10/50/90 of: peak | mean of the lit pixels (>= 26)")
    q = lambda v: "%3.0f %3.0f %3.0f" % tuple(np.percentile(v, [10, 50, 90]))
    torch.manual_seed(SEED); some = torch.randperm(len(y))[:40000]
    for lab, s in (("training digits", some[y[some] < 10]), ("training doodles", some[y[some] >= 10])):
        b = x[s].clone()
        say("  %-52s %s | %s   (%d images)" % ((lab,) + tuple(q(v) for v in lit(pixels(b))) + (len(b),)))
        torch.manual_seed(SEED)
        say("  %-52s %s | %s" % ((lab + ", after the current augmentation",) + tuple(q(v) for v in lit(pixels(C["augment"](b))))))
        torch.manual_seed(SEED)
        say("  %-52s %s | %s" % ((lab + ", after the messy augmentation",) + tuple(q(v) for v in lit(pixels(messy_augment(b))))))
    say("  %-52s %s | %s   (%d shapes, 3 sizes)" % (("simulated dashboard drawings",) + tuple(q(v) for v in lit(torch.tensor(np.stack(keep)))) + (len(keep),)))

def sets():
    xv, yv = val("x"), val("y")
    t0 = time.time()
    sk = torch.cat([skeleton(xv[i:i + 1000]) for i in range(0, len(xv), 1000)])
    say("thinned %d images in %.0f s" % (len(xv), time.time() - t0))
    q = lambda x, s: "p10/50/90 %s" % " ".join("%.2f" % v for v in np.percentile(line_width(x[s]), [10, 50, 90]))
    dg = (yv < 10)
    say("line width in px (same measure as 'pen'): clean digits %s | doodles %s" % (q(xv, dg), q(xv, ~dg)))
    pick = torch.cat([(yv == c).nonzero().view(-1)[3:4] for c in (0, 2, 4, 5, 7, 8, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19)])
    rows = [("clean", xv[pick])]
    for name in STRESS:
        x = pixels(make(name, xv, sk)).to(torch.uint8)
        np.save(os.path.join(D3, "val_%s.npy" % name.replace(" ", "_")), x.numpy())
        f = x.float() / 255
        rows.append((name, f[pick]))
        say("  %-10s width digits %s | doodles %s | mean lit brightness digits %.0f doodles %.0f | sha256 %s" % (name, q(f, dg), q(f, ~dg), np.median(lit(x[dg])[1]), np.median(lit(x[~dg])[1]), hashlib.sha256(x.numpy().tobytes()).hexdigest()[:16]))
    im, *_ , path = picture(os.path.join(OUT, "step3_stress_grid.png"), rows, len(pick), "Stress sets: one change at a time, the same 16 validation images in every row (what the network gets, 4x enlarged)")
    im.save(path, optimize=True); say("grid: " + path.replace("\\", "/"))

# ---------------------------------------------------------------- step 6: training with messy drawings
PEAKS = (.5, 1.0)                                              # random peak brightness, the same range for every class
TRAIN_W = (1.2, 1.8, 2.4, 3.0)                                 # line widths for training: on purpose not the ones of the stress sets
def widths():
    x = torch.from_numpy(np.load(os.path.join(D, "x_train.npy"), mmap_mode="c")); n = len(x)
    path, done = os.path.join(D3, "train_widths.npy"), os.path.join(D3, "train_widths_done.json")
    fresh = not os.path.exists(done)
    a = np.lib.format.open_memmap(path, mode="w+" if fresh else "r+", dtype=np.uint8, **({"shape": (n, len(TRAIN_W), 28, 28)} if fresh else {}))
    start, t0 = (0 if fresh else json.load(open(done))["n"]), time.time()
    for i in range(start, n, 1000):
        b = x[i:i + 1000].clone(); sk = skeleton(b)
        for k, w in enumerate(TRAIN_W):
            a[i:i + 1000, k] = pixels(redraw(sk, b, w))[:, 0].to(torch.uint8).numpy()
        if (i // 1000) % 10 == 9 or i + 1000 >= n:
            a.flush(); json.dump({"n": min(i + 1000, n)}, open(done, "w"))
            say("%s redrawn %d of %d (%.0f s)" % (time.strftime("%H:%M:%S"), min(i + 1000, n), n, time.time() - t0))

class Messy:
    """training images; x[:2000] (calibration) = the clean images, x[idx] (a batch) = half clean, half redrawn with a random line width"""
    def __init__(self, x):
        assert json.load(open(os.path.join(D3, "train_widths_done.json")))["n"] == len(x)
        self.x, self.w = x, np.load(os.path.join(D3, "train_widths.npy"), mmap_mode="r")
    def __getitem__(self, i):
        b = self.x[i]
        if not isinstance(i, torch.Tensor):
            return b
        use = torch.rand(len(i)) < .5; k = torch.randint(0, len(TRAIN_W), (len(i),))
        r = torch.from_numpy(self.w[i[use].numpy(), k[use].numpy()]).float()[:, None] / 255
        b[use] = r
        return b

def messy_augment(x):
    """cnn_24.py's augment() (rotation, scale, shift: same ranges) + slant up to 0.25, one axis 0.8..1.0, wobble up to 0.7 px rms
       in one resampling step, then 1 or 2 gaps in part of the images. No stray dots. Last, the peak of every image is set to a random
       brightness from ONE range for digits and doodles, so brightness does not tell them apart."""
    n = len(x)
    ang = (torch.rand(n) - .5) * (20 * np.pi / 180)
    sc = 0.85 + 0.25 * torch.rand(n)
    t_ = (torch.rand(n, 2) - .5) * (4 / 14)
    th = torch.stack([torch.stack([torch.cos(ang) / sc, -torch.sin(ang) / sc], 1), torch.stack([torch.sin(ang) / sc, torch.cos(ang) / sc], 1)], 1)
    sl, f, w = (torch.rand(n) - .5) * .5, .8 + .2 * torch.rand(n), torch.rand(n) < .5
    sx, sy, z = torch.where(w, f, 1.), torch.where(w, 1., f), torch.zeros(n)
    m = torch.stack([torch.stack([1 / sx, sl / sx], 1), torch.stack([z, 1 / sy], 1)], 1)
    g = F.affine_grid(torch.cat([m @ th, t_[..., None]], 2), x.shape, align_corners=False)
    g = g + (wobble_field(n, 1.0) * (.7 * torch.rand(n))[:, None, None, None]).permute(0, 2, 3, 1) / 14
    x = F.grid_sample(x, g, align_corners=False)
    r = torch.stack([1.2 * (torch.rand(n) < .3), 1.2 * (torch.rand(n) < .5)], 1).float()
    r[r[:, 0] == 0] = -1; r[r == 0] = -1                      # radius -1 = no gap
    x = x * (1 - blobs(ink_points(x, 2), r))
    lo, hi = PEAKS
    return x * ((lo + (hi - lo) * torch.rand(n)) / x.amax((1, 2, 3)).clamp(min=.05))[:, None, None, None]

def traingrid():
    x = torch.from_numpy(np.load(os.path.join(D, "x_train.npy"), mmap_mode="c")[:16].copy()); torch.manual_seed(SEED)
    sk = skeleton(x)
    red = lambda w: pixels(redraw(sk, x, w)).float() / 255
    b = lambda: torch.stack([(x if torch.rand(1) < .5 else red(TRAIN_W[int(torch.randint(0, 4, (1,)))]))[i] for i in range(16)])
    rows = [("clean", x)] + [("width %.1f" % w, red(w)) for w in TRAIN_W] + [("now", C["augment"](x))] + [("messy %d" % i, messy_augment(b())) for i in range(1, 5)]
    im, *_, path = picture(os.path.join(OUT, "step3_train_grid.png"), rows, 16, "Training images: clean, redrawn widths, the current augmentation ('now'), and four random draws of the messy augmentation")
    im.save(path, optimize=True); say("grid: " + path)

def train_messy(run, seed):
    os.environ["EXP_TAG"] = "M_"
    E["verify"](RUNS[run][0])
    x, y, xv, yv = E["load"]()
    E["augment"] = messy_augment                               # epoch() looks it up at every batch
    say("=== messy run %s seed %d: %s, %d + %d epochs  %s ===" % ((run, seed) + RUNS[run] + (time.strftime("%Y-%m-%d %H:%M:%S"),)))
    d_ = E["phase"](run, seed, "dense", Messy(x), y, xv, yv)
    E["phase"](run, seed, "s24", Messy(x), y, xv, yv, start=d_)
    for n in ("dense", "s24"):
        E["show"]("M_" + run, seed, n, E["evaluate"](run, seed, n, [x, y, xv, yv]))
    say("=== messy run %s seed %d finished %s ===" % (run, seed, time.strftime("%H:%M:%S")))

# ---------------------------------------------------------------- evaluation on clean + stress sets
SETS = ["clean"] + list(STRESS)
def setx(name):
    if name == "clean":
        return pixels(val("x"))
    return torch.from_numpy(np.load(os.path.join(D3, "val_%s.npy" % name.replace(" ", "_")))).long()

def current(key):
    js = open(os.path.join("dashboard", "data", "model.js"), encoding="utf-8").read()
    r = json.loads(js[js.index("{"):js.rindex("}") + 1])
    scale, r = r["score_scale"][key], r[key]
    n = object.__new__(C["IntNet"])                            # = the current checkpoints (mistakes.log:8-9)
    n.w1, n.w2, n.w3 = (torch.tensor(r[l]["w"]).reshape(s) for l, s in (("conv1", (8, 1, 3, 3)), ("conv2", (16, 8, 3, 3)), ("fc", (20, 400))))
    n.B1, n.B2, n.B3 = (torch.tensor(r[l]["B"]) for l in ("conv1", "conv2", "fc"))
    n.M1, n.S1, n.M2, n.S2 = r["conv1"]["M"], r["conv1"]["S"], r["conv2"]["M"], r["conv2"]["S"]
    return (lambda p: n.scores(n.fc_input_pix(p))), scale

_X = {}
def scores_of(tag, run, seed, name, cal=[]):
    """{set: (prediction, gap in logit units)} on all sets; cached with the hash of the model and of the sets"""
    src = os.path.join("dashboard", "data", "model.js") if tag == "current" else os.path.join(D, "%s%s_s%d_%s_last.pt" % (tag, run, seed, name))
    if not os.path.exists(src):
        return None
    key = hashlib.sha256(open(src, "rb").read()).hexdigest()
    cache = os.path.join(D3, "eval_%s%s_s%d_%s.pt" % (tag, run, seed, name))
    if os.path.exists(cache):
        s = torch.load(cache, weights_only=False)
        if s["key"] == key:
            return s["r"]
    if tag == "current":
        f, scale = current(name)
    else:
        st = torch.load(src, weights_only=False)
        if len(st["hist"]) < RUNS[run][1 if name == "dense" else 2]:
            return None
        if not cal:
            cal.append(torch.from_numpy(np.load(os.path.join(D, "x_train.npy"), mmap_mode="c")[:2000].copy()))
        m = E["ARCH"][RUNS[run][0]][0](); m.load_state_dict(st["model"])
        di = E["DeepInt"](m, RUNS[run][0], cal[0]); f, scale = di.scores, di.scale
    r = {}
    for s in SETS:
        if s not in _X:
            _X[s] = setx(s)
        sc = torch.cat([f(_X[s][i:i + 1000]) for i in range(0, len(_X[s]), 1000)])
        top = sc.topk(2, 1).values
        r[s] = (sc.argmax(1), (top[:, 0] - top[:, 1]).double() * scale)
    torch.save({"key": key, "r": r}, cache)
    return r

def evals():
    yv = val("y"); acc, clk, kind = {}, {}, {}
    nets = [("current", "", (0,))] + [(t, r, (0, 1, 2)) for t in ("", "M_") for r in RUNS]
    for tag, run, seeds in nets:
        for name in ("dense", "s24"):
            rs = [scores_of(tag, run, s, name) for s in seeds]
            if any(r is None for r in rs):
                continue
            k = (tag + run, name)
            acc[k] = {s: [pct(r[s][0] == yv) for r in rs] for s in SETS}
            clk[k] = {s: [int(((yv == 19) & (r[s][0] == 15)).sum()) for r in rs] for s in SETS}
            kind[k] = {s: [(pct(r[s][0][yv >= 10] < 10), pct(r[s][0][yv < 10] >= 10)) for r in rs] for s in SETS}
            acc[k]["stress mean"] = [sum(acc[k][s][i] for s in RULE_SETS) / len(RULE_SETS) for i in range(len(seeds))]
    say("Integer-only accuracy in %, 20,000 validation images per set; mean [min, max] over the seeds. No test images.")
    say("'stress mean' = average of " + ", ".join(RULE_SETS) + " (thick 2.9 and bright+ are reported but left out)")
    mean = lambda a: sum(a) / len(a)
    for k, v in acc.items():
        say("\n%s %s" % k)
        c = mean(v["clean"])
        for s in ["clean", "stress mean"] + sorted(STRESS, key=lambda s: mean(v[s])):
            extra = "" if s == "stress mean" else "   smiley -> clock %4.0f | doodle called digit %5.2f%%, digit called doodle %5.2f%%" % (
                mean(clk[k][s]), mean([a[0] for a in kind[k][s]]), mean([a[1] for a in kind[k][s]]))
            say("  %-12s %.2f [%.2f, %.2f]   drop %+.2f%s" % (s, mean(v[s]), min(v[s]), max(v[s]), mean(v[s]) - c, extra))
    for k in acc:
        if k[0].startswith("M_"):
            b = (k[0][2:], k[1]); d_ = lambda s: mean(acc[k][s]) - mean(acc[b][s])
            say("\n%s vs %s, %s: clean %+.2f, stress mean %+.2f | %s" % (k[0], b[0], k[1], d_("clean"), d_("stress mean"), "  ".join("%s %+.2f" % (s, d_(s)) for s in STRESS)))
            if k[1] == "s24":
                say("RULE messy training, %s: stress mean %+.3f (limit +2.0), clean %+.3f (limit -0.3) -> %s"
                    % (b[0], d_("stress mean"), d_("clean"), "ADOPT" if d_("stress mean") >= 2 - 1e-9 and d_("clean") >= -.3 - 1e-9 else "DO NOT ADOPT"))

# ---------------------------------------------------------------- step 7: "not sure"
LIMITS = (0.5, 1.0, 1.5, 2.0, 3.0)
def unsure(run, tag):
    yv = val("y"); rs = [scores_of(tag, run, s, "s24") for s in (0, 1, 2)]
    say("2:4 model %s%s, mean of seeds 0 1 2: answers with a score gap below the limit become 'not sure' (gap in logit units)" % (tag, run))
    curve = {}
    for lab, group in (("clean", ["clean"]), ("stress", RULE_SETS)):
        ok = torch.cat([r[s][0] == yv for r in rs for s in group]); gap = torch.cat([r[s][1] for r in rs for s in group])
        f = 1 / (3 * len(group))                               # figures per 20,000 images
        w, c = float((~ok).sum()) * f, float(ok.sum()) * f
        say("\n%s (%s): per 20,000 images %.0f right, %.0f wrong = %.2f%%" % (lab, ", ".join(group), c, w, pct(ok)))
        pts = []
        for l in LIMITS:
            cw, rr = float((~ok & (gap < l)).sum()) * f, float((ok & (gap < l)).sum()) * f
            pts.append((100 * rr / c, 100 * cw / w))
            say("  limit %.1f: mistakes caught %5.0f = %4.1f%% | right answers rejected %5.0f = %4.1f%% | 'not sure' in total %4.1f%% | accuracy of the answers given %.2f%%"
                % (l, cw, pts[-1][1], rr, pts[-1][0], (cw + rr) / 200, 100 * (c - rr) / (c - rr + w - cw)))
        g = torch.linspace(0, 6, 121)
        curve[lab] = (pts, [(100 * float((ok & (gap < l)).sum()) * f / c, 100 * float((~ok & (gap < l)).sum()) * f / w) for l in g])
    import matplotlib; matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    plt.rcParams.update({"text.color": "#191919", "axes.labelcolor": "#666666", "xtick.color": "#666666", "ytick.color": "#666666", "axes.edgecolor": "#e6e6e6",
                         "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True, "grid.color": "#e6e6e6", "axes.axisbelow": True})
    fig, ax = plt.subplots(figsize=(7.2, 4.6), layout="constrained")
    for (lab, (p, c)), col in zip(curve.items(), ("#257de0", "#f47230")):
        ax.plot(*zip(*c), color=col, lw=2, label={"clean": "clean validation", "stress": "stress sets"}[lab]); ax.plot(*zip(*p), "o", ms=8, color=col, mec="white", mew=1.5)
        for l, q in zip(LIMITS, p):
            ax.annotate("%.1f" % l, q, xytext=(7, -11), textcoords="offset points", fontsize=9)
    ax.set_xlabel("right answers wrongly rejected (%)"); ax.set_ylabel("mistakes caught (%)"); ax.legend(frameon=False, loc="lower right")
    ax.set_xlim(0, max(q[0] for p, _ in curve.values() for q in p) * 1.12); ax.set_ylim(0, 100)
    ax.set_title("'Not sure' limit on the score gap (dots: limits 0.5 to 3.0)", loc="left", fontsize=11)
    fig.savefig(os.path.join(OUT, "step3_unsure.png"), dpi=130)

# ---------------------------------------------------------------- commands
cmd = ARGS[0]
if cmd == "pen":
    pen()
elif cmd == "brightness":
    brightness()
elif cmd == "sets":
    sets()
elif cmd == "widths":
    widths()
elif cmd == "traingrid":
    traingrid()
elif cmd == "run":
    train_messy(ARGS[1], int(ARGS[2]))
elif cmd == "eval":
    evals()
elif cmd == "unsure":
    unsure(ARGS[1], ARGS[2] + "_" if len(ARGS) > 2 else "")
else:
    sys.exit("unknown command " + cmd)
