# Whole-CNN energy with matched clock modelling (step 6p rerun, 2026-12-09)

**What changed.** The old step-6p builds had no clock buffer, and their clock net was never routed: Vivado estimated
the Clocks row (see `clock_power_investigation.md`). Here both models were rebuilt with **one BUFG inside the design**.
- The wrapper is `scripts/stagec_bufg_wrap.v`. The flow is `scripts/power_stagec_mc.tcl`, a copy of `power_stagec.tcl` that
  leaves the old script and its results untouched.
- Both builds use the same constraints, strategy and 10 ns (100 MHz) clock. The rest of the method is unchanged:
  SDF simulation of 20 images, the bit-exact check, SAIF through `saif_prep.py`, and report_power per layer window
  (0.5 ns analysis clock, x0.05).
- Evidence (copies from `build/power_stagec_mc/`): `results/evidence/stagec_power_mc/`. Below, `mc/` means that folder.

Labels: every power, energy, timing and area number is a **VIVADO REPORT**; bit-exact results and cycle counts are
**SIMULATION**; percentages and sums are **COMPUTED** (formula given).

## 1. Builds (both with a real global clock)
| | dense (MODE=1) | 2:4 (MODE=2) | source |
|---|---|---|---|
| Clock buffer | BUFG at BUFGCTRL_X0Y16, 914 clock loads, 3 regions | BUFG at BUFGCTRL_X0Y16, 1543 clock loads, 4 regions | `mc/m1_clock_util.rpt:49`, `mc/m2_clock_util.rpt:50` |
| WNS / WHS at 10 ns | +1.233 / +0.028 ns | +1.175 / +0.048 ns | `mc/flow_m1_try1_shutdown.log:1471`, `mc/flow_m2.log:1486` |
| Slice LUTs / Block RAM tiles | 783 / 14.5 | 1272 / 25 | `mc/m1_util.rpt:35,106`, `mc/m2_util.rpt:35,106` |

## 2. Power values are used only after bit-exact simulation (SIMULATION)
- MODE=1: SDF simulation of 20 images, `errs=0`, done at cycle 47325 (same as RTL). Zero-delay runs at 10 ns and 0.5 ns
  also PASS: `mc/flow_m1.log:340,348,355`.
- MODE=2: SDF simulation of 20 images, `errs=0`, done at cycle 39728 (same as RTL). ZD10 and ZD05 PASS: `mc/flow_m2.log:1705,1713,1720`.
- SAIF annotation: at least 99% of design nets matched in every window (`mc/summary.log:351`).
- Compression self-check: zero difference in all six layers (`mc/summary.log:360-365`).

## 3. Clocks row, old vs matched (mW at 100 MHz, VIVADO REPORT)
| | dense old | dense matched | 2:4 old | 2:4 matched |
|---|---|---|---|---|
| conv1 / conv2 / fc, img0 | 12.700 / 12.700 / 12.700 | 4.100 / 4.150 / 4.100 | 6.200 / 6.200 / 6.100 | 5.650 / 5.650 / 5.600 |
| source | `stagec_step6p_summary.log:414-416` | `mc/summary.log:418-420` | `stagec_step6p_summary.log:417-419` | `mc/summary.log:421-423` |

The 20-image means of the matched run are the same: dense 4.100 / 4.150 / 4.100, 2:4 5.650 / 5.650 / 5.600
(`mc/summary.log:433-438`).

With a real clock tree, the 2:4 build's clock power is now **higher** than the dense build's (5.65 vs 4.1 mW). That fits
its 1.6x clock loads (1543 vs 914). The old 12.7 mW dense figure was the outlier: about 3x the routed value.

