#!/usr/bin/env python3
# scripts/check_sdf_cnn.py -- gate for the whole-CNN post-route simulation with cell delays (power_phase4_gated.tcl)
#
# Same idea and same limits as scripts/check_sdf_delays.py (FC layer), whose parsers and checks are imported. Extra here:
#   * hierarchical netlist (RAM32* sub-modules), more cell types, many short VCD windows
#   * wire delays are included everywhere a cell has a path to its output: LUT, MUXF7 and CARRY4 inputs, clock pins and RAM32
#     read addresses. Pins without such a path (D, CE, R of flip-flops, RAM and DSP data, address and enable pins) cannot be
#     seen here; their wire delays are checked by scripts/check_sdf_pins.py
#   * CARRY4 is checked like every other cell: every transition must be exact
#   * settled logic: before every rising clock edge each LUT, MUXF7 and CARRY4 output must equal its logic function
#   * X / Z time in every SAIF, parameters, cycle count, clock period and window lengths
# --netlist and --sdf are the renamed pair BEFORE the carry step, so all delays are compared with Vivado's own SDF.
#
# The last line is exactly one "SDF_GATE: PASS ..." or "SDF_GATE: FAIL <reasons>"; exit code 0 / 1. Anything missing,
# empty or not understood is a FAIL, and so is a crash.
import argparse
import glob
import multiprocessing
import os
import re
import sys
import time
from bisect import bisect_left, bisect_right
from collections import Counter, defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_sdf_delays as g  # noqa: E402

GateError = g.GateError
RAM32_TYPES = {"RAMD32", "RAMS32"}
CLOCKED = g.CLOCKED_TYPES | RAM32_TYPES | {"SRL16E"}
LOGIC_TYPES = g.LUT_TYPES | {"MUXF7", "CARRY4"}
WIRE_DROP_TYPES = g.LUT_TYPES | {"MUXF7"}
OUT_PINS = dict(g.OUT_PINS)
OUT_PINS.update({"MUXF7": ("O",), "RAMD32": ("O",), "RAMS32": ("O",), "SRL16E": ("Q",)})
SETTLE_PS = 100                      # settled logic is sampled this long before a rising clock edge at the port
SKIP_EDGES = 2                       # ... but not at the first edges of a VCD window
T0_AFTER_PS = 10000                  # transitions are judged from this time after the start of a VCD window
MIN_CLOCK_EXAMPLES = 6
MAX_WORKERS = 4
TB = "tb_stagec_power"


def is_net(b):
    """Pin bits are (net, bit), or '0' / '1' / 'x' for a constant."""
    return type(b) is tuple


def inner(b):
    """Net inside a RAM32* sub-module that is not connected to a net of the top module."""
    return b[0].startswith("?")


# ------------------------------------------------------------------------------------------------ netlist
def const_bits(s):
    width, rest = s.split("'")
    rest = rest.lstrip("sS")
    base, digits = rest[0].lower(), rest[1:].replace("_", "")
    n = int(width) if width else 32
    if re.search(r"[xXzZ?]", digits):
        return ["x"] * n
    val = int(digits, {"b": 2, "o": 8, "d": 10, "h": 16}[base])
    return list(format(val & ((1 << n) - 1), "0%db" % n))


class Module(g.Netlist):
    """One module, parsed by the FC gate's parser; constants keep their value and LUTs their INIT."""

    def __init__(self, name, text):
        self.top = name
        self.t = [(m.lastgroup, m.group()) for m in g.TOK_RE.finditer(text) if m.lastgroup != "skip"]
        self.t.append(("end", ""))
        self.decl, self.cells, self.init = {}, {}, {}
        self._parse()
        self.assigns, self.ports = [], set()
        for i, tok in enumerate(self.t):
            if tok == ("id", "assign"):
                lhs, k = self._expr(i + 1)
                rhs, _ = self._expr(self._want(k, "="))
                if len(lhs) != len(rhs):
                    raise GateError("netlist: assign with different widths in " + name)
                self.assigns += list(zip(lhs, rhs))
            elif tok[0] == "id" and tok[1] in ("input", "output", "inout"):
                k = i + 1
                if self.t[k] == ("sym", "["):
                    k = self._range(k)[2]
                self.ports.add(self._name(k)[0])
        del self.t

    def _expr(self, i):
        kind, s = self.t[i]
        if kind == "const":
            return const_bits(s), i + 1
        return super()._expr(i)

    def _instance(self, i):
        init = None
        if self.t[i][1] in g.LUT_TYPES and self.t[i + 1] == ("sym", "#"):
            k = i + 2
            while self.t[k][1] != "INIT":
                if self.t[k] == ("sym", ";") or self.t[k][0] == "end":
                    raise GateError("LUT without INIT")
                k += 1
            if self.t[k + 2][0] != "const":
                raise GateError("LUT INIT not understood")
            init = "".join(const_bits(self.t[k + 2][1]))
        end = super()._instance(i)
        if init is not None:
            if "x" in init:
                raise GateError("LUT INIT with X")
            self.init[next(reversed(self.cells))] = int(init, 2)
        return end


