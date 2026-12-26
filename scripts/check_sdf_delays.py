#!/usr/bin/env python3
# scripts/check_sdf_delays.py -- automatic gate: did the simulator really apply the SDF cell delays?
#
# Why: xelab prints "SDF backannotation was successful" (XSIM 43-3452) even when it skipped every single cell
# (XSIM 43-3477). So that message is never used as proof. This script compares the simulated waveform of a timing
# netlist with the delays in its SDF file, transition by transition, and stops the flow if they do not agree.
#
# Usage:
#   python scripts/check_sdf_delays.py --netlist N.v --sdf N.sdf --vcd w.vcd --elab elab.log --sim sim.log \
#          --t0 <ps> [--label txt] [--report out.txt]
#   --t0: events up to this time (reset, GSR) are ignored
# The last line is exactly one "SDF_GATE: PASS ..." or "SDF_GATE: FAIL <reasons>"; exit code 0 / 1.
# A missing file, a parse problem or empty data is a FAIL, never a silent pass.
#
# Inputs: a flat (one module) timesim netlist from write_verilog, its SDF from write_sdf, and a 1 ps VCD that holds
# the nets of scope <testbench>/dut. Cell pins are not in the VCD, so every delay is checked from net to net.
#
# Limits (they also occur in Vivado's own simulation flow with xsim 2026.1; counted and printed, never hidden):
#   a. wire (INTERCONNECT) delays that end at clocked cells have no effect, including the clock pins
#   b. bits of one bus can share one delay, so a bus bit can switch a little early          -> class bus_early
#   c. a single LUT input wire delay can be dropped                                         -> class wire_drop
#   d. CARRY4 outputs do not follow the per-bit SDF values, so CARRY4 delays are reported for information only and
#      are NOT verified by this gate
import argparse
import re
import sys
from bisect import bisect_left, bisect_right
from collections import Counter, defaultdict

# ---- acceptance limits. They cover the three known xsim limits a-c above; set from s24base image 0 (6 ns).
TOL_PS = 1.0 + 1e-6                 # rounding of the SDF values to the 1 ps time resolution
BUS_EARLY_MAX_PS = 60.0             # largest accepted "early" of a bus bit against its own SDF value
BUS_EARLY_MAX_FRACTION = 0.10       # of all checked transitions (clock buffer not counted)
WIRE_DROP_MAX_FRACTION = 0.005      # of all checked transitions (clock buffer not counted)
WIRE_DROP_MAX_CELLS = 3
# ---- strict sample (cells with a scalar output net, every transition exact)
MIN_EXACT_FF = 5
MIN_FF_DELAY_VALUES = 3
MIN_EXACT_LUT = 5
MIN_LUT_TYPES = 3
FF_TABLE_ROWS = 8
LUT_TABLE_ROWS = 12

FF_TYPES = {"FDRE", "FDSE", "FDCE", "FDPE"}
LUT_TYPES = {"LUT1", "LUT2", "LUT3", "LUT4", "LUT5", "LUT6"}
BLOCK_TYPES = {"RAMB18E1", "RAMB36E1", "DSP48E1"}
CLOCKED_TYPES = FF_TYPES | BLOCK_TYPES
CHECKED_TYPES = CLOCKED_TYPES | LUT_TYPES | {"BUFG"}
INFO_TYPES = {"CARRY4"}
NO_DELAY_TYPES = {"GND", "VCC"}     # constants, never in the SDF
CLOCK_PINS = {"C", "CLK", "CLKARDCLK", "CLKBWRCLK"}
RAM_OUT = ("DOADO", "DOBDO", "DOPADOP", "DOPBDOP", "CASCADEOUTA", "CASCADEOUTB", "DBITERR", "SBITERR",
           "ECCPARITY", "RDADDRECC")
DSP_OUT = ("P", "PCOUT", "ACOUT", "BCOUT", "CARRYOUT", "CARRYCASCOUT", "MULTSIGNOUT", "OVERFLOW", "UNDERFLOW",
           "PATTERNDETECT", "PATTERNBDETECT")
OUT_PINS = {"BUFG": ("O",), "CARRY4": ("O", "CO"), "RAMB18E1": RAM_OUT, "RAMB36E1": RAM_OUT, "DSP48E1": DSP_OUT}
for _t in FF_TYPES:
    OUT_PINS[_t] = ("Q",)
for _t in LUT_TYPES:
    OUT_PINS[_t] = ("O",)


class GateError(Exception):
    pass


