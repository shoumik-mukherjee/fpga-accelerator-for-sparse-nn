#!/usr/bin/env python3
r"""
scripts/fix_saif.py  --  repair xsim SAIF net names so Vivado's read_saif can match them.

Problem: for nets whose names contain [ ] / . (escaped Verilog identifiers in the
routed funcsim netlist), xsim writes the name escaped TWICE, e.g.

    (\\FSM_sequential_state\[0\]_i_1_n_0\  (T0 31400) ...

i.e. an extra leading "\\" and a trailing "\ ". read_saif does not match these,
so ~30 % of nets fall back to default (vectorless) activity.

Escaped BUS bits get the same treatment, with the bit index after the "\ ":

    (\\u_ctrl\/bw_r\ \[0\] (T0 3121400) ...

Fix: strip the extra leading "\\" and the "\ " terminator, keep the inner,
already SAIF-escaped name (and bit index):

    (FSM_sequential_state\[0\]_i_1_n_0 (T0 31400) ...
    (u_ctrl\/bw_r\[0\] (T0 3121400) ...

Usage:
    python scripts/fix_saif.py in.saif                # writes in_fixed.saif
    python scripts/fix_saif.py in.saif -o out.saif
    python scripts/fix_saif.py in.saif --inplace      # overwrite (keeps in.saif.bak)
Prints how many names were repaired.
"""
import argparse, os, re, shutil, sys

# "(" + "\\" + name + "\ " [+ "\[i\]"] + whitespace + "(T0"
PAT = re.compile(r'\(\\\\(\S+?)\\ (\\\[\d+\\\])?(\s+\(T0 )')

def fix(text):
    return PAT.subn(lambda m: "(" + m.group(1) + (m.group(2) or "") + m.group(3), text)

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("saif")
    ap.add_argument("-o", "--out")
    ap.add_argument("--inplace", action="store_true")
    a = ap.parse_args()
    with open(a.saif, "rb") as f:
        raw = f.read()
    text = raw.decode("latin-1")
    fixed, n = fix(text)
    if a.inplace:
        shutil.copy(a.saif, a.saif + ".bak")
        out = a.saif
    else:
        out = a.out or os.path.splitext(a.saif)[0] + "_fixed.saif"
    with open(out, "wb") as f:
        f.write(fixed.encode("latin-1"))
    left = len(re.findall(r'^\s*\(\\\\', fixed, re.M))
    print(f"{os.path.basename(a.saif)}: repaired {n} escaped net name(s) -> {out}"
          + (f"   WARNING: {left} still look escaped" if left else ""))
    return 0

if __name__ == "__main__":
    sys.exit(main())
