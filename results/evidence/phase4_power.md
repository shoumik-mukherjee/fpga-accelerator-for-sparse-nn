# Phase 4 stage D: whole-CNN energy of the step 1 design, matched clock

**ENERGY FIGURES ON HOLD: the SDF simulations applied net delays only, and all cell delays were skipped. See phase4_audit.md.**

Same method as Phase 3 (`stagec_power_matched_clock.md`): one BUFG per build, 100 MHz, SDF simulation of 20 images (net delays
only, not cell delays, in both phases), power per layer window. Script `scripts/power_phase4.tcl`. Weights are the Phase 3 weights, conv1 is dense in both models.
`p4/` = `results/evidence/phase4_power/`, `mc/` = `results/evidence/stagec_power_mc/` (Phase 3).
Power, timing and area are **VIVADO REPORT**, cycles and bit-exact checks **SIMULATION**, percentages and totals **COMPUTED**.
There is no power sensor on the board; none of this is measured.

## Dynamic energy per inference (nJ, mean of 20 images) - ON HOLD
| Layer | Phase 3 dense | Phase 3 2:4 | change | Phase 4 dense | Phase 4 2:4 | change |
|---|---|---|---|---|---|---|
| conv1 (ON HOLD) | 3981.25 | 4277.30 | +7.4% ON HOLD | 3721.87 | 3819.39 | **+2.6%** ON HOLD |
| conv2 (ON HOLD) | 6088.31 | 3481.25 | -42.8% ON HOLD | 5944.49 | 3171.37 | **-46.7%** ON HOLD |
| fc (ON HOLD) | 396.42 | 211.23 | -46.7% ON HOLD | 398.16 | 213.67 | **-46.3%** ON HOLD |
| **total dynamic** (ON HOLD) | 10465.98 | 7969.79 | -23.9% ON HOLD | **10064.52** | **7204.44** | **-28.4%** ON HOLD |

Sources: Phase 3 `mc/summary.log:403-406`, Phase 4 `p4/summary.log:403-406`.

## Total including static (COMPUTED: static power x done cycles x 10 ns + dynamic) - ON HOLD
| | dense | 2:4 | change |
|---|---|---|---|
| Static power (ON HOLD) | 0.078 W | 0.079 W | `p4/m1_sdf_img0_conv2_power.rpt:37`, `p4/m2_sdf_img0_conv2_power.rpt:37` |
| Done cycles | 31026 | 23429 | `p4/flow_m1.log:1694`, `p4/flow_m2.log:1714` |
| Static energy (ON HOLD) | 24200.3 nJ | 18508.9 nJ | |
| **Total, Phase 4** (ON HOLD) | **34264.8 nJ** | **25713.4 nJ** | **-25.0%** ON HOLD |
| Total, Phase 3 (ON HOLD) | 47379.5 nJ | 39354.9 nJ | -16.9% ON HOLD (`stagec_power_matched_clock.md`, section 4) |

## Phase 4 against Phase 3, same model (COMPUTED) - ON HOLD
| | dense | 2:4 |
|---|---|---|
| Dynamic energy (ON HOLD) | -3.8% ON HOLD | -9.6% ON HOLD |
| Total including static (ON HOLD) | -27.7% ON HOLD | -34.7% ON HOLD |

- ON HOLD: Average power during the conv layers is higher than before (conv1 dense 18.390 -> 28.910 mW, ON HOLD), because the same work is done
  in fewer cycles (21649 -> 12874). `mc/summary.log:387`, `p4/summary.log:387`.
- ON HOLD: Most of the gain in the totals comes from the shorter run time, which cuts static energy.
- Phase 4 rebuilt both designs, so small differences also contain place-and-route variation (one run per build). The fc
  layer, whose RTL did not change, moved by +0.4% / +1.2% (energy, ON HOLD).

## Checks
- Bit-exact before any power number: SDF 20/20 images, errs=0, same done cycle as RTL (`p4/flow_m1.log:1694,1700`,
  `p4/flow_m2.log:1714,1720`); the zero-delay checks also pass (`p4/flow_m1.log:1708,1715`, `p4/flow_m2.log:1728,1735`).
  The SDF runs applied net delays only, not cell delays: function and cycles hold, but this is no proof with real cell delays.
- SAIF: all 120 SDF windows matched 100% of the nets; all 12 zero-delay check windows matched 99%
  ("PWRC_WIN" lines in `p4/flow_m1.log` and `p4/flow_m2.log`).
- One BUFG per build: 934 clock loads (dense), 1572 (2:4), `p4/m1_clock_util.rpt:50`, `p4/m2_clock_util.rpt:50`. The
  `PWRC_CLOCK: buffers=none` line in the flow logs is wrong: that query in the script finds nothing. The clock reports count.
- WNS / WHS at 10 ns: dense +1.547 / +0.036 ns, 2:4 +1.594 / +0.020 ns (`p4/flow_m1.log:1480`, `p4/flow_m2.log:1500`).
- Slice LUTs / registers / BRAM tiles / DSPs: dense 799 / 884 / 14.5 / 9, 2:4 1293 / 1481 / 25 / 18
  (`p4/m1_util.rpt`, `p4/m2_util.rpt`, lines 35, 40, 106, 121).
- The 2:4 build contains the dense core as well, because its conv1 runs there (same as in Phase 3).
- Run times: MODE 1 2260 s, MODE 2 3156 s (`p4/chain.log`).