class Net:
    """Netlist with the one-level RAM32* sub-modules flattened: instance names <sub-module instance>/<cell>."""

    def __init__(self, path, top="stagec_top"):
        text = g.read_text(path)
        mods = {}
        for m in re.finditer(r"^module\s+([^\s(;]+).*?^endmodule", text, re.S | re.M):
            if m.group(1) != "glbl":
                mods[m.group(1)] = Module(m.group(1), m.group(0)[:-len("endmodule")])
        if top not in mods:
            raise GateError("netlist has no module " + top)
        t = mods[top]
        self.top, self.decl, self.init = top, t.decl, t.init
        self.cells, self.used = {}, set()
        for p in t.ports:
            rng = t.decl[p]
            self.used |= {(p, b) for b in (range(rng[1], rng[0] + 1) if rng else (0,))}
        for inst, (ctype, pins) in t.cells.items():
            for conn in pins.values():
                self.used.update(b for b in conn if is_net(b))
            if ctype not in mods:
                self.cells[inst] = (ctype, pins)
                continue
            sub = mods[ctype]
            port = {}
            for pin, conn in pins.items():
                rng = sub.decl[pin]
                bits = range(rng[0], rng[1] - 1, -1) if rng else (0,)
                if conn and len(conn) != len(bits):
                    raise GateError("netlist: width of %s/%s" % (inst, pin))
                port.update(((pin, b), o) for b, o in zip(bits, conn))
            alias = {}
            for lhs, rhs in sub.assigns:
                if lhs in port:
                    alias[rhs] = port[lhs]
                elif rhs in port:
                    alias[lhs] = port[rhs]

            def resolve(b):
                if not is_net(b):
                    return b
                return alias.get(b, port.get(b, ("?" + inst + "/" + b[0], b[1])))
            for name, (ct, p) in sub.cells.items():
                if ct in mods:
                    raise GateError("netlist: more than one level of sub-modules")
                self.cells[inst + "/" + name] = (ct, {k: [resolve(b) for b in v] for k, v in p.items()})
        if not self.cells:
            raise GateError("netlist has no cells")

    is_vector = g.Netlist.is_vector


# ------------------------------------------------------------------------------------------------ check plan
def build_plan(net, sdf):
    """Every observable output bit with its SDF paths, as plain tuples (sent once to every worker)."""
    plan, logic, hidden = [], [], []
    for inst in sorted(net.cells):
        ctype, pins = net.cells[inst]
        if ctype not in OUT_PINS:
            continue                         # reported as an unknown type
        for pin in OUT_PINS[ctype]:
            conn = pins.get(pin, [])
            for pos, key in enumerate(conn):
                if not is_net(key) or g.unconnected(key[0]):
                    continue
                bit = len(conn) - 1 - pos
                if inner(key):
                    hidden.append((inst, pin))
                    continue
                paths = []
                for (sname, shi, slo), (dname, dhi, dlo), rise, fall in sdf.iopath.get(inst, ()):
                    if dname != pin or not (dhi is None or dlo <= bit <= dhi):
                        continue
                    if sname not in pins:
                        raise GateError("SDF pin %s/%s is not in the netlist" % (inst, sname))
                    src = pins[sname]
                    for b in g.bit_list(shi, slo, len(src)):
                        k = src[len(src) - 1 - b]
                        if not is_net(k):
                            continue
                        if inner(k):
                            raise GateError("input %s/%s is not on a top-level net" % (inst, sname))
                        wire = sdf.wire.get((inst, sname, b), (0.0, 0.0))
                        label = sname if len(src) == 1 else "%s[%d]" % (sname, b)
                        paths.append((k, label, (rise, fall), wire, sname in g.CLOCK_PINS and ctype in CLOCKED))
                if ctype in LOGIC_TYPES:
                    logic.append((len(plan), logic_inputs(net, inst, ctype, pins), net.init.get(inst)))
                plan.append((inst, ctype, pin, bit, key, net.is_vector(key[0]), paths))
    return plan, logic, hidden


def logic_inputs(net, inst, ctype, pins):
    def bits(pin, n):
        conn = pins.get(pin, [])
        if len(conn) != n:
            raise GateError("pin %s/%s has %d bits, expected %d" % (inst, pin, len(conn), n))
        return tuple(reversed(conn))
    if ctype == "CARRY4":
        return bits("CI", 1) + bits("CYINIT", 1) + bits("DI", 4) + bits("S", 4)
    if ctype == "MUXF7":
        return bits("I0", 1) + bits("I1", 1) + bits("S", 1)
    if inst not in net.init:
        raise GateError("no INIT for " + inst)
    return tuple(bits("I%d" % i, 1)[0] for i in range(int(ctype[3:])))


