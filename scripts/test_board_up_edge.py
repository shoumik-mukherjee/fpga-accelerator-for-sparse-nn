#!/usr/bin/env python3
"""scripts/test_board_up_edge.py -- offline test of board_up_edge.py. No board, no Vivado, no serial port:
subprocess.run, the serial module, the port list, the Vivado check and sleep are stubs. The ping runs the real
board_ping.py code on a fake serial port, so its text format is tested too. The bitstream is a dummy in a temp folder.

    python scripts/test_board_up_edge.py

Last line: ALL PASS (n) or "k FAILED of n". Exit code 0 only if all pass.
"""
import contextlib
import hashlib
import io
import os
import subprocess
import sys
import tempfile
import types
from types import SimpleNamespace as NS

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

# ---- fake pyserial, installed before board_ping.py is imported
W = NS(ports=[], replies={}, locked=(), vivado_rc=0, vivado_out="", vivado_exc=None, busy=[], cmds=[], opened=[])


class SerialException(Exception):
    pass


class FakeSerial:
    def __init__(self, port, *args, **kw):
        W.opened.append(port)
        if port in W.locked:
            raise SerialException("Access is denied.")
        self.port, self.sent = port, b""

    def __enter__(self): return self
    def __exit__(self, *e): return False
    def reset_input_buffer(self): pass
    def flush(self): pass
    def write(self, b): self.sent += b
    def read(self, n): return W.replies.get(self.port, b"")[:n] if self.sent == b"\xa5\x00" else b""


ser, tools, lp = (types.ModuleType(n) for n in ("serial", "serial.tools", "serial.tools.list_ports"))
ser.Serial, ser.SerialException, ser.tools, tools.list_ports = FakeSerial, SerialException, tools, lp
lp.comports = lambda: list(W.ports)
sys.modules.update({"serial": ser, "serial.tools": tools, "serial.tools.list_ports": lp})

import board_ping                                   # noqa: E402
import board_up_edge as be                          # noqa: E402


def fake_run(cmd, **kw):
    W.cmds.append(list(cmd))
    if "-source" in cmd:                            # Vivado
        if W.vivado_exc:
            raise W.vivado_exc
        return NS(returncode=W.vivado_rc, stdout=W.vivado_out, stderr="")
    if os.path.basename(cmd[1]) == "board_ping.py":
        buf, old = io.StringIO(), sys.argv
        sys.argv = list(cmd[1:])
        try:
            with contextlib.redirect_stdout(buf):
                rc = board_ping.main()
        finally:
            sys.argv = old
        return NS(returncode=rc, stdout=buf.getvalue(), stderr="")
    raise AssertionError("unexpected command %r" % (cmd,))


be.subprocess = NS(run=fake_run, TimeoutExpired=subprocess.TimeoutExpired)
be.bu.other_vivado = lambda: list(W.busy)
be.time = NS(time=lambda: 0.0, sleep=lambda s: None)

n = fails = 0


def check(name, ok, detail=""):
    global n, fails
    n += 1
    fails += not ok
    print("%s  %-30s %s" % ("PASS" if ok else "FAIL", name, detail))


def port(dev, sn=None, pid=0x6010, vid=0x0403, loc=None):
    return NS(device=dev, vid=vid, pid=pid, serial_number=sn, location=loc, description="USB Serial Port (%s)" % dev)


def reply(ver=4, ncls=20):
    body = bytes([0]) + b"GK" + bytes([ver, ncls])
    return b"\x5a" + body + bytes([sum(body) & 0xFF])


OK_OUT = "#     puts \"PROGRAM_OK: ...\"\nPROGRAM_DEVICE: xc7a50t_0 (xc7a50t)\nPROGRAM_OK: DONE and End of startup HIGH (xc7a50t_0, x.bit)\n"
WRONG = "wrong board: expected an xc7a50t (EDGE Artix 7), found xc7a35t (an xc7a35t is the Basys 3)"
READY = "BOARD READY (EDGE Artix 7, version 04, 20 classes)"
bt = port("COM3", vid=None, pid=None)
one = [bt, port("COM5", "EDGE0001B")]
two = [port("COM10", "EDGE0001B"), port("COM9", "EDGE0001A")]

