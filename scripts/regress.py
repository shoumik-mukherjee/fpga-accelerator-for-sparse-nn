#!/usr/bin/env python3
"""
scripts/regress.py  --  one-command regression for the sparse-NN accelerator project.

Runs every self-checking testbench, both GATE_EN / GATED variants where it applies,
and prints one PASS/FAIL/SKIP line per test plus a summary. Exit code 0 = no failures (SKIP is not a failure).

Usage (from the project root, e.g. D:\\Shoumik\\wt-phase3):
    python scripts/regress.py              # full run (Vivado xsim)
    python scripts/regress.py --quick      # skip the 512-beat sparsity sweep except 50 %
    python scripts/regress.py --sim iverilog   # use Icarus Verilog instead of xsim
    python scripts/regress.py --list       # list tests and exit
    python scripts/regress.py -k nn        # run only tests whose name contains "nn"
    python scripts/regress.py --data phase5  # other weights: board/mem_phase5 + vivado_nn24/stagec_phase5, build/regress_phase5
    python scripts/regress.py -j 4         # run 4 tests at a time (default 1); results still print in list order

Simulator lookup (xsim): XILINX_VIVADO env var, else --vivado <dir>, else
D:/vivado/2026.1/Vivado, else xvlog/xelab/xsim on PATH.
Needs Python 3.8+ and numpy (for the vector generators).
Everything is built under build/regress/ (ignored by git); the repo is not modified.
"""
import argparse, glob, os, re, shutil, subprocess, sys, threading, time
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "build", "regress")
MEM = os.path.join(ROOT, "board", "mem")                       # weights, stored images, expected scores (--data changes both)
GOLD = os.path.join(ROOT, "vivado_nn24", "stagec")             # layer-by-layer golden dumps
NN_RTL = sorted(glob.glob(os.path.join(ROOT, "rtl_nn", "*.v")))
BENCH_RTL = os.path.join(ROOT, "rtl", "mac_array_top.v")
IS_WIN = os.name == "nt"

# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------
def sh(cmd, cwd, log, timeout):
    with open(log, "a", encoding="utf-8", errors="replace") as f:
        f.write("\n$ " + " ".join(cmd) + "\n")
        f.flush()
        try:
            r = subprocess.run(cmd, cwd=cwd, stdout=f, stderr=subprocess.STDOUT,
                               stdin=subprocess.DEVNULL, timeout=timeout)
            return r.returncode
        except subprocess.TimeoutExpired:
            f.write(f"\n*** TIMEOUT after {timeout}s ***\n")
            return 124

