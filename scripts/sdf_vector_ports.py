#!/usr/bin/env python3
"""
scripts/sdf_vector_ports.py -- does it matter that xsim drops the wire delays into multi-bit BRAM / DSP inputs?

xsim 2026.1 ignores the SDF wire (INTERCONNECT) delays into vector ports of DSP48E1 / RAMB18E1 / RAMB36E1. This test puts
them back: every such port gets one transport delay per bit (module VDLY, max of the SDF rise and fall value), in a copy
of the Phase 4 simulation netlist. Then the same image is simulated and the activity (SAIF) is compared net by net with
the committed method's run without these delays. Same method as the MODE 2 image 0 test of Phase 4
(results/evidence/phase4_power_gated/faults/vector_ports.txt), now for MODE 1 and for the FC designs.

    python scripts/sdf_vector_ports.py prep  <case> <phase4 root>    # m1 | fbase | s24base -> build/vecport/<case>/
    build/vecport/<case>/run.bat                                     # xvlog, xelab, xsim
    python scripts/sdf_vector_ports.py check <case> <phase4 root>    # result, last line VECPORT_RESULT

The Phase 4 worktree is only read. check needs all of: simulation PASS without timing violations; positive control: every
transition at a monitored vector pin comes exactly its SDF delay after the net; all nets of the old SAIF present.
"""
import os, re, shutil, sys
from bisect import bisect_right
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import check_sdf_delays as g

VIV = r"D:\vivado\2026.1\Vivado"
BLOCKS = ("DSP48E1", "RAMB18E1", "RAMB36E1")
# case: netlist prefix, folder of the run without these delays, testbench top, extra tops, netlist top module
CASES = {
    "m1":      ("build/power_phase4_gated/m1", "build/power_phase4_gated/sim_m1_sdf", "tb_stagec_power", "pinmon ", "stagec_top"),
    "fbase":   ("build/sdf_fix/fc2/fbase", "build/sdf_fix/fc2/sim_fbase_sdf_6ns_img0", "tb_nn", "", "accel_top"),
    "s24base": ("build/sdf_fix/fc2/s24base", "build/sdf_fix/fc2/sim_s24base_sdf_6ns_img0", "tb_nn24", "", "accel24_top"),
}
# MODE 1, image 0: SAIF windows in ns (start, end), as sim_m1_sdf/windows.txt
M1_WIN = (("conv1", 29995, 158735), ("conv2", 158735, 323665), ("fc", 323665, 340255))

VDLY = """
`timescale 1ps/1ps
module VDLY #(parameter N = 1, parameter [16*N-1:0] D = 0) (output reg [N-1:0] o, input [N-1:0] i);
  genvar k;
  generate for (k = 0; k < N; k = k + 1) begin : g
    initial #1 o[k] = i[k];
    always @(i[k]) o[k] <= #(D[16*k +: 16]) i[k];
  end endgenerate
endmodule
"""

def top_module(path, top):
    """The top module of a netlist, parsed by the gate's own parser."""
    text = g.read_text(path)
    m = re.search(r"^module\s+%s\b.*?^endmodule" % re.escape(top), text, re.S | re.M)
    if not m:
        raise SystemExit("module %s not found in %s" % (top, path))
    n = g.Netlist.__new__(g.Netlist)
    n.top = top
    n.t = [(x.lastgroup, x.group()) for x in g.TOK_RE.finditer(m.group(0)[:-len("endmodule")]) if x.lastgroup != "skip"]
    n.t.append(("end", ""))
    n.decl, n.cells = {}, {}
    n._parse()
    return n

def vector_wires(sdf, net):
    """{(instance, pin): {bit: delay ps}} of all SDF wires into multi-bit ports of DSP / BRAM cells."""
    out = {}
    for (inst, pin, bit), v in sdf.wire.items():
        if sdf.cells.get(inst) in BLOCKS and len(net.cells[inst][1][pin]) > 1:
            out.setdefault((inst, pin), {})[bit] = int(max(v) + 0.5)
    return out

