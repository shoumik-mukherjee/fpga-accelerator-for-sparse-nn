#!/usr/bin/env python3
"""scripts/board_up_edge.py -- one command to program the EDGE Artix 7 (xc7a50tftg256-1) and check that it answers.

Steps (the Basys 3 version is scripts/board_up.py):
  0. the bitstream: print its SHA-256; if <bit>.sha256 lies next to it, the two must agree
  1. refuse if another Vivado is running (it may hold the JTAG target)
  2. find the board's serial port(s): USB vendor ID 0403 (FTDI). The FT2232H on the board can show one or two ports;
     which channel carries the UART is not documented, so all ports of the ONE board are kept. Several boards: refused.
     --port COMn skips the search.
  3. vivado -source scripts/program_edge.tcl: JTAG/SRAM only, never the flash. It refuses any board that is not an
     xc7a50t and any bitstream that is not for it
  4. scripts/board_ping.py on each kept port; the first valid answer counts. Expected: version 04, 20 classes
Last line: "BOARD READY (EDGE Artix 7, version 04, 20 classes)" or "BOARD NOT READY: <step and what to do>".
Exit code 0 only if ready.

The ping proves that a protocol v4 design with 20 classes runs. It can NOT tell which weights are loaded: every v4
bitstream gives the same ping. The scores can: python scripts/board_frame.py --port COMn --cycles 33984/26386
--mem board/mem_phase5

  python scripts/board_up_edge.py [--bit board/out/phase5_edge/edge_phase5.bit] [--port COMn] [--vivado <dir>] [--dry-run]

--dry-run does steps 0 to 2 and prints the Vivado command: nothing is programmed and no port is opened (exit code 1).
Close the dashboard first: it holds the COM port. Offline test: python scripts/test_board_up_edge.py
"""
import argparse
import hashlib
import os
import re
import subprocess
import sys
import time

import board_up as bu            # Basys 3 script: other_vivado(), done(), FTDI_VID, ROOT

ROOT = bu.ROOT
DEFAULT_BIT = os.path.join("board", "out", "phase5_edge", "edge_phase5.bit")
LOG = os.path.join(ROOT, "board", "out", "program_edge.log")
WANT_VERSION = 4
WANT_CLASSES = 20
CHANNELS = {0x6010: "AB", 0x6011: "ABCD"}          # FTDI chips whose serial number gets a channel letter per port

NO_PORT_HELP = """What to check:
  - power: switch SW2 on USB, the board switched on (a power LED is lit)
  - cable: USB cable in the USB JTAG port U9 of the board, not a charge-only cable
  - Device Manager (devmgmt.msc): "USB Serial Port (COMn)" under Ports (COM & LPT)
  - only "USB Serial Converter A" and "B" there, but no COM port: USB Serial Converter B > Properties > Advanced >
    tick Load VCP, then replug the cable (no port still: do the same for Converter A)"""


def board_key(p):
    """Same key = same board: serial number without the channel letter, else the USB location without the interface.
    Without an own serial number Windows gives only a short fragment (such as "6"), which identifies nothing."""
    sn = (getattr(p, "serial_number", None) or "").upper()
    if len(sn) > 1 and sn[-1] in CHANNELS.get(getattr(p, "pid", None), ""):
        sn = sn[:-1]
    if len(sn) >= 4:
        return "serial number " + sn
    loc = re.sub(r":.*$", "", getattr(p, "location", None) or "")
    return "USB location " + loc if loc else "unknown serial number"


def pick_ports(ports):
    """-> (port names of the one board, None) or (None, error). `ports`: pyserial comports() entries. No I/O."""
    boards = {}
    for p in ports:
        if getattr(p, "vid", None) == bu.FTDI_VID:
            boards.setdefault(board_key(p), []).append(p.device)
    if not boards:
        seen = ", ".join("%s (%s)" % (p.device, p.description) for p in ports) or "none"
        return None, "no FTDI serial port found, see the list above (serial ports seen: %s)" % seen
    # one FT2232H has two channels, so more than two ports are more than one board, whatever the serial numbers say
    if len(boards) > 1 or any(len(d) > 2 for d in boards.values()):
        what = "; ".join("%s: %s" % (k, ", ".join(d)) for k, d in boards.items())
        return None, "more than one FTDI board or cable is connected (%s): connect only the EDGE board, or give --port" % what
    names = next(iter(boards.values()))
    return sorted(names, key=lambda s: (len(s), s)), None


def file_sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def check_sha(bit):
    """-> (sha256 of the file, None) or (sha256, error)"""
    sha = file_sha256(bit)
    side = bit + ".sha256"
    if not os.path.isfile(side):
        return sha, None
    with open(side, "rb") as f:
        raw = f.read()
    text = raw.decode("utf-16" if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig", errors="replace")
    m = re.match(r"\s*([0-9a-fA-F]{64})\b", text)
    if not m:
        return sha, "%s holds no SHA-256" % side
    if m.group(1).lower() != sha:
        return sha, "SHA-256 mismatch: %s says %s. Copy or build the bitstream again" % (side, m.group(1).lower())
    return sha, None


def program(vivado, bit):
    """-> None or an error text"""
    exe = os.path.join(vivado, "bin", "vivado.bat" if os.name == "nt" else "vivado")
    cmd = [exe, "-mode", "batch", "-nojournal", "-log", LOG, "-source", os.path.join(ROOT, "scripts", "program_edge.tcl"),
           "-tclargs", bit]
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    t0 = time.time()
    try:
        p = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, errors="replace", timeout=300)
    except FileNotFoundError:
        return "vivado not found at %s, give --vivado" % exe
    except subprocess.TimeoutExpired:
        return "vivado did not finish within 300 s: replug the board, close Vivado, then rerun"
    lines = (p.stdout + p.stderr).splitlines()              # script lines echoed by Vivado start with "#"
    for l in lines:
        if l.startswith(("PROGRAM_", "ERROR", "CRITICAL WARNING")):
            print("  " + l.strip())
    print("  vivado exit code %d, %.0f s (full log: %s)" % (p.returncode, time.time() - t0, LOG))
    err = next((l[len("PROGRAM_ERROR: "):] for l in lines if l.startswith("PROGRAM_ERROR: ")), None)
    if err or p.returncode != 0 or not any(l.startswith("PROGRAM_OK") for l in lines):
        return err or "no PROGRAM_OK from vivado (exit code %d), see %s" % (p.returncode, LOG)
    return None


