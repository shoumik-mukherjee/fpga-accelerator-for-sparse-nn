#!/usr/bin/env python3
"""scripts/board_up.py -- one command to (re)program the Basys 3 and check it answers. For demos.

Steps (any Basys 3: no serial numbers or COM names are hard-coded):
  0. find the board's USB-UART: the one serial port with USB vendor ID 0403 (FTDI; the Basys 3 uses an FT2232),
     unless --port is given (listing ports does not open them)
  1. refuse if another Vivado is running (a Hardware Manager GUI may hold the JTAG target; close it first)
  2. vivado -mode batch -source scripts/program_board.tcl -tclargs <bit>   (JTAG/SRAM only, never the QSPI flash;
     takes the single Digilent JTAG target)
  3. scripts/board_ping.py --port <port>, and check the design version: 04 for basys3_stagec.bit, 03 for basys3_demo.bit
Prints one final line: "BOARD READY (version NN, M classes)" or "BOARD NOT READY: <failing step>". Exit 0 only if ready.

  python scripts/board_up.py [--bit board/out/stagec/basys3_stagec.bit] [--port COMn] [--vivado D:\\vivado\\2026.1\\Vivado]
"""
import argparse
import os
import re
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_BIT = os.path.join("board", "out", "stagec", "basys3_stagec.bit")


def other_vivado():
    """running vivado.exe processes (Windows tasklist), [] if none or not on Windows. A leftover hw_server alone is fine
    (it accepts several clients); a running Vivado may have the target open in its Hardware Manager."""
    if os.name != "nt":
        return []
    out = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True).stdout
    return [l.split(",")[0].strip('"') + " pid " + l.split(",")[1].strip('"')
            for l in out.splitlines() if re.match(r'"vivado\.exe"', l, re.I)]


FTDI_VID = 0x0403


def pick_port(ports, override=None):
    """-> (port name, None) or (None, error). `ports`: pyserial list_ports.comports() entries (need .device, .vid,
    .description). Pure function (no I/O), unit-tested in scripts/test_board_up.py."""
    if override:
        return override, None
    ftdi = [p for p in ports if getattr(p, "vid", None) == FTDI_VID]
    if not ftdi:
        seen = ", ".join("%s (%s)" % (p.device, p.description) for p in ports) or "no serial ports at all"
        return None, "no FTDI (USB VID 0403) serial port found; is the Basys 3 plugged in? Ports seen: " + seen
    if len(ftdi) > 1:
        return None, "%d FTDI serial ports found (%s); connect only one board or give --port" % (
            len(ftdi), ", ".join(p.device for p in ftdi))
    return ftdi[0].device, None


def detect_port(override=None):
    if override:
        return override, None
    from serial.tools import list_ports
    return pick_port(list(list_ports.comports()))


def done(ok, msg):
    print(("BOARD READY " if ok else "BOARD NOT READY: ") + msg)
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description="Program the Basys 3 over JTAG and ping it.")
    ap.add_argument("--bit", default=DEFAULT_BIT)
    ap.add_argument("--port", help="override the auto-detected FTDI port (e.g. COM15)")
    ap.add_argument("--vivado", default=r"D:\vivado\2026.1\Vivado")
    ap.add_argument("--expect-version", type=lambda s: int(s, 0), help="default: 4 for *stagec*, 3 for basys3_demo.bit")
    a = ap.parse_args()

    bit = a.bit if os.path.isabs(a.bit) else os.path.join(ROOT, a.bit)
    name = os.path.basename(bit)
    if not name.lower().endswith(".bit"):                  # checked before anything touches JTAG
        return done(False, "step 0 (bitstream): %s is not a .bit file" % name)
    if not os.path.isfile(bit):
        return done(False, "step 0 (bitstream): not found: %s" % bit)
    want = a.expect_version or (4 if "stagec" in name else 3 if name == "basys3_demo.bit" else None)
    if want is None:
        return done(False, "step 0 (arguments): unknown bitstream %s, give --expect-version" % name)

    port, perr = detect_port(a.port)                       # before JTAG: no point programming a board we cannot ping
    if perr:
        return done(False, "step 0 (serial port): " + perr)
    print("serial port: %s%s" % (port, " (--port)" if a.port else " (auto-detected, USB VID 0403)"))

    busy = other_vivado()
    if busy:
        print("Another Vivado is running: %s" % ", ".join(busy))
        print("If its Hardware Manager has the board open, close the target there (or close Vivado), then rerun.")
        return done(False, "step 1 (JTAG): another Vivado is running; not fighting it for the target")

    # ---- step 2: program over JTAG
    exe = os.path.join(a.vivado, "bin", "vivado.bat" if os.name == "nt" else "vivado")
    log = os.path.join(ROOT, "board", "out", "program_board.log")
    os.makedirs(os.path.dirname(log), exist_ok=True)
    cmd = [exe, "-mode", "batch", "-nojournal", "-log", log, "-source", os.path.join(ROOT, "scripts", "program_board.tcl"),
           "-tclargs", bit]
    print("step 2: programming %s over JTAG (SRAM only) ..." % name)
    t0 = time.time()
    try:
        p = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=300)
    except FileNotFoundError:
        return done(False, "step 2 (program): vivado not found at %s" % exe)
    except subprocess.TimeoutExpired:
        return done(False, "step 2 (program): vivado did not finish within 300 s")
    lines = (p.stdout + p.stderr).splitlines()
    for l in lines:
        if l.lstrip().startswith("#"):                      # Vivado echoes the script's source lines
            continue
        if l.startswith("PROGRAM_") or "End of startup status" in l or l.startswith(("ERROR", "CRITICAL WARNING")):
            print("  " + l.strip())
    print("  vivado exit code %d, %.0f s (full log: %s)" % (p.returncode, time.time() - t0, os.path.relpath(log, ROOT)))
    err = next((l for l in lines if l.startswith("PROGRAM_ERROR")), None)
    if p.returncode != 0 or not any(l.startswith("PROGRAM_OK") for l in lines):
        return done(False, "step 2 (program): " + (err[len("PROGRAM_ERROR: "):] if err else "vivado exit code %d" % p.returncode))

    # ---- step 3: ping over USB-UART
    time.sleep(1.0)
    print("step 3: ping on %s ..." % port)
    q = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "board_ping.py"), "--port", port],
                       capture_output=True, text=True, timeout=30)
    for l in q.stdout.splitlines():
        print("  " + l)
    if q.returncode != 0:
        return done(False, "step 3 (ping): board_ping.py exit code %d" % q.returncode)
    mv = re.search(r"^version : ([0-9a-f]{2})", q.stdout, re.M)
    mc = re.search(r"^classes : (\d+)", q.stdout, re.M)
    if not mv or not mc:
        return done(False, "step 3 (ping): could not read version/classes from board_ping.py")
    ver, ncls = int(mv.group(1), 16), int(mc.group(1))
    if ver != want:
        return done(False, "step 3 (ping): design version %02d, expected %02d for %s" % (ver, want, name))
    return done(True, "(version %02d, %d classes)" % (ver, ncls))


if __name__ == "__main__":
    sys.exit(main())
