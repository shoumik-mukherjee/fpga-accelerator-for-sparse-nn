#!/usr/bin/env python3
# scripts/export_dash.py -- copy the results of the phase5 design (EDGE Artix 7 board) into the dashboard.
#
# Reads the logs and reports the flow already wrote, and writes dashboard/data/hw.js (window.GK_HW).
# Nothing is re-run here. Every value is parsed from a file and carries its file:line ("src"); the few percentages and
# differences computed here say how. If a file or line is missing, nothing is written and the exit code is 1.
#
# Usage (project root):  python scripts/export_dash.py
#   optional:            --ev <folder with the simulation logs of the CNN>   default results/evidence/phase5
#                        --ev-board <folder of the EDGE board build>         default results/evidence/phase5_edge
#                        --mem <folder with the board ROM files>             default board/mem_phase5
#
# Inputs in --ev (SIMULATION, the CNN itself, the same RTL on both boards):
#   ov_top.log, ov_top_mode1.log, ov_top_mode2.log
# Inputs in --ev-board:
#   board_build_util.rpt, board_build_timing.rpt   VIVADO REPORTs of the routed EDGE build; required, and refused if they
#                                                  are not of design edge_phase5 on an xc7a50t (never the Basys 3 build)
#   edge_board.log, edge_board_uart.log            SIMULATION of the EDGE board top. While a log is missing, the one of the
#                                                  Basys 3 board top in --ev (board_exp.log, board_exp_uart.log) is cited, and
#                                                  this script says so; hw.js names the file in every "src"
# Accuracy is not in hw.js: the pages read it from dashboard/data/model.js (python/cnn_24.py --web).
import argparse, datetime, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def energy():
    """Whole-CNN energy of this design. There is no result yet, so the pages show the words "being updated".

    To show a result later, return this instead (all values parsed with grab(), never typed in):
      {"layers": [{"name": "conv1", "dense": {"nj": .., "src": ..}, "s24": {"nj": .., "src": ..}, "d_pct": .., "table_src": ..},
                  .. conv2, fc ..],
       "total": {"dense": .., "s24": .., "d_pct": .., "src": ..},        dynamic energy per inference, nJ
       "with_static": {"d_pct": .., "how": ..},
       "note": "one sentence: which build, which simulation, how many images"}
    The Hardware, How it works and Pipeline pages switch to the numbers as soon as "total" is there."""
    return {"status": "being updated"}


def read(p):
    with open(p, "r", errors="replace") as f:
        return f.read()


def rel(p):
    return os.path.relpath(p, ROOT).replace("\\", "/")


def grab(p, pattern):
    """First non-echo line of file `p` matching `pattern` -> (match, 'file:line')."""
    rx = re.compile(pattern)
    q = os.path.join(ROOT, p)
    if not os.path.isfile(q):
        raise ValueError("missing file %s" % p)
    for i, l in enumerate(read(q).splitlines(), 1):
        if l.lstrip().startswith("#"):
            continue
        m = rx.search(l)
        if m:
            return m, "%s:%d" % (rel(q), i)
    raise ValueError("no line matching %r in %s" % (pattern, p))


def need(ok, what):
    if not ok:
        raise ValueError("check failed: " + what)


PART, TOP = "xc7a50tftg256-1", "edge_phase5"


def edge_reports(evb):
    """The two reports of the EDGE build -> (util path, timing path, part). Stops if missing or of another board."""
    u, t = evb + "/board_build_util.rpt", evb + "/board_build_timing.rpt"
    gone = [p for p in (u, t) if not os.path.isfile(os.path.join(ROOT, p))]
    if gone:
        raise ValueError("no report of the EDGE Artix 7 build: %s. Build it (board/build_board_edge.tcl), copy util.rpt and "
                         "timing.rpt from board/out/phase5_edge there under these names, then run this again" % ", ".join(gone))
    part, s = grab(u, r"^\|\s*Device\s*:\s*(\S+)")
    need(part.group(1) == PART, "the utilization report is of %s, not of %s, %s" % (part.group(1), PART, s))
    m, s = grab(t, r"^\|\s*Device\s*:\s*(\S+)")
    need(m.group(1).startswith("7a50t"), "the timing report is of %s, not of an xc7a50t, %s" % (m.group(1), s))
    for p in (u, t):
        m, s = grab(p, r"^\|\s*Design\s*:\s*(\S+)")
        need(m.group(1) == TOP, "design %s, not %s, %s" % (m.group(1), TOP, s))
    return u, t, part.group(1)