# ------------------------------------------------------------------------------------------------ one VCD window
class CnnPath(g.Path):
    """Path with the wire delay always included, also for clocked cells and clock pins."""
    __slots__ = ()

    def __init__(self, wave, pin, io, wire, clock):
        super().__init__(wave, pin, io, wire, clock, True)

    def options(self, val):
        io = self.io[0 if val == "1" else 1]
        if self.clock:
            return (("1", io, self.wire[0]),)
        return (("1", io, self.wire[0]), ("0", io, self.wire[1]))


WORK = {}


def init_worker(plan, logic, decl, used, period):
    WORK.update(plan=plan, logic=logic, decl=decl, used=used, period=period)


def is_exact(t, opts):
    for times, vals, need, d in opts:
        i = bisect_right(times, t - d + g.TOL_PS) - 1
        lo = t - d - g.TOL_PS
        while i >= 0 and times[i] >= lo:
            if vals[i] == need or vals[i] not in "01":
                return True
            i -= 1
    return False


def check_window(path):
    """All checks of one VCD window. Returns plain data."""
    vcd = g.Vcd(path, WORK["decl"])
    waves = vcd.wave
    first = min(w[0][0] for w in waves.values() if w[0])
    t0 = first + T0_AFTER_PS
    res = {"file": os.path.basename(path), "first": first, "end": vcd.end, "stats": {}, "active": set(), "early": 0.0,
           "drop": set(), "bad": [], "nbad": 0, "missing": set(), "sample": [], "clock": []}
    stats = defaultdict(Counter)
    nclock = Counter()
    for inst, ctype, pin, bit, key, vector, ppaths in WORK["plan"]:
        wave = waves.get(key)
        if wave is None:
            res["missing"].add(key)
            continue
        paths = []
        for k, label, io, wire, clock in ppaths:
            if k in waves:
                paths.append(CnnPath(waves[k], label, io, wire, clock))
            else:
                res["missing"].add(k)
        times, vals = wave
        start = bisect_right(times, t0)
        if start == len(times):
            continue
        opts = {v: [(p.times, p.vals, need, io + w) for p in paths for need, io, w in p.options(v)] for v in "01"}
        st = stats[ctype]
        sampled = not vector and (ctype in g.FF_TYPES or ctype in g.LUT_TYPES)
        window = max([max(p.io) + max(p.wire) for p in paths] or [0.0]) + 100.0
        obs = defaultdict(set)
        n = good = seen = 0
        for i in range(start, len(times)):
            t, val = times[i], vals[i]
            if val not in "01":
                continue                     # X and Z are reported by check F
            n += 1
            if is_exact(t, opts[val]):
                kind, early = "exact", 0.0
                good += 1
            else:
                kind, early = g.classify(t, val, paths, vector and ctype != "CARRY4", ctype in WIRE_DROP_TYPES)
            st[kind] += 1
            if kind == "bus_early":
                res["early"] = max(res["early"], early)
            elif kind == "wire_drop":
                res["drop"].add(inst)
            elif kind == "unexplained":
                res["nbad"] += 1
                if len(res["bad"]) < 5:
                    o = g.observe(t, paths, window)
                    res["bad"].append("%s %s/%s[%d] net %s[%d] -> %s at %d ps, %s" % (
                        ctype, inst, pin, bit, key[0], key[1], val, t,
                        "observed %d ps after %s, SDF %.0f" % (o[1], o[0].pin, max(o[0].io) + max(o[0].wire))
                        if o else ("no SDF path" if not paths else "no input transition fits")))
            if sampled and seen < 3:
                o = g.observe(t, paths, window)
                if o:
                    seen += 1
                    obs[o[0].pin].add(int(o[1]))
            if ctype in CLOCKED and kind == "exact" and nclock[ctype] < 6 and n == 1:
                for p in paths:
                    e = p.find(0, t, "1") if p.clock else None
                    if e is not None:
                        nclock[ctype] += 1
                        res["clock"].append((ctype, inst, "%s[%d]" % (pin, bit), p.pin, p.wire[0],
                                             p.io[0 if val == "1" else 1], int(t - e)))
                        break
        st["transitions"] += n
        if n:
            res["active"].add((ctype, inst))
            if sampled:
                res["sample"].append({
                    "type": ctype, "inst": inst, "pin": pin, "bit": bit, "n": n, "good": good, "obs": dict(obs),
                    "sdf": {p.pin: max(p.io) + max(p.wire) for p in paths},
                    "cq": max([max(p.io) for p in paths if p.clock] or [0.0])})
    res["stats"] = {k: dict(v) for k, v in stats.items()}
    window_x(res, waves, t0)
    window_clock_and_logic(res, waves, first)
    return res


