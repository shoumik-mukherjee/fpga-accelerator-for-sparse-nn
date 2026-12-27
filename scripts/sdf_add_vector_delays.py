#!/usr/bin/env python3
"""
scripts/sdf_add_vector_delays.py -- put back the SDF wire delays that xsim drops at multi-bit DSP / BRAM inputs.

    python scripts/sdf_add_vector_delays.py <ren.v> <ren.sdf> <simnet in> <simnet out> <top module>

A step of power_phase5_gated.tcl. xsim 2026.1 ignores the SDF INTERCONNECT delays into vector ports of DSP48E1 / RAMB18E1 /
RAMB36E1, so data can reach a RAM too early and the hold check reports a violation that the real design does not have
(phase5 MODE 2, u_q1s: 372 ps after the clock, limit 405 ps; static timing: hold slack +0.323 ns or more at these pins).
Every such port gets one transport delay per bit, equal to its SDF value: the method and the VDLY module of
sdf_vector_ports.py (results/evidence/phase4_vector_ports.md). Instances and wires are called CY4TD_V..., so SAIF and VCD
leave them out, like the inside of the carry model. scripts/check_sdf_pins.py checks afterwards that the delays are there.
"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_sdf_delays as g
from sdf_vector_ports import BLOCKS, VDLY, top_module, vector_wires

def main(ren_v, ren_sdf, src, dst, top):
    sdf, net = g.Sdf(ren_sdf), top_module(ren_v, top)
    todo = vector_wires(sdf, net)
    count = [0, 0]                                      # ports, bits

    def cell(m):
        typ, name, body = m.group(1), m.group(2).strip().lstrip("\\"), m.group(0)
        if sdf.cells.get(name) != typ:
            sys.exit("%s is not a %s in the SDF" % (name, typ))
        head = tail = ""
        for key in sorted(k for k in todo if k[0] == name):
            pin, bits = key[1], todo.pop(key)
            q = re.search(r"\.%s\(((?:[^()]|\([^()]*\))*)\)" % pin, body)
            n = len(net.cells[name][1][pin])
            if not q or max(bits) >= n or max(bits.values()) >= 65536:
                sys.exit("cannot add the delays of %s %s" % (name, pin))
            k = count[0]
            body = body[:q.start()] + ".%s(CY4TD_VW%d)" % (pin, k) + body[q.end():]
            head += "\n  wire [%d:0] CY4TD_VW%d;" % (n - 1, k)
            tail += "\n  VDLY #(.N(%d),.D(%d'h%x)) CY4TD_VD%d (.o(CY4TD_VW%d),.i(%s));" % (
                n, 16 * n, sum(v << (16 * b) for b, v in bits.items()), k, k, q.group(1))
            count[0] += 1
            count[1] += len(bits)
        return head + body + tail

    with open(src, newline="", encoding="utf-8") as f:
        text = f.read().replace("\r\n", "\n")
    if "CY4TD_V" in text:
        sys.exit("the delays are already there")
    text = re.sub(r"(?ms)\n  (%s) #\(.*?\)\) *\n?\s*(\\\S+ |\w+)\s*\n\s+\(\..*?\);" % "|".join(BLOCKS), cell, text)
    if todo or not count[0]:
        sys.exit("ports not found in the netlist: %s" % list(todo)[:5])
    with open(dst, "w", newline="\n", encoding="utf-8") as f:
        f.write(text + VDLY)
    print("VECTOR WIRES: %d ports, %d bits of DSP / BRAM inputs got their SDF wire delay" % tuple(count))

if __name__ == "__main__":
    if len(sys.argv) != 6:
        sys.exit(__doc__)
    main(*sys.argv[1:])
