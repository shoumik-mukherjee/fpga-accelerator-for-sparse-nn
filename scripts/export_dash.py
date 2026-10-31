#!/usr/bin/env python3
# scripts/export_dash.py -- copy the measured Vivado results into the dashboard.
#
# Reads the logs and reports the flow already wrote, and writes dashboard/data/hw.js
# (window.GK_HW) for the Hardware page. Nothing is re-run or re-computed by Vivado here;
# every number on the page is parsed from these files, so the page and the GUI always agree.
#
# Usage (project root):  python scripts/export_dash.py
#   optional:            python scripts/export_dash.py --power vivado_nn24/power_cnn.log --signoff vivado_nn24/signoff.log
#
# Inputs (first file found is used; a missing file only drops its section):
#   power   : vivado_nn24/power_cnn_v1.log, vivado_nn24/power_cnn.log    (power_nn24.tcl -tclargs cnn)
#   signoff : vivado_nn24/signoff_v1.log,  vivado_nn24/signoff.log       (signoff_nn24.tcl)
#   board   : board/out/timing.rpt, board/out/util.rpt                   (board/build_board.tcl)
import argparse, datetime, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Accuracy is measured in Python (python/cnn_24.py), not in Vivado; copied here from its output.
ACCURACY = {
    "source": "python/cnn_24.py, INT8 integer model (IntNet) on the held-out test set",
    "mnist": {"dense": 97.58, "s24": 97.83},
    "mix20": {"dense": 94.64, "s24": 94.45, "kind": 99.59},
}


def first(paths):
    for p in paths:
        q = os.path.join(ROOT, p)
        if os.path.isfile(q):
            return q
    return None


def read(p):
    with open(p, "r", errors="replace") as f:
        return f.read()


def rel(p):
    return os.path.relpath(p, ROOT).replace("\\", "/")


def table_after(text, title):
    """Rows 'name | v1 v2 ...' of the first table whose title line contains `title` (skips '#' echo lines)."""
    lines = [l for l in text.splitlines() if not l.lstrip().startswith("#")]
    for i, l in enumerate(lines):
        if title in l:
            head, rows = None, []
            for l2 in lines[i + 1:i + 40]:
                if l2.startswith("===") and rows:
                    break
                if "|" not in l2:
                    continue
                left, right = [s.strip() for s in l2.split("|", 1)]
                cells = right.replace("|", " ").split()
                if head is None and not re.match(r"^-?[\d.]+%?$", cells[0] if cells else ""):
                    head = cells
                    continue
                rows.append((left, cells))
            return head, rows
    return None, []


def num(s):
    return float(s.rstrip("%"))


def parse_power(p):
    t = read(p)
    out = {"file": rel(p)}
    # 1. dynamic power, 2. energy per job
    for key, title in (("power_mw", "1. Dynamic power"), ("energy_nj", "2. Energy per job")):
        head, rows = table_after(t, title)
        if not head:
            continue
        variants = [h for h in head if not h.startswith("d_")]
        imgs = {}
        cyc = None
        for name, cells in rows:
            if name == "cyc":
                cyc = dict(zip(variants, [int(c) for c in cells]))
            elif name.startswith("img"):
                imgs[name] = dict(zip(variants, [num(c) for c in cells[:len(variants)]]))
        out[key] = {"variants": variants, "images": imgs}
        if cyc:
            out["cycles"] = cyc
    # 3. breakdown
    head, rows = table_after(t, "3. Dynamic breakdown")
    if head:
        out["breakdown_mw"] = {name: dict(zip(head, [num(c) for c in cells])) for name, cells in rows}
    # 4. area
    head, rows = table_after(t, "4. Area")
    if rows:
        area = {}
        for name, cells in rows:
            # LUT d_LUT FF d_FF DSP BRAMtile WNS
            if len(cells) >= 7:
                area[name] = {"lut": int(cells[0]), "ff": int(cells[2]), "dsp": int(cells[4]),
                              "bram": num(cells[5]), "wns": num(cells[6])}
        out["area"] = area
    m = re.search(r"mW @ ([\d.]+) MHz", t)
    out["clock_mhz"] = float(m.group(1)) if m else 100.0
    return out


def parse_signoff(p):
    t = read(p)
    out = {"file": rel(p), "images": {}}
    for l in t.splitlines():
        if l.lstrip().startswith("#"):
            continue
        m = re.match(r"\s*(img\d+)\s*\|\s*([\d.]+)\s+([\d.]+)\s+[-+\d.]+%\s*\|\s*([\d.]+)\s+([\d.]+)\s+([-+\d.]+)%", l)
        if m:
            out["images"][m.group(1)] = {"fbase_mw": float(m.group(2)), "s24_mw": float(m.group(3)),
                                         "fbase_nj": float(m.group(4)), "s24_nj": float(m.group(5)),
                                         "d_energy": float(m.group(6))}
    m = re.search(r"^\s*mean energy saving s24base vs fbase \(with glitches\):\s*([-+\d.]+)%", t, re.M)
    if m:
        out["mean_saving"] = float(m.group(1))
    out["sdf_matched"] = sorted(set(re.findall(r"sdf img\d+: matched (\d+)%", t)))
    return out