def window_x(res, waves, t0):
    used, bad, nlw, loose = WORK["used"], [], 0, 0
    for key, (times, vals) in waves.items():
        i = bisect_right(times, t0)
        if i > 0 and vals[i - 1] in "01" and all(v in "01" for v in vals[i:]):
            continue
        if g.unconnected(key[0]):
            nlw += 1
        elif key not in used:
            loose += 1
        else:
            bad.append("%s[%d]" % key)
    res["x"] = (sorted(bad)[:10], len(bad), nlw, loose)


def window_clock_and_logic(res, waves, first):
    clk = waves.get(("clk", 0))
    if clk is None:
        raise GateError("net clk is not in the VCD")
    edges = [t for t, v in zip(*clk) if v == "1" and t > first]
    res["edges"] = len(edges)
    res["period_bad"] = sum(b - a != WORK["period"] for a, b in zip(edges, edges[1:]))
    samples = [t - SETTLE_PS for t in edges[SKIP_EDGES:]]
    n = len(samples)
    full = (1 << n) - 1
    cache = {"0": (0, 0), "1": (full, 0), "x": (0, full)}

    def masks(key):
        """(ones, unknowns): bit i belongs to sample i."""
        m = cache.get(key)
        if m is None:
            times, vals = waves[key]
            ones, known = 0, 0
            lo = bisect_left(samples, times[0]) if times else n
            for i, v in enumerate(vals):
                hi = bisect_left(samples, times[i + 1]) if i + 1 < len(times) else n
                if hi > lo and v in "01":
                    seg = (1 << hi) - (1 << lo)
                    known |= seg
                    if v == "1":
                        ones |= seg
                lo = hi
            m = cache[key] = (ones, full ^ known)
        return m

    checks = Counter()
    unknown = flight = nwrong = 0
    wrong = []
    for index, inputs, init in WORK["logic"]:
        inst, ctype, pin, bit, key, _, ppaths = WORK["plan"][index]
        if key not in waves or any(is_net(k) and k not in waves for k in inputs):
            continue                         # already reported as missing
        ones, skip = masks(key)
        v = []
        for k in inputs:
            a, u = masks(k)
            v.append(a)
            skip |= u
        if ctype == "CARRY4":
            c = v[0] | v[1]
            for b in range(bit + 1):
                s = v[6 + b]
                out = s ^ c
                c = (s & c) | (v[2 + b] & (full ^ s))
            if pin == "CO":
                out = c
        elif ctype == "MUXF7":
            out = (v[2] & v[1]) | ((full ^ v[2]) & v[0])
        else:
            level = [full if init >> i & 1 else 0 for i in range(1 << len(v))]
            for a in v:
                na = full ^ a
                level = [(level[i + 1] & a) | (level[i] & na) for i in range(0, len(level), 2)]
            out = level[0]
        checks[ctype] += n - bin(skip).count("1")
        unknown += bin(skip).count("1")
        diff = (out ^ ones) & (full ^ skip)
        if diff:
            reach = max([max(io) + max(w) for _, _, io, w, _ in ppaths] or [0.0]) + 2
            for i in range(n):
                if diff >> i & 1:
                    s = samples[i]
                    # an input edge that has not reached the output yet is no error; a stable wrong value is
                    if any(bisect_right(waves[p[0]][0], s) > bisect_left(waves[p[0]][0], s - reach) for p in ppaths):
                        flight += 1
                        continue
                    nwrong += 1
                    if len(wrong) < 5:
                        wrong.append("%s %s/%s[%d] is %d, expected %d at %d ps" % (
                            ctype, inst, pin, bit, ones >> i & 1, out >> i & 1, s))
    res["logic"] = {"samples": n, "checks": dict(checks), "unknown": unknown, "flight": flight, "nwrong": nwrong,
                    "wrong": wrong}