def read_text(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        text = fh.read()
    if not text.strip():
        raise GateError("empty file " + path)
    return text


def unescape(s):
    return re.sub(r"\\(.)", r"\1", s)


def unconnected(name):
    return name.startswith("NLW_") and name.endswith("_UNCONNECTED")


# ------------------------------------------------------------------------------------------------ SDF
_MAX = r"\([^:()]*:[^:()]*:([^:()]*)\)"
SDF_RE = re.compile(
    r'\(CELLTYPE\s+"(?P<type>[^"]+)"\s*\)'
    r"|\((?P<inst>INSTANCE)[ \t]*(?P<name>[^\s)]*)\s*\)"
    r"|\(IOPATH\s+\(?(?:posedge\s+|negedge\s+)?(?P<src>[^\s()]+)\)?\s+(?P<dst>[^\s()]+)\s+" + _MAX + r"(?:\s*" + _MAX + r")?"
    r"|\(INTERCONNECT\s+(?P<from>\S+)\s+(?P<to>\S+)\s+" + _MAX + r"(?:\s*" + _MAX + r")?")
PORT_RE = re.compile(r"(\w+)(?:\[(\d+)(?::(\d+))?\])?$")


def sdf_port(s):
    m = PORT_RE.match(unescape(s))
    if not m:
        raise GateError("SDF port not understood: " + s)
    if m.group(2) is None:
        return m.group(1), None, None
    hi = int(m.group(2))
    lo = int(m.group(3)) if m.group(3) is not None else hi
    return m.group(1), max(hi, lo), min(hi, lo)


class Sdf:
    def __init__(self, path):
        text = read_text(path)
        if not re.search(r"\(TIMESCALE\s+1\s*ps\s*\)", text):
            raise GateError("SDF time scale is not 1ps")
        if not re.search(r"\(DIVIDER\s+/\s*\)", text):
            raise GateError("SDF divider is not /")
        self.cells = {}                      # instance -> cell type (without the top-level entry)
        self.iopath = defaultdict(list)      # instance -> [(src port, dst port, rise, fall)]
        self.wire = {}                       # (instance, pin, bit) -> (rise, fall)
        self.top_entries = 0
        count = Counter()
        ctype = inst = None
        for m in SDF_RE.finditer(text):
            if m.group("type"):
                ctype, inst = m.group("type"), None
                count["(CELLTYPE"] += 1
            elif m.group("inst"):
                count["(INSTANCE"] += 1
                inst = unescape(m.group("name"))
                if ctype is None:
                    raise GateError("SDF INSTANCE without CELLTYPE")
                if inst == "":
                    self.top_entries += 1
                elif inst in self.cells:
                    raise GateError("SDF instance listed twice: " + inst)
                else:
                    self.cells[inst] = ctype
            elif m.group("src"):
                count["(IOPATH"] += 1
                if not inst:
                    raise GateError("SDF IOPATH outside a cell")
                rise = float(m.group(6))
                fall = float(m.group(7)) if m.group(7) is not None else rise
                self.iopath[inst].append((sdf_port(m.group("src")), sdf_port(m.group("dst")), rise, fall))
            else:
                count["(INTERCONNECT"] += 1
                rise = float(m.group(10))
                fall = float(m.group(11)) if m.group(11) is not None else rise
                dest, slash, pin = unescape(m.group("to")).rpartition("/")
                if slash:                    # without a slash the wire ends at a top-level port
                    name, hi, _ = sdf_port(pin)
                    self.wire[dest, name, hi or 0] = (rise, fall)
        for word in ("(CELLTYPE", "(INSTANCE", "(IOPATH", "(INTERCONNECT"):
            if text.count(word) != count[word]:
                raise GateError("SDF parse problem: %d of %d %s entries understood"
                                % (count[word], text.count(word), word[1:]))
        if not self.cells or not self.iopath or not self.wire:
            raise GateError("SDF has no cells, no IOPATH or no INTERCONNECT entries")


# ------------------------------------------------------------------------------------------------ netlist
TOK_RE = re.compile(
    r"(?P<skip>\s+|//[^\n]*|/\*.*?\*/|\(\*(?:\"[^\"]*\"|[^\"])*?\*\)|`[^\n]*)"
    r"|(?P<str>\"(?:\\.|[^\"\\])*\")"
    r"|(?P<esc>\\\S+)"
    r"|(?P<const>\d*'[sS]?[bodhBODH][0-9a-fA-FxXzZ?_]+)"
    r"|(?P<id>[A-Za-z_$][\w$]*)"
    r"|(?P<num>\d+(?:\.\d+)?)"
    r"|(?P<sym>.)", re.S)
DECL_WORDS = {"input", "output", "inout", "wire", "tri", "tri0", "tri1", "reg"}


class Netlist:
    """Structural netlist of one flat module: declared nets and library cells with the net bit on every pin bit."""

    def __init__(self, path):
        text = read_text(path)
        mods = [x for x in re.findall(r"^[ \t]*module\s+(\\?[^\s(;]+)", text, re.M) if x != "glbl"]
        if len(mods) != 1:
            raise GateError("netlist must have one flat module, found %d" % len(mods))
        start = re.search(r"^[ \t]*module\s+" + re.escape(mods[0]), text, re.M).start()
        end = re.compile(r"^[ \t]*endmodule", re.M).search(text, start)
        if not end:
            raise GateError("netlist has no endmodule (truncated file?)")
        self.top = mods[0].lstrip("\\")
        self.t = [(m.lastgroup, m.group()) for m in TOK_RE.finditer(text, start, end.start())
                  if m.lastgroup != "skip"]
        self.t.append(("end", ""))
        self.decl = {}                       # net -> (msb, lsb) or None for a scalar
        self.cells = {}                      # instance -> (type, {pin: [net bit, MSB first]})
        self._parse()
        del self.t
        if not self.cells:
            raise GateError("netlist has no cells")

    def _want(self, i, sym):
        if self.t[i][1] != sym or self.t[i][0] != "sym":
            raise GateError("netlist parse problem: expected '%s', found '%s'" % (sym, self.t[i][1]))
        return i + 1

    def _name(self, i):
        kind, s = self.t[i]
        if kind == "esc":
            return s[1:], i + 1
        if kind == "id":
            return s, i + 1
        raise GateError("netlist parse problem: expected a name, found '%s'" % s)

    def _find(self, i, word):
        while self.t[i][1] != word:
            if self.t[i][0] == "end":
                raise GateError("netlist parse problem: '%s' not found" % word)
            i += 1
        return i

    def _range(self, i):
        m = [self.t[i + k] for k in range(5)]
        if m[1][0] != "num" or m[2][1] != ":" or m[3][0] != "num" or m[4][1] != "]":
            raise GateError("netlist parse problem: range not understood")
        msb, lsb = int(m[1][1]), int(m[3][1])
        if msb < lsb:
            raise GateError("netlist: ascending range is not supported")
        return msb, lsb, i + 5

    def _expr(self, i):
        kind, s = self.t[i]
        if kind == "sym" and s == ")":
            return [], i                     # open pin
        if kind == "sym" and s == "{":
            bits = []
            i += 1
            while True:
                part, i = self._expr(i)
                bits += part
                if self.t[i] == ("sym", ","):
                    i += 1
                    continue
                return bits, self._want(i, "}")
        if kind == "const":
            width = s.split("'")[0]
            return [None] * (int(width) if width else 32), i + 1
        name, i = self._name(i)
        if self.t[i] == ("sym", "["):
            if self.t[i + 2] == ("sym", "]") and self.t[i + 1][0] == "num":
                return [(name, int(self.t[i + 1][1]))], i + 3
            msb, lsb, i = self._range(i)
            return [(name, b) for b in range(msb, lsb - 1, -1)], i
        rng = self.decl.get(name)
        if rng:
            return [(name, b) for b in range(rng[0], rng[1] - 1, -1)], i
        return [(name, 0)], i

    def _parse(self):
        i = self._find(0, ";") + 1           # module header
        while self.t[i][0] != "end":
            kind, s = self.t[i]
            if kind == "id" and s in DECL_WORDS:
                i += 1
                while self.t[i][0] == "id" and self.t[i][1] in ("wire", "reg", "signed"):
                    i += 1
                rng = None
                if self.t[i] == ("sym", "["):
                    msb, lsb, i = self._range(i)
                    rng = (msb, lsb)
                while True:
                    name, i = self._name(i)
                    if rng or name not in self.decl:
                        self.decl[name] = rng
                    if self.t[i] == ("sym", ","):
                        i += 1
                        continue
                    i = self._want(i, ";")
                    break
            elif kind == "id" and s == "assign":
                i = self._find(i, ";") + 1   # both nets are in the VCD under their own names
            elif kind == "id" and s == "initial":
                i = self._find(i, "end") + 1
            elif kind == "sym" and s == ";":
                i += 1
            else:
                i = self._instance(i)

    def _instance(self, i):
        ctype, i = self._name(i)
        if self.t[i] == ("sym", "#"):
            i = self._want(i + 1, "(")
            depth = 1
            while depth:
                kind, s = self.t[i]
                if kind == "end":
                    raise GateError("netlist parse problem: open parameter list")
                if kind == "sym":
                    depth += (s == "(") - (s == ")")
                i += 1
        inst, i = self._name(i)
        i = self._want(i, "(")
        pins = {}
        while self.t[i] != ("sym", ")"):
            i = self._want(i, ".")
            pin, i = self._name(i)
            i = self._want(i, "(")
            pins[pin], i = self._expr(i)
            i = self._want(i, ")")
            if self.t[i] == ("sym", ","):
                i += 1
        i = self._want(i + 1, ";")
        if inst in self.cells:
            raise GateError("netlist instance listed twice: " + inst)
        self.cells[inst] = (ctype, pins)
        return i

    def is_vector(self, net):
        rng = self.decl.get(net)
        return bool(rng) and rng[0] != rng[1]


# ------------------------------------------------------------------------------------------------ VCD
VAR_RE = re.compile(r"\$var\s+\w+\s+(\d+)\s+(\S+)\s+(\\\S+|[^\s\[]+)\s*(\[[^\]]*\])?\s*\$end")


class Vcd:
    """Value changes of the nets in <tb>/dut. wave[(net, bit)] = ([times], [values])."""

    def __init__(self, path, decl):
        head, sep, body = read_text(path).partition("$enddefinitions")
        if not sep:
            raise GateError("VCD has no $enddefinitions")
        if not re.search(r"\$timescale\s+1\s*ps\s+\$end", head):
            raise GateError("VCD time scale is not 1ps")
        self.wave = {}
        ids = defaultdict(list)
        scope = []
        for line in head.split("\n"):
            line = line.strip()
            if line.startswith("$scope"):
                scope.append(line.split()[2])
            elif line.startswith("$upscope"):
                scope.pop()
            elif line.startswith("$var") and len(scope) == 2 and scope[1] == "dut":
                m = VAR_RE.match(line)
                if not m:
                    raise GateError("VCD variable not understood: " + line)
                width, ident, name = int(m.group(1)), m.group(2), m.group(3).lstrip("\\")
                rng = decl.get(name)
                # xsim renumbers ranges ([9:2] is dumped as [7:0]), so the bit numbers come from the netlist
                if name not in decl:
                    raise GateError("VCD net is not declared in the netlist: " + name)
                msb, lsb = rng if rng else (0, 0)
                if msb - lsb + 1 != width:
                    raise GateError("VCD width of %s is %d, netlist %d" % (name, width, msb - lsb + 1))
                keys = [(name, b) for b in range(msb, lsb - 1, -1)]
                for k in keys:
                    self.wave[k] = ([], [])
                ids[ident].append((width, [self.wave[k] for k in keys]))
        if not self.wave:
            raise GateError("VCD has no nets in <testbench>/dut")
        self.end = self._body(body, ids)

    @staticmethod
    def _body(body, ids):
        now = 0
        last = {}
        for line in body.split("\n"):
            line = line.strip()
            if not line or line[0] == "$":
                continue
            c = line[0]
            if c == "#":
                now = int(line[1:])
                continue
            if c in "01xzXZ":
                val, ident = c.lower(), line[1:].strip()
            elif c in "bB":
                val, ident = line[1:].split()
                val = val.lower()
            elif c in "rR":
                continue
            else:
                raise GateError("VCD line not understood: " + line[:60])
            if ident not in ids:
                continue
            width = ids[ident][0][0]
            if len(val) < width:
                val = val.rjust(width, "0" if val[0] in "01" else val[0])
            elif len(val) > width:
                raise GateError("VCD value wider than its net")
            old = last.get(ident)
            if val == old:
                continue
            last[ident] = val
            for k in range(width):
                if old is None or val[k] != old[k]:
                    for _, waves in ids[ident]:
                        waves[k][0].append(now)
                        waves[k][1].append(val[k])
        return now


# ------------------------------------------------------------------------------------------------ delay check
class Path:
    """One SDF path from an input net to the checked output bit."""
    __slots__ = ("times", "vals", "pin", "io", "wire", "clock", "comb")

    def __init__(self, wave, pin, io, wire, clock, comb):
        self.times, self.vals = wave
        self.pin, self.io, self.wire, self.clock, self.comb = pin, io, wire, clock, comb

    def options(self, val):
        """(needed input value or None, IOPATH, wire delay) for an output edge to val."""
        io = self.io[0 if val == "1" else 1]
        if self.clock:
            return (("1", io, 0.0),)
        if not self.comb:                    # other pins of clocked cells: xsim ignores the wire delay (limit a)
            return ((None, io, 0.0),)
        return (("1", io, self.wire[0]), ("0", io, self.wire[1]))

    def find(self, lo, hi, need):
        """Latest input transition in [lo, hi] with the needed value."""
        i = bisect_right(self.times, hi) - 1
        while i >= 0 and self.times[i] >= lo:
            if need is None or self.vals[i] == need or self.vals[i] not in "01":
                return self.times[i]
            i -= 1
        return None


def bit_list(hi, lo, width):
    return range(width) if hi is None else range(lo, min(hi, width - 1) + 1)


def output_paths(inst, ctype, pins, sdf, vcd, out_pin, out_bit, missing):
    paths = []
    comb = ctype not in CLOCKED_TYPES
    for (sname, shi, slo), (dname, dhi, dlo), rise, fall in sdf.iopath.get(inst, ()):
        if dname != out_pin or not (dhi is None or dlo <= out_bit <= dhi):
            continue
        if sname not in pins:
            raise GateError("SDF pin %s/%s is not in the netlist" % (inst, sname))
        conn = pins[sname]
        for b in bit_list(shi, slo, len(conn)):
            net = conn[len(conn) - 1 - b]
            if net is None:                  # constant input
                continue
            wave = vcd.wave.get(net)
            if wave is None:
                missing.add(net)
                continue
            label = sname if len(conn) == 1 else "%s[%d]" % (sname, b)
            wire = sdf.wire.get((inst, sname, b), (0.0, 0.0)) if comb else (0.0, 0.0)      # limit a
            paths.append(Path(wave, label, (rise, fall), wire, sname in CLOCK_PINS and not comb, comb))
    return paths


def classify(t, val, paths, vector, is_lut):
    """Returns (class, early in ps)."""
    for p in paths:
        for need, io, wire in p.options(val):
            x = t - io - wire
            if p.find(x - TOL_PS, x + TOL_PS, need) is not None:
                return "exact", 0.0
    if vector:
        best = None
        for p in paths:
            for need, io, wire in p.options(val):
                d = io + wire
                # latest edge gives the largest early value, so scan from the predicted time upwards
                i = bisect_right(p.times, t - d)
                while i < len(p.times) and p.times[i] <= min(t, t - d + BUS_EARLY_MAX_PS):
                    if need is None or p.vals[i] == need or p.vals[i] not in "01":
                        early = p.times[i] + d - t
                        best = early if best is None else min(best, early)
                        break
                    i += 1
        if best is not None:
            return "bus_early", best
    if is_lut:
        for p in paths:
            for need, io, _ in p.options(val):
                if p.find(t - io - TOL_PS, t - io + TOL_PS, need) is not None:
                    return "wire_drop", 0.0
    return "unexplained", 0.0


def single_candidate(t, paths, window):
    """The only input transition in the window before t, as (path, observed delay), else None."""
    found = None
    for p in paths:
        lo, hi = bisect_left(p.times, t - window), bisect_right(p.times, t)
        if hi - lo > 1 or (hi - lo == 1 and found):
            return None
        if hi - lo == 1:
            found = (p, t - p.times[lo])
    return found


def observe(t, paths, window):
    """Observed net-to-net delay without using the SDF value: last rising clock edge, or a lone input edge."""
    clocks = [p for p in paths if p.clock]
    if clocks:
        x = clocks[0].find(0, t, "1")
        return (clocks[0], t - x) if x is not None else None
    return single_candidate(t, paths, window)


def check_delays(net, sdf, vcd, t0):
    res = {"stats": defaultdict(Counter), "early": 0.0, "drop_cells": set(), "bad": [], "sample": [],
           "missing": set(), "types": sorted({c[0] for c in net.cells.values()}), "carry": Counter(),
           "carry_obs": Counter()}
    for inst in sorted(net.cells):
        ctype, pins = net.cells[inst]
        if ctype not in CHECKED_TYPES and ctype not in INFO_TYPES:
            continue
        st = res["stats"][ctype]
        st["cells"] += 1
        active = False
        for pin in OUT_PINS[ctype]:
            conn = pins.get(pin, [])
            for pos, key in enumerate(conn):
                if key is None or unconnected(key[0]):
                    continue
                bit = len(conn) - 1 - pos
                wave = vcd.wave.get(key)
                if wave is None:
                    res["missing"].add(key)
                    continue
                paths = output_paths(inst, ctype, pins, sdf, vcd, pin, bit, res["missing"])
                window = max([max(p.io) + max(p.wire) for p in paths] or [0.0]) + 100.0
                vector = net.is_vector(key[0])
                obs = defaultdict(set)
                n = good = 0
                for i in range(bisect_right(wave[0], t0), len(wave[0])):
                    t, val = wave[0][i], wave[1][i]
                    if val not in "01":
                        continue             # X and Z are reported by check F
                    n += 1
                    if ctype in INFO_TYPES:
                        kind, _ = classify(t, val, paths, False, False)
                        res["carry"]["transitions"] += 1
                        res["carry"]["exact"] += kind == "exact"
                        lone = single_candidate(t, paths, window)
                        if lone:
                            res["carry_obs"]["%s->%s[%d] SDF %.0f observed %d" % (
                                lone[0].pin, pin, bit, max(lone[0].io) + max(lone[0].wire), lone[1])] += 1
                        continue
                    kind, early = classify(t, val, paths, vector, ctype in LUT_TYPES)
                    st[kind] += 1
                    good += kind == "exact"
                    if kind == "bus_early":
                        res["early"] = max(res["early"], early)
                    elif kind == "wire_drop":
                        res["drop_cells"].add(inst)
                    elif kind == "unexplained":
                        o = observe(t, paths, window)
                        res["bad"].append("%s %s/%s[%d] net %s[%d] -> %s at %d ps, %s" % (
                            ctype, inst, pin, bit, key[0], key[1], val, t,
                            "observed %d ps after %s, SDF %.0f" % (o[1], o[0].pin, max(o[0].io) + max(o[0].wire))
                            if o else ("no SDF path" if not paths else "no input transition fits")))
                    if not vector and ctype in FF_TYPES | LUT_TYPES:
                        o = observe(t, paths, window)
                        if o:
                            obs[o[0].pin].add(int(o[1]))
                st["transitions"] += n if ctype not in INFO_TYPES else 0
                active = active or n > 0
                if n and not vector and ctype in FF_TYPES | LUT_TYPES:
                    res["sample"].append({"type": ctype, "inst": inst, "n": n, "good": good, "obs": obs,
                                          "sdf": {p.pin: max(p.io) + (max(p.wire) if p.comb else 0.0)
                                                  for p in paths}})
        st["active"] += int(active)
    return res


def interleave(queues, limit=None):
    out = []
    queues = [list(q) for q in queues]
    while any(queues) and (limit is None or len(out) < limit):
        for q in queues:
            if q and (limit is None or len(out) < limit):
                out.append(q.pop(0))
    return out


def spread(rows, limit):
    """Deterministic pick: round robin over the cell types and, inside a type, over the SDF values."""
    types = defaultdict(lambda: defaultdict(list))
    for r in sorted(rows, key=lambda r: (not r["obs"], r["inst"])):
        types[r["type"]][max(r["sdf"].values())].append(r)
    picked = interleave([interleave([types[t][v] for v in sorted(types[t])]) for t in sorted(types)], limit)
    return sorted(picked, key=lambda r: (r["type"], r["inst"]))


# ------------------------------------------------------------------------------------------------ report
class Report:
    def __init__(self):
        self.lines = []
        self.fails = []

    def out(self, text=""):
        self.lines.append(text)

    def fail(self, reason):
        self.fails.append(reason)
        self.out("   ** FAIL: " + reason)

    def load(self, what, fn):
        try:
            return fn()
        except (OSError, GateError, ValueError, IndexError, KeyError) as e:
            self.fail("%s: %s: %s" % (what, type(e).__name__, e))
            return None


SDF_WORDS = re.compile(r"sdf|annotat|hierarchical path|interconnect|iopath|specify|timing check", re.I)


def check_elab(rep, text):
    rep.out("A. Elaboration log")
    count, first = Counter(), {}
    skipped = related = errors = 0
    for line in text.split("\n"):
        m = re.match(r"\s*(CRITICAL WARNING|WARNING|FATAL_ERROR|FATAL ERROR|ERROR)\b:?\s*(?:\[([^\]]+)\])?", line)
        skip = "43-3477" in line or "annotation will be skipped" in line
        skipped += skip
        if m:
            key = "%s [%s]" % (m.group(1), m.group(2) or "no id")
            count[key] += 1
            first.setdefault(key, line.strip())
            errors += "ERROR" in m.group(1)
            related += bool(not skip and SDF_WORDS.search(line))
    for key in sorted(count):
        rep.out("   %6d x %s   first: %s" % (count[key], key, first[key][:200]))
    if not count:
        rep.out("   no WARNING or ERROR lines")
    done = "43-3452" in text
    rep.out("   XSIM 43-3452 'SDF backannotation was successful': %s (not used as proof)"
            % ("present" if done else "MISSING"))
    if skipped:
        rep.fail("elab log: %d skipped SDF annotations (XSIM 43-3477)" % skipped)
    if related:
        rep.fail("elab log: %d other SDF-related warnings" % related)
    if errors:
        rep.fail("elab log: %d ERROR lines" % errors)
    if not done:
        rep.fail("elab log: no XSIM 43-3452 line, the SDF file was not processed")


def check_cells(rep, net, sdf):
    rep.out("B. Cells in the SDF against cells in the netlist (top module %s)" % net.top)
    cells = {k: v[0] for k, v in net.cells.items() if v[0] not in NO_DELAY_TYPES}
    a, b = Counter(sdf.cells.values()), Counter(cells.values())
    for t in sorted(set(a) | set(b)):
        rep.out("   %-10s SDF %5d   netlist %5d" % (t, a[t], b[t]))
    rep.out("   total      SDF %5d   netlist %5d   (constants GND/VCC in the netlist: %d)"
            % (len(sdf.cells), len(cells), len(net.cells) - len(cells)))
    if sdf.top_entries != 1:
        rep.fail("SDF has %d top-level entries, expected 1" % sdf.top_entries)
    for title, diff in (("only in the SDF", set(sdf.cells) - set(cells)),
                        ("only in the netlist", set(cells) - set(sdf.cells)),
                        ("with another type", {k for k in cells if sdf.cells.get(k, cells[k]) != cells[k]})):
        if diff:
            for k in sorted(diff)[:20]:
                rep.out("      %s: %s" % (title, k))
            rep.fail("%d cells %s" % (len(diff), title))


def check_transitions(rep, res):
    rep.out("C. Delay of every output transition after t0 (net to net, SDF MAX column, tolerance 1 ps)")
    rep.out("   %-10s %6s %7s %12s %10s %10s %10s %12s" % (
        "type", "cells", "active", "transitions", "exact", "bus_early", "wire_drop", "unexplained"))
    total = Counter()
    for t in sorted(res["stats"]):
        if t in INFO_TYPES:
            continue
        s = res["stats"][t]
        rep.out("   %-10s %6d %7d %12d %10d %10d %10d %12d" % (
            t, s["cells"], s["active"], s["transitions"], s["exact"], s["bus_early"], s["wire_drop"], s["unexplained"]))
        if t != "BUFG":
            total.update(s)
    n = total["transitions"]
    rep.out("   without BUFG: %d transitions, largest bus_early %.0f ps, wire_drop in %d cells%s" % (
        n, res["early"], len(res["drop_cells"]),
        (": " + ", ".join(sorted(res["drop_cells"])[:10])) if res["drop_cells"] else ""))
    unexplained = sum(s["unexplained"] for s in res["stats"].values())
    for line in res["bad"][:10]:
        rep.out("      unexplained: " + line)
    if n == 0:
        rep.fail("no output transitions after t0")
    if unexplained:
        rep.fail("%d transitions do not match the SDF delays" % unexplained)
    if n and total["bus_early"] > BUS_EARLY_MAX_FRACTION * n:
        rep.fail("bus_early %.2f%% of transitions (limit %.0f%%)"
                 % (100.0 * total["bus_early"] / n, 100 * BUS_EARLY_MAX_FRACTION))
    if n and total["wire_drop"] > WIRE_DROP_MAX_FRACTION * n:
        rep.fail("wire_drop %.2f%% of transitions (limit %.1f%%)"
                 % (100.0 * total["wire_drop"] / n, 100 * WIRE_DROP_MAX_FRACTION))
    if len(res["drop_cells"]) > WIRE_DROP_MAX_CELLS:
        rep.fail("wire_drop in %d cells (limit %d)" % (len(res["drop_cells"]), WIRE_DROP_MAX_CELLS))
    if res["missing"]:
        rep.fail("%d connected net bits are not in the VCD, first %s" % (len(res["missing"]), sorted(res["missing"])[0]))
    other = [t for t in res["types"] if t not in CHECKED_TYPES | INFO_TYPES | NO_DELAY_TYPES]
    if other:
        rep.fail("cell types without a delay check: " + " ".join(other))
    c = res["carry"]
    if "CARRY4" in res["types"]:
        rep.out("   CARRY4 (INFORMATION ONLY, not part of the result): %d transitions, %d match the SDF, %d do not."
                % (c["transitions"], c["exact"], c["transitions"] - c["exact"]))
        rep.out("   xsim does not use the per-bit CARRY4 delays, so CARRY4 delays are NOT verified. Most common, one input edge:")
        for k, v in sorted(res["carry_obs"].items(), key=lambda x: (-x[1], x[0]))[:6]:
            rep.out("      %6d x %s ps" % (v, k))
    return n


def check_sample(rep, res):
    rep.out("D. Strict sample: cells with a scalar output net that switch after t0 (delays in ps, LUT: wire + cell)")
    ffs = [r for r in res["sample"] if r["type"] in FF_TYPES]
    luts = [r for r in res["sample"] if r["type"] in LUT_TYPES]
    ff_ok = [r for r in ffs if r["good"] == r["n"]]
    lut_ok = [r for r in luts if r["good"] == r["n"]]
    ff_values = {max(r["sdf"].values()) for r in ff_ok}
    lut_types = {r["type"] for r in lut_ok}
    rep.out("   flip-flops: %d of %d all exact, %d different SDF clock-to-Q values: %s" % (
        len(ff_ok), len(ffs), len(ff_values), " ".join("%.0f" % v for v in sorted(ff_values))))
    rep.out("   LUTs:       %d of %d all exact, types: %s" % (len(lut_ok), len(luts), " ".join(sorted(lut_types))))
    rep.out("   %-6s %-52s %-30s %6s %6s" % ("type", "instance", "pin: SDF / observed", "trans", "exact"))
    for r in spread(ff_ok, FF_TABLE_ROWS) + spread(lut_ok, LUT_TABLE_ROWS):
        pins = sorted(r["obs"]) or sorted(r["sdf"])[:1]
        text = "; ".join("%s: %.0f / %s" % (p, r["sdf"][p], ",".join(map(str, sorted(r["obs"].get(p, ())))) or "-")
                         for p in pins[:3])
        rep.out("   %-6s %-52s %-30s %6d %6d" % (r["type"], r["inst"], text, r["n"], r["good"]))
    if len(ff_ok) < MIN_EXACT_FF or len(ff_values) < MIN_FF_DELAY_VALUES:
        rep.fail("strict sample: %d exact flip-flops with %d delay values (need %d and %d)"
                 % (len(ff_ok), len(ff_values), MIN_EXACT_FF, MIN_FF_DELAY_VALUES))
    if len(lut_ok) < MIN_EXACT_LUT or len(lut_types) < MIN_LUT_TYPES:
        rep.fail("strict sample: %d exact LUTs of %d types (need %d and %d)"
                 % (len(lut_ok), len(lut_types), MIN_EXACT_LUT, MIN_LUT_TYPES))
    bad = [r["inst"] for r in ffs if r["good"] != r["n"]]
    if bad:
        rep.fail("%d scalar-output flip-flops are not exact, first %s" % (len(bad), bad[0]))
    return len(ff_ok), len(lut_ok)


UNIT_PS = {"fs": 0.001, "ps": 1.0, "ns": 1000.0, "us": 1000000.0}


def check_violations(rep, text, t0):
    rep.out("E. Timing violations in the simulation log")
    before, after, unknown = [], [], []
    for line in text.split("\n"):
        if "timing violation" not in line.lower():
            continue
        m = re.search(r"at time\s+([\d.]+)\s*(fs|ps|ns|us)\b", line)
        if not m:
            unknown.append(line)
        else:
            (after if float(m.group(1)) * UNIT_PS[m.group(2)] > t0 else before).append(line)
    rep.out("   total %d: %d up to t0 (reported only), %d after t0"
            % (len(before) + len(after) + len(unknown), len(before), len(after)))
    for line in (after + unknown + before)[:10]:
        rep.out("      " + line.strip()[:260])
    if after:
        rep.fail("%d timing violations after t0" % len(after))
    if unknown:
        rep.fail("%d timing violation lines without a readable time" % len(unknown))


def check_x(rep, vcd, t0):
    rep.out("F. X and Z on the nets of dut")
    later, start, stuck, ignored = Counter(), Counter(), Counter(), set()
    for (name, bit), (times, vals) in vcd.wave.items():
        i = bisect_right(times, t0)
        at_start = i == 0 or vals[i - 1] not in "01"
        goes = any(v not in "01" for v in vals[i:])
        if unconnected(name):
            if at_start or goes:
                ignored.add((name, bit))
            continue
        start[name] += at_start
        later[name] += goes
        # X or Z at t0 and at the end of the VCD; also a bit that never got a value
        stuck[name] += at_start and (not vals or vals[-1] not in "01")
    start, later, stuck = +start, +later, +stuck
    rep.out("   net bits X or Z at t0: %d%s" % (sum(start.values()), (
        "  (" + ", ".join("%s: %d" % x for x in sorted(start.items())[:8]) + ")") if start else ""))
    rep.out("   net bits going to X or Z after t0: %d" % sum(later.values()))
    for name in sorted(later)[:20]:
        rep.out("      %s (%d bits)" % (name, later[name]))
    rep.out("   net bits X or Z at t0 and still at the end: %d" % sum(stuck.values()))
    for name in sorted(stuck)[:20]:
        rep.out("      %s (%d bits)" % (name, stuck[name]))
    rep.out("   excluded, X or Z on unconnected outputs (NLW_*_UNCONNECTED): %d bits" % len(ignored))
    if later:
        rep.fail("%d net bits go to X or Z after t0, first %s" % (sum(later.values()), sorted(later)[0]))
    if stuck:
        rep.fail("%d net bits stay X or Z from t0 to the end, first %s" % (sum(stuck.values()), sorted(stuck)[0]))


def print_limits(rep, sdf):
    rep.out("G. What this gate does NOT prove")
    clk, other = [], 0
    if sdf:
        for (inst, pin, _), d in sdf.wire.items():
            if sdf.cells.get(inst) in CLOCKED_TYPES:
                if pin in CLOCK_PINS:
                    clk.append(max(d))
                else:
                    other += 1
    rep.out("   xsim 2026.1 ignores the wire delays that end at clocked cells: %d at clock pins%s, %d at other pins."
            % (len(clk), " (%.0f to %.0f ps)" % (min(clk), max(clk)) if clk else "", other))
    rep.out("   So clock skew and the last wire of every register path are missing in the simulation, and an empty list")
    rep.out("   of timing violations is not a setup or hold proof. Setup at 6 ns is proven by static timing, not by this")
    rep.out("   simulation. CARRY4 delays are not verified. bus_early and wire_drop are known xsim deviations, counted in C.")


def run(args, rep):
    rep.out("==== SDF delay gate %s ====" % args.label)
    for k in ("netlist", "sdf", "vcd", "elab", "sim"):
        rep.out("   %-8s %s" % (k, getattr(args, k)))
    rep.out("   t0       %g ps" % args.t0)
    elab = rep.load("elab log", lambda: read_text(args.elab))
    if elab is not None:
        check_elab(rep, elab)
    sdf = rep.load("SDF", lambda: Sdf(args.sdf))
    net = rep.load("netlist", lambda: Netlist(args.netlist))
    vcd = rep.load("VCD", lambda: Vcd(args.vcd, net.decl)) if net else None
    n = ffs = luts = 0
    if net and sdf:
        check_cells(rep, net, sdf)
    if net and sdf and vcd:
        res = rep.load("delay check", lambda: check_delays(net, sdf, vcd, args.t0))
        if res:
            n = check_transitions(rep, res)
            ffs, luts = check_sample(rep, res)
    sim = rep.load("sim log", lambda: read_text(args.sim))
    if sim is not None:
        check_violations(rep, sim, args.t0)
    if vcd:
        rep.out("   (VCD ends at %d ps)" % vcd.end)
        check_x(rep, vcd, args.t0)
    print_limits(rep, sdf)
    return ("%d transitions checked against the SDF, %d flip-flops and %d LUTs all exact; CARRY4 not verified"
            % (n, ffs, luts))


def main():
    ap = argparse.ArgumentParser(description="Gate: compare simulated cell delays with the SDF file")
    for k in ("netlist", "sdf", "vcd", "elab", "sim"):
        ap.add_argument("--" + k, required=True)
    ap.add_argument("--t0", type=float, required=True, help="ignore events up to this time (ps)")
    ap.add_argument("--label", default="")
    ap.add_argument("--report")
    args = ap.parse_args()
    rep = Report()
    summary = ""
    try:
        summary = run(args, rep)
    except Exception as e:                   # a crash must never look like a pass
        rep.fail("internal error: %s: %s" % (type(e).__name__, e))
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
