#!/usr/bin/env python3
"""
scripts/mutate_ov.py -- proves that each monitor of the overlapped-job experiment catches the bug it is there for.

Every mutation breaks a COPY of the RTL in build/mutate_ov/<name>/ (exact text substitution; an error if a text does not
occur exactly once), runs the testbench in xsim and must (1) end with a FAIL result line and (2) have its named counter
above 0. The unmutated baselines go through the same path and must PASS. The repo itself is not modified.

    python scripts/mutate_ov.py            # everything, 4 runs at a time
    python scripts/mutate_ov.py -j 1       # one at a time
    python scripts/mutate_ov.py -k bank    # baselines + mutations whose name contains "bank"

Exit code 0 = baselines pass and every mutation is caught by its named monitor.
"""
import argparse, glob, os, re, shutil, sys, time
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import regress

ROOT = regress.ROOT
OUT = os.path.join(ROOT, "build", "mutate_ov")

# testbench key -> (top module, tb files, generics, result line)
TBS = {
    "core": ("tb_core_ov", ("job_ov_mon.v", "tb_core_ov.v"), {}, "CORE_OV_RESULT"),
    "top":  ("tb_stagec_top_ov", ("act_bank_mon_ov.v", "job_ov_mon.v", "tb_stagec_top_ov.v"), {"NIMG": 1, "MODE": 2}, "TOP_RESULT"),
    "top_dense": ("tb_stagec_top_ov", ("act_bank_mon_ov.v", "job_ov_mon.v", "tb_stagec_top_ov.v"), {"NIMG": 1, "MODE": 1}, "TOP_RESULT"),
}

# (name, [(file, old text, new text), ...], testbench, counter that must be > 0)
MUTATIONS = [
    # the result pulse comes one clock after the only clock in which acc_flat is final
    ("res_v_late",
     [("accel_ctrl_ov.v", "assign res_v    = res_r[2];",
       "reg res_x; always @(posedge clk) res_x <= res_r[2]; assign res_v = res_x;")],
     "core", "e_cap"),
    # dense core: the next job is accepted in the clock of the last read, so there is no empty beat for pe_clear
    # (two files: the control must offer rdy one clock early and the reader must take the job in that clock)
    ("no_empty_beat",
     [("accel_top_ov.v", ".s_rd_en(rd_en), .s_pe_last(pe_last));", ".s_rd_en(rd_en & ~act_last), .s_pe_last(pe_last));"),
      ("stream_rd_ctrl_ov.v", "if (rd_en_r) begin", "if (rd_en_r && !(act_last && start)) begin")],
     "core", "e_mix"),
    # results of short jobs come closer together than the 8 clocks the serializer needs
    ("no_spacing_interlock",
     [("accel_ctrl_ov.v", "assign rdy   = !s_rd_en && (length >= need_r);", "assign rdy   = !s_rd_en;")],
     "core", "e_ser"),
    # conv2: the bank is given back to the loader after pass 0, while pass 1 still reads it. Run on the dense model
    # (MODE 1): in MODE 2 the conv2 loader (76 clocks per patch) is slower than the two 2:4 jobs (74), so a bank that is
    # released early is never refilled early and the mutation has no effect there
    ("bank_released_early",
     [("conv_runner_ov.v", "wire       bank_end = c_act_last && (t_run[10] == np);", "wire       bank_end = c_act_last;")],
     "top_dense","a_load_into_read_bank"),
    # the serializer needs 16 clocks per capture instead of 8
    ("slow_serializer",
     [("conv_runner_ov.v", "reg [255:0] acc_r;",
       "reg [255:0] acc_r; reg ser_tgl = 1'b0; always @(posedge clk) ser_tgl <= ~ser_tgl;"),
      ("conv_runner_ov.v", "if (ser_on) begin", "if (ser_on && ser_tgl) begin")],
     "top", "e_ser"),
    # 2:4 core: act_last already in the clock of the last WEIGHT read, one clock before the last activation read
    ("act_last_early",
     [("stream_rd_24_ov.v", "assign act_last       = last1;", "assign act_last       = rd_en_r & (rem_r == 1);")],
     "top", "e_r"),
]

def top_data():
    """(source, name in the run folder) of the data files of tb_stagec_top_ov, as in regress.py (stagec == "top")."""
    gold = os.path.join(ROOT, "vivado_nn24", "stagec", "board")
    mem = os.path.join(ROOT, "board", "mem")
    pairs = [(os.path.join(mem, n), n) for n in ("wd.mem", "w24.mem", "idx24.mem", "sc_wd.mem", "sc_w24.mem", "sc_idx24.mem",
             "sc_bias_d.mem", "sc_bias_s.mem", "sc_rq_d.mem", "sc_rq_s.mem", "biasd.mem", "biass.mem", "sc_pix.mem",
             "scores.mem", "expect.mem")]
    pairs += [(os.path.join(gold, "q0.mem"), "g_q0.mem")]
    pairs += [(os.path.join(gold, m, s + ".mem"), "g_%s_%s.mem" % (s, tag))
              for tag, m in (("d", "dense"), ("s", "s24")) for s in ("q1", "q2")]
    return pairs