# ------------------------------------------------------------------------------------------------ reports
def report_transitions(rep, net, results, hidden):
    rep.out("C. Delay of every output transition in %d VCD windows (net to net, wire + cell, SDF MAX column, tolerance 1 ps)"
            % len(results))
    cells = Counter(c[0] for c in net.cells.values())
    active = Counter(t for t, _ in set().union(*(r["active"] for r in results)))
    stats = defaultdict(Counter)
    for r in results:
        for t, s in r["stats"].items():
            stats[t].update(s)
    cols = ("transitions", "exact", "bus_early", "wire_drop", "unexplained")
    rep.out("   %-10s %6s %7s %12s %10s %10s %10s %12s" % (("type", "cells", "active") + cols))
    total, everything = Counter(), Counter()
    for t in sorted(cells):
        s = stats[t]
        rep.out("   %-10s %6d %7d %12d %10d %10d %10d %12d" % ((t, cells[t], active[t]) + tuple(s[c] for c in cols)))
        everything.update(s)
        if t not in ("BUFG", "CARRY4"):
            total.update(s)
    drops = set().union(*(r["drop"] for r in results))
    n = total["transitions"]
    rep.out("   all types: %d transitions, %d exact. Largest bus_early %.0f ps, wire_drop in %d cells%s" % (
        everything["transitions"], everything["exact"], max(r["early"] for r in results), len(drops),
        (": " + ", ".join(sorted(drops)[:10])) if drops else ""))
    rep.out("   The limits for bus_early and wire_drop use the %d transitions without BUFG and CARRY4, as in the FC gate." % n)
    rep.out("   Output bits inside RAM32* sub-modules without a top-level net (not in the VCD, not checked): %d" % len(hidden))
    unexplained = sum(r["nbad"] for r in results)
    for line in [x for r in results for x in r["bad"]][:10]:
        rep.out("      unexplained: " + line)
    if n == 0:
        rep.fail("no output transitions in the VCD windows")
    if unexplained:
        rep.fail("%d transitions do not match the SDF delays" % unexplained)
    if total["bus_early"] > g.BUS_EARLY_MAX_FRACTION * n:
        rep.fail("bus_early %.2f%% of transitions (limit %.0f%%)"
                 % (100.0 * total["bus_early"] / max(n, 1), 100 * g.BUS_EARLY_MAX_FRACTION))
    if total["wire_drop"] > g.WIRE_DROP_MAX_FRACTION * n:
        rep.fail("wire_drop %.2f%% of transitions (limit %.1f%%)"
                 % (100.0 * total["wire_drop"] / max(n, 1), 100 * g.WIRE_DROP_MAX_FRACTION))
    if len(drops) > g.WIRE_DROP_MAX_CELLS:
        rep.fail("wire_drop in %d cells (limit %d)" % (len(drops), g.WIRE_DROP_MAX_CELLS))
    carry = stats["CARRY4"]
    if carry["exact"] != carry["transitions"]:
        rep.fail("CARRY4: only %d of %d transitions exact" % (carry["exact"], carry["transitions"]))
    missing = set().union(*(r["missing"] for r in results))
    if missing:
        rep.fail("%d connected net bits are not in the VCD, first %s[%d]" % ((len(missing),) + sorted(missing)[0]))
    unknown = sorted(set(cells) - set(OUT_PINS) - g.NO_DELAY_TYPES)
    if unknown:
        rep.fail("cell types without a delay check: " + " ".join(unknown))
    return everything


def report_sample(rep, results):
    merged = {}
    for r in results:
        for s in r["sample"]:
            m = merged.setdefault((s["inst"], s["pin"], s["bit"]), dict(s, n=0, good=0, obs=defaultdict(set)))
            m["n"] += s["n"]
            m["good"] += s["good"]
            for k, v in s["obs"].items():
                m["obs"][k] |= v
    rows = list(merged.values())
    counts = g.check_sample(rep, {"sample": rows})
    rep.out("   (added up over all VCD windows; here the values also include the wire delay into the pin)")
    cq = {r["cq"] for r in rows if r["type"] in g.FF_TYPES and r["good"] == r["n"]}
    if len(cq) < g.MIN_FF_DELAY_VALUES:
        rep.fail("strict sample: only %d different flip-flop clock-to-Q values (need %d)" % (len(cq), g.MIN_FF_DELAY_VALUES))
    rep.out("   Clocked cells: clock wire + clock-to-output delay from the SDF against the simulation (ps)")
    rep.out("   %-9s %-52s %-10s %-10s %8s %8s %8s %9s" % (
        "type", "instance", "output", "clock pin", "wire", "cell", "sum", "observed"))
    types = defaultdict(dict)
    for r in results:
        for ex in r["clock"]:
            types[ex[0]].setdefault(ex[1], ex)
    picked = sorted(g.interleave([[types[t][i] for i in sorted(types[t])] for t in sorted(types)], 14))
    for ctype, inst, out, pin, wire, io, seen in picked:
        rep.out("   %-9s %-52s %-10s %-10s %8.0f %8.0f %8.0f %9d" % (ctype, inst, out, pin, wire, io, wire + io, seen))
    if len(picked) < MIN_CLOCK_EXAMPLES:
        rep.fail("only %d examples of clocked cells (need %d)" % (len(picked), MIN_CLOCK_EXAMPLES))
    return counts


def report_x(rep, results):
    rep.out("F. X and Z on the nets of dut")
    n = sum(r["x"][1] for r in results)
    rep.out("   VCD windows: %d connected net bits X or Z after the start of a window" % n)
    rep.out("   excluded, largest number in one window: %d bits of unconnected outputs (NLW_*_UNCONNECTED), "
            "%d bits that no cell pin and no top port uses" % (max(r["x"][2] for r in results), max(r["x"][3] for r in results)))
    if n:
        names = sorted({x for r in results for x in r["x"][0]})
        for x in names[:20]:
            rep.out("      " + x)
        rep.fail("%d net bits X or Z in the VCD windows, first %s" % (n, names[0]))