# ---- 1. port grouping
check("reply() is the known ping", reply() == bytes.fromhex("5a00474b0414aa"))
for name, ports, want, err in [
    ("no port", [], None, "no FTDI serial port found"),
    ("Bluetooth + CP210x only", [bt, port("COM7", "0001", 0xEA60, 0x10C4)], None, "no FTDI serial port found"),
    ("one port", one, ["COM5"], None),
    ("one board, two ports", two, ["COM9", "COM10"], None),
    ("two boards", [port("COM5", "EDGE0001B"), port("COM6", "210183A6F355B")], None, "more than one FTDI board"),
    ("two boards, two ports each", two + [port("COM11", "XYZ12345A"), port("COM12", "XYZ12345B")], None, "more than one FTDI board"),
    ("no serial number, location", [port("COM5", None, loc="1-2:x.0"), port("COM6", None, loc="1-2:x.1")], ["COM5", "COM6"], None),
    ("two locations", [port("COM5", None, loc="1-2:x.1"), port("COM6", None, loc="1-3:x.1")], None, "more than one FTDI board"),
    ("serial fragment, 2 ports", [port("COM5", "6"), port("COM6", "6")], ["COM5", "COM6"], None),
    ("serial fragment, 3 ports", [port("COM5", "6"), port("COM6", "6"), port("COM7", "6")], None, "more than one FTDI board"),
    ("FT232R serial keeps its A", [port("COM5", "A5001A", 0x6001), port("COM6", "A5001B", 0x6001)], None, "more than one FTDI board"),
]:
    got, e = be.pick_ports(ports)
    check("group: " + name, got == want and ((e is None) if err is None else (e or "").startswith(err)), "%r %r" % (got, e))

# ---- 2. whole runs of main()
tmp = tempfile.TemporaryDirectory()
be.LOG = os.path.join(tmp.name, "program_edge.log")
bit = os.path.join(tmp.name, "edge_phase5.bit")
with open(bit, "wb") as f:
    f.write(b"dummy bitstream")
SHA = hashlib.sha256(b"dummy bitstream").hexdigest()
all_cmds = []


def run(name, want_last, ports=one, args=(), prog=True, pinged=None, sidecar=None, want_in="", bitfile=bit, **world):
    """want_last: start of the final line; prog: must Vivado be started; pinged: ports that must be opened, in order"""
    W.__dict__.update(ports=ports, replies={"COM5": reply()}, locked=(), vivado_rc=0, vivado_out=OK_OUT, vivado_exc=None,
                      busy=[], cmds=[], opened=[])
    W.__dict__.update(world)
    side = bit + ".sha256"
    if os.path.exists(side):
        os.remove(side)
    if sidecar is not None:
        with open(side, "wb") as f:
            f.write(sidecar)
    buf, old = io.StringIO(), sys.argv
    sys.argv = ["board_up_edge.py", "--bit", bitfile] + list(args)
    try:
        with contextlib.redirect_stdout(buf):
            rc = be.main()
    finally:
        sys.argv = old
    out = buf.getvalue()
    last = out.strip().splitlines()[-1]
    viv = [c for c in W.cmds if "-source" in c]
    all_cmds.extend(W.cmds)
    ok = (last.startswith(want_last) and (rc == 0) == (last == READY) and want_in in out and len(viv) == int(prog)
          and (pinged is None or W.opened == list(pinged)))
    check("run: " + name, ok, "rc=%r opened=%r | %s" % (rc, W.opened, last))


