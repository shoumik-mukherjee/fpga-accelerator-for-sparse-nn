#!/usr/bin/env python3
"""scripts/test_board_up.py -- offline unit test of board_up.py's serial-port picker. Opens no port and no JTAG:
pick_port() is fed fake pyserial port lists; serial.tools.list_ports is replaced by a stub for detect_port().

    python scripts/test_board_up.py
"""
import importlib.util
import os
import sys
import types
from types import SimpleNamespace as Port

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("board_up", os.path.join(HERE, "board_up.py"))
bu = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bu)                     # import only: main() is not run

basys = Port(device="COM15", vid=0x0403, pid=0x6010, description="USB Serial Port (COM15)")        # Basys 3 (FT2232)
basys2 = Port(device="COM22", vid=0x0403, pid=0x6010, description="USB Serial Port (COM22)")       # a second board
bt1 = Port(device="COM3", vid=None, pid=None, description="Standard Serial over Bluetooth link (COM3)")
bt2 = Port(device="COM4", vid=None, pid=None, description="Standard Serial over Bluetooth link (COM4)")
other_usb = Port(device="COM7", vid=0x10C4, pid=0xEA60, description="Silicon Labs CP210x (COM7)")  # not FTDI

fails = 0
def check(name, ports, override, want_port, want_err_part):
    global fails
    port, err = bu.pick_port(ports, override)
    ok = port == want_port and ((err is None) if want_err_part is None else (err is not None and want_err_part in err))
    fails += not ok
    print("%s  %-28s -> port=%r err=%r" % ("PASS" if ok else "FAIL", name, port, err))

check("none", [], None, None, "no FTDI (USB VID 0403) serial port found")
check("one (Basys 3)", [basys], None, "COM15", None)
check("one among others", [bt1, basys, other_usb, bt2], None, "COM15", None)
check("two boards", [basys, basys2], None, None, "2 FTDI serial ports found (COM15, COM22)")
check("Bluetooth only", [bt1, bt2], None, None, "no FTDI (USB VID 0403) serial port found")
check("non-FTDI USB only", [other_usb], None, None, "Ports seen: COM7")
check("override wins (none)", [], "COM9", "COM9", None)
check("override wins (two)", [basys, basys2], "COM22", "COM22", None)

# detect_port() with a stubbed serial.tools.list_ports (no real enumeration, nothing opened)
stub = types.ModuleType("serial.tools.list_ports"); stub.comports = lambda: [bt1, basys]
tools = types.ModuleType("serial.tools"); tools.list_ports = stub
ser = types.ModuleType("serial"); ser.tools = tools
saved = {k: sys.modules.get(k) for k in ("serial", "serial.tools", "serial.tools.list_ports")}
sys.modules.update({"serial": ser, "serial.tools": tools, "serial.tools.list_ports": stub})
try:
    got = bu.detect_port(None)
finally:
    for k, v in saved.items():
        if v is None: sys.modules.pop(k, None)
        else: sys.modules[k] = v
ok = got == ("COM15", None); fails += not ok
print("%s  %-28s -> %r" % ("PASS" if ok else "FAIL", "detect_port (stubbed list)", got))

print("ALL PASS" if not fails else "%d FAILED" % fails)
sys.exit(1 if fails else 0)