def report_logic(rep, results):
    rep.out("H. Settled logic: LUT, MUXF7 and CARRY4 outputs against their logic function, %d ps before every rising clock"
            % SETTLE_PS)
    rep.out("   edge at the port, without the first %d edges of a window" % SKIP_EDGES)
    checks, logic = Counter(), [r["logic"] for r in results]
    for x in logic:
        checks.update(x["checks"])
    for t in sorted(checks):
        rep.out("   %-8s %10d checks" % (t, checks[t]))
    wrong = sum(x["nwrong"] for x in logic)
    rep.out("   total    %10d checks at %d clock edges: %d wrong, %d not judged because an input edge was still on its way, "
            "%d skipped (X)" % (sum(checks.values()), sum(x["samples"] for x in logic), wrong,
                                sum(x["flight"] for x in logic), sum(x["unknown"] for x in logic)))
    for line in [w for x in logic for w in x["wrong"]][:10]:
        rep.out("      " + line)
    if wrong:
        rep.fail("%d settled logic values are wrong" % wrong)
    if not checks["CARRY4"] or not any(checks[t] for t in g.LUT_TYPES):
        rep.fail("no settled logic checks")
    return sum(checks.values())


# ------------------------------------------------------------------------------------------------ SAIF
SAIF_NET = re.compile(r"^[ \t]*\((\S+)(?: (\\\[\d+\\\]))?\s+\(T0 \d+\) \(T1 \d+\) \(TX (\d+)\) \(TZ (\d+)\) \(TB \d+\) \(TC (\d+)\)",
                      re.M)


def saif_key(raw, index):
    """SAIF net name -> (net, bit) as in the netlist."""
    if raw.startswith("\\\\"):               # \\escaped\name\  with an optional \[bit\]
        if not raw.endswith("\\"):
            raise GateError("SAIF name not understood: " + raw)
        return g.unescape(raw[2:-1]), int(index[2:-2]) if index else 0
    m = re.match(r"(.+)\\\[(\d+)\\\]$", raw)
    if m:
        return m.group(1), int(m.group(2))
    return raw, 0


def read_windows(path):
    words = [w for line in g.read_text(path).split("\n") if not line.startswith("#") for w in line.split()]
    if not words or len(words) % 3:
        raise GateError("windows file not understood")
    return {words[i]: (int(round(float(words[i + 1]) * 1000)), int(round(float(words[i + 2]) * 1000)))
            for i in range(0, len(words), 3)}


def check_saifs(rep, files, windows, net, nimg):
    rep.out("   SAIF windows: %d files, expected %d" % (len(files), 3 * nimg))
    names = {os.path.splitext(os.path.basename(f))[0]: f for f in files}
    if len(windows) != 3 * nimg or set(names) != set(windows) or len(files) != len(names):
        rep.fail("SAIF files and SAIF windows do not agree (%d files, %d windows, expected %d)"
                 % (len(files), len(windows), 3 * nimg))
    cache, bad, excluded = {}, Counter(), [0, 0]
    wrong_len, wrong_top, short = [], [], []
    for name in sorted(names):
        text = g.read_text(names[name])
        parts = re.split(r"\(INSTANCE\s+", text)
        heads = [p.split("\n", 1)[0].strip() for p in parts]
        if heads[1:3] != [TB, "dut"] or "CY4TD" in text:
            wrong_top.append(name)
            continue
        m = re.search(r"\(DURATION\s+(\d+)\)", parts[0])
        if not m or name not in windows or int(m.group(1)) != windows[name][1]:
            wrong_len.append(name)
        seen, count, nlw, loose = set(), 0, 0, 0
        for m in SAIF_NET.finditer(parts[2]):
            count += 1
            raw = m.group(1, 2)
            key = cache.get(raw)
            if key is None:
                key = cache[raw] = saif_key(*raw)
            seen.add(key)
            if m.group(3) != "0" or m.group(4) != "0":
                if g.unconnected(key[0]):
                    nlw += 1
                elif key not in net.used:
                    loose += 1
                else:
                    bad["%s[%d]" % key] += 1
        for head, part in zip(heads[3:], parts[3:]):
            for m in SAIF_NET.finditer(part):
                count += 1
                if m.group(3) != "0" or m.group(4) != "0":
                    bad["%s/%s" % (head, m.group(1))] += 1
        if count != text.count("(T0 "):
            raise GateError("%s: %d of %d SAIF nets understood" % (name, count, text.count("(T0 ")))
        lost = [k for k in net.used if k not in seen]
        if lost:
            short.append("%s (%d bits, first %s[%d])" % ((name, len(lost)) + sorted(lost)[0]))
        excluded = [max(excluded[0], nlw), max(excluded[1], loose)]
    rep.out("   connected net bits with X or Z time: %d" % len(bad))
    rep.out("   excluded, largest number in one SAIF: %d bits of unconnected outputs, %d bits that no cell pin and no top "
            "port uses" % tuple(excluded))
    for k in sorted(bad)[:20]:
        rep.out("      %s in %d windows" % (k, bad[k]))
    if bad:
        rep.fail("%d connected net bits have X or Z time in a SAIF, first %s" % (len(bad), sorted(bad)[0]))
    if wrong_top:
        rep.fail("SAIF scope is not plain %s/dut or holds carry model nets: %s" % (TB, wrong_top[0]))
    if wrong_len:
        rep.fail("%d SAIF durations differ from their windows, first %s" % (len(wrong_len), wrong_len[0]))
    if short:
        rep.fail("connected nets are missing in %d SAIFs, first %s" % (len(short), short[0]))