def prep(case, p4):
    pre, old, tb, extra, top = CASES[case]
    pre, old = os.path.join(p4, pre), os.path.join(p4, old)
    wd = os.path.join(ROOT, "build", "vecport", case)
    if os.path.exists(wd):
        raise SystemExit(wd + " exists already")
    os.makedirs(wd)
    sdf, net = g.Sdf(pre + "_ren.sdf"), top_module(pre + "_ren.v", top)
    want = vector_wires(sdf, net)
    todo, cnt = dict(want), Counter()

    def inst(m):
        typ, name, body = m.group(1), m.group(2).strip().lstrip("\\"), m.group(0)
        assert sdf.cells.get(name) == typ, (typ, name)
        head = tail = ""
        for i, pin in sorted(k for k in list(todo) if k[0] == name):
            bits = todo.pop((i, pin))
            q = re.search(r"\.%s\(((?:[^()]|\([^()]*\))*)\)" % pin, body)
            assert q, (name, pin)
            n = len(net.cells[name][1][pin])
            assert max(bits) < n and max(bits.values()) < 65536
            d = sum(v << (16 * b) for b, v in bits.items())
            k = cnt["ports"]
            body = body[:q.start()] + ".%s(VD_%d)" % (pin, k) + body[q.end():]
            head += "\n  wire [%d:0] VD_%d;" % (n - 1, k)
            tail += "\n  VDLY #(.N(%d),.D(%d'h%x)) CY4TD_VD%d (.o(VD_%d),.i(%s));" % (n, 16 * n, d, k, k, q.group(1))
            cnt["ports"] += 1; cnt["bits"] += len(bits)
        return head + body + tail

    with open(pre + "_simnet.v", newline="", encoding="utf-8") as f:
        text = f.read().replace("\r\n", "\n")
    text = re.sub(r"(?ms)\n  (%s) #\(.*?\)\) *\n?\s*(\\\S+ |\w+)\s*\n\s+\(\..*?\);" % "|".join(BLOCKS), inst, text)
    if todo:
        raise SystemExit("ports not found in the netlist: %s" % list(todo)[:5])
    with open(os.path.join(wd, "sim.v"), "w", newline="\n", encoding="utf-8") as f:
        f.write(text + VDLY)
    shutil.copy(pre + "_simnet.sdf", os.path.join(wd, "sim.sdf"))
    for n in os.listdir(old):
        if n.endswith(".mem"):
            shutil.copy(os.path.join(old, n), wd)
    tbt = open(os.path.join(old, "tb.v"), encoding="utf-8").read()
    files, steps = "sim.v tb.v", []
    if case == "m1":
        tbt, k = re.subn(r"(parameter\s+NIMG\s*=\s*)\d+|(\bNIMG\s*=\s*)20\b", lambda m: (m.group(1) or m.group(2)) + "1", tbt, count=1)
        assert k == 1, "NIMG not found in tb.v"
        shutil.copy(os.path.join(p4, "build/power_phase4_gated/sim_pins_m1/pinmon.v"), wd)
        files += " pinmon.v"
        t = ["current_scope /tb_stagec_power/dut", "set all [get_objects -r *]", "set objs {}",
             "foreach x $all { if {![string match {*CY4TD_*} $x]} { lappend objs $x } }",
             "set dobjs [get_objects *]", "set pobjs [get_objects /pinmon/*]", "current_scope /",
             'puts "OBJECTS saif [llength $objs] pins [llength $pobjs]"', "run %d ns" % M1_WIN[0][1]]
        for name, a, b in M1_WIN:
            mid = (a + b) // 20 * 10 + 2.5             # one 2 us VCD window in the middle, for the positive control
            t += ["open_saif img0_%s.saif" % name, "log_saif $objs", "run %.3f ns" % (mid - a),
                  "open_vcd %s.vcd" % name, "log_vcd $dobjs", "log_vcd $pobjs", "run 1995.000 ns", "close_vcd",
                  "run %.3f ns" % (b - mid - 1995), "close_saif"]
        with open(os.path.join(wd, "run.tcl"), "w") as f:
            f.write("\n".join(t + ["run all", "puts DONE", "quit"]) + "\n")
        steps = ["run.tcl"]
    else:
        t = open(os.path.join(old, "run.tcl"), encoding="utf-8").read()
        t, k = re.subn(r'open_saif "[^"]*"', 'open_saif "raw.saif"', t)
        assert k == 1
        with open(os.path.join(wd, "run.tcl"), "w") as f:
            f.write(t)
        shutil.copy(os.path.join(old, "vcd.tcl"), wd)
        steps = ["run.tcl", "vcd.tcl"]
    with open(os.path.join(wd, "tb.v"), "w", encoding="utf-8") as f:
        f.write(tbt)
    # same xelab options as the Phase 4 runs
    b = ["@echo off", 'cd /d "%s"' % wd,
         r'call "%s\bin\xvlog.bat" %s "%s\data\verilog\src\glbl.v" < nul > compile.log 2>&1 || exit /b 11' % (VIV, files, VIV),
         r'call "%s\bin\xelab.bat" -debug typical --maxdelay -L simprims_ver -L secureip -transport_int_delays -pulse_r 0 '
         r'-pulse_int_r 0 -pulse_e 0 -pulse_int_e 0 -sdfmax "/%s/dut=sim.sdf" %s %sglbl -s snap < nul > elab.log 2>&1 || exit /b 12' % (VIV, tb, tb, extra)]
    for i, s in enumerate(steps):
        b.append(r'call "%s\bin\xsim.bat" snap -tclbatch %s -onerror quit -onfinish quit -log x%d.log < nul > sim%d.log 2>&1 || exit /b %d'
                 % (VIV, s, i, i, 13 + i))
    with open(os.path.join(wd, "run.bat"), "w") as f:
        f.write("\r\n".join(b + ["exit /b 0"]) + "\r\n")
    print("VECPORT_PREP: %s ports %d bits %d (all SDF wires into multi-bit DSP/BRAM ports)" % (case, cnt["ports"], cnt["bits"]))