def parse_timing(p):
    t = read(p)
    out = {"file": rel(p)}
    m = re.search(r"WNS\(ns\).*?\n\s*-+.*?\n\s*([-\d.]+)\s+([-\d.]+)\s+(\d+)\s+(\d+)\s+([-\d.]+)\s+([-\d.]+)", t)
    if m:
        out.update(wns=float(m.group(1)), tns=float(m.group(2)), failing=int(m.group(3)),
                   endpoints=int(m.group(4)), whs=float(m.group(5)), ths=float(m.group(6)))
    m = re.search(r"^(\w+)\s+\{[\d. ]+\}\s+([\d.]+)\s+([\d.]+)", t, re.M)
    if m:
        out.update(clock=m.group(1), period_ns=float(m.group(2)), freq_mhz=float(m.group(3)))
    return out


def parse_util(p):
    t = read(p)
    out = {"file": rel(p)}
    for key, label in (("lut", "Slice LUTs"), ("ff", "Slice Registers"), ("bram", "Block RAM Tile"), ("dsp", "DSPs")):
        m = re.search(r"\|\s*" + re.escape(label) + r"\*?\s*\|\s*([\d.]+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.<]+)", t)
        if m:
            out[key] = {"used": float(m.group(1)), "avail": int(m.group(2)), "pct": m.group(3)}
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--power"); ap.add_argument("--signoff")
    ap.add_argument("--timing"); ap.add_argument("--util")
    ap.add_argument("--out", default=os.path.join(ROOT, "dashboard", "data", "hw.js"))
    a = ap.parse_args()

    src = {
        "power":   a.power   or first(["vivado_nn24/power_cnn_v1.log", "vivado_nn24/power_cnn.log"]),
        "signoff": a.signoff or first(["vivado_nn24/signoff_v1.log", "vivado_nn24/signoff.log"]),
        "timing":  a.timing  or first(["board/out/timing.rpt"]),
        "util":    a.util    or first(["board/out/util.rpt"]),
    }
    hw = {"generated": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"), "device": "xc7a35tcpg236-1 (Basys-3)",
          "accuracy": ACCURACY}
    parsers = {"power": parse_power, "signoff": parse_signoff, "timing": parse_timing, "util": parse_util}
    for k, p in src.items():
        if not p or not os.path.isfile(p):
            print("  %-8s missing  (section left out)" % k)
            continue
        try:
            hw[k if k not in ("timing", "util") else "board_" + k] = parsers[k](p)
            print("  %-8s %s" % (k, rel(p)))
        except Exception as e:                                    # a malformed file must not stop the others
            print("  %-8s could not parse %s: %s" % (k, rel(p), e))

    # sanity checks: the page must never show a number the logs do not support
    pw = hw.get("power", {})
    if "energy_nj" in pw and not pw["energy_nj"]["images"]:
        print("  warning: energy table found but no image rows")
    so = hw.get("signoff", {})
    if so and "mean_saving" not in so:
        print("  warning: sign-off log has no 'mean energy saving' line (did Step 6 finish?)")

    os.makedirs(os.path.dirname(a.out), exist_ok=True)
    with open(a.out, "w", newline="\n") as f:
        f.write("// generated by scripts/export_dash.py on %s -- do not edit by hand\n" % hw["generated"])
        f.write("window.GK_HW = %s;\n" % json.dumps(hw, separators=(",", ":")))
    print("wrote %s" % rel(a.out))
    if so.get("mean_saving") is not None:
        print("  energy per inference, 2:4 vs dense (sign-off, with glitches): %+.1f%%" % so["mean_saving"])
    if "area" in pw and "s24base" in pw["area"] and "fbase" in pw["area"]:
        f0, s = pw["area"]["fbase"]["lut"], pw["area"]["s24base"]["lut"]
        print("  LUT, 2:4 vs dense: %d -> %d (%+.1f%%)" % (f0, s, 100.0 * (s - f0) / f0))
    bt = hw.get("board_timing", {})
    if "wns" in bt:
        print("  board bitstream: WNS %+.3f ns, WHS %+.3f ns at %.0f MHz" % (bt["wns"], bt["whs"], bt.get("freq_mhz", 100)))


if __name__ == "__main__":
    main()