# ------------------------------------------------------------------------------------------------ parameters
def check_parameters(rep, args, sim, windows, results):
    rep.out("P. Parameters, result line, clock and windows")
    want = {"MODE": args.mode, "NIMG": args.nimg, "PERIOD_PS": args.period_ps, "T0": args.t0_cyc, "SLOT": args.slot,
            "EXP_DONE": args.exp_done}
    got = defaultdict(list)
    for m in re.finditer(r"^PARAM (\w+) (\S+)\s*$", sim, re.M):
        got[m.group(1)].append(m.group(2))
    for k, v in want.items():
        rep.out("   %-10s expected %-8d simulation %s" % (k, v, " ".join(got[k]) or "-"))
        if got[k] != [str(v)]:
            rep.fail("parameter %s is %s in the simulation, expected %d" % (k, " ".join(got[k]) or "missing", v))
    lines = re.findall(r"^PWR_RESULT: .*$", sim, re.M)
    rep.out("   " + (lines[0].strip() if lines else "no PWR_RESULT line"))
    good = "PWR_RESULT: mode=%d images=%d errs=0 done_cycle=%d PASS" % (args.mode, args.nimg, args.exp_done)
    if [x.strip() for x in lines] != [good]:
        rep.fail("result line is not '%s'" % good)
    if re.search(r"^(ERROR|SLOT ERROR|SCORE MISMATCH|PRED MISMATCH)", sim, re.M):
        rep.fail("error lines in the simulation log")
    if not results or not windows:
        return
    covered = {name: 0 for name in windows}
    stray = []
    for r in results:
        name = re.sub(r"_\d+\.vcd$", "", r["file"])
        start, length = windows.get(name, (0, 0))
        if name in covered and start <= r["first"] and r["end"] <= start + length:
            covered[name] += 1
        else:
            stray.append(r["file"])
    if stray:
        rep.fail("%d VCD windows are not inside their SAIF window, first %s" % (len(stray), stray[0]))
    empty = [k for k, n in covered.items() if n == 0]
    if empty:
        rep.fail("%d SAIF windows have no VCD window, first %s" % (len(empty), empty[0]))
    bad = sum(r["period_bad"] for r in results)
    edges = [r["edges"] for r in results]
    rep.out("   clk: %d to %d rising edges per VCD window, %d periods not equal to %d ps" % (min(edges), max(edges), bad, args.period_ps))
    if bad:
        rep.fail("%d clock periods differ from %d ps" % (bad, args.period_ps))
    if min(edges) < args.vcd_cycles - 1:
        rep.fail("a VCD window has only %d rising clock edges (expected %d)" % (min(edges), args.vcd_cycles - 1))