# ---------------------------------------------------------------- check
class PinVcd(g.Vcd):
    """VCD with the nets of the design (scope dut) and the pin monitor wires (p<n> or pinmon_p<n>)."""
    def __init__(self, path, decl):
        head, _, body = g.read_text(path).partition("$enddefinitions")
        self.wave, ids, scope = {}, {}, []
        for line in head.split("\n"):
            q = line.split()
            if line.startswith("$scope"):
                scope.append(q[2])
            elif line.startswith("$upscope"):
                scope.pop()
            elif line.startswith("$var"):
                m = g.VAR_RE.match(line.strip())
                width, ident, name = int(m.group(1)), m.group(2), m.group(3).lstrip("\\")
                pin = re.fullmatch(r"(?:pinmon_)?p(\d+)", name)
                if pin and (scope[-1] == "pinmon" or name.startswith("pinmon_")):
                    keys = [("PIN", int(pin.group(1)))]
                elif scope[-1] == "dut" and name in decl:
                    r = decl[name] or (0, 0)
                    keys = [(name, x) for x in range(r[0], r[1] - 1, -1)]
                    if len(keys) != width:
                        continue
                else:                                   # VD_<n>, testbench signals, inside of a cell
                    keys = [("OTHER", ident, x) for x in range(width)]
                for k in keys:
                    self.wave[k] = ([], [])
                ids.setdefault(ident, []).append((width, [self.wave[k] for k in keys]))
        self.end = self._body(body, ids)

SAIF_RE = re.compile(r"^( *)\((\S+(?: \S+)*?)\s+\(T0 (\d+)\) \(T1 (\d+)\) \(TX (\d+)\) \(TZ (\d+)\) \(TB (\d+)\) \(TC (\d+)\)")

def saif(path):
    d, sc, tc = {}, {}, 0
    for l in open(path, encoding="latin-1"):
        tc += l.count("(TC ")
        m = re.match(r"^( *)\(INSTANCE\s+(.*?)\s*$", l)
        if m:
            n = len(m.group(1))
            sc = {k: v for k, v in sc.items() if k < n}
            sc[n] = m.group(2).split("\\(")[0]
            continue
        m = SAIF_RE.match(l)
        if m:
            k = ("/".join(sc[x] for x in sorted(sc)), m.group(2))
            assert k not in d, k
            d[k] = tuple(map(int, m.groups()[2:]))      # T0 T1 TX TZ TB TC
    if len(d) < 500 or len(d) != tc:
        raise SystemExit("%d nets understood of %d in %s" % (len(d), tc, path))
    return d