def board_log(ev, evb, edge, other):
    """Simulation log of the EDGE board top if it is there, else the one of the Basys 3 board top."""
    p = evb + "/" + edge
    return p if os.path.isfile(os.path.join(ROOT, p)) else ev + "/" + other


# ---------------------------------------------------------------- the whole CNN on the FPGA design
def parse_stagec(ev, evb):
    sc = {"layers": ["conv1", "pool", "conv2", "pool", "fc"], "clock_ns": 10.0}
    top, one = ev + "/ov_top.log", {"dense": ev + "/ov_top_mode1.log", "s24": ev + "/ov_top_mode2.log"}
    mode = {"dense": 1, "s24": 2}
    # 1. both models running, bit-exact vs the Python model (RTL simulation of the whole CNN)
    m, s = grab(top, r"TOP_RESULT: mode=0 images=(\d+) scores=(\d+) preds=(\d+) errs=(\d+) (PASS|FAIL)")
    m2, s2 = grab(top, r"TOP_SCORES:.*correct vs label: dense (\d+)/(\d+) 2:4 (\d+)/(\d+)")
    sc["bitexact"] = {"images": int(m.group(1)), "scores": int(m.group(2)), "preds": int(m.group(3)),
                      "errs": int(m.group(4)), "pass": m.group(5) == "PASS", "src": s,
                      "correct": {"dense": int(m2.group(1)), "s24": int(m2.group(3)), "of": int(m2.group(2))}, "src_correct": s2}
    need(sc["bitexact"]["pass"] and sc["bitexact"]["errs"] == 0, s)
    # 2. cycles until each model finishes, both running: whole-CNN log, board top (stand-alone) and board top over UART
    m, s = grab(top, r"TOP_CYCLES .*: dense img0 (\d+) min (\d+) max (\d+) mean \d+ \| 2:4 img0 (\d+) min (\d+) max (\d+) ")
    d, x = int(m.group(1)), int(m.group(4))
    need(m.group(2) == m.group(3) == m.group(1) and m.group(5) == m.group(6) == m.group(4), "same cycles for every image, " + s)
    m, sb = grab(board_log(ev, evb, "edge_board.log", "board_exp.log"),
                 r"(?:EDGE|BOARDC)_RESULT: images=(\d+) errs=(\d+) dense_cycles=(\d+) s24_cycles=(\d+)")
    need(m.group(2) == "0" and (int(m.group(3)), int(m.group(4))) == (d, x), "errs=0 and the cycles of ov_top.log, " + sb)
    mu, su = grab(board_log(ev, evb, "edge_board_uart.log", "board_exp_uart.log"),
                  r"(?:EDGE_UART|UARTC)_RESULT: frames=(\d+) runs=(\d+) errs=(\d+)")
    need(mu.group(3) == "0", "errs=0, " + su)
    sc["both_cycles"] = {"dense": d, "s24": x, "src": sb + ", " + s}
    sc["board_sim"] = {"images": int(m.group(1)), "src": sb, "uart_frames": int(mu.group(1)), "uart_src": su}
    # 3. one model alone (run .. done), and its layers (runner start .. done); fc + control = the rest
    lat, conv = {}, {}
    for k in ("dense", "s24"):
        m, s = grab(one[k], r"TOP_RESULT: mode=%d .*errs=(\d+) (PASS|FAIL)" % mode[k])
        need(m.group(1) == "0" and m.group(2) == "PASS", s)
        m, s = grab(one[k], r"TOP_DONE .*: mode=%d min=(\d+) max=(\d+)" % mode[k])
        need(m.group(1) == m.group(2), "same cycles for every image, " + s)
        cyc = int(m.group(1))
        lat[k] = {"cycles": cyc, "ms": cyc * sc["clock_ns"] * 1e-6, "src": s}
        m, s = grab(one[k], r"TOP_LAYER_CYCLES \(MODE=%d,.*conv1_%s=(\d+) .*conv2_%s=(\d+)" % (mode[k], k, k))
        conv[k] = (int(m.group(1)), int(m.group(2)), s)
    sc["latency"] = lat
    rows = []
    for i, name in enumerate(("conv1", "conv2", "fc")):
        v = {k: conv[k][i] if i < 2 else lat[k]["cycles"] - conv[k][0] - conv[k][1] for k in ("dense", "s24")}
        rows.append({"name": name, "dense": v["dense"], "s24": v["s24"], "kind": "sim" if i < 2 else "computed",
                     "src": conv["dense"][2] + ", " + conv["s24"][2] + ("" if i < 2 else "; one model alone minus conv1 and conv2")})
    sc["layer_cycles"] = rows
    need(rows[0]["dense"] == rows[0]["s24"], "conv1 takes the same time in both models")
    c1 = rows[0]["dense"]
    sc["pruned_cycles"] = {"dense": lat["dense"]["cycles"] - c1, "s24": lat["s24"]["cycles"] - c1, "conv1": c1,
                           "src": rows[0]["src"], "how": "one model alone minus conv1 (conv1 is not pruned)"}
    # 4. distance between two job starts, both models running
    m, s = grab(top, r"TOP_PERIODS .*conv1_dense=(\d+)\.\.(\d+) .*conv2_dense=(\d+)\.\.(\d+) .*conv2_s24=(\d+)\.\.(\d+) ")
    g = [int(v) for v in m.groups()]
    sc["period"] = {"conv1": g[0:2], "conv2_dense": g[2:4], "conv2_s24": g[4:6], "src": s}
    # 5. board design (both cores + whole-CNN control, UART, display), routed at 100 MHz
    (u, t, part), b = edge_reports(evb), {}
    b["part"] = part
    for key, label in (("lut", "Slice LUTs"), ("ff", "Slice Registers"), ("bram", "Block RAM Tile"), ("dsp", "DSPs")):
        m, s = grab(u, r"^\|\s*" + re.escape(label) + r"\s*\|\s*([\d.]+)\s*\|\s*\d+\s*\|\s*\d+\s*\|\s*(\d+)\s*\|\s*([\d.]+)")
        b[key] = {"used": float(m.group(1)), "avail": int(m.group(2)), "pct": m.group(3), "src": s}
    m, s = grab(t, r"^\s*([-\d.]+)\s+([-\d.]+)\s+(\d+)\s+(\d+)\s+([-\d.]+)\s+([-\d.]+)\s+(\d+)\s+(\d+)")
    b["wns"], b["whs"] = float(m.group(1)), float(m.group(5))
    b["failing"], b["endpoints"], b["timing_src"] = int(m.group(3)) + int(m.group(7)), int(m.group(4)), s
    sc["board"] = b
    sc["energy"] = energy()
    return sc


