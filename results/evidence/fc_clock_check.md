# FC-layer builds: is the clock buffered and routed? (read-only check, 2026-12-09)

**Question.** The step-6p whole-CNN builds had no clock buffer and an unrouted `clk` net, so Vivado guessed their
Clocks row (`clock_power_investigation.md`). Do the FC-layer builds behind −30.3% (`signoff_nn24.tcl`) and the
gating result (`power_nn24.tcl -tclargs cnn`) have the same problem?

**How.** `scripts/fc_clock_check.tcl` opened the four existing routed checkpoints in batch mode and only read them:
`vivado_nn24/impl_{pbase,pgated,s24base,s24gated}.dcp`. The run took 62 s (18:29:18–18:30:20) and wrote nothing.
- Log: `results/evidence/fc_clock_check.log`.
- fbase has no checkpoint of its own: it is `impl_pbase` simulated with the unpruned weights (`scripts/signoff_nn24.tcl:8,32`).
- The power reports cited below are copied to `results/evidence/fc_clock_power/` (`fp/` below). They are the zero-delay
  CNN runs `*_sc{0..4}` and the SDF sign-off runs `*_sdf_img{0..4}`.

Labels: VIVADO REPORT = read from a Vivado log or report; COMPUTED = arithmetic on those, with the formula given.

## 1. Clock structure per build (VIVADO REPORT, `results/evidence/fc_clock_check.log`)
| Build | Clock buffer (BUFG) | `clk` net | Routing nodes / PIPs | Clock loads | HD.CLK_SRC | line |
|---|---|---|---|---|---|---|
| pbase (also fbase) | **no** (0 clock cells) | LOCAL_CLOCK, ROUTE_STATUS = HIERPORT | 0 / 0 | 366 | not set | :84 |
| pgated | **no** | LOCAL_CLOCK, HIERPORT | 0 / 0 | 373 | not set | :119 |
| s24base | **no** | LOCAL_CLOCK, HIERPORT | 0 / 0 | 445 | not set | :154 |
| s24gated | **no** | LOCAL_CLOCK, HIERPORT | 0 / 0 | 452 | not set | :189 |

**Verdict:** all four FC builds have the same artifact as the old step-6p builds. There is no clock buffer, and the clock
net is never routed. Their Clocks row is therefore Vivado's estimate for an unrouted net, not a routed clock tree.
The flow's own log also warns `HD.CLK_SRC ... is not set` (`results/evidence/power_cnn.log:188`).

## 2. Clocks rows (VIVADO REPORT; W at the analysis clock, line 55 = Clocks, line 36 = Dynamic in every report)
| Run | fbase | pbase | pgated | s24base | s24gated |
|---|---|---|---|---|---|
| zero-delay CNN img0 (`fp/<build>_sc0_power.rpt:55`) | 0.053 | 0.063 | 0.065 | 0.074 | 0.076 |
| SDF sign-off img0..4 (`fp/<build>_sdf_img{0..4}_power.rpt:55`) | 0.053 / 0.053 / 0.056 / 0.054 / 0.053 | | | 0.074 / 0.073 / 0.076 / 0.074 / 0.072 | |
| SDF sign-off img0, mW at 100 MHz (`results/evidence/signoff.log:1007`) | 3.18 | | | 4.44 | |

- **The direction is the opposite of Stage C.** There the unrouted estimate gave the dense build *more* clock power
  (12.7 vs 6.2 mW). Here the 2:4 build gets *more* (0.074 vs 0.053 W, +40%) and has 22% more clock loads (445 vs 366).
  The estimate does not flatter the 2:4 design here.
- The estimate also changes with activity on one netlist: fbase and pbase share `impl_pbase` but get 0.053 vs 0.063 W.

## 3. Could −30.3% be affected the same way? (COMPUTED, SDF sign-off runs, 5 images)
Energy = P × cycles; the cycles are 409 for fbase and 210 for s24base (`results/evidence/power_cnn.log:2814`). P and Clocks come
from `fp/{fbase,s24base}_sdf_img{0..4}_power.rpt:36,55`.