NOT = "BOARD NOT READY: "
run("success", READY, pinged=["COM5"], want_in="SHA-256    : " + SHA)
run("success, sha file agrees", READY, sidecar=(SHA + " *edge_phase5.bit\n").encode(), want_in="agrees")
run("success, sha file UTF-16", READY, sidecar=(SHA.upper() + "\r\n").encode("utf-16"), want_in="agrees")
run("success, UART on 2nd port", READY, ports=two, replies={"COM10": reply()}, pinged=["COM9", "COM10"], want_in="UART port  : COM10")
run("success, 1st port locked", READY, ports=two, replies={"COM10": reply()}, locked=("COM9",), pinged=["COM9", "COM10"])
run("success, --port", READY, ports=[], args=["--port", "COM22"], replies={"COM22": reply()}, pinged=["COM22"])
run("sha mismatch", NOT + "step 0 (bitstream): SHA-256 mismatch", prog=False, pinged=[], sidecar=(("0" * 64) + " *x.bit").encode())
run("sha file unreadable", NOT + "step 0 (bitstream)", prog=False, pinged=[], sidecar=b"hello")
run("bitstream missing", NOT + "step 0 (bitstream): not found", prog=False, pinged=[], bitfile=os.path.join(tmp.name, "no.bit"))
run("not a .bit file", NOT + "step 0 (bitstream): not a .bit file", prog=False, pinged=[], bitfile=os.path.join(tmp.name, "a.bin"))
run("other Vivado open", NOT + "step 1 (JTAG): another Vivado is running (vivado.exe pid 42)", prog=False, pinged=[], busy=["vivado.exe pid 42"])
run("no serial port", NOT + "step 2 (serial port): no FTDI", ports=[bt], prog=False, pinged=[], want_in="Load VCP")
run("two boards", NOT + "step 2 (serial port): more than one FTDI board", prog=False, pinged=[],
    ports=[port("COM5", "EDGE0001B"), port("COM6", "210183A6F355B")])
run("dry run", NOT + "dry run", args=["--dry-run"], prog=False, pinged=[])
run("wrong board", NOT + "step 3 (program): " + WRONG, pinged=[], vivado_rc=1, vivado_out="PROGRAM_ERROR: %s\n" % WRONG)
run("programming fails", NOT + "step 3 (program): programming failed: LOW", pinged=[], vivado_rc=1,
    vivado_out="PROGRAM_ERROR: programming failed: LOW\n")
run("vivado crash", NOT + "step 3 (program): no PROGRAM_OK from vivado (exit code 1)", pinged=[], vivado_rc=1, vivado_out="ERROR: x\n")
run("OK line only echoed", NOT + "step 3 (program): no PROGRAM_OK", pinged=[], vivado_out="#  puts \"PROGRAM_OK: x\"\n# PROGRAM_OK: x\n")
run("OK line but exit code 1", NOT + "step 3 (program)", pinged=[], vivado_rc=1)
run("vivado missing", NOT + "step 3 (program): vivado not found", pinged=[], vivado_exc=FileNotFoundError())
run("vivado timeout", NOT + "step 3 (program): vivado did not finish", pinged=[], vivado_exc=subprocess.TimeoutExpired("vivado", 300))
run("no ping answer, one port", NOT + "step 4 (ping): the board is programmed but does not answer (COM5: no valid answer)", replies={}, pinged=["COM5"])
run("no ping answer, two ports", NOT + "step 4 (ping)", ports=two, replies={}, pinged=["COM9", "COM10"])
run("port held by dashboard", NOT + "step 4 (ping): the board is programmed but does not answer (COM5: cannot open", locked=("COM5",))
run("bad ping checksum", NOT + "step 4 (ping)", replies={"COM5": reply()[:-1] + b"\x00"})
run("wrong version", NOT + "step 4 (ping): COM5 answers with design version 03, expected 04", replies={"COM5": reply(ver=3)})
run("wrong class count", NOT + "step 4 (ping): COM5 answers with 10 classes, expected 20", replies={"COM5": reply(ncls=10)})

# ---- 3. never the flash; only the EDGE Tcl script is ever started
viv = [c for c in all_cmds if "-source" in c]
check("flash: no flash command run", bool(viv) and not any("cfgmem" in x.lower() or "flash" in x.lower() for c in all_cmds for x in c))
check("flash: only program_edge.tcl", all(os.path.basename(c[c.index("-source") + 1]) == "program_edge.tcl" for c in viv))
with open(os.path.join(HERE, "board_up_edge.py"), encoding="utf-8") as f:
    check("flash: no cfgmem in the source", "cfgmem" not in f.read().lower())

# ---- 4. the double-click files must have CRLF line ends (cmd.exe)
for b in ("1_Program_Board.bat", "2_Open_Dashboard.bat"):
    with open(os.path.join(be.ROOT, b), "rb") as f:
        raw = f.read()
    check("CRLF: " + b, raw.count(b"\n") > 0 and raw.count(b"\n") == raw.count(b"\r\n"))

tmp.cleanup()
print("%d FAILED of %d" % (fails, n) if fails else "ALL PASS (%d)" % n)
sys.exit(1 if fails else 0)
