#!/usr/bin/env python3
"""scripts/board_frame.py -- Stage C UART pixel-frame test (basys3_stagec.bit, cmd A5 02).

Protocol (board/rtl/basys3_stagec.v header l.7-14), 115200 8N1, chk = sum of the bytes after the marker mod 256:
    ping     : A5 00                          -> 5A 00 'G' 'K' 04 <NCLS> <chk>            (7 B)
    classify : A5 02 <784 raw px 0..255> <chk> -> 5A <st> <pd> <ps> <cyc_d:3> <cyc_s:3>
                                                  <NCLS x score_d:4> <NCLS x score_s:4> <chk>   (171 B, big-endian)
    status 00 ok, 01 bad checksum (no run), 02 unsupported.
Pixels  : board/mem/sc_pix.mem (raw 0..255, image k at k*784; the same file tb_board_stagec_uart.v sends).
Golden  : board/mem/scores.mem (per image 20 dense then 20 2:4 scores) + board/mem/expect.mem (label, pred_d, pred_s),
          python/cnn_24.py --board; equal to the step-1 dumps vivado_nn24/stagec/board/{dense,s24}/scores.mem.
Cycles  : expected 43899 / 36302 (SIMULATION, results/evidence/phase4_step1_board_stagec_uart.log, overlapped activation
          loading). The Phase 3 bitstream gives 68973 / 61376: use the el-phase3 version of this script for it.
          Job-overlap experiment (basys3_exp.bit): --cycles 33984/26386 (SIMULATION, docs/BOARD_TEST_EXP.md).

Board traffic: 1 ping, one frame per --images entry, then (unless --no-neg) 1 bad-checksum frame + 1 follow-up frame.
Stops at the first transport failure (no retries). Exit 0 only if every check passed.

    python scripts/board_frame.py [--port COM15] [--baud 115200] [--images 0-19] [--cycles D/S]
    python scripts/board_frame.py --build-only 0        # print the frame for image 0, no board access
"""
import argparse
import os
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEM = os.path.join(ROOT, "board", "mem")
NCLS, NPIX = 20, 784
RLEN = 10 + 8 * NCLS + 1                 # 171
CYC_D, CYC_S = 43899, 36302
NEG_IMG, FOLLOW_IMG = 5, 13              # bad-checksum frame uses image 5 (as the TB); follow-up uses image 13


def read_mem(name):
    with open(os.path.join(MEM, name)) as f:
        return [l.strip() for l in f if l.strip() and not l.lstrip().startswith("//")]


def s32(h):
    v = int(h, 16)
    return v - (1 << 32) if v & 0x80000000 else v


def load_golden():
    pix = [int(x, 16) for x in read_mem("sc_pix.mem")]
    sc = [s32(x) for x in read_mem("scores.mem")]
    ex = [(int(x[0:2], 16), int(x[2:4], 16), int(x[4:6], 16)) for x in read_mem("expect.mem")]
    nimg = len(pix) // NPIX
    assert len(pix) == nimg * NPIX and len(sc) == nimg * 2 * NCLS and len(ex) >= nimg, "golden file sizes"
    return pix, sc, ex, nimg


def build_frame(pix, k, corrupt=False):
    px = pix[k * NPIX:(k + 1) * NPIX]
    chk = (0x02 + sum(px)) & 0xFF
    if corrupt:
        chk = ~chk & 0xFF                # same corruption as tb_board_stagec_uart.v (send(~chk))
    return bytes([0xA5, 0x02] + px + [chk])


def parse_images(s):
    out = []
    for part in s.split(","):
        if "-" in part:
            a, b = part.split("-"); out += range(int(a), int(b) + 1)
        elif part:
            out.append(int(part))
    return out


def read_reply(ser, n):
    r = ser.read(n)
    return r


def check_reply(r):
    """marker, checksum; returns error string or None"""
    if len(r) != RLEN:
        return "got %d bytes, expected %d" % (len(r), RLEN)
    if r[0] != 0x5A:
        return "marker %02x" % r[0]
    if (sum(r[1:RLEN - 1]) & 0xFF) != r[RLEN - 1]:
        return "reply checksum %02x, computed %02x" % (r[RLEN - 1], sum(r[1:RLEN - 1]) & 0xFF)
    return None