# ---------------------------------------------------------------- earlier test of the FC cores alone: clock-enable gating (area only)
def parse_gating():
    m, s = grab("results/evidence/power_cnn.log", r"^pgated\s*\|\s*\d+\s+([-+\d.]+)%")
    return {"lut_pct": float(m.group(1)), "lut_src": s}


# ---------------------------------------------------------------- Pipeline tab: facts for the animated flow
# "design" = a constant in the RTL (file:line); "simulation" = from an xsim log or the ROM files the simulation was checked
# against; "computed" = arithmetic on those (the formula is stored in "how").
def mem_lines(p, a, n):
    """n hex values from 1-based line a of a $readmemh file -> (values, 'file:a-b')."""
    q = os.path.join(ROOT, p)
    ls = [l.strip() for l in read(q).splitlines()]
    return [int(x, 16) for x in ls[a - 1:a - 1 + n]], "%s:%d-%d" % (rel(q), a, a + n - 1)


def signed32(v):
    return v - (1 << 32) if v & 0x80000000 else v


def parse_pipeline(sc, ev, evb, mem):
    top, st, pe, pg = "board/rtl/edge_phase5.v", "rtl_nn/stagec_top_ov.v", "rtl_nn/pe_array.v", "rtl_nn/patch_gen.v"
    pl = {}
    m, s = grab(top, r"classify\s*:\s*A5 02 <(\d+) pixels.*<chk>")
    npx = int(m.group(1))
    m2, s2 = grab(top, r"USB-UART (\d+) 8N1")
    baud = int(m2.group(1))
    nbytes = 1 + 1 + npx + 1                                          # A5, cmd 02, pixels, checksum
    pl["frame"] = {"marker": "A5", "cmd": "02", "pixels": npx, "bytes": nbytes, "src": s,
                   "baud": baud, "baud_src": s2, "bits_per_byte": 10,
                   "ms": 1000.0 * nbytes * 10 / baud, "how": "%d bytes x 10 bits (8N1) / %d baud" % (nbytes, baud)}
    m, s = grab(top, r"Stand-alone:\s+sw\[4:0\] stored image 0\.\.(\d+).*pb_run run")
    pl["select"] = {"nimg": int(m.group(1)) + 1, "src": s}
    m, s = grab(top, r"sw\[14\] display: 0 class, 1 microseconds")
    pl["display_src"] = s
    m, s = grab(top, r"reg \[10:0\] us_d, us_s;.*cycles / (\d+)")
    pl["us_div"], pl["us_src"] = int(m.group(1)), s
    m, s = grab(pe, r"parameter N_PE\s*=\s*(\d+)")
    pl["lanes"] = {"n": int(m.group(1)), "src": s}
    m, s = grab(st, r"\.len\(ph == 2'd2 \? 8'd(\d+) : 8'd(\d+)\)")
    m2, s2 = grab(st, r"\.len\(8'd(\d+)\), \.rq_m")
    pl["beats"] = {"conv1": int(m.group(2)), "conv2_dense": int(m.group(1)), "src": s, "conv2_s24": int(m2.group(1)), "s24_src": s2}
    m, s = grab(pg, r"conv1 input q0: 1 x (\d+) x (\d+).*-> (\d+) x (\d+) output positions")
    m2, s2 = grab(pg, r"conv2 input q1: (\d+) x (\d+) x (\d+).*-> (\d+) x (\d+) output positions used")
    m3, s3 = grab(pg, r"Positions advance in 2x2-pool-window order")
    pl["patch"] = {"in": int(m.group(1)), "c1_out": int(m.group(3)), "c1_src": s,
                   "c1_ch": int(m2.group(1)), "pool1": int(m2.group(2)), "c2_used": int(m2.group(4)), "c2_src": s2, "order_src": s3}
    m, s = grab("python/cnn_24.py", r"self\.conv2 = nn\.Conv2d\((\d+), (\d+), 3\)")
    m2, s2 = grab("python/cnn_24.py", r"self\.fc = nn\.Linear\((\d+), NCLS\)")
    pl["net"] = {"c2_ch": int(m.group(2)), "src": s, "fc_in": int(m2.group(1)), "fc_src": s2}
    # stored image 0: pixels, its result in the board simulation, and the 20 + 20 scores that simulation matched bit for bit
    px, s = mem_lines(mem + "/sc_pix.mem", 1, npx)
    pl["image"] = {"k": 0, "pixels": px, "src": s}
    m, s = grab(board_log(ev, evb, "edge_board.log", "board_exp.log"), r"img\s*0\s+label\s+(\d+) \| dense pred\s+(\d+) cycles (\d+) \| 2:4 pred\s+(\d+) cycles (\d+)")
    cd, cs = int(m.group(3)), int(m.group(5))
    pl["board_run"] = {"label": int(m.group(1)), "pred_d": int(m.group(2)), "pred_s": int(m.group(4)), "cyc_d": cd, "cyc_s": cs, "src": s,
                       "us_d": cd // pl["us_div"], "us_s": cs // pl["us_div"], "us_how": "floor(cycles / %d)" % pl["us_div"],
                       "extra": cd - sc["latency"]["dense"]["cycles"], "extra_s": cs - sc["latency"]["s24"]["cycles"]}
    m, s = grab(mem + "/board_info.txt", r"class names: (.*)$")
    pl["classes"] = {"names": [x.split("=", 1)[1] for x in m.group(1).split(", ")], "src": s}
    ncls = len(pl["classes"]["names"])                                # scores.mem: per image NCLS dense, then NCLS 2:4
    sd, s1 = mem_lines(mem + "/scores.mem", 1, ncls)
    ss, s2 = mem_lines(mem + "/scores.mem", ncls + 1, ncls)
    pl["scores"] = {"dense": [signed32(v) for v in sd], "s24": [signed32(v) for v in ss], "src_d": s1, "src_s": s2,
                    "check_src": sc["bitexact"]["src"]}
    need(len(px) == npx and len(sd) == len(ss) == ncls, "file sizes in " + mem)
    return pl


