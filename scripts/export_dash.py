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
#   board   : board/out/timing.rpt, board/out/util.rpt                   (board/build_board.tcl, Stage B board)
#   stagec  : results/evidence/stagec_step* (whole CNN: bit-exactness, latency, board design, per-layer energy);
#             each value is stored with its file:line ("src")
import argparse, datetime, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Accuracy is measured in Python (python/cnn_24.py), not in Vivado; copied here from its output.
ACCURACY = {
    "source": "python/cnn_24.py, INT8 integer model (IntNet) on the held-out test set",
    "mnist": {"dense": 97.58, "s24": 97.83},
    "mix20": {"dense": 94.64, "s24": 94.45, "kind": 99.59},
    "src": {"mnist": "results/evidence/mnist_eval.log:10", "mix20": "results/evidence/mix20_eval.log:10",
            "kind": "results/evidence/mix20_eval.log:13"},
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


# ---------------------------------------------------------------- Stage C: the whole CNN on the FPGA design
# Every value below is parsed from results/evidence (committed copies of the Stage C logs) and carries the
# file:line it came from. Two percentages are computed here from those values (labelled "computed" on the page).
EV = "results/evidence"


def grab(paths, pattern):
    """First non-echo line matching `pattern` in the first file of `paths` that has one -> (match, 'file:line')."""
    rx = re.compile(pattern)
    for p in paths:
        q = os.path.join(ROOT, p)
        if not os.path.isfile(q):
            continue
        for i, l in enumerate(read(q).splitlines(), 1):
            if l.lstrip().startswith("#"):
                continue
            m = rx.search(l)
            if m:
                return m, "%s:%d" % (rel(q), i)
    raise ValueError("no line matching %r in %s" % (pattern, ", ".join(paths)))


def parse_stagec():
    sc = {"layers": ["conv1", "pool", "conv2", "pool", "fc"], "clock_ns": 10.0}
    # 1. whole CNN, both models, bit-exact vs the Python model (RTL simulation of the full Stage C top)
    m, s = grab([EV + "/stagec_step5b_sim.log"], r"TOP_RESULT: images=(\d+) scores=(\d+) preds=(\d+) errs=(\d+) (PASS|FAIL)")
    m2, s2 = grab([EV + "/stagec_step5b_sim.log"], r"TOP_SCORES:.*correct vs label: dense (\d+)/(\d+) 2:4 (\d+)/(\d+)")
    sc["bitexact"] = {"images": int(m.group(1)), "scores": int(m.group(2)), "preds": int(m.group(3)),
                      "errs": int(m.group(4)), "pass": m.group(5) == "PASS", "src": s,
                      "correct": {"dense": int(m2.group(1)), "s24": int(m2.group(3)), "of": int(m2.group(2))}, "src_correct": s2}
    # 2. latency, one model alone (SIMULATION: cycle where the last layer is done; 10 ns clock), from the step-6p
    #    summary line "layer windows (cycles, c1 c2 fc done): MODE=1: ... | MODE=2: ..."
    lat = {}
    for mode, key in ((1, "dense"), (2, "s24")):
        m, s = grab([EV + "/stagec_step6p_summary.log"],
                    r"layer windows \(cycles, c1 c2 fc done\):.*MODE=%d: (\d+) (\d+) (\d+) (\d+)" % mode)
        cyc = int(m.group(4))
        lat[key] = {"cycles": cyc, "ms": cyc * sc["clock_ns"] * 1e-6, "src": s}
    sc["latency"] = lat
    m, s = grab([EV + "/stagec_step5a_sim.log"], r"CR_CYCLES.*conv2_dense=(\d+) conv2_s24=(\d+)")
    sc["conv2_cycles"] = {"dense": int(m.group(1)), "s24": int(m.group(2)), "src": s}
    m, s = grab([EV + "/stagec_step2_sim.log"], r"STAGEC_CORES_CYCLES.*conv2_dense=(\d+) conv2_s24=(\d+)")
    sc["job_cycles"] = {"dense": int(m.group(1)), "s24": int(m.group(2)), "src": s}
    # 3. board design (both cores + whole-CNN control, UART, display), routed at 100 MHz
    u = EV + "/stagec_step6_util.rpt"
    b = {}
    for key, label in (("lut", "Slice LUTs"), ("ff", "Slice Registers"), ("bram", "Block RAM Tile"), ("dsp", "DSPs")):
        m, s = grab([u], r"^\|\s*" + re.escape(label) + r"\s*\|\s*([\d.]+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)")
        b[key] = {"used": float(m.group(1)), "avail": int(m.group(2)), "pct": m.group(3), "src": s}
    m, s = grab([EV + "/stagec_step6_timing.rpt"], r"^\s*([-\d.]+)\s+([-\d.]+)\s+(\d+)\s+(\d+)\s+([-\d.]+)\s+([-\d.]+)\s+(\d+)\s+(\d+)")
    b["wns"], b["whs"], b["failing"], b["endpoints"], b["timing_src"] = float(m.group(1)), float(m.group(5)), int(m.group(3)), int(m.group(4)), s
    sc["board"] = b
    # 4. dynamic energy per layer (SDF timing simulation, glitches included, mean over 20 images)
    sm = EV + "/stagec_step6p_summary.log"
    layers = []
    for L in ("conv1", "conv2", "fc"):
        row = {"name": L}
        for mode, key in ((1, "dense"), (2, "s24")):
            m, s = grab([sm], r"MODE=%d %s\s+P\s+([\d.]+) mW\s+x\s+(\d+) cycles\s+->\s+E\s+([\d.]+) nJ" % (mode, L))
            m2, s2 = grab([sm], r"^\s*MODE=%d %s\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s*$" % (mode, L))
            row[key] = {"p_mw": float(m.group(1)), "cycles": int(m.group(2)), "nj": float(m.group(3)), "src": s,
                        "clocks_mw": float(m2.group(2)), "clocks_src": s2}
        m, s = grab([sm], r"^\s*%s\s+dense\s+([\d.]+)\s+2:4\s+([\d.]+)\s+([-+\d.]+)%%" % L)
        row["d_pct"], row["table_src"] = float(m.group(3)), s
        layers.append(row)
    m, s = grab([sm], r"TOTAL\s+dense\s+([\d.]+)\s+2:4\s+([\d.]+)\s+([-+\d.]+)%")
    en = {"layers": layers, "total": {"dense": float(m.group(1)), "s24": float(m.group(2)), "d_pct": float(m.group(3)), "src": s}}
    # static power from the Vivado power reports (img0 conv1 of each model; same value in every report of a model)
    st = {}
    for mode, key in ((1, "dense"), (2, "s24")):
        m, s = grab([EV + "/stagec_step6p_power_m%d/m%d_sdf_img0_conv1_power.rpt" % (mode, mode)], r"Device Static \(W\)\s*\|\s*([\d.]+)")
        st[key] = {"mw": 1000.0 * float(m.group(1)), "src": s}
    en["static"] = st
    # computed (from the values above): (a) equal clock power: give every 2:4 layer the dense design's clock-tree
    # power (the 2:4 build's clock tree draws less, which is a build difference, not sparsity); (b) total incl. static
    T = sc["clock_ns"] * 1e-3                                       # mW x cycles x ns = pJ; x1e-3 -> nJ
    e2_eq = sum((r["s24"]["p_mw"] + r["dense"]["clocks_mw"] - r["s24"]["clocks_mw"]) * r["s24"]["cycles"] * T for r in layers)
    e1, e2 = en["total"]["dense"], en["total"]["s24"]
    t1 = e1 + st["dense"]["mw"] * lat["dense"]["cycles"] * T
    t2 = e2 + st["s24"]["mw"] * lat["s24"]["cycles"] * T
    en["computed"] = {
        "equal_clock": {"s24_nj": e2_eq, "d_pct": 100.0 * (e2_eq - e1) / e1,
                        "how": "2:4 dynamic energy with each layer's clock power replaced by the dense design's (C4, img0), vs dense"},
        "with_static": {"dense_nj": t1, "s24_nj": t2, "d_pct": 100.0 * (t2 - t1) / t1,
                        "how": "dynamic energy + device static power x latency, 2:4 vs dense"},
        "raw_d_pct": 100.0 * (e2 - e1) / e1}
    en["clock_caveat"] = {"dense_mw": layers[0]["dense"]["clocks_mw"], "s24_mw": layers[0]["s24"]["clocks_mw"],
                          "src": layers[0]["dense"]["clocks_src"] + ", " + layers[0]["s24"]["clocks_src"]}
    sc["energy"] = en
    # Phase I/II result (FC layer only), kept as a separate line
    m, s = grab([EV + "/signoff.log", "vivado_nn24/signoff.log"], r"mean energy saving s24base vs fbase \(with glitches\):\s*([-+\d.]+)%")
    sc["fc_result"] = {"d_pct": float(m.group(1)), "src": s}
    # clock-adjusted energy (scripts/clock_adjusted_energy.py): the 2:4 build is charged the dense build's clock power
    # per layer (mean Clocks row over the 20 SDF images); the dashboard shows these, with the raw values beside them
    ca = EV + "/clock_adjusted_energy.md"
    adj = {"layers": {}}
    for L in ("conv1", "conv2", "fc"):
        m, s = grab([ca], r"^\|\s*%s\s*\|\s*[\d.]+\s*\|\s*[\d.]+\s*\|\s*([-+\d.]+)%%\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)\s*\|\s*\*\*([-+\d.]+)%%\*\*" % L)
        adj["layers"][L] = {"raw_pct": float(m.group(1)), "p_adj_mw": float(m.group(2)), "nj": float(m.group(3)),
                            "d_pct": float(m.group(4)), "src": s}
    m, s = grab([ca], r"^\|\s*total dynamic\s*\|.*\*\*([-+\d.]+)%\*\*")
    adj["total_dyn"] = {"d_pct": float(m.group(1)), "src": s}
    m, s = grab([ca], r"^\|\s*total incl\. static\s*\|.*\|\s*([-+\d.]+)%\s*\|.*\*\*([-+\d.]+)%\*\*")
    adj["with_static"] = {"raw_pct": float(m.group(1)), "d_pct": float(m.group(2)), "src": s}
    m, s = grab([ca], r"power x([\d.]+)")
    adj["power_x"], adj["power_src"] = float(m.group(1)), s
    m, s = grab([ca], r"^- time: .* x([\d.]+)")
    adj["time_x"], adj["time_src"] = float(m.group(1)), s
    m, s = grab([ca], r"^- energy: x([\d.]+)")
    adj["energy_x"], adj["energy_src"] = float(m.group(1)), s
    adj["how"] = "2:4 build charged the dense build's clock power per layer (scripts/clock_adjusted_energy.py)"
    en["adjusted"] = adj
    # cycles of the pruned layers (conv2 + fc) = latency - conv1 window (SIMULATION windows, step-6p summary)
    m, s = grab([sm], r"layer windows \(cycles, c1 c2 fc done\):.*MODE=1: (\d+) \d+ \d+ (\d+) \| MODE=2: (\d+) \d+ \d+ (\d+)")
    sc["pruned_cycles"] = {"dense": int(m.group(2)) - int(m.group(1)), "s24": int(m.group(4)) - int(m.group(3)),
                           "conv1": int(m.group(1)), "src": s, "how": "latency - conv1 window (conv1 is not pruned)"}
    sc["live_board"] = "The Demo page talks to the board over USB-UART: with the Stage C bitstream (v4) the whole CNN runs " \
                       "on the FPGA from the pixels; a Stage A/B bitstream (v3) runs only the fc layer."
    return sc


# ---------------------------------------------------------------- earlier test of the FC cores alone: clock-enable gating
def parse_gating():
    p = EV + "/power_cnn.log"
    lines = read(os.path.join(ROOT, p)).splitlines()
    start = next(i for i, l in enumerate(lines) if l.startswith("=== 2. Energy per job"))   # energy table, not the power one
    rows = []
    for k in range(5):
        rx = re.compile(r"^\s*img%d \|(\s+[\d.]+){5}\s+[-+\d.]+%%\s+([-+\d.]+)%%" % k)
        i = next(j for j in range(start, len(lines)) if rx.search(lines[j]))
        rows.append((float(rx.search(lines[i]).group(2)), "%s:%d" % (p, i + 1)))
    m, s = grab([p], r"^pgated\s*\|\s*\d+\s+([-+\d.]+)%")
    return {"energy_min_pct": min(r[0] for r in rows), "energy_max_pct": max(r[0] for r in rows),
            "energy_src": "%s-%s" % (rows[0][1], rows[-1][1].split(":")[-1]), "lut_pct": float(m.group(1)), "lut_src": s,
            "what": "pgated vs fbase energy per job (FC core alone, 5 test images); pgated vs pbase LUTs"}


# ---------------------------------------------------------------- Pipeline tab: facts for the animated flow
# "design" = a constant in the RTL (file:line); "measured" = from a simulation log or the bit-exact ROM the hardware
# matched; "computed" = arithmetic on those (the formula is stored in "how").
def mem_lines(p, a, n):
    """n hex values from 1-based line a of a $readmemh file -> (values, 'file:a-b')."""
    q = os.path.join(ROOT, p)
    ls = [l.strip() for l in read(q).splitlines()]
    return [int(x, 16) for x in ls[a - 1:a - 1 + n]], "%s:%d-%d" % (rel(q), a, a + n - 1)


def signed32(v):
    return v - (1 << 32) if v & 0x80000000 else v


def parse_pipeline(sc):
    top, st, pe, pg = "board/rtl/basys3_stagec.v", "rtl_nn/stagec_top.v", "rtl_nn/pe_array.v", "rtl_nn/patch_gen.v"
    pl = {}
    m, s = grab([top], r"classify\s*:\s*A5 02 <(\d+) pixels.*<chk>")
    npx = int(m.group(1))
    m2, s2 = grab([top], r"USB-UART (\d+) 8N1")
    baud = int(m2.group(1))
    nbytes = 1 + 1 + npx + 1                                          # A5, cmd 02, pixels, checksum
    pl["frame"] = {"marker": "A5", "cmd": "02", "pixels": npx, "bytes": nbytes, "src": s,
                   "baud": baud, "baud_src": s2, "bits_per_byte": 10,
                   "ms": 1000.0 * nbytes * 10 / baud, "how": "%d bytes x 10 bits (8N1) / %d baud" % (nbytes, baud)}
    m, s = grab([top], r"Stand-alone:\s+SW4\.\.0 stored image 0\.\.(\d+).*BTNC run")
    pl["select"] = {"nimg": int(m.group(1)) + 1, "src": s}
    m, s = grab([top], r"SW14 display: 0 class, 1 microseconds")
    pl["display_src"] = s
    m, s = grab([top], r"reg \[10:0\] us_d, us_s;.*cycles / (\d+)")
    pl["us_div"], pl["us_src"] = int(m.group(1)), s
    m, s = grab([pe], r"parameter N_PE\s*=\s*(\d+)")
    pl["lanes"] = {"n": int(m.group(1)), "src": s}
    m, s = grab([st], r"\.len\(ph == 2'd2 \? 8'd(\d+) : 8'd(\d+)\)")
    m2, s2 = grab([st], r"\.len\(8'd(\d+)\), \.rq_m")
    pl["beats"] = {"conv1": int(m.group(2)), "conv2_dense": int(m.group(1)), "src": s, "conv2_s24": int(m2.group(1)), "s24_src": s2}
    m, s = grab([pg], r"conv1 input q0: 1 x (\d+) x (\d+).*-> (\d+) x (\d+) output positions")
    m2, s2 = grab([pg], r"conv2 input q1: (\d+) x (\d+) x (\d+).*-> (\d+) x (\d+) output positions used")
    m3, s3 = grab([pg], r"Positions advance in 2x2-pool-window order")
    pl["patch"] = {"in": int(m.group(1)), "c1_out": int(m.group(3)), "c1_src": s,
                   "c1_ch": int(m2.group(1)), "pool1": int(m2.group(2)), "c2_used": int(m2.group(4)), "c2_src": s2, "order_src": s3}
    m, s = grab(["python/cnn_24.py"], r"self\.conv2 = nn\.Conv2d\((\d+), (\d+), 3\)")
    m2, s2 = grab(["python/cnn_24.py"], r"self\.fc = nn\.Linear\((\d+), NCLS\)")
    pl["net"] = {"c2_ch": int(m.group(2)), "src": s, "fc_in": int(m2.group(1)), "fc_src": s2}
    # stored image 0: pixels, its board-simulation result, and the 20 + 20 scores the hardware produced bit-exactly
    px, s = mem_lines("board/mem/sc_pix.mem", 1, npx)
    pl["image"] = {"k": 0, "pixels": px, "src": s}
    m, s = grab([EV + "/stagec_step6_sim.log"], r"img 0 label\s+(\d+) \| dense pred\s+(\d+) cycles (\d+) \| 2:4 pred\s+(\d+) cycles (\d+)")
    cd, cs = int(m.group(3)), int(m.group(5))
    pl["board_run"] = {"label": int(m.group(1)), "pred_d": int(m.group(2)), "pred_s": int(m.group(4)), "cyc_d": cd, "cyc_s": cs, "src": s,
                       "us_d": cd // pl["us_div"], "us_s": cs // pl["us_div"], "us_how": "floor(cycles / %d)" % pl["us_div"],
                       "extra": cd - sc["latency"]["dense"]["cycles"], "extra_s": cs - sc["latency"]["s24"]["cycles"]}
    m, s = grab(["board/mem/board_info.txt"], r"class names: (.*)$")
    pl["classes"] = {"names": [x.split("=", 1)[1] for x in m.group(1).split(", ")], "src": s}
    ncls = len(pl["classes"]["names"])                                # scores.mem: per image NCLS dense, then NCLS 2:4
    sd, s1 = mem_lines("board/mem/scores.mem", 1, ncls)
    ss, s2 = mem_lines("board/mem/scores.mem", ncls + 1, ncls)
    pl["scores"] = {"dense": [signed32(v) for v in sd], "s24": [signed32(v) for v in ss], "src_d": s1, "src_s": s2,
                    "check_src": sc["bitexact"]["src"]}
    return pl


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

    try:
        hw["gating"] = g = parse_gating()
        print("  gating   %+.1f..%+.1f%% energy, %+.1f%% LUTs (%s)" % (g["energy_min_pct"], g["energy_max_pct"], g["lut_pct"], g["energy_src"]))
    except Exception as e:
        print("  gating   could not parse: %s (section left out)" % e)
    try:
        hw["stagec"] = parse_stagec()
        print("  stagec   %s/stagec_step* (whole CNN)" % EV)
    except Exception as e:                                        # missing evidence only drops the Stage C section
        print("  stagec   could not parse: %s (section left out)" % e)
    if "stagec" in hw:
        try:
            hw["pipeline"] = parse_pipeline(hw["stagec"])
            p = hw["pipeline"]
            print("  pipeline frame %d B, %.1f ms @ %d baud; beats %d/%d; image 0 label %d -> dense %d, 2:4 %d; display %d / %d us"
                  % (p["frame"]["bytes"], p["frame"]["ms"], p["frame"]["baud"], p["beats"]["conv2_dense"], p["beats"]["conv2_s24"],
                     p["board_run"]["label"], p["board_run"]["pred_d"], p["board_run"]["pred_s"], p["board_run"]["us_d"], p["board_run"]["us_s"]))
        except Exception as e:
            print("  pipeline could not parse: %s (section left out)" % e)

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
    sc = hw.get("stagec")
    if sc:
        en, lat, b = sc["energy"], sc["latency"], sc["board"]
        print("  whole CNN bit-exact: %d images, %d scores + %d preds, errs=%d  (%s)"
              % (sc["bitexact"]["images"], sc["bitexact"]["scores"], sc["bitexact"]["preds"], sc["bitexact"]["errs"], sc["bitexact"]["src"]))
        print("  latency: dense %d cycles (%.3f ms), 2:4 %d cycles (%.3f ms)"
              % (lat["dense"]["cycles"], lat["dense"]["ms"], lat["s24"]["cycles"], lat["s24"]["ms"]))
        for r in en["layers"]:
            print("  energy %-5s dense %8.2f nJ  2:4 %8.2f nJ  %+.1f%%" % (r["name"], r["dense"]["nj"], r["s24"]["nj"], r["d_pct"]))
        print("  energy TOTAL dense %8.2f nJ  2:4 %8.2f nJ  %+.1f%% raw (%s)" % (en["total"]["dense"], en["total"]["s24"], en["total"]["d_pct"], en["total"]["src"]))
        print("  computed: equal clock power %+.1f%%, total incl. static (%.0f/%.0f mW) %+.1f%%"
              % (en["computed"]["equal_clock"]["d_pct"], en["static"]["dense"]["mw"], en["static"]["s24"]["mw"], en["computed"]["with_static"]["d_pct"]))
        print("  board design: %d LUTs, %d FFs, %d DSPs, %.1f BRAM, WNS %+.3f / WHS %+.3f ns"
              % (b["lut"]["used"], b["ff"]["used"], b["dsp"]["used"], b["bram"]["used"], b["wns"], b["whs"]))
    bt = hw.get("board_timing", {})
    if "wns" in bt:
        print("  board bitstream: WNS %+.3f ns, WHS %+.3f ns at %.0f MHz" % (bt["wns"], bt["whs"], bt.get("freq_mhz", 100)))


if __name__ == "__main__":
    main()
