#!/usr/bin/env python3
"""scripts/board_ping.py -- ping the Basys-3 demo design over USB-UART and decode the reply.

Protocol (board/rtl/basys3_top.v, board/rtl/basys3_stagec.v), 115200 8N1:
    PC -> board : A5 00
    board -> PC : 5A <status> 'G' 'K' <version> <classes> <chk>     (7 bytes)
    chk = sum of the bytes after the marker, excluding chk, mod 256.
    version 03 = Stage A/B (basys3_demo.bit), 04 = Stage C (basys3_stagec.bit).

Sends exactly one ping. Exit code 0 only if marker, id and checksum are all OK.

Usage:  python scripts/board_ping.py [--port COM15] [--baud 115200]
"""
import argparse
import sys

import serial

REPLY_LEN = 7
VERSIONS = {0x03: "Stage A/B (basys3_demo.bit)", 0x04: "Stage C (basys3_stagec.bit)"}


def main():
    ap = argparse.ArgumentParser(description="Ping the Basys-3 demo design (A5 00) and decode the reply.")
    ap.add_argument("--port", default="COM15")
    ap.add_argument("--baud", type=int, default=115200)
    a = ap.parse_args()

    try:
        s = serial.Serial(a.port, a.baud, bytesize=8, parity="N", stopbits=1, timeout=1)
    except serial.SerialException as e:
        print(f"ERROR: cannot open {a.port}: {e}")
        return 2
    with s:
        s.reset_input_buffer()
        s.write(bytes([0xA5, 0x00]))
        s.flush()
        r = s.read(16)                  # up to 16 bytes, 1 s timeout

    print(f"sent    : a5 00  ({a.port}, {a.baud} 8N1)")
    print(f"received: {r.hex(' ') if r else '(nothing)'}  ({len(r)} bytes)")
    if len(r) < REPLY_LEN:
        print(f"FAIL: expected {REPLY_LEN} bytes, got {len(r)}")
        return 1

    m = r[:REPLY_LEN]
    marker_ok = m[0] == 0x5A
    id_ok = m[2:4] == b"GK"
    calc = sum(m[1:REPLY_LEN - 1]) & 0xFF
    chk_ok = calc == m[REPLY_LEN - 1]
    print(f"marker  : {m[0]:02x}  {'OK' if marker_ok else 'BAD (expected 5a)'}")
    print(f"status  : {m[1]:02x}")
    print(f"id      : {m[2]:02x} {m[3]:02x} = {m[2:4].decode('ascii', 'replace')!r}  {'OK' if id_ok else 'BAD (expected GK)'}")
    print(f"version : {m[4]:02x}  {VERSIONS.get(m[4], 'unknown')}")
    print(f"classes : {m[5]}")
    print(f"checksum: got {m[6]:02x}, computed {calc:02x}  {'OK' if chk_ok else 'BAD'}")
    if len(r) > REPLY_LEN:
        print(f"note    : {len(r) - REPLY_LEN} extra byte(s) after the reply")
    ok = marker_ok and id_ok and chk_ok
    print("PING OK" if ok else "PING FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