def main():
    ap = argparse.ArgumentParser(description="Write dashboard/data/hw.js from the logs and reports of the phase5 design.")
    ap.add_argument("--ev", default="results/evidence/phase5")
    ap.add_argument("--ev-board", default="results/evidence/phase5_edge")
    ap.add_argument("--mem", default="board/mem_phase5")
    ap.add_argument("--out", default=os.path.join(ROOT, "dashboard", "data", "hw.js"))
    a = ap.parse_args()
    hw = {"generated": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"), "evidence": a.ev, "evidence_board": a.ev_board}
    try:
        hw["stagec"] = sc = parse_stagec(a.ev, a.ev_board)
        hw["device"] = "%s (EDGE Artix 7)" % sc["board"]["part"]
        hw["pipeline"] = p = parse_pipeline(sc, a.ev, a.ev_board, a.mem)
        hw["gating"] = parse_gating()
    except (ValueError, OSError) as e:                                # the page must never show a number the logs do not support
        print("ERROR: %s\nnothing written" % e)
        return 1
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    with open(a.out, "w", newline="\n") as f:
        f.write("// generated by scripts/export_dash.py on %s -- do not edit by hand\n" % hw["generated"])
        f.write("window.GK_HW = %s;\n" % json.dumps(hw, separators=(",", ":")))
    bx, lat, bc, b = sc["bitexact"], sc["latency"], sc["both_cycles"], sc["board"]
    pc = lambda r: 100.0 * (r["s24"] / r["dense"] - 1)
    print("  bit-exact  %d images, %d scores + %d preds, errs=%d  (%s)" % (bx["images"], bx["scores"], bx["preds"], bx["errs"], bx["src"]))
    print("  one alone  %d / %d cycles, %+.1f%%" % (lat["dense"]["cycles"], lat["s24"]["cycles"], 100.0 * (lat["s24"]["cycles"] / lat["dense"]["cycles"] - 1)))
    print("  both       %d / %d cycles, %+.1f%%  display %04d / %04d us" % (bc["dense"], bc["s24"], pc(bc), p["board_run"]["us_d"], p["board_run"]["us_s"]))
    for r in sc["layer_cycles"]:
        print("  %-5s      %d / %d cycles" % (r["name"], r["dense"], r["s24"]))
    print("  board      %d LUTs, %d FFs, %d DSPs, %.1f BRAM, WNS %+.3f / WHS %+.3f ns, %d failing"
          % (b["lut"]["used"], b["ff"]["used"], b["dsp"]["used"], b["bram"]["used"], b["wns"], b["whs"], b["failing"]))
    for s in (sc["board_sim"]["src"], sc["board_sim"]["uart_src"]):
        print("  board sim  %s%s" % (s, "" if s.startswith(a.ev_board + "/") else "  (Basys 3 board top: no EDGE log yet)"))
    print("  energy     %s" % sc["energy"].get("status", "from the logs"))
    print("wrote %s" % a.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