def read(p):
    try:
        with open(p, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""

def variant_copy(src, dst_dir, params):
    """Copy an RTL file, changing parameter DEFAULTS, e.g. {"GATE_EN": 0, "ADDR_W": 10}."""
    s2 = read(src)
    for param, value in params.items():
        s2, n = re.subn(r"(parameter\s+%s\s*=\s*)\d+" % param, r"\g<1>%d" % value, s2, count=1)
        if n != 1:
            raise RuntimeError(f"parameter {param} not found in {src}")
    dst = os.path.join(dst_dir, os.path.basename(src))
    with open(dst, "w", encoding="utf-8") as f:
        f.write(s2)
    return dst

# --------------------------------------------------------------------------
# simulator back-ends
# --------------------------------------------------------------------------
class Xsim:
    name = "xsim"
    def __init__(self, vivado_dir):
        ext = ".bat" if IS_WIN else ""
        cands = []
        if os.environ.get("XILINX_VIVADO"):
            cands.append(os.environ["XILINX_VIVADO"])
        if vivado_dir:
            cands.insert(0, vivado_dir)
        cands.append("D:/vivado/2026.1/Vivado")
        self.tool = {}
        for t in ("xvlog", "xelab", "xsim"):
            path = None
            for c in cands:
                p = os.path.join(c, "bin", t + ext)
                if os.path.exists(p):
                    path = p
                    break
            path = path or shutil.which(t + ext) or shutil.which(t)
            if not path:
                sys.exit(f"ERROR: cannot find {t}. Set XILINX_VIVADO or pass --vivado <Vivado install dir>.")
            self.tool[t] = path

    def run(self, wd, srcs, top, generics, runtime_ns, log, timeout, unisims=False):
        if unisims:                           # Xilinx primitives (MMCM, BUFG, FDCE): library models + glbl
            vivado = os.path.dirname(os.path.dirname(self.tool["xvlog"]))
            srcs = srcs + [os.path.join(vivado, "data", "verilog", "src", "glbl.v")]
        rc = sh([self.tool["xvlog"]] + srcs, wd, log, timeout)
        if rc:
            return rc, "compile (xvlog)"
        # Options go in a file: Windows .bat wrappers split "NAME=VALUE" at the '='.
        opts = ["-debug off", "--timescale 1ns/1ps", top, "-s snap"]
        if unisims:
            opts += ["glbl", "-L unisims_ver", "-L secureip"]
        opts += ['-generic_top "%s=%s"' % (k, v) for k, v in generics.items()]
        with open(os.path.join(wd, "elab.opt"), "w") as f:
            f.write("\n".join(opts) + "\n")
        with open(log, "a") as f:
            f.write("elab.opt:\n  " + "\n  ".join(opts) + "\n")
        rc = sh([self.tool["xelab"], "-f", "elab.opt"], wd, log, timeout)
        if rc:
            return rc, "elaborate (xelab)"
        with open(os.path.join(wd, "run.tcl"), "w") as f:
            f.write(("run %d ns\n" % runtime_ns) if runtime_ns else "run all\n")
            f.write("quit\n")
        rc = sh([self.tool["xsim"], "snap", "-tclbatch", "run.tcl", "-onerror", "quit", "-onfinish", "quit"], wd, log, timeout)
        return rc, "simulate (xsim)"

class Icarus:
    name = "iverilog"
    def __init__(self):
        for t in ("iverilog", "vvp"):
            if not shutil.which(t):
                sys.exit(f"ERROR: {t} not found on PATH.")

    def run(self, wd, srcs, top, generics, runtime_ns, log, timeout):
        tops = ["-s", top]
        if runtime_ns:
            fin = os.path.join(wd, "regress_stop.v")
            with open(fin, "w") as f:
                f.write("`timescale 1ns/1ps\nmodule regress_stop; initial #%d $finish; endmodule\n" % runtime_ns)
            srcs = srcs + [fin]
            tops += ["-s", "regress_stop"]
        g = []
        for k, v in generics.items():
            g += ["-P", f"{top}.{k}={v}"]
        rc = sh(["iverilog", "-g2012", "-o", "sim.vvp"] + tops + g + srcs, wd, log, timeout)
        if rc:
            return rc, "compile (iverilog)"
        rc = sh(["vvp", "-n", "sim.vvp"], wd, log, timeout)
        return rc, "simulate (vvp)"

# --------------------------------------------------------------------------
# test definitions
# --------------------------------------------------------------------------
GEN_LOCK = threading.Lock()                   # -j: the shared vector generators run once, one at a time

def ensure_vectors(py, log):
    vec = os.path.join(ROOT, "tb", "vectors")
    need = ["w.mem", "d.mem", "len.mem", "exp_acc.mem", "exp_skip.mem", "ncases.mem"]
    if not all(os.path.exists(os.path.join(vec, n)) for n in need):
        rc = sh([py, os.path.join(ROOT, "python", "gen_vectors.py")], ROOT, log, 300)
        if rc:
            raise RuntimeError("python/gen_vectors.py failed (is numpy installed?)")
    return vec

def ensure_sparse(py, log):
    out = os.path.join(BUILD, "_mem")
    if not os.path.exists(os.path.join(out, "s90", "exp.mem")):
        rc = sh([py, os.path.join(ROOT, "python", "gen_sparse.py"), out], ROOT, log, 300)
        if rc:
            raise RuntimeError("python/gen_sparse.py failed (is numpy installed?)")
    return out

def ensure_24(py, log):
    out = os.path.join(BUILD, "_mem24")
    if not os.path.exists(os.path.join(out, "a90", "exp24.mem")):
        rc = sh([py, os.path.join(ROOT, "python", "gen_24.py"), out], ROOT, log, 300)
        if rc:
            raise RuntimeError("python/gen_24.py failed (is numpy installed?)")
    return out

def tests(quick):
    T = []
    tb = lambda n: os.path.join(ROOT, "tb", n)
    # unit / integration tests on tb/vectors (both GATE_EN inside each testbench)
    for name, f, pat in [("pe_array_replay", "tb_pe_array_replay.v", r"^PASS:"),
                         ("read_path", "tb_read_path.v", r"^PASS:"),
                         ("accel_top", "tb_accel_top.v", r"^PASS:")]:
        T.append(dict(name=name, srcs=NN_RTL + [tb(f)], top=os.path.splitext(f)[0],
                      gens={}, rt=0, vectors=True, ok=pat, bad=r"FAIL|MISMATCH"))
    # live-demo testbench (gated + baseline side by side)
    T.append(dict(name="wave_demo", srcs=NN_RTL + [tb("tb_wave_demo.v")], top="tb_wave_demo",
                  gens={}, rt=0, ok=r"DEMO_RESULT: PASS", bad=r"FAIL|MISMATCH"))
    # 512-beat workloads: accel_top built with GATE_EN per variant and ADDR_W=10,
    # matching tb_nn.v's 10-bit address ports and scripts/synth_nn.tcl (xsim leaves
    # unmatched upper port bits floating, so the widths must agree).
    sps = [50] if quick else [0, 25, 50, 75, 90]
    for sp in sps:
        for g in (0, 1):
            T.append(dict(name=f"nn_s{sp}_gate{g}", srcs=None, nn_gate=g, nn_sp=sp, top="tb_nn",
                          gens={"PERIOD_PS": 6000}, rt=20000,
                          ok=r"NN_RESULT: len=512 errs=0 .*done=1", bad=r"MISMATCH"))
    # 2:4 structured-sparse design (accel24_top, ADDR_W=9 = same dense capacity) on python/gen_24.py
    # data, plus the dense designs on the SAME pruned network (pnn = pruned dense, must give equal acc)
    for sp in sps:
        for g in (0, 1):
            T.append(dict(name=f"nn24_a{sp}_gate{g}", srcs=None, nn24_gate=g, nn_sp=sp, top="tb_nn24",
                          gens={"PERIOD_PS": 6000}, rt=20000,
                          ok=r"NN_RESULT: len=256 errs=0 .*done=1", bad=r"MISMATCH"))
    for g in (0, 1):
        T.append(dict(name=f"pnn_a50_gate{g}", srcs=None, nn_gate=g, nn_sp=50, pruned=True, top="tb_nn",
                      gens={"PERIOD_PS": 6000}, rt=20000,
                      ok=r"NN_RESULT: len=512 errs=0 .*done=1", bad=r"MISMATCH"))
    # Basys-3 demo top (both cores, 16 MNIST images, display + LEDs); needs board/mem from cnn_24.py --board
    T.append(dict(name="board_demo", srcs=None, board=True, top="tb_board", gens={}, rt=0,
                  ok=r"BOARD_RESULT: images=\d+ errs=0 ", bad=r"ERROR"))
    # Stage B: the testbench plays the dashboard over the UART pins (ping, 16 frames, bad checksum)
    T.append(dict(name="board_uart", srcs=None, board=True, top="tb_board_uart", gens={}, rt=0,
                  ok=r"UART_RESULT: frames=[1-9]\d* errs=0", bad=r"ERROR"))
    # Stage C step 2: exported conv layouts (board/mem/sc_*.mem) on the unchanged cores vs the step-1 dumps.
    # Needs vivado_nn24/stagec/ (git-ignored, torch venv): SKIP with the regenerate command when missing.
    T.append(dict(name="stagec_cores", srcs=None, stagec="cores", top="tb_stagec_cores", gens={}, rt=0,
                  ok=r"STAGEC_CORES_RESULT: .*errs=0 PASS", bad=r"MISMATCH|FAIL"))
    # Stage C step 3: requant_pool vs the step-1 dumps (q1/q2) + IntNet.requant edge cases; same SKIP rule
    T.append(dict(name="stagec_requant", srcs=None, stagec="requant", top="tb_requant_pool", gens={}, rt=0,
                  ok=r"RQP_RESULT: .*errs=0 PASS", bad=r"MISMATCH|FAIL"))
    # Stage C step 4: patch_gen vs python/gen_patch_ref.py (regenerated each run) + im2col of the dumps; same SKIP rule
    T.append(dict(name="stagec_patch", srcs=None, stagec="patch", top="tb_patch_gen", gens={}, rt=0,
                  ok=r"PG_RESULT: .*errs=0 PASS", bad=r"MISMATCH|ERROR|FAIL"))
    # Stage C step 5a: conv_runner + both unchanged cores, each conv layer vs the dumps + weight-row/step/BRAM rules
    T.append(dict(name="stagec_runner", srcs=None, stagec="runner", top="tb_conv_runner", gens={}, rt=0,
                  ok=r"CR_RESULT: .*errs=0 PASS", bad=r"MISMATCH|COUNT R|FAIL"))
    # Stage C step 5b: whole CNN on chip (stagec_top), pixels in, scores out, vs scores.mem/expect.mem + per-layer dumps
    T.append(dict(name="stagec_top", srcs=None, stagec="top", top="tb_stagec_top", gens={}, rt=0,
                  ok=r"TOP_RESULT: .*errs=0 PASS", bad=r"MISMATCH|FAIL"))
    # Phase 4 step 1: the same check with one model alone (stagec_top MODE 1 = dense, 2 = 2:4)
    for m in (1, 2):
        T.append(dict(name=f"stagec_top_mode{m}", srcs=None, stagec="top", top="tb_stagec_top", gens={"MODE": m}, rt=0,
                      ok=r"TOP_RESULT: mode=%d .*errs=0 PASS" % m, bad=r"MISMATCH|FAIL"))
    # Experiment exp-job-overlap: overlapped core jobs. Unit test of both *_ov cores, then the whole CNN on stagec_top_ov
    # (same data and SKIP rule as stagec_top)
    T.append(dict(name="ov_core", srcs=NN_RTL + [tb("job_ov_mon.v"), tb("tb_core_ov.v")], top="tb_core_ov", gens={}, rt=0,
                  ok=r"CORE_OV_RESULT: .*errs=0 PASS", bad=r"ERROR|FAIL"))
    for m in (0, 1, 2):
        T.append(dict(name="ov_top" + (f"_mode{m}" if m else ""), srcs=None, stagec="top", top="tb_stagec_top_ov",
                      mons=("act_bank_mon_ov.v", "job_ov_mon.v"), gens={"MODE": m} if m else {}, rt=0,
                      ok=r"TOP_RESULT: mode=%d .*errs=0 PASS" % m, bad=r"MISMATCH|FAIL"))
    # Stage C step 6: the Stage C board top (whole CNN from pixels): button path + UART pixel frames
    T.append(dict(name="board_stagec", srcs=None, board=True, top="tb_board_stagec", gens={}, rt=0,
                  ok=r"BOARDC_RESULT: images=20 errs=0 ", bad=r"ERROR"))
    T.append(dict(name="board_stagec_uart", srcs=None, board=True, top="tb_board_stagec_uart", gens={}, rt=0,
                  ok=r"UARTC_RESULT: frames=20 runs=21 errs=0", bad=r"ERROR"))
    # Job-overlap experiment: the same two board tests on basys3_exp (stagec_top_ov)
    T.append(dict(name="board_exp", srcs=None, board=True, top="tb_board_exp", gens={}, rt=0,
                  ok=r"BOARDC_RESULT: images=20 errs=0 ", bad=r"ERROR"))
    T.append(dict(name="board_exp_uart", srcs=None, board=True, top="tb_board_exp_uart", gens={}, rt=0,
                  ok=r"UARTC_RESULT: frames=20 runs=21 errs=0", bad=r"ERROR"))
    # EDGE Artix 7 board top (edge_phase5) from the 50 MHz clock, with the real MMCM model: xsim only
    T.append(dict(name="edge_board", srcs=None, board=True, edge=True, top="tb_edge", gens={}, rt=0,
                  ok=r"EDGE_RESULT: images=20 errs=0 dense_cycles=33984 s24_cycles=26386", bad=r"ERROR|Error: \[Unisim"))
    T.append(dict(name="edge_board_uart", srcs=None, board=True, edge=True, top="tb_edge_uart", gens={}, rt=0,
                  ok=r"EDGE_UART_RESULT: frames=20 runs=21 errs=0\b", bad=r"ERROR|Error: \[Unisim"))
    # Phase-4 benchmark scoreboard (GATED default changed per variant), 20 % duty
    for label, gated, hold in [("bench_base", 0, 0), ("bench_base_hold", 0, 1), ("bench_gated", 1, 0)]:
        T.append(dict(name=label, srcs=None, bench_gated=gated, top="tb_top",
                      gens={"DUTY_PCT": 20, "HOLD_IDLE": hold}, rt=14000,
                      ok=r"TB_RESULT: .*data_err=0 vld_err=0", bad=r"VLD_ERR",
                      gated_idle=bool(gated)))
    return T

def run_test(t, sim, py, log_root, timeout):
    wd = os.path.join(BUILD, t["name"])
    shutil.rmtree(wd, ignore_errors=True)
    os.makedirs(wd)
    log = os.path.join(wd, "regress.log")
    srcs = t["srcs"]
    if t.get("vectors"):
        with GEN_LOCK:
            vec = ensure_vectors(py, log)
        os.makedirs(os.path.join(wd, "tb"))
        shutil.copytree(vec, os.path.join(wd, "tb", "vectors"))
    if "nn_gate" in t:
        with GEN_LOCK:
            if t.get("pruned"):
                src_dir = os.path.join(ensure_24(py, log), "a%d" % t["nn_sp"])
            else:
                src_dir = os.path.join(ensure_sparse(py, log), "s%d" % t["nn_sp"])
        for n in ("w.mem", "d.mem", "exp.mem"):
            shutil.copy(os.path.join(src_dir, n), wd)
        top_src = os.path.join(ROOT, "rtl_nn", "accel_top.v")
        srcs = [p for p in NN_RTL if p != top_src] + [variant_copy(top_src, wd, {"GATE_EN": t["nn_gate"], "ADDR_W": 10}),
                                                      os.path.join(ROOT, "tb", "tb_nn.v")]
    if "nn24_gate" in t:
        with GEN_LOCK:
            mem = os.path.join(ensure_24(py, log), "a%d" % t["nn_sp"])
        for n in ("w24.mem", "idx24.mem", "d.mem", "exp24.mem"):
            shutil.copy(os.path.join(mem, n), wd)
        top_src = os.path.join(ROOT, "rtl_nn", "accel24_top.v")
        srcs = [p for p in NN_RTL if p != top_src] + [variant_copy(top_src, wd, {"GATE_EN": t["nn24_gate"], "ADDR_W": 9}),
                                                      os.path.join(ROOT, "tb", "tb_nn24.v")]
    if t.get("edge") and sim.name != "xsim":
        return None, "SKIP: needs the Vivado unisims library (xsim only)", log
    if t.get("board"):
        mems = sorted(glob.glob(os.path.join(MEM, "*.mem")))
        if not mems:
            return False, "board/mem/*.mem missing: run python/cnn_24.py --board (torch venv)", log
        for m in mems:
            shutil.copy(m, wd)
        brd = sorted(glob.glob(os.path.join(ROOT, "board", "rtl", "*.v")))
        if not t.get("edge"):                 # the EDGE top instantiates Xilinx primitives: only its own tests compile it
            brd = [p for p in brd if not os.path.basename(p).startswith("edge_")]
        srcs = NN_RTL + brd + [os.path.join(ROOT, "board", "tb", t["top"] + ".v")]
    if t.get("stagec") == "top":
        gold = os.path.join(GOLD, "board")
        mem = MEM
        pairs = [(os.path.join(mem, n), n) for n in ("wd.mem", "w24.mem", "idx24.mem", "sc_wd.mem", "sc_w24.mem",
                 "sc_idx24.mem", "sc_bias_d.mem", "sc_bias_s.mem", "sc_rq_d.mem", "sc_rq_s.mem", "biasd.mem",
                 "biass.mem", "sc_pix.mem", "scores.mem", "expect.mem")]
        pairs += [(os.path.join(gold, "q0.mem"), "g_q0.mem")]
        pairs += [(os.path.join(gold, m, s + ".mem"), "g_%s_%s.mem" % (s, tag))
                  for tag, m in (("d", "dense"), ("s", "s24")) for s in ("q1", "q2")]
        missing = [os.path.relpath(s, ROOT) for s, _ in pairs if not os.path.exists(s)]
        if missing:
            return None, ("SKIP: %s missing -- regenerate with the torch venv: "
                          "python python/cnn_24.py --task mix20 --stagec" % missing[0]), log
        for s, d in pairs:
            shutil.copy(s, os.path.join(wd, d))
        srcs = NN_RTL + [os.path.join(ROOT, "tb", n) for n in t.get("mons", ("act_bank_mon.v",)) + (t["top"] + ".v",)]
    if t.get("stagec") == "runner":
        gold = os.path.join(GOLD, "board")
        mem = MEM
        pairs = [(os.path.join(mem, n), n) for n in ("wd.mem", "w24.mem", "idx24.mem", "sc_wd.mem", "sc_w24.mem",
                 "sc_idx24.mem", "sc_bias_d.mem", "sc_bias_s.mem", "sc_rq_d.mem", "sc_rq_s.mem")]
        pairs += [(os.path.join(gold, "q0.mem"), "q0.mem")]
        pairs += [(os.path.join(gold, m, s + ".mem"), "%s_%s.mem" % (s, tag))
                  for tag, m in (("d", "dense"), ("s", "s24")) for s in ("q1", "q2")]
        missing = [os.path.relpath(s, ROOT) for s, _ in pairs if not os.path.exists(s)]
        if missing:
            return None, ("SKIP: %s missing -- regenerate with the torch venv: "
                          "python python/cnn_24.py --task mix20 --stagec" % missing[0]), log
        for s, d in pairs:
            shutil.copy(s, os.path.join(wd, d))
        srcs = NN_RTL + [os.path.join(ROOT, "tb", "act_bank_mon.v"), os.path.join(ROOT, "tb", t["top"] + ".v")]
    if t.get("stagec") == "patch":
        gold = GOLD
        pairs = [(os.path.join(gold, "board", "q0.mem"), "q0.mem"),
                 (os.path.join(gold, "board", "dense", "q1.mem"), "q1_d.mem"),
                 (os.path.join(gold, "board", "s24", "q1.mem"), "q1_s.mem")]
        missing = [os.path.relpath(s, ROOT) for s, _ in pairs if not os.path.exists(s)]
        if missing:
            return None, ("SKIP: %s missing -- regenerate with the torch venv: "
                          "python python/cnn_24.py --task mix20 --stagec" % missing[0]), log
        for s, d in pairs:
            shutil.copy(s, os.path.join(wd, d))
        rc = sh([py, os.path.join(ROOT, "python", "gen_patch_ref.py"), wd, gold], ROOT, log, 300)
        if rc:
            return False, "python/gen_patch_ref.py failed", log
        srcs = [os.path.join(ROOT, "rtl_nn", "patch_gen.v"), os.path.join(ROOT, "tb", t["top"] + ".v")]
    if t.get("stagec") == "requant":
        gold = GOLD
        mem = MEM
        pairs = [(os.path.join(gold, "board", m, s + ".mem"), "%s_%s.mem" % (d, tag))
                 for tag, m in (("d", "dense"), ("s", "s24"))
                 for s, d in (("c1acc", "c1"), ("c2acc", "c2"), ("q1", "q1"), ("q2", "q2"))]
        pairs += [(os.path.join(mem, n), n) for n in ("sc_bias_d.mem", "sc_bias_s.mem", "sc_rq_d.mem", "sc_rq_s.mem")]
        pairs += [(os.path.join(gold, "edge", "requant_edge.mem"), "requant_edge.mem")]
        missing = [os.path.relpath(s, ROOT) for s, _ in pairs if not os.path.exists(s)]
        if missing:
            return None, ("SKIP: %s missing -- regenerate with the torch venv: "
                          "python python/cnn_24.py --task mix20 --stagec" % missing[0]), log
        for s, d in pairs:
            shutil.copy(s, os.path.join(wd, d))
        srcs = [os.path.join(ROOT, "rtl_nn", "requant_pool.v"), os.path.join(ROOT, "tb", t["top"] + ".v")]
    if t.get("stagec") == "cores":
        gold = os.path.join(GOLD, "board")
        mem = MEM
        need = [os.path.join(gold, n) for n in ("q0.mem", "dense/q1.mem", "s24/q1.mem", "dense/c1acc.mem",
                                               "s24/c1acc.mem", "dense/c2acc.mem", "s24/c2acc.mem")] +                [os.path.join(mem, n) for n in ("wd.mem", "w24.mem", "idx24.mem", "sc_wd.mem", "sc_w24.mem", "sc_idx24.mem")]
        missing = [os.path.relpath(n, ROOT) for n in need if not os.path.exists(n)]
        if missing:
            return None, ("SKIP: %s missing -- regenerate with the torch venv: "
                          "python python/cnn_24.py --task mix20 --stagec" % missing[0]), log
        for n in ("wd.mem", "w24.mem", "idx24.mem", "sc_wd.mem", "sc_w24.mem", "sc_idx24.mem"):
            shutil.copy(os.path.join(mem, n), wd)
        shutil.copy(os.path.join(gold, "q0.mem"), wd)
        for tag, m in (("d", "dense"), ("s", "s24")):
            for src, dst in (("q1", "q1"), ("c1acc", "c1"), ("c2acc", "c2")):
                shutil.copy(os.path.join(gold, m, src + ".mem"), os.path.join(wd, "%s_%s.mem" % (dst, tag)))
        srcs = NN_RTL + [os.path.join(ROOT, "tb", t["top"] + ".v")]
    if "bench_gated" in t:
        srcs = [variant_copy(BENCH_RTL, wd, {"GATED": t["bench_gated"]}), os.path.join(ROOT, "tb", "tb_top.v")]
    for s in srcs:
        if not os.path.exists(s):
            return False, f"missing source {os.path.relpath(s, ROOT)}", log
    rc, stage = sim.run(wd, srcs, t["top"], t["gens"], t["rt"], log, timeout, **({"unisims": True} if t.get("edge") else {}))
    out = read(log)
    if rc:
        return False, f"{stage} failed (rc={rc})", log
    if re.search(t["bad"], out, re.M):
        line = re.search(r".*(%s).*" % t["bad"], out, re.M).group(0).strip()
        return False, line[:110], log
    m = re.search(t["ok"], out, re.M)
    if not m:
        return False, "no PASS line found", log
    if t.get("gated_idle"):
        it = re.search(r"idle_toggles=(\d+)", out)
        if not it or int(it.group(1)) != 0:
            return False, "gated output toggled while idle", log
    summary = re.search(r"(PASS:.*|DEMO_RESULT:.*|NN_RESULT:.*|TB_RESULT:.*|BOARD_RESULT:.*|UART_RESULT:.*|STAGEC_\w+_RESULT:.*|RQP_RESULT:.*|PG_RESULT:.*|CR_RESULT:.*|TOP_RESULT:.*|CORE_OV_RESULT:.*|BOARDC_RESULT:.*|UARTC_RESULT:.*|EDGE_RESULT:.*|EDGE_UART_RESULT:.*)", out).group(0).strip()
    return True, summary[:110], log

# --------------------------------------------------------------------------
def main():
    global BUILD, MEM, GOLD
    ap = argparse.ArgumentParser(description="Regression for the sparse-NN accelerator")
    ap.add_argument("--sim", choices=["xsim", "iverilog"], default="xsim")
    ap.add_argument("--vivado", help="Vivado install dir (contains bin/xvlog)")
    ap.add_argument("--quick", action="store_true", help="only the 50 %% sparsity workload")
    ap.add_argument("-k", help="run only tests whose name contains this text")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--timeout", type=int, default=900, help="seconds per tool step")
    ap.add_argument("-j", type=int, default=1, metavar="N", help="run N tests at a time (default 1)")
    ap.add_argument("--data", metavar="NAME", help="use board/mem_NAME and vivado_nn24/stagec_NAME instead of the default weights")
    a = ap.parse_args()
    if a.data:
        BUILD, MEM, GOLD = ("%s_%s" % (p, a.data) for p in (BUILD, MEM, GOLD))
        for p in (MEM, GOLD):
            if not os.path.isdir(p):
                sys.exit("ERROR: %s not found" % p)

    T = tests(a.quick)
    if a.k:
        T = [t for t in T if a.k in t["name"]]
    if a.list:
        for t in T:
            print(t["name"])
        return 0
    if not NN_RTL:
        sys.exit("ERROR: no rtl_nn/*.v found. Run from the project root.")
    sim = Xsim(a.vivado) if a.sim == "xsim" else Icarus()
    os.makedirs(BUILD, exist_ok=True)
    py = sys.executable

    print(f"Regression: {len(T)} test(s), simulator={sim.name}, root={ROOT}, weights={os.path.relpath(MEM, ROOT)}")
    print("-" * 100)
    results, t0 = [], time.time()
    def one(t):
        s = time.time()
        try:
            ok, msg, log = run_test(t, sim, py, BUILD, a.timeout)
        except Exception as e:
            ok, msg, log = False, f"setup error: {e}", ""
        return t, ok, msg, log, time.time() - s
    # both forms give the results in list order; the built-in map runs one test after the other
    for t, ok, msg, log, dt in (ThreadPoolExecutor(a.j).map(one, T) if a.j > 1 else map(one, T)):
        results.append(ok)
        print(f"{'SKIP' if ok is None else 'PASS' if ok else 'FAIL'}  {t['name']:<18} {dt:6.1f}s  {msg}")
        if ok is False and log:
            print(f"      log: {os.path.relpath(log, ROOT)}")
        sys.stdout.flush()
    print("-" * 100)
    n_ok, n_skip = results.count(True), results.count(None)
    n_fail = len(results) - n_ok - n_skip
    print(f"SUMMARY: {n_ok}/{len(results)} passed, {n_skip} skipped, {n_fail} failed in {time.time() - t0:.0f}s"
          + ("" if n_fail == 0 else "   <-- FAILURES"))
    return 0 if n_fail == 0 else 1

if __name__ == "__main__":
    sys.exit(main())
