#!/usr/bin/env python3
r"""
scripts/saif_prep.py -- fast pre-pass for power_stagec.tcl report_power (step 6p).

Does exactly what power_stagec.tcl's Tcl procs saif_fix + saif_div did, byte for byte:
  1. saif_fix, regsub 1: (INSTANCE\s+[^\s\\]+)\\\([^)]*\)  -> \1
     strips the testbench parameter list "\(MODE\=2\,...\)" from the top INSTANCE name.
  2. saif_fix, regsub 2: \(\\\\(\S+?)\\ (\\\[[0-9]+\\\])?(\s+\(T0 )  -> (\1\2\3
     undoes xsim's double escaping of net names (see scripts/fix_saif.py).
  3. saif_div (only if factor != 1): every (T0|T1|TX|TZ|TB|DURATION <n>) -> n // factor
     (TC is not touched), i.e. the 0.5 ns -> 10 ns time compression, /20.
All matches are unique (\S cannot cross the "\ " that ends a name), so Tcl's ARE and Python's re
give the same matches; equivalence is checked byte for byte by scripts/check_saif_prep.tcl.

Usage: python scripts/saif_prep.py <in.saif> <out.saif> <factor>
"""
import re
import sys

R1 = re.compile(rb'(INSTANCE\s+[^\s\\]+)\\\([^)]*\)')
R2 = re.compile(rb'\(\\\\(\S+?)\\ (\\\[[0-9]+\\\])?(\s+\(T0 )')
RD = re.compile(rb'(\((?:T0|T1|TX|TZ|TB|DURATION) +)(\d+)(\))')


def prep(s: bytes, factor: int) -> bytes:
    s = R1.sub(rb'\1', s)
    s = R2.sub(lambda m: b'(' + m.group(1) + (m.group(2) or b'') + m.group(3), s)
    if factor != 1:
        s = RD.sub(lambda m: m.group(1) + str(int(m.group(2)) // factor).encode() + m.group(3), s)
    return s


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__)
        return 2
    src, dst, factor = sys.argv[1], sys.argv[2], int(sys.argv[3])
    with open(src, 'rb') as fh:
        s = fh.read()
    with open(dst, 'wb') as fh:
        fh.write(prep(s, factor))
    return 0


if __name__ == '__main__':
    sys.exit(main())
