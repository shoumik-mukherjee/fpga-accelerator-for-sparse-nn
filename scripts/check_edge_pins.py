#!/usr/bin/env python3
"""
scripts/check_edge_pins.py -- compares the pins of board/edge_artix7.xdc with the official EDGE Artix 7 master XDC, port by port.

    python scripts/check_edge_pins.py <official master .xdc> [io.rpt] [--xdc board/edge_artix7.xdc]

Checks: every port of board/rtl/edge_phase5.v is constrained exactly once, with the pin, I/O standard and pull setting the
master gives for it (pb_run = master pb[4], pb_rst = master pb[0]), no pin is used twice, and the clock is 20 ns.
With io.rpt (Vivado report_io of the routed design): the same ports, and nothing else, sit on those pins.
Last line: EDGE_PINS: PASS or FAIL (exit code 0 / 1).
"""
import argparse, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RENAMED = {"pb_run": "pb[4]", "pb_rst": "pb[0]"}               # design port -> master port
PORTS = (["clk", "pb_run", "pb_rst", "usb_uart_rxd", "usb_uart_txd"] + ["sw[%d]" % i for i in range(16)] +
         ["led[%d]" % i for i in range(16)] + ["Seven_Seg[%d]" % i for i in range(8)] + ["digit[%d]" % i for i in range(4)])
INPUTS = {"clk", "pb_run", "pb_rst", "usb_uart_rxd"} | {"sw[%d]" % i for i in range(16)}

def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()

def pins(path):
    """{port: [(properties), ...]} from the active set_property -dict lines."""
    out = {}
    for line in read(path).splitlines():
        if line.lstrip().startswith("#") or "PACKAGE_PIN" not in line:
            continue
        m = re.match(r"\s*set_property\s+-dict\s*\{([^}]*)\}\s*\[\s*get_ports\s*\{?\s*([^\s{}]+)\s*\}?\s*\]", line)
        if not m:
            sys.exit("ERROR: cannot read this line of %s: %s" % (path, line.strip()))
        w = m.group(1).split()
        out.setdefault(m.group(2), []).append(dict(zip(w[0::2], w[1::2])))
    return out

def clock(path):
    m = re.search(r"^\s*create_clock\b.*-period\s+([\d.]+).*get_ports\s*\{?\s*clk\b", read(path), re.M)
    return float(m.group(1)) if m else None

def io_report(path):
    """{port: (pin, use, standard)} from the pin table of report_io."""
    out, col = {}, None
    for line in read(path).splitlines():
        if not line.startswith("|"):
            continue
        c = [x.strip() for x in line.strip().strip("|").split("|")]
        if "Pin Number" in c and "Signal Name" in c:
            col = [c.index(n) for n in ("Signal Name", "Pin Number", "Use", "IO Standard")]
        elif col and len(c) > max(col) and c[col[0]]:
            out[c[col[0]]] = tuple(c[i] for i in col[1:])
    return out

def main():
    ap = argparse.ArgumentParser(description="EDGE Artix 7 pin check against the official master XDC")
    ap.add_argument("master")
    ap.add_argument("io_rpt", nargs="?")
    ap.add_argument("--xdc", default=os.path.join(ROOT, "board", "edge_artix7.xdc"))
    a = ap.parse_args()
    master, ours, bad = pins(a.master), pins(a.xdc), []
    io = io_report(a.io_rpt) if a.io_rpt else None

    for p in PORTS:
        ref, got, errs = master.get(RENAMED.get(p, p), []), ours.get(p, []), []
        if len(ref) != 1:
            errs.append("%d entries in the master" % len(ref))
        if len(got) != 1:
            errs.append("%d entries in %s" % (len(got), os.path.basename(a.xdc)))
        if not errs and ref[0] != got[0]:
            errs.append("master %s, ours %s" % (ref[0], got[0]))
        pin = got[0].get("PACKAGE_PIN", "?") if got else "?"
        if io is not None:
            want = (pin, "INPUT" if p in INPUTS else "OUTPUT", "LVCMOS33")
            if io.get(p) != want:
                errs.append("routed design %s, expected %s" % (io.get(p), want))
        print("%-4s %-13s %-4s master %s%s" % ("FAIL" if errs else "ok", p, pin, RENAMED.get(p, p),
                                               "  <-- " + "; ".join(errs) if errs else ""))
        bad += [p] * bool(errs)

    def rule(ok, text):
        print("%-4s %s" % ("ok" if ok else "FAIL", text))
        if not ok:
            bad.append(text)
    extra = sorted(set(ours) - set(PORTS))
    rule(not extra, "no other ports in the XDC" + (": " + " ".join(extra) if extra else ""))
    used = [d.get("PACKAGE_PIN") for v in ours.values() for d in v]
    rule(len(used) == len(set(used)), "no pin used twice (%d pins)" % len(used))
    rule(clock(a.master) == clock(a.xdc) == 20.0, "clock period: master %s, ours %s ns" % (clock(a.master), clock(a.xdc)))
    if io is not None:
        extra = sorted(set(io) - set(PORTS))
        rule(not extra, "no other signals in the routed design" + (": " + " ".join(extra) if extra else ""))

    print("EDGE_PINS: %s ports=%d problems=%d%s" % ("FAIL" if bad else "PASS", len(PORTS), len(bad),
                                                    " (with io.rpt)" if io is not None else ""))
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