## 4. Energy per inference (nJ, mean over 20 images)
Dynamic energy per layer = mean power × window length (VIVADO REPORT, from `mc/summary.log:387-392`, totals at `:403-406`).
| Layer | dense | 2:4 | change (COMPUTED, 2:4 / dense − 1) |
|---|---|---|---|
| conv1 | 3981.25 | 4277.30 | **+7.4%** |
| conv2 | 6088.31 | 3481.25 | **−42.8%** |
| fc | 396.42 | 211.23 | **−46.7%** |
| **total dynamic** | **10465.98** | **7969.79** | **−23.9%** |

conv1 runs on the dense core in both models and is not pruned (same 21649 cycles). Its +7.4% is the 2:4 build's larger
clock tree and extra idle logic, all of which is clocked during conv1.

**Total including static** (COMPUTED). Static power is the report's Device Static row:
- dense: 0.078 W (`mc/m1_sdf_img0_conv2_power.rpt:37`); 2:4: 0.079 W (`mc/m2_sdf_img0_conv2_power.rpt:37`). It is the
  same in all 60 SDF windows of each build.
- Static energy = static power × run time. Run time = done cycles × 10 ns.
  - dense: 0.078 × 47325 × 10 ns = 36913.5 nJ, so the total is 47379.5 nJ.
  - 2:4: 0.079 × 39728 × 10 ns = 31385.1 nJ, so the total is 39354.9 nJ.
- Change: 39354.9 / 47379.5 − 1 = **−16.9%**.

## 5. Matched run vs the old run and vs the hand correction (COMPUTED)
| Figure | old raw (step 6p) | old hand-corrected (`clock_adjusted_energy.py`) | **matched clock (this run)** |
|---|---|---|---|
| total dynamic, 2:4 vs dense | −43.3% (`stagec_step6p_summary.log:406`) | −25.6% (`clock_adjusted_energy.md:31`) | **−23.9%** (`mc/summary.log:406`) |
| total incl. static | −23.0% (`clock_adjusted_energy.md:32`) | −18.0% (`clock_adjusted_energy.md:32`) | **−16.9%** (section 4) |
| conv1 / conv2 / fc | −24.5 / −55.8 / −59.5% (`stagec_step6p_summary.log:403-405`) | −0.5 / −42.2 / −46.5% (`clock_adjusted_energy.md:28-30`) | **+7.4 / −42.8 / −46.7%** |
| dense dynamic energy | 14563.38 nJ (`stagec_step6p_summary.log:406`) | 14563.26 nJ | **10465.98 nJ** (−28.1%) |
| 2:4 dynamic energy | 8250.72 nJ | 10833.99 nJ | **7969.79 nJ** (−3.4% vs old raw) |

- The raw −43.3% did not survive: it came from the inconsistent clock estimate.
- The hand-corrected −25.6% **mostly holds**. With a real, matched clock network Vivado gives −23.9%, 1.7 percentage
  points less, and −16.9% including static (the hand correction gave −18.0%).
- Both absolute energies dropped, because the old unrouted clock estimate was too high for both builds (dense 12.7 → 4.1 mW).
  So the nJ values of the old run should not be reused.

## 6. Run times (from the logs)
- Clock probes (investigation): 09:55–09:59 and 10:15–10:16.
- MODE=1, try 1: 10:16:50 start; build done 10:19, RTL simulation 16 s. The laptop shut down about 11:10 during the SDF simulation
  (52/60 SAIFs, discarded, not used).
- MODE=1, try 2 (`reuse mode 1`: build reused, SDF from the start): 12:38:39 → 13:49:00, 70 min (`mc/flow_m1.log:7,1041`).
- MODE=2: 13:49:25 → 16:01:38, 2 h 12 min: build, RTL simulation, SDF simulation of 20 images, zero-delay checks, 66 power windows (`mc/flow_m2.log:7,2425`).
- Summary: 16:01:50 → 16:01:57 (`mc/summary.log:7,441`).
- Only one Vivado job ran at a time. The board was programmed once during MODE=2's SDF simulation, with the user's
  explicit OK; that did not touch the job.

## Not changed
No dashboard, `hw.js` or document numbers were changed. The user decides what to use.