def substitute(rtl_dir, edits):
    for fname, old, new in edits:
        path = os.path.join(rtl_dir, fname)
        if not os.path.exists(path):
            raise RuntimeError(f"{fname} not found")
        text = regress.read(path)
        n = text.count(old)
        if n != 1:
            raise RuntimeError(f"text occurs {n} times instead of once in {fname}: {old!r}")
        with open(path, "w", encoding="utf-8") as f:
            f.write(text.replace(old, new))

def run_one(job, sim, timeout):
    """-> (name, ok, text for the table, seconds)"""
    name, edits, tb, counter = job
    t0 = time.time()
    try:
        top, tb_files, gens, result = TBS[tb]
        wd = os.path.join(OUT, name)
        shutil.rmtree(wd, ignore_errors=True)
        rtl_dir = os.path.join(wd, "rtl_nn")
        os.makedirs(rtl_dir)
        for p in glob.glob(os.path.join(ROOT, "rtl_nn", "*.v")):
            shutil.copy(p, rtl_dir)
        for n in tb_files:
            shutil.copy(os.path.join(ROOT, "tb", n), wd)
        if top == "tb_stagec_top_ov":
            for s, d in top_data():
                shutil.copy(s, os.path.join(wd, d))
        substitute(rtl_dir, edits)
        log = os.path.join(wd, "mutate.log")
        srcs = sorted(glob.glob(os.path.join(rtl_dir, "*.v"))) + [os.path.join(wd, n) for n in tb_files]
        rc, stage = sim.run(wd, srcs, top, gens, 0, log, timeout)
        if rc:
            return name, False, f"{stage} failed (rc={rc}), see {os.path.relpath(log, ROOT)}", time.time() - t0
        out = regress.read(log)
        m = re.search(r"^%s: .*errs=(\d+) (PASS|FAIL)" % result, out, re.M)
        if not m:
            return name, False, f"no {result} line, see {os.path.relpath(log, ROOT)}", time.time() - t0
        verdict = f"errs={m.group(1)} {m.group(2)}"
        if counter is None:
            return name, m.group(2) == "PASS", verdict, time.time() - t0
        # counters only from the summary lines, not from the messages of the monitors
        lines = "\n".join(re.findall(r"^(?:CORE_OV_RESULT|TOP_BANKS|TOP_JOBS):.*", out, re.M))
        c = re.search(r"\b%s=(\d+)" % counter, lines)
        if not c:
            return name, False, f"{verdict}, counter {counter} not printed", time.time() - t0
        return name, m.group(2) == "FAIL" and int(c.group(1)) > 0, f"{verdict}, {counter}={c.group(1)}", time.time() - t0
    except Exception as e:
        return name, False, f"setup error: {e}", time.time() - t0

def main():
    ap = argparse.ArgumentParser(description="Mutation tests of the overlapped-job monitors")
    ap.add_argument("--vivado", help="Vivado install dir (contains bin/xvlog)")
    ap.add_argument("-j", type=int, default=4, metavar="N", help="runs at a time (default 4)")
    ap.add_argument("-k", help="only mutations whose name contains this text (the baselines always run)")
    ap.add_argument("--timeout", type=int, default=900, help="seconds per tool step")
    a = ap.parse_args()
    missing = [os.path.relpath(s, ROOT) for s, _ in top_data() if not os.path.exists(s)]
    if missing:
        sys.exit(f"ERROR: {missing[0]} missing -- regenerate with the torch venv: python python/cnn_24.py --task mix20 --stagec")
    muts = [m for m in MUTATIONS if not a.k or a.k in m[0]]
    if not muts:
        sys.exit(f"ERROR: no mutation name contains {a.k!r}")
    jobs = [("baseline_" + tb, [], tb, None) for tb in TBS] + muts
    sim = regress.Xsim(a.vivado)
    print(f"Mutation tests: {len(TBS)} baselines, {len(muts)} mutations, {a.j} at a time, folder {OUT}")
    print("-" * 100)
    bad = 0
    with ThreadPoolExecutor(max(1, a.j)) as ex:
        for (name, ok, text, dt), job in zip(ex.map(lambda j: run_one(j, sim, a.timeout), jobs), jobs):
            word = ("PASS" if ok else "FAIL") if job[3] is None else ("CAUGHT" if ok else "MISSED")
            bad += not ok
            print(f"{word:<7} {name:<22} {dt:6.1f}s  tb={TBS[job[2]][0]:<17} {text}")
            sys.stdout.flush()
    print("-" * 100)
    print(f"MUTATE_RESULT: runs={len(jobs)} bad={bad} {'PASS' if bad == 0 else 'FAIL'}")
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
