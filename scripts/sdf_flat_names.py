#!/usr/bin/env python3
r"""
scripts/sdf_flat_names.py -- prepares a Vivado timing netlist and its SDF for xsim 2026.1 (power_phase4_gated.tcl).

Commands (python -I scripts/sdf_flat_names.py ...):
  rename  <in.v> <in.sdf> <out.v> <out.sdf>
      xsim silently drops every INTERCONNECT delay whose destination cell has an escaped slash in its name (u_core\/x).
      Instance names get "_SL_" instead of "/", the same way in both files. Nets keep their names.
      xsim also gives cells with the same inner instance name (SP, RAMA, ...) in different RAM32* wrapper modules the delays
      of the first one. So the inner cells of wrapper number n get the suffix "_U<n>", also in both files.
  carry   <ren.v> <ren.sdf> <sim.v> <sim.sdf>
      CARRY4 -> CARRY4_TD (scripts/carry4_td.v, appended to sim.v; the reason is explained there). Its delays, wire + IOPATH,
      are taken from the SDF. The CARRY4 cells and the wires that end at them are removed from sim.sdf. The carry
      instances are called CY4TD_<n>, so that their inner signals can be left out of SAIF and VCD files.
  restore <in.saif> <out.saif>
      puts the original instance names back, written as xsim writes them for the netlist that was not renamed.
Every command checks its own result, prints one line, and ends with exit code 1 if anything is unexpected.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_sdf_cnn as cnn  # noqa: E402
import check_sdf_delays as g  # noqa: E402

TAG = "_SL_"
CARRY_IN = {"CI": 0, "CYINIT": 1, "DI": 2, "S": 6}
CARRY_OUT = {"O": 0, "CO": 4}


def need(cond, msg):
    if not cond:
        raise g.GateError(msg)


def read(path):
    with open(path, "r", encoding="latin-1", newline="") as fh:    # latin-1 and newline="": byte for byte
        text = fh.read()
    need(text.strip(), "empty file " + path)
    return text


def write(path, text):
    with open(path, "w", encoding="latin-1", newline="") as fh:
        fh.write(text)


# ------------------------------------------------------------------------------------------------ rename
INNER = r"(?s)(RAM[DS]32 #\(.*?\)\)\s*)"     # a RAMD32 / RAMS32 cell up to its instance name


def unique_ram_cells(v, s):
    """Unique names for the cells inside the RAM32* wrappers. Returns netlist, SDF, wrappers, cells."""
    bodies = {m.group(1): m for m in re.finditer(r"(?ms)^module[ \t]+([^\s(;]+).*?^endmodule", v)}
    for name in ("stagec_top", "glbl"):
        bodies.pop(name, None)
    need(all(re.match(r"RAM32\w+$", x) for x in bodies), "a sub-module is not a RAM32* wrapper")
    tops = {}
    for m in re.finditer(r"(?m)^[ \t]*(RAM32\w+)\s+(\\\S+|\w+)\s+\(\.", v):
        need(m.group(1) not in tops, "wrapper %s is instantiated more than once" % m.group(1))
        tops[m.group(1)] = m.group(2).lstrip("\\")
    need(set(tops) == set(bodies), "RAM32* modules and instances do not agree")
    cells = {}                               # wrapper instance -> (n, inner cell names)
    pieces, end = [], 0
    number = {mod: n for n, mod in enumerate(sorted(tops))}
    for mod, m in sorted(bodies.items(), key=lambda x: x[1].start()):
        n, names = number[mod], []

        def suffix(x):
            names.append(x.group(2))
            return "%s%s_U%d%s" % (x.group(1), x.group(2), n, x.group(3))
        body = re.sub(INNER + r"(\w+)(\s+\(\.)", suffix, m.group(0))
        need(names and len(names) == len(set(names)) == len(re.findall(r"(?m)^\s*RAM[DS]32\b", m.group(0))),
             "inner cells of %s not understood" % mod)
        cells[tops[mod]] = (n, set(names))
        pieces += [v[end:m.start()], body]
        end = m.end()
    v2 = "".join(pieces) + v[end:]

    def sdf_name(m):
        top = cells.get(g.unescape(m.group(1)))
        if top is None or m.group(2) not in top[1]:
            return m.group(0)
        return "%s/%s_U%d" % (m.group(1), m.group(2), top[0])
    s2 = re.sub(r"(?<=[ \t])([^\s/()]+)/(\w+)(?=[/)])", sdf_name, s)
    found = {(g.unescape(a), b) for a, b in re.findall(r"\(INSTANCE[ \t]+([^\s/()]+)/(\w+)\s*\)", s2)}
    wanted = {(top, "%s_U%d" % (c, n)) for top, (n, names) in cells.items() for c in names}
    need(found == wanted, "%d inner RAM cells differ between netlist and SDF" % len(found ^ wanted))
    need(re.sub(INNER + r"(\w+?)_U\d+(\s+\(\.)", r"\1\2\3", v2) == v
         and re.sub(r"(?<=[ \t])([^\s/()]+/\w+?)_U\d+(?=[/)])", r"\1", s2) == s, "the inner cell names are not reversible")
    return v2, s2, len(cells), len(wanted)


def rename(in_v, in_sdf, out_v, out_sdf):
    v, s = read(in_v), read(in_sdf)
    need(TAG not in v and TAG not in s, "%s already occurs in an input file" % TAG)
    names = []

    def flat(m):                             # an escaped name directly before "(." is an instance name
        names.append(m.group(1)[1:])
        return m.group(1).replace("/", TAG) + m.group(2)
    v2 = re.sub(r"(\\\S+)(\s+\(\.)", flat, v)
    s2 = s.replace("\\/", TAG)
    need(v2.replace(TAG, "/") == v and s2.replace(TAG, "\\/") == s, "renaming is not reversible")
    need("\\/" not in s2, "escaped slashes left in the SDF")
    slash = [n for n in names if "/" in n]
    need(len(slash) == len(set(slash)), "an instance name occurs twice")
    const = set(re.findall(r"(?m)^\s*(?:GND|VCC)\s+\\(\S+)\s", v))         # constants have no SDF entry
    sdf_names = set()
    for raw in re.findall(r"\(INSTANCE[ \t]+([^\s)]+)\s*\)", s):
        raw = re.split(r"(?<!\\)/", raw)[0]  # u_core\/ram/RAMA: the part before the hierarchy divider was renamed
        if "\\/" in raw:
            sdf_names.add(g.unescape(raw))
    need(slash, "no instance name with a slash found")
    diff = (set(slash) - const) ^ sdf_names
    need(not diff, "%d slash instances differ between netlist and SDF, first %s" % (len(diff), sorted(diff)[:1]))
    v3, s3, wrappers, inner = unique_ram_cells(v2, s2)
    write(out_v, v3)
    write(out_sdf, s3)
    print("RENAME: %d of %d escaped instance names renamed, %d names in the SDF (%d places), %d cells in %d RAM32 wrappers made "
          "unique, reverse check ok" % (len(slash), len(names), len(sdf_names), s.count("\\/"), inner, wrappers))


# ------------------------------------------------------------------------------------------------ carry
def carry_inputs(pins, pin, bit):
    """Inputs (pin, bit) that can change this output, with constant inputs taken into account."""
    def val(p, b):
        conn = pins.get(p, [])
        need(b < len(conn), "CARRY4 input %s is open" % p)
        return conn[len(conn) - 1 - b]

    def one(p, b):                           # (constant or None, set of inputs)
        v = val(p, b)
        return (None, {(p, b)}) if cnn.is_net(v) else (v, set())
    a, b = one("CI", 0), one("CYINIT", 0)
    if "1" in (a[0], b[0]):
        c = ("1", set())
    elif a[0] == b[0] == "0":
        c = ("0", set())
    else:
        c = (None, a[1] | b[1])
    for i in range(bit + 1):
        s, d = one("S", i), one("DI", i)
        if pin == "O" and i == bit:
            return s[1] | c[1]
        if s[0] == "1":
            pass
        elif s[0] == "0":
            c = d
        elif d[0] is not None and d[0] == c[0]:
            c = (d[0], set())
        else:
            c = (None, s[1] | d[1] | c[1])
    return c[1]


def carry_delays(inst, net, sdf):
    """The parameter D of CARRY4_TD."""
    need(net.cells[inst][0] == "CARRY4" and sdf.cells.get(inst) == "CARRY4", inst + " is not a CARRY4 in both files")
    pins, delays = net.cells[inst][1], {}
    for (sname, shi, slo), (dname, dhi, dlo), rise, fall in sdf.iopath.get(inst, ()):
        for b in (range(slo, shi + 1) if shi is not None else (0,)):
            wire = sdf.wire.get((inst, sname, b), (0.0, 0.0))
            need(rise == fall and wire[0] == wire[1], "%s: rise and fall delay differ, CARRY4_TD has only one" % inst)
            for o in (range(dlo, dhi + 1) if dhi is not None else (0,)):
                k = 10 * (CARRY_OUT[dname] + o) + CARRY_IN[sname] + b
                need(k not in delays, "%s: path listed twice in the SDF" % inst)
                delays[k] = int(rise + wire[0] + 0.5)
                need(0 <= delays[k] < 65536, "%s: delay out of range" % inst)
    for pin, base in CARRY_OUT.items():
        conn = pins.get(pin, [])
        for pos, key in enumerate(conn):
            if not cnn.is_net(key) or g.unconnected(key[0]):
                continue
            bit = len(conn) - 1 - pos
            for p, b in sorted(carry_inputs(pins, pin, bit)):
                need(10 * (base + bit) + CARRY_IN[p] + b in delays, "%s: no SDF entry for %s[%d] -> %s[%d]" % (inst, p, b, pin, bit))
    return sum(d << (16 * k) for k, d in delays.items())


def carry(in_v, in_sdf, out_v, out_sdf):
    v, s = read(in_v), read(in_sdf)
    need("CARRY4_TD" not in v and "CY4TD_" not in v and "CY4TD_" not in s, "the carry step was already done")
    net, sdf = cnn.Net(in_v), g.Sdf(in_sdf)
    names = []

    def swap(m):
        raw = m.group(2)
        names.append(raw)
        d = carry_delays(raw[1:] if raw.startswith("\\") else raw, net, sdf)
        return "%sCARRY4_TD #(.D(1280'h%x)) CY4TD_%d%s" % (m.group(1), d, len(names) - 1, m.group(3))
    v2 = re.sub(r"(\n\s*)CARRY4 (\S+)(\s)", swap, v)
    cells = {k for k, t in sdf.cells.items() if t == "CARRY4"}
    n = len(names)
    need(n == len(cells) == v.count("CARRY4 ") == sum(c[0] == "CARRY4" for c in net.cells.values()) and n > 0,
         "CARRY4 counts differ: %d replaced, %d in the SDF, %d in the netlist text" % (n, len(cells), v.count("CARRY4 ")))
    need(v2.count("CARRY4_TD #(") == n and "CARRY4 " not in v2, "CARRY4 count in the output is wrong")
    back = re.sub(r"CARRY4_TD #\(\.D\(1280'h[0-9a-f]+\)\) CY4TD_(\d+)(?=\s)", lambda m: "CARRY4 " + names[int(m.group(1))], v2)
    need(back == v, "putting the CARRY4 cells back does not give the input netlist")

    parts = re.split(r"(?m)^(?=\(CELL\b)", s)
    keep = [p for p in parts if not re.match(r'\(CELL\s+\(CELLTYPE "CARRY4"\)', p)]
    need(len(parts) - len(keep) == n and keep[-1] is parts[-1], "removing the CARRY4 cells from the SDF failed")
    lines, wires = [], 0
    for line in "".join(keep).split("\n"):
        m = re.match(r"\s*\(INTERCONNECT\s+\S+\s+(\S+)\s", line)
        if m and g.unescape(m.group(1)).rpartition("/")[0] in cells:
            need(line.count("(") == line.count(")"), "INTERCONNECT line not understood")
            wires += 1
            continue
        lines.append(line)
    s2 = "\n".join(lines)
    expected = sum(k[0] in cells for k in sdf.wire)
    need(wires == expected and 'CELLTYPE "CARRY4"' not in s2, "%d CARRY4 wires removed, expected %d" % (wires, expected))
    model = read(os.path.join(os.path.dirname(os.path.abspath(__file__)), "carry4_td.v"))
    write(out_v, v2 + "\n" + model)
    write(out_sdf, s2)
    print("CARRY: %d CARRY4 cells replaced by CARRY4_TD, %d cells and %d wires removed from the SDF, reverse check ok"
          % (n, len(parts) - len(keep), wires))


# ------------------------------------------------------------------------------------------------ restore
def restored(text):
    """SAIF text (latin-1) with the original instance names, and the number of names changed."""
    def back(m):
        name = m.group(2)
        if name.startswith("\\\\"):          # already escaped for another reason: \\name\ (space)
            return m.group(1) + name.replace(TAG, "\\/") + m.group(3)
        return m.group(1) + "\\\\" + name.replace(TAG, "\\/") + "\\ " + m.group(3).lstrip(" ")
    out, n = re.subn(r"(?m)^([ \t]*\(INSTANCE[ \t]+)(\S*%s\S*)([ ]*\r?)$" % TAG, back, text)
    # xsim does not list the cells inside the RAM32* wrappers; if it ever does, their suffix is removed too
    out, k = re.subn(r"(?m)^([ \t]*\(INSTANCE[ \t]+(?:RAM[A-D](?:_D1)?|SP|DP))_U\d+(?=[ ]*\r?$)", r"\1", out)
    need(TAG not in out, "%s is left in the SAIF" % TAG)
    return out, n + k


def restore(in_saif, out_saif):
    text = read(in_saif)
    need("(SAIFILE" in text, in_saif + " is not a SAIF file")
    out, n = restored(text)
    write(out_saif, out)
    print("RESTORE: %d instance names" % n)


def main():
    commands = {"rename": (rename, 4), "carry": (carry, 4), "restore": (restore, 2)}
    if len(sys.argv) < 2 or sys.argv[1] not in commands or len(sys.argv) - 2 != commands[sys.argv[1]][1]:
        print(__doc__)
        return 1
    try:
        commands[sys.argv[1]][0](*sys.argv[2:])
    except Exception as e:
        print("SDF_FLAT_NAMES: FAIL %s: %s: %s" % (sys.argv[1], type(e).__name__, e))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