def print_limits(rep, windows, results, period):
    rep.out("G. What this gate does NOT prove")
    if windows and results:
        rep.out("   The VCD windows are samples: %d of the %d clock cycles inside the SAIF windows. The score check, the violations"
                % (sum(r["edges"] for r in results), sum(n for _, n in windows.values()) // period))
        rep.out("   and the X / Z time in the SAIFs cover the whole simulation; delays and settled logic only the VCD windows.")
    rep.out("   CARRY4 is simulated with our own model (scripts/carry4_td.v, delays = wire + IOPATH from the SDF), not with the")
    rep.out("   Xilinx library model. bus_early and wire_drop are known xsim deviations, counted in C.")
    rep.out("   Wire delays into pins without a path to an output (D, CE, R of flip-flops, RAM and DSP data, address and enable")
    rep.out("   pins) are not visible here; scripts/check_sdf_pins.py checks them in a separate run. Known result: xsim drops the")
    rep.out("   wire delays into vector ports of DSP48E1 / RAMB18E1 / RAMB36E1 (A, B, addresses, data). The nets, and so the SAIF,")
    rep.out("   are not affected, because the outputs of these cells depend only on the clock pin. Setup and hold at these pins")
    rep.out("   are not exercised with the real wire delays; static timing covers them.")
    rep.out("   Setup and hold are signed off by static timing, not by this simulation.")


# ------------------------------------------------------------------------------------------------ main
def expand(patterns, ext):
    out = []
    for p in patterns:
        out += glob.glob(os.path.join(p, "*" + ext)) if os.path.isdir(p) else glob.glob(p)
    return sorted(set(os.path.abspath(f) for f in out))


def run_windows(files, plan, logic, net, period):
    init = (plan, logic, net.decl, net.used, period)
    workers = min(MAX_WORKERS, os.cpu_count() or 1, len(files))
    if workers <= 1:
        init_worker(*init)
        return [check_window(f) for f in files]
    with multiprocessing.get_context("spawn").Pool(workers, init_worker, init) as pool:
        return pool.map(check_window, files, 1)


def run(args, rep):
    rep.out("==== SDF delay gate (whole CNN) %s ====" % args.label)
    vcds, saifs = expand(args.vcd, ".vcd"), expand(args.saif, ".saif")
    for k in ("netlist", "sdf", "elab", "sim", "windows"):
        rep.out("   %-8s %s" % (k, getattr(args, k)))
    rep.out("   %d VCD windows, %d SAIF files, end of reset %d ps" % (len(vcds), len(saifs), args.t0_reset))
    elab = rep.load("elab log", lambda: g.read_text(args.elab))
    if elab is not None:
        g.check_elab(rep, elab)
    text = rep.load("SDF text", lambda: g.read_text(args.sdf))
    if text is not None and "\\/" in text:
        rep.fail("the SDF still has escaped slashes in names; xsim drops wire delays to such cells")
    sdf = rep.load("SDF", lambda: g.Sdf(args.sdf))
    net = rep.load("netlist", lambda: Net(args.netlist))
    windows = rep.load("windows", lambda: read_windows(args.windows))
    sim = rep.load("sim log", lambda: g.read_text(args.sim))
    if not vcds:
        rep.fail("no VCD files")
    if not saifs:
        rep.fail("no SAIF files")
    results, total, counts, checks = None, Counter(), (0, 0), 0
    if net and sdf:
        g.check_cells(rep, net, sdf)
        built = rep.load("check plan", lambda: build_plan(net, sdf))
        if built and vcds:
            results = rep.load("VCD windows", lambda: run_windows(vcds, built[0], built[1], net, args.period_ps))
        if results:
            total = report_transitions(rep, net, results, built[2])
            counts = report_sample(rep, results)
    if sim is not None:
        g.check_violations(rep, sim, args.t0_reset)
    if results:
        report_x(rep, results)
    if net and windows and saifs:
        rep.load("SAIF", lambda: check_saifs(rep, saifs, windows, net, args.nimg))
    if results:
        checks = report_logic(rep, results)
    if sim is not None:
        check_parameters(rep, args, sim, windows, results)
    print_limits(rep, windows, results, args.period_ps)
    return ("%d transitions in %d VCD windows checked against the SDF, %d flip-flops and %d LUTs all exact, "
            "%d settled logic checks, %d SAIF files" % (total["transitions"], len(vcds), counts[0], counts[1], checks, len(saifs)))


def main():
    ap = argparse.ArgumentParser(description="Gate for the whole-CNN simulation with cell delays")
    for k in ("netlist", "sdf", "elab", "sim", "windows"):
        ap.add_argument("--" + k, required=True)
    ap.add_argument("--vcd", nargs="+", required=True, help="files, patterns or folders")
    ap.add_argument("--saif", nargs="+", required=True, help="files, patterns or folders")
    for k in ("mode", "nimg", "period_ps", "t0_cyc", "slot", "exp_done", "t0_reset"):
        ap.add_argument("--" + k, type=int, required=True)
    ap.add_argument("--vcd_cycles", type=int, default=200, help="clock cycles of one VCD window")
    ap.add_argument("--label", default="")
    ap.add_argument("--report")
    args = ap.parse_args()
    start = time.time()
    rep = g.Report()
    summary = ""
    try:
        summary = run(args, rep)
    except Exception as e:                   # a crash must never look like a pass
        rep.fail("internal error: %s: %s" % (type(e).__name__, e))
    rep.out("   gate run time %.0f s" % (time.time() - start))
    text = "\n".join(rep.lines) + "\n"

    def verdict():
        if rep.fails:
            return "SDF_GATE: FAIL " + "; ".join(r.replace("\n", " ") for r in rep.fails)
        return "SDF_GATE: PASS " + summary

    if args.report:
        try:
            with open(args.report, "w", encoding="utf-8") as fh:
                fh.write(text + verdict() + "\n")
        except OSError as e:
            rep.fails.append("cannot write the report: %s" % e)
    sys.stdout.write((text + verdict() + "\n").encode("ascii", "replace").decode("ascii"))
    return 1 if rep.fails else 0


if __name__ == "__main__":
    sys.exit(main())
