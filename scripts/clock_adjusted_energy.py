#!/usr/bin/env python3
"""Clock-adjusted whole-CNN energy (Stage C step 6p): give the 2:4 build the dense build's clock-tree power.

Why: the two routed out-of-context builds (MODE=1 dense model, MODE=2 2:4 model, same stagec_top RTL) got different
clock trees from place and route (Vivado "Clocks" row about 12.7 mW vs 6.2 mW). That difference comes from the
build, not from sparsity, so for a sparsity-only comparison the 2:4 build is charged the dense build's clock power.

Inputs (all from committed evidence, nothing re-run):
  results/evidence/stagec_step6p_summary.log
    - C2 rows: mean glitch-aware dynamic power per layer over 20 images (SDF) and the layer window length in cycles
    - "## array set PW" rows (one per mode): per-image, per-layer Vivado component powers incl. "Clocks" (mW @ 100 MHz)
  results/evidence/stagec_step6p_power_m{1,2}/m{1,2}_sdf_img*_*_power.rpt
    - "Device Static (W)" row (Vivado report_power)
Formula (COMPUTED):
  P_adj(2:4, L) = P_dyn(2:4, L) - Clk(2:4, L) + Clk(dense, L)        Clk = mean "Clocks" over the 20 SDF images of layer L
  E(L)         = P * cycles(L) * 10 ns
  total incl. static: E_dyn + P_static * (sum of cycles) * 10 ns
Usage:  python scripts/clock_adjusted_energy.py [--md results/evidence/clock_adjusted_energy.md]
"""
import argparse
import glob
import os
import re
import statistics as st

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EV = os.path.join(ROOT, "results", "evidence")
SUMMARY = os.path.join(EV, "stagec_step6p_summary.log")
LAYERS = ("conv1", "conv2", "fc")
PERIOD_NS = 10.0
REL = lambda p: os.path.relpath(p, ROOT).replace("\\", "/")


def read_summary():
    lines = open(SUMMARY, encoding="utf-8", errors="replace").read().splitlines()
    c2, pw = {}, {}
    for i, ln in enumerate(lines, 1):
        m = re.match(r"\s+MODE=(\d) (conv1|conv2|fc)\s+P\s+([\d.]+) mW\s+x\s+(\d+) cycles\s+->\s+E\s+([\d.]+) nJ", ln)
        if m:
            c2[(int(m.group(1)), m.group(2))] = dict(P=float(m.group(3)), cyc=int(m.group(4)), E=float(m.group(5)), line=i)
        if ln.startswith("## array set PW"):
            for mm in re.finditer(r"(\d),sdf,(\d+),(conv1|conv2|fc) \{([^}]*)\}", ln):
                kv = mm.group(4).split()
                d = {kv[j]: float(kv[j + 1]) for j in range(0, len(kv), 2)}
                pw.setdefault((int(mm.group(1)), mm.group(3)), {})[int(mm.group(2))] = dict(d, line=i)
    return c2, pw


def read_static(mode):
    vals, src = [], []
    for f in sorted(glob.glob(os.path.join(EV, f"stagec_step6p_power_m{mode}", f"m{mode}_sdf_img*_power.rpt"))):
        for i, ln in enumerate(open(f, encoding="utf-8", errors="replace"), 1):
            m = re.match(r"\|\s*Device Static \(W\)\s*\|\s*([\d.]+)", ln)
            if m:
                vals.append(float(m.group(1))); src.append(f"{REL(f)}:{i}")
    return vals, src