def decode(r):
    be = lambda b: int.from_bytes(b, "big")
    sb = lambda b: int.from_bytes(b, "big", signed=True)
    scores = [sb(r[10 + 4 * n:14 + 4 * n]) for n in range(2 * NCLS)]
    return {"status": r[1], "pd": r[2], "ps": r[3], "cd": be(r[4:7]), "cs": be(r[7:10]),
            "sd": scores[:NCLS], "ss": scores[NCLS:]}


def compare(k, d, sc, ex):
    """returns (score_errs, pred_errs, cyc_errs, first mismatch text)"""
    lab, ed, es = ex[k]
    gd, gs = sc[k * 2 * NCLS:k * 2 * NCLS + NCLS], sc[k * 2 * NCLS + NCLS:(k + 1) * 2 * NCLS]
    first = None
    se = 0
    for n in range(NCLS):
        if d["sd"][n] != gd[n]:
            se += 1; first = first or "dense score %d got %d exp %d" % (n, d["sd"][n], gd[n])
        if d["ss"][n] != gs[n]:
            se += 1; first = first or "2:4 score %d got %d exp %d" % (n, d["ss"][n], gs[n])
    pe = int(d["pd"] != ed) + int(d["ps"] != es)
    if pe:
        first = first or "pred %d/%d exp %d/%d" % (d["pd"], d["ps"], ed, es)
    ce = int(d["cd"] != CYC_D) + int(d["cs"] != CYC_S)
    if ce:
        first = first or "cycles %d/%d exp %d/%d" % (d["cd"], d["cs"], CYC_D, CYC_S)
    return se, pe, ce, first


def cyc_pair(s):
    d, x = s.split("/")
    return int(d), int(x)


