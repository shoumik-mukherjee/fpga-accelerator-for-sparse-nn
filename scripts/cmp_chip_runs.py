# Compares the inputs of two energy runs. Usage: python scripts/cmp_chip_runs.py <run folder A> <run folder B>
#  SDF : delays per cell instance (the order of the lines inside a cell does not matter)
#  SAIF: every file of both 20-image runs, all lines but the date
import sys, glob, os, re
a, b = sys.argv[1:3]
def cells(f):
    d = {}
    for c in re.split(r"(?=\(CELL\b)", open(f).read())[1:]:
        k = re.search(r"\(INSTANCE\s*([^\n]*)\)", c).group(1)
        assert k not in d, "instance twice: " + k
        d[k] = sorted(re.sub(r"\s+", " ", l).strip() for l in c.splitlines() if l.strip(" )\r"))
    return d
for m in "12":
    x, y = (cells(f"{r}/m{m}_timesim.sdf") for r in (a, b))
    assert x and x.keys() == y.keys(), "other cells"
    print(f"m{m}_timesim.sdf: {len(x)} cell entries in both, entries with other delays: {sum(x[k] != y[k] for k in x)}")
fa = sorted(glob.glob(f"{a}/sim_m[12]_sdf/*.saif")); n = 0
assert fa and len(fa) == len(glob.glob(f"{b}/sim_m[12]_sdf/*.saif")), "number of SAIF files"
for f in fa:
    g = os.path.join(b, os.path.relpath(f, a))
    p, q = ([l for l in open(z) if "(DATE" not in l] for z in (f, g))
    n += p != q
print(f"SAIF files compared: {len(fa)} pairs, different apart from the date: {n}")