def ping(port):
    """-> (version, classes, None) or (None, None, reason)"""
    try:
        q = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "board_ping.py"), "--port", port],
                           capture_output=True, text=True, errors="replace", timeout=30)
    except subprocess.TimeoutExpired:
        return None, None, "%s: ping hangs" % port
    for l in q.stdout.splitlines():
        print("  " + re.sub(r"\s*\(basys3_\w+\.bit\)", "", l))      # board_ping.py names the Basys 3 files
    if q.returncode == 2:
        return None, None, "%s: cannot open the port (close the dashboard and serial terminals)" % port
    mv = re.search(r"^version : ([0-9a-f]{2})", q.stdout, re.M)
    mc = re.search(r"^classes : (\d+)", q.stdout, re.M)
    if q.returncode != 0 or not mv or not mc:
        return None, None, "%s: no valid answer" % port
    return int(mv.group(1), 16), int(mc.group(1)), None


def main():
    ap = argparse.ArgumentParser(description="Program the EDGE Artix 7 over JTAG (SRAM only) and ping it.")
    ap.add_argument("--bit", default=DEFAULT_BIT)
    ap.add_argument("--port", help="use this serial port instead of searching (e.g. COM5)")
    ap.add_argument("--vivado", default=r"D:\vivado\2026.1\Vivado")
    ap.add_argument("--dry-run", action="store_true", help="steps 0 to 2 only: program nothing, open no port")
    a = ap.parse_args()

    # ---- step 0: bitstream
    bit = os.path.normpath(os.path.join(ROOT, a.bit))       # an absolute --bit stays as it is
    if not bit.lower().endswith(".bit"):
        return bu.done(False, "step 0 (bitstream): not a .bit file: %s" % bit)
    if not os.path.isfile(bit):
        return bu.done(False, "step 0 (bitstream): not found: %s" % bit)
    sha, err = check_sha(bit)
    print("bitstream  : %s" % bit)
    print("SHA-256    : %s%s" % (sha, "" if err or not os.path.isfile(bit + ".sha256") else "  (agrees with the .sha256 file)"))
    if err:
        return bu.done(False, "step 0 (bitstream): " + err)

    # ---- step 1: no other Vivado
    busy = bu.other_vivado()
    if busy:
        return bu.done(False, "step 1 (JTAG): another Vivado is running (%s): close it, then rerun" % ", ".join(busy))

    # ---- step 2: serial ports, before JTAG: no point programming a board that cannot be pinged
    if a.port:
        ports = [a.port]
    else:
        try:
            from serial.tools import list_ports
        except ImportError:
            return bu.done(False, "step 2 (serial port): pyserial is missing, use the Python of the main checkout's .venv")
        ports, err = pick_ports(list(list_ports.comports()))
        if err:
            if err.startswith("no FTDI"):
                print(NO_PORT_HELP)
            return bu.done(False, "step 2 (serial port): " + err)
    print("serial port: %s%s" % (", ".join(ports), " (--port)" if a.port else " (found, USB VID 0403)"))

    if a.dry_run:
        print("dry run: would run %s with scripts/program_edge.tcl, then ping %s" % (a.vivado, ", ".join(ports)))
        return bu.done(False, "dry run, nothing was programmed")

    # ---- step 3: program over JTAG
    print("step 3: programming %s over JTAG (SRAM only) ..." % os.path.basename(bit))
    err = program(a.vivado, bit)
    if err:
        return bu.done(False, "step 3 (program): " + err)

    # ---- step 4: ping
    time.sleep(1.0)
    reasons = []
    for port in ports:
        print("step 4: ping on %s ..." % port)
        ver, ncls, err = ping(port)
        if err:
            reasons.append(err)
            continue
        if ver != WANT_VERSION:
            return bu.done(False, "step 4 (ping): %s answers with design version %02d, expected %02d: wrong bitstream?"
                           % (port, ver, WANT_VERSION))
        if ncls != WANT_CLASSES:
            return bu.done(False, "step 4 (ping): %s answers with %d classes, expected %d: wrong bitstream?"
                           % (port, ncls, WANT_CLASSES))
        print("UART port  : %s (choose this one in the dashboard)" % port)
        print("note       : the ping cannot tell which weights are loaded. The scores can:")
        print("             python scripts/board_frame.py --port %s --cycles 33984/26386 --mem board/mem_phase5" % port)
        return bu.done(True, "(EDGE Artix 7, version %02d, %d classes)" % (ver, ncls))
    return bu.done(False, "step 4 (ping): the board is programmed but does not answer (%s). Press reset (top button) and "
                   "rerun; if it fails again, try the board's other COM port with --port" % "; ".join(reasons))


if __name__ == "__main__":
    sys.exit(main())