| Assumption for the clock power | img0 | img1 | img2 | img3 | img4 |
|---|---|---|---|---|---|
| as reported (the −30.3% mean, `signoff.log:994`) | −29.8% | −30.9% | −29.6% | −30.7% | −30.6% |
| clock power left out of both builds | −30.1% | −31.3% | −29.4% | −31.0% | −30.6% |
| 2:4 given fbase's clock power | −33.9% | −34.8% | −33.6% | −34.6% | −34.3% |
| 2:4 clock = fbase clock × loads (445/366) | −31.7% | −32.5% | −31.2% | −32.3% | −32.0% |

- **−30.3% is not inflated by the clock artifact.** Every plausible clock assumption gives the same or a larger saving
  (−29.4% to −34.8%). The reason: clocks are only about 20% of dynamic power in both builds (0.053 / 0.261 and 0.074 / 0.357),
  the 2:4 design runs about half the cycles (210 vs 409), and here the estimate already charges the 2:4 build more.
- One caution stays: the absolute nJ per inference will move with a routed clock, as they did in Stage C (dense dynamic
  energy −28%). Only a matched-clock rerun gives the real figure.

## 4. Could the gating result (+2.3..+3.1%) be affected? (COMPUTED, zero-delay CNN runs, 5 images)
Energy is P × 409 cycles for all three builds. P and Clocks come from `fp/<build>_sc{0..4}_power.rpt:36,55`.

| Comparison | as reported | clock power left out |
|---|---|---|
| pgated vs fbase (the published +2.3..+3.1%, `power_cnn.log:2806-2810`) | +3.1 / +2.3 / +3.1 / +2.7 / +2.7% | **−1.9 / −2.8 / −1.0 / −1.9 / −2.4%** |
| pgated vs pbase (same weights, gating alone) | +3.5 / +3.4 / +3.5 / +3.4 / +3.1% | +3.6 / +3.5 / +3.6 / +3.5 / +3.0% |
| s24gated vs s24base (gating alone) | +2.0 / +2.0 / +2.3 / +2.0 / +2.0% | +1.8 / +1.8 / +2.2 / +1.8 / +1.8% |
| pbase vs fbase (same netlist, pruned vs full weights) | −0.4 / −1.1 / −0.4 / −0.8 / −0.4% | −5.3 / −6.2 / −4.5 / −5.2 / −5.3% |

- **Yes, the published number is affected.** The +2.3..+3.1% compares pgated with fbase, which run different weights,
  and the gap comes from the Clocks row. pgated's estimated clock power is 0.065 W vs fbase's 0.053 W. Leave clocks out
  and pgated uses 1.0–2.8% *less* energy than fbase.
- **The conclusion still holds.** Comparing like with like (same weights, with vs without gating), gating costs energy
  with or without the clock row: +3.0..+3.6% (dense core) and +1.8..+2.3% (2:4 core).
- "Clock-enable gating saved nothing; skipping work (2:4) saves energy" still stands. A cleaner figure to quote is the
  same-weights one (pgated vs pbase); a matched-clock rerun would settle the size.

## 5. Matched-clock rerun estimate (not run)
Same method as Stage C: a BUFG wrapper around each FC top, no HD.CLK_SRC, otherwise the scripts unchanged (new copies).
Durations of the original runs (VIVADO REPORT, log timestamps):
- Implementation of the 4 builds: about 12:19–12:29, 10 min (checkpoint times in `vivado_nn24/`).
- `power_nn24.tcl` (zero-delay sweep): 3 min (`results/evidence/power_nn24.log:7,2340`).
- `power_nn24.tcl -tclargs cnn`: 4 min (`results/evidence/power_cnn.log:7,2879`).
- `signoff_nn24.tcl` (SDF, 5 images × 2 builds + margin run): 9 min (`results/evidence/signoff.log:7,1013`).

**Estimate (COMPUTED from these): about 30 min of Vivado time, roughly 45 min with setup and checks.** One job at a time,
on a quiet machine. The FC designs are about 10× smaller than Stage C, so it is far shorter than Stage C's 3.5 h.