def main():
    global CYC_D, CYC_S, MEM
    ap = argparse.ArgumentParser(description="Stage C UART pixel-frame test against the golden scores.")
    ap.add_argument("--port", default="COM15")
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--images", default="0-19")
    ap.add_argument("--mem", default=MEM, help="folder with the golden data (default board/mem; phase5: board/mem_phase5)")
    ap.add_argument("--no-neg", action="store_true", help="skip the bad-checksum + follow-up frames")
    ap.add_argument("--build-only", type=int, metavar="K", help="print the frame for image K and exit (no board)")
    ap.add_argument("--cycles", type=cyc_pair, default=(CYC_D, CYC_S), metavar="D/S",
                    help="expected cycle counts, dense/2:4 (default %d/%d)" % (CYC_D, CYC_S))
    a = ap.parse_args()
    CYC_D, CYC_S = a.cycles; MEM = a.mem

    pix, sc, ex, nimg = load_golden()
    if a.build_only is not None:
        f = build_frame(pix, a.build_only)
        print("frame image %d: %d bytes, chk %02x" % (a.build_only, len(f), f[-1]))
        print(f.hex(" "))
        return 0

    imgs = parse_images(a.images)
    if any(k < 0 or k >= nimg for k in imgs):
        print("ERROR: images must be in 0..%d" % (nimg - 1)); return 2

    import serial
    print("board_frame.py: port %s %d 8N1 | pixels %s/sc_pix.mem | golden scores.mem + expect.mem there"
          " | cycles exp %d/%d" % (a.port, a.baud, os.path.abspath(MEM), CYC_D, CYC_S))
    try:
        ser = serial.Serial(a.port, a.baud, bytesize=8, parity="N", stopbits=1, timeout=2)
    except serial.SerialException as e:
        print("ERROR: cannot open %s: %s" % (a.port, e)); return 2

    with ser:
        ser.reset_input_buffer()
        # ---- ping, abort unless version 04
        ser.write(bytes([0xA5, 0x00])); ser.flush()
        r = ser.read(7)
        print("ping    : %s" % (r.hex(" ") or "(nothing)"))
        if len(r) != 7 or r[0] != 0x5A or r[2:4] != b"GK" or (sum(r[1:6]) & 0xFF) != r[6]:
            print("ABORT: no valid ping reply"); return 1
        if r[4] != 0x04:
            print("ABORT: design version %02x, need 04 (Stage C)" % r[4]); return 1
        print("ping OK : version 04, %d classes" % r[5])

        tot_se = tot_pe = tot_ce = 0
        n_ok = 0
        for k in imgs:
            ser.reset_input_buffer()
            t0 = time.perf_counter()
            ser.write(build_frame(pix, k)); ser.flush()
            r = read_reply(ser, RLEN)
            ms = (time.perf_counter() - t0) * 1000
            err = check_reply(r)
            if err:
                print("img%-2d FAIL transport: %s (raw %s)" % (k, err, r[:16].hex(" ")))
                print("STOP: transport failure, no retry")
                print("images=%d score_errs=%d pred_errs=%d cyc_errs=%d (stopped at img%d)" % (n_ok, tot_se, tot_pe, tot_ce, k))
                return 1
            d = decode(r)
            if d["status"] != 0:
                print("img%-2d FAIL status %02x" % (k, d["status"]))
                print("STOP: unexpected status, no retry"); return 1
            se, pe, ce, first = compare(k, d, sc, ex)
            tot_se += se; tot_pe += pe; tot_ce += ce; n_ok += 1
            print("img%-2d %s | label %2d pred %2d/%2d | cyc %d/%d | 40 scores %s | %.0f ms%s"
                  % (k, "OK  " if not (se or pe or ce) else "FAIL", ex[k][0], d["pd"], d["ps"], d["cd"], d["cs"],
                     "match" if not se else "%d differ" % se, ms, "" if not first else " | first: " + first))

        neg_fail = 0
        if not a.no_neg:
            # ---- bad checksum: status 01, all zeros after it, and no further reply (no run)
            ser.reset_input_buffer()
            ser.write(build_frame(pix, NEG_IMG, corrupt=True)); ser.flush()
            r = read_reply(ser, RLEN)
            err = check_reply(r)
            if err:
                print("neg   FAIL transport: %s (raw %s)" % (err, r[:16].hex(" "))); neg_fail += 1
            else:
                zeros = all(b == 0 for b in r[2:RLEN - 1])
                ser.timeout = 0.5
                extra = ser.read(RLEN)            # a run would answer with a second (result) reply
                ser.timeout = 2
                ok = r[1] == 0x01 and zeros and not extra
                neg_fail += int(not ok)
                print("neg   %s | bad-checksum frame (img%d, chk inverted) -> status %02x, payload %s, extra bytes in 0.5 s: %d"
                      % ("OK  " if ok else "FAIL", NEG_IMG, r[1], "all zero" if zeros else "NONZERO", len(extra)))
            # ---- follow-up valid frame
            ser.reset_input_buffer()
            ser.write(build_frame(pix, FOLLOW_IMG)); ser.flush()
            r = read_reply(ser, RLEN)
            err = check_reply(r)
            if err:
                print("follow FAIL transport: %s" % err); neg_fail += 1
            else:
                d = decode(r)
                se, pe, ce, first = compare(FOLLOW_IMG, d, sc, ex)
                ok = d["status"] == 0 and not (se or pe or ce)
                neg_fail += int(not ok)
                print("follow %s | img%d after the bad frame -> status %02x pred %d/%d cyc %d/%d, 40 scores %s%s"
                      % ("OK  " if ok else "FAIL", FOLLOW_IMG, d["status"], d["pd"], d["ps"], d["cd"], d["cs"],
                         "match" if not se else "%d differ" % se, "" if not first else " | first: " + first))

    print("images=%d score_errs=%d pred_errs=%d cyc_errs=%d%s"
          % (n_ok, tot_se, tot_pe, tot_ce, "" if a.no_neg else " neg_errs=%d" % neg_fail))
    return 0 if (tot_se == tot_pe == tot_ce == neg_fail == 0 and n_ok == len(imgs)) else 1


if __name__ == "__main__":
    sys.exit(main())