def check(case, p4):
    pre, old, tb, _, top = CASES[case]
    pre, old = os.path.join(p4, pre), os.path.join(p4, old)
    wd = os.path.join(ROOT, "build", "vecport", case)
    logs = "".join(open(os.path.join(wd, n), errors="replace").read() for n in sorted(os.listdir(wd)) if re.fullmatch(r"(sim\d|elab)\.log", n))
    bad = []
    print("== %s: %s, image 0" % (case, {"m1": "whole CNN, dense model alone (MODE 1)", "fbase": "FC layer, dense", "s24base": "FC layer, 2:4"}[case]))
    res = re.findall(r"^(?:PWR_RESULT|NN_RESULT):.*", logs, re.M)
    viol = len(re.findall(r"timing violation|\$(?:setup|hold|setuphold|width|recovery|removal)\b.*(?:violation|failed)", logs, re.I))
    skip = len(re.findall(r"XSIM 43-3477", logs))
    print("1. simulation: %s | timing violations %d, cells without SDF %d" % (sorted(set(res)), viol, skip))
    # every xsim run must have ended by itself (the front end can stop early)
    runs = [n for n in sorted(os.listdir(wd)) if re.fullmatch(r"sim\d\.log", n)]
    ended = [n for n in runs if "Exiting xsim" in open(os.path.join(wd, n), errors="replace").read()]
    if len(runs) != (1 if case == "m1" else 2) or ended != runs:
        bad.append("an xsim run did not end normally")
    if not res or not all("errs=0" in r for r in res) or viol or skip:
        bad.append("simulation")
    # positive control
    sdf, net = g.Sdf(pre + "_ren.sdf"), top_module(pre + "_ren.v", top)
    want = vector_wires(sdf, net)
    mon = {}
    for l in open(os.path.join(wd, "pinmon.v" if case == "m1" else "tb.v"), encoding="utf-8"):
        m = re.search(r"wire (?:pinmon_)?p(\d+) *= *(?:\w+\.)?dut\.\\?(\S+) *\.(\w+)(?:\[(\d+)\])?;", l)
        if m and (m.group(2), m.group(3)) in want and int(m.group(4) or 0) in want[m.group(2), m.group(3)]:
            mon[int(m.group(1))] = (m.group(2), m.group(3), int(m.group(4) or 0))
    tot, act = Counter(), set()
    vcds = sorted(n for n in os.listdir(wd) if n.endswith(".vcd"))
    if len(vcds) != (3 if case == "m1" else 1):
        bad.append("VCD files: %s" % vcds)
    for f in vcds:
        v = PinVcd(os.path.join(wd, f), net.decl)
        t0 = min(w[0][0] for w in v.wave.values() if w[0]) + 10000
        if case != "m1":
            t0 = max(t0, 192000)                        # after the reset, as in the FC gate
        for n, (inst, pin, bit) in mon.items():
            c = net.cells[inst][1][pin]
            k = c[len(c) - 1 - bit]
            if k is None:
                continue
            if tuple(k) not in v.wave or ("PIN", n) not in v.wave:
                tot["not in the VCD"] += 1
                continue
            a, o = v.wave[tuple(k)], v.wave["PIN", n]
            d = want[inst, pin][bit]
            for j in range(bisect_right(o[0], t0), len(o[0])):
                act.add(n)
                T, x = o[0][j], o[1][j]
                q = bisect_right(a[0], T - d + 1.001) - 1
                # the net must have changed to the same value exactly d earlier
                ok = False
                while q >= 0 and a[0][q] >= T - d - 1.001:
                    ok |= a[1][q] == x
                    q -= 1
                tot["with SDF delay" if ok else "OTHER"] += 1
            # the other direction: every change of the net arrives at the pin
            for j in range(bisect_right(a[0], t0), len(a[0])):
                T = a[0][j] + d
                if T > v.end - 2:
                    break
                q = bisect_right(o[0], T + 1.001) - 1
                tot["net changes arrived" if q >= 0 and o[0][q] >= T - 1.001 else "net changes LOST"] += 1
    print("2. positive control: %d of %d wires monitored, %d active, delays %d..%d ps, pin transitions: %s"
          % (len(mon), sum(map(len, want.values())), len(act), min(min(b.values()) for b in want.values()),
             max(max(b.values()) for b in want.values()), dict(tot)))
    if len(mon) != sum(map(len, want.values())) or tot["OTHER"] or tot["net changes LOST"] or tot["not in the VCD"] or tot["with SDF delay"] < 1000:
        bad.append("positive control")
    # activity
    print("3. activity with the delays (B) against the Phase 4 run without them (A)")
    tc_diff = 0
    for n in (["img0_%s.saif" % w[0] for w in M1_WIN] if case == "m1" else ["raw.saif"]):
        a, b = saif(os.path.join(old, n)), saif(os.path.join(wd, n))
        if set(a) - set(b):
            bad.append("%s: %d nets missing" % (n, len(set(a) - set(b))))
        extra = {k for k in set(b) - set(a) if not k[1].lstrip("\\").startswith("VD_")}
        if extra:
            bad.append("%s: unexpected nets %s" % (n, sorted(extra)[:2]))
        c = set(a) & set(b)
        dt = [k for k in c if a[k][5] != b[k][5]]
        df = [k for k in c if a[k] != b[k]]
        real = [k for k in df if "UNCONNECTED" not in k[1]]
        tc_diff += len(dt)
        print("   %-15s nets %d | total toggles A %d B %d | nets with another toggle count: %d | with another T0/T1/TX/TZ/TB only: %d, of them connected %d"
              % (n, len(c), sum(a[k][5] for k in c), sum(b[k][5] for k in c), len(dt), len(df) - len(dt), len([k for k in real if k not in dt])))
        for k in sorted(df, key=lambda k: -max(abs(x - y) for x, y in zip(a[k], b[k])))[:8]:
            print("      %s A %s B %s (T0 T1 TX TZ TB TC, ps)" % (k[1], a[k], b[k]))
    print("VECPORT_RESULT: %s %s nets_with_changed_toggles=%d" % (case, "INVALID (" + "; ".join(bad) + ")" if bad else "VALID", tc_diff))
    return 1 if bad else 0

if __name__ == "__main__":
    if len(sys.argv) != 4 or sys.argv[1] not in ("prep", "check") or sys.argv[2] not in CASES:
        sys.exit(__doc__)
    sys.exit({"prep": prep, "check": check}[sys.argv[1]](sys.argv[2], sys.argv[3]))