def pct(a, b):
    return 100.0 * (a / b - 1.0)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--md", default=os.path.join(EV, "clock_adjusted_energy.md"))
    a = ap.parse_args()
    c2, pw = read_summary()
    for m in (1, 2):
        for L in LAYERS:
            assert (m, L) in c2, f"C2 row missing for MODE={m} {L}"
            assert len(pw[(m, L)]) == 20, f"PW rows for MODE={m} {L}: {len(pw[(m, L)])} images, want 20"
            # cross-check: mean of the per-image Dyn rows == the C2 mean
            dm = st.mean(v["Dyn"] for v in pw[(m, L)].values())
            assert abs(dm - c2[(m, L)]["P"]) < 0.0015, f"Dyn mean {dm} != C2 {c2[(m, L)]['P']} for MODE={m} {L}"
    clk = {k: st.mean(v["Clocks"] for v in d.values()) for k, d in pw.items()}
    clk_rng = {k: (min(v["Clocks"] for v in d.values()), max(v["Clocks"] for v in d.values())) for k, d in pw.items()}
    stat = {}
    for m in (1, 2):
        vals, src = read_static(m)
        assert len(vals) == 60, f"MODE={m}: {len(vals)} SDF power reports, want 60"
        stat[m] = dict(W=st.mean(vals), lo=min(vals), hi=max(vals), n=len(vals), src=src[0])

    def run(clkfn):
        rows, E = [], {1: 0.0, 2: 0.0, "2adj": 0.0}
        for L in LAYERS:
            d, s = c2[(1, L)], c2[(2, L)]
            cd, cs = clkfn(1, L), clkfn(2, L)
            p_adj = s["P"] - cs + cd
            e_d, e_s = d["P"] * d["cyc"] * PERIOD_NS / 1000, s["P"] * s["cyc"] * PERIOD_NS / 1000
            e_a = p_adj * s["cyc"] * PERIOD_NS / 1000
            E[1] += e_d; E[2] += e_s; E["2adj"] += e_a
            rows.append(dict(L=L, Pd=d["P"], Ps=s["P"], cd=cd, cs=cs, Pa=p_adj, cyd=d["cyc"], cys=s["cyc"],
                             Ed=e_d, Es=e_s, Ea=e_a, raw=pct(e_s, e_d), adj=pct(e_a, e_d)))
        cyc = {1: sum(c2[(1, L)]["cyc"] for L in LAYERS), 2: sum(c2[(2, L)]["cyc"] for L in LAYERS)}
        S = {m: stat[m]["W"] * 1000 * cyc[m] * PERIOD_NS / 1000 for m in (1, 2)}      # nJ
        tot = dict(raw=pct(E[2], E[1]), adj=pct(E["2adj"], E[1]),
                   inc_raw=pct(E[2] + S[2], E[1] + S[1]), inc_adj=pct(E["2adj"] + S[2], E[1] + S[1]),
                   E=E, S=S, cyc=cyc)
        return rows, tot

    rows, tot = run(lambda m, L: clk[(m, L)])
    rows62, tot62 = run(lambda m, L: 12.7 if m == 1 else 6.2)

    out = []
    P = out.append
    P("# Clock-adjusted whole-CNN energy (2:4 build charged the dense build's clock power)")
    P("")
    P("Generated by `python scripts/clock_adjusted_energy.py` from committed evidence only (no Vivado or xsim run).")
    P("Every result below is **COMPUTED** from **VIVADO REPORT** power (glitch-aware, SDF-annotated SAIF, routed out-of-context")
    P("`stagec_top` builds, one per model, 100 MHz) and **SIMULATION** window lengths (cycles).")
    P("")
    P("## Formula")
    P("- `P_adj(2:4, L) = P_dyn(2:4, L) - Clk(2:4, L) + Clk(dense, L)`; `Clk` = mean Vivado `Clocks` row of layer L over the 20 SDF images.")
    P("- `E(L) = P x cycles(L) x 10 ns`; change = `E(2:4) / E(dense) - 1`.")
    P("- Including static: `E_dyn + P_static x (conv1+conv2+fc cycles) x 10 ns`, `P_static` = Vivado `Device Static (W)`.")
    P("")
    P("## Inputs")
    P("| Mode | Layer | P_dyn mW (C2 mean) | cycles | Clocks mW (mean of 20) | Clocks range | source |")
    P("|---|---|---|---|---|---|---|")
    for m in (1, 2):
        for L in LAYERS:
            r = c2[(m, L)]; lo, hi = clk_rng[(m, L)]
            P(f"| {m} {'dense' if m == 1 else '2:4'} | {L} | {r['P']:.3f} | {r['cyc']} | {clk[(m, L)]:.4f} | {lo:.2f}..{hi:.2f} | "
              f"`{REL(SUMMARY)}:{r['line']}` (P, cycles), `:{next(iter(pw[(m, L)].values()))['line']}` (Clocks) |")
    for m in (1, 2):
        s = stat[m]
        P(f"- Static, MODE={m}: {s['W'] * 1000:.1f} mW (all {s['n']} SDF reports {s['lo'] * 1000:.0f}..{s['hi'] * 1000:.0f} mW), e.g. `{s['src']}`")
    P("- Cross-check: the mean of the per-image `Dyn` values in the PW rows equals each C2 mean (asserted by the script).")
    P("")
    P("## Results (COMPUTED), clocks from the per-layer evidence rows")
    P("| Layer | dense nJ | 2:4 raw nJ | raw change | 2:4 P_adj mW | 2:4 adjusted nJ | adjusted change |")
    P("|---|---|---|---|---|---|---|")
    for r in rows:
        P(f"| {r['L']} | {r['Ed']:.2f} | {r['Es']:.2f} | {r['raw']:+.1f}% | {r['Pa']:.3f} | {r['Ea']:.2f} | **{r['adj']:+.1f}%** |")
    E = tot["E"]
    P(f"| total dynamic | {E[1]:.2f} | {E[2]:.2f} | {tot['raw']:+.1f}% | | {E['2adj']:.2f} | **{tot['adj']:+.1f}%** |")
    P(f"| total incl. static | {E[1] + tot['S'][1]:.2f} | {E[2] + tot['S'][2]:.2f} | {tot['inc_raw']:+.1f}% | | "
      f"{E['2adj'] + tot['S'][2]:.2f} | **{tot['inc_adj']:+.1f}%** |")
    P("")
    P(f"Static energy: dense {tot['S'][1]:.2f} nJ ({tot['cyc'][1]} cycles), 2:4 {tot['S'][2]:.2f} nJ ({tot['cyc'][2]} cycles).")
    P("")
    P("## Same calculation with the rounded clock values 12.7 / 6.2 mW (for comparison)")
    P("| Layer | adjusted change |")
    P("|---|---|")
    for r in rows62:
        P(f"| {r['L']} | {r['adj']:+.1f}% |")
    P(f"| total dynamic | {tot62['adj']:+.1f}% |")
    P(f"| total incl. static | {tot62['inc_adj']:+.1f}% |")
    P("")
    P("## Ratios for the dashboard (whole CNN, one model alone, COMPUTED)")
    pd_ = E[1] / (tot["cyc"][1] * PERIOD_NS / 1000); pa = E["2adj"] / (tot["cyc"][2] * PERIOD_NS / 1000)
    P(f"- mean dynamic power: dense {pd_:.3f} mW, 2:4 clock-adjusted {pa:.3f} mW -> power x{pa / pd_:.3f}")
    P(f"- time: {tot['cyc'][2]} / {tot['cyc'][1]} cycles -> x{tot['cyc'][2] / tot['cyc'][1]:.3f}")
    P(f"- energy: x{E['2adj'] / E[1]:.3f} ({tot['adj']:+.1f}%)")
    P("")
    P("Caveat: Vivado `Device Static` comes from the same report_power runs (SAIF time-compressed /20, see the summary log");
    P("header); it is a model estimate, not a measurement. No power sensor exists on the board.")
    txt = "\n".join(out) + "\n"
    open(a.md, "w", encoding="utf-8", newline="\n").write(txt)
    print(txt)


if __name__ == "__main__":
    main()
