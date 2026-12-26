#!/usr/bin/env python3
"""
scripts/compare_activity.py -- proof that the activity files (SAIF) of the gated rerun are new, and how much they differ.

Usage: python -I scripts/compare_activity.py --old build/power_phase4 --new build/power_phase4_gated --mode N
For the 60 SAIFs of the simulation with cell delays and the 6 zero-delay ones: date, SHA-256 of the content (first 12 digits),
toggles (sum of TC over the nets of dut without NLW_*_UNCONNECTED) and nets with another toggle count, old against new.
The content hash leaves out what differs without any new activity: the DATE line, the parameter list in the name of the top
instance, and the renamed instance names (original names are put back first).
"above_zero" = toggles minus the zero-delay toggles of image 0 in the same layer (only for image 0).
FAIL if a content hash of a simulation with cell delays is equal, a new date is not later than the old one, the net names
differ, or a file is missing. Zero-delay content is expected to be equal (same netlist, same simulation) and only reported.
"""
import argparse
import hashlib
import os
import re
import sys
from collections import defaultdict
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sdf_flat_names  # noqa: E402

LAYERS = ("conv1", "conv2", "fc")
NET = re.compile(r"^[ \t]*\((\S+)(?: (\\\[\d+\\\]))?\s+\(T0 \d+\) \(T1 \d+\) \(TX \d+\) \(TZ \d+\) \(TB \d+\) \(TC (\d+)\)", re.M)


def load(path):
    """(date, hash, {net: TC} in dut, {all names, also in the sub-modules})"""
    with open(path, "rb") as fh:
        data = fh.read()
    text = sdf_flat_names.restored(data.decode("latin-1"))[0]
    date = datetime.strptime(re.search(r'\(DATE "([^"]+)"\)', text).group(1), "%a %b %d %H:%M:%S %Y")
    parts = re.split(r"\(INSTANCE\s+", text)
    if len(parts) < 3 or parts[2].split("\n", 1)[0].strip() != "dut":
        raise ValueError(path + ": no dut instance")
    nets, names, count = {}, set(), 0
    for i, part in enumerate(parts[2:]):
        head = part.split("\n", 1)[0].strip()
        for m in NET.finditer(part):
            count += 1
            name = m.group(1) + (m.group(2) or "")
            names.add(head + " " + name)
            if i == 0 and not re.search(r"NLW_.*_UNCONNECTED", name):
                nets[name] = int(m.group(3))
    if count == 0 or count != text.count("(T0 "):
        raise ValueError(path + ": not all nets understood")
    body, n = re.subn(r'(?m)^[ \t]*\(DATE "[^"]*"\)[ \t]*\r?\n', "", text)
    body, k = re.subn(r"(\(INSTANCE\s+tb_stagec_power)[^\r\n]*", r"\1", body)
    if n != 1 or k != 1:
        raise ValueError(path + ": DATE line or top instance not understood")
    body = body.replace("\r\n", "\n")
    return date, hashlib.sha256(body.encode("latin-1")).hexdigest()[:12], nets, names


def pct(new, old):
    return "%+.2f%%" % (100.0 * (new - old) / old) if old else "-"


def main():
    ap = argparse.ArgumentParser(description="Old against new SAIF files")
    ap.add_argument("--old", required=True)
    ap.add_argument("--new", required=True)
    ap.add_argument("--mode", type=int, choices=(1, 2), required=True)
    ap.add_argument("--nimg", type=int, default=20)
    args = ap.parse_args()
    runs = [("zd10", 0, L) for L in LAYERS] + [("zd05", 0, L) for L in LAYERS]
    runs += [("sdf", k, L) for k in range(args.nimg) for L in LAYERS]
    fails, zero, total = [], {}, defaultdict(lambda: [0, 0, 0])
    same_names = zero_equal = 0
    print("Activity MODE %d, old %s, new %s (SIMULATION)" % (args.mode, args.old, args.new))
    print("%-17s %-19s %-19s %-12s %-12s %11s %11s %8s %7s  %s" % (
        "window", "date old", "date new", "hash old", "hash new", "toggles old", "new", "change", "nets", "above_zero old / new"))
    for run, k, layer in runs:
        tag = "%s img%d_%s" % (run, k, layer)
        rel = os.path.join("sim_m%d_%s" % (args.mode, run), "img%d_%s.saif" % (k, layer))
        try:
            od, oh, on, oa = load(os.path.join(args.old, rel))
            nd, nh, nn, na = load(os.path.join(args.new, rel))
        except Exception as e:
            fails.append("%s: %s: %s" % (tag, type(e).__name__, e))
            continue
        if run != "sdf":
            zero_equal += oh == nh
        elif oh == nh:
            fails.append(tag + ": same content")
        if nd <= od:
            fails.append(tag + ": the new date is not later")
        if oa == na:
            same_names += 1
        else:
            d = sorted(oa ^ na)
            fails.append("%s: %d net names differ, first %s" % (tag, len(d), d[0]))
        to, tn = sum(on.values()), sum(nn.values())
        changed = sum(on.get(x) != nn.get(x) for x in set(on) | set(nn))
        above = ""
        if run == "zd10":
            zero[layer] = (to, tn)
        elif run == "sdf":
            for i, x in enumerate((to, tn, changed)):
                total[layer][i] += x
            if k == 0 and layer in zero:
                above = "%+d / %+d" % (to - zero[layer][0], tn - zero[layer][1])
        print("%-17s %-19s %-19s %-12s %-12s %11d %11d %8s %7d  %s" % (tag, od, nd, oh, nh, to, tn, pct(tn, to), changed, above))
    print("Totals of the %d images, simulation with cell delays:" % args.nimg)
    rows = [(L, total[L]) for L in LAYERS] + [("all", [sum(total[L][i] for L in LAYERS) for i in range(3)])]
    for layer, (to, tn, changed) in rows:
        print("   %-6s toggles old %12d   new %12d   %8s   nets changed per window (mean) %.0f" % (
            layer, to, tn, pct(tn, to), changed / float(args.nimg * (3 if layer == "all" else 1))))
    print("Net name sets equal in %d of %d windows" % (same_names, len(runs)))
    print("Zero-delay windows with equal content: %d of %d (equal is expected)" % (zero_equal, 2 * len(LAYERS)))
    for f in fails[:20]:
        print("   ** " + f)
    print("ACTIVITY: FAIL %d problems" % len(fails) if fails
          else "ACTIVITY: PASS %d windows, content of all %d windows with cell delays differs, all new dates are later, same net names"
          % (len(runs), len(runs) - 2 * len(LAYERS)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
