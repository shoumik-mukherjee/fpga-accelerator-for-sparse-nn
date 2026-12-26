# Phase 4: missing SDF cell delays, cause, fix and FC rerun (2026-12-26)

Follows `phase4_audit.md`. Paths: `sf/` = `results/evidence/phase4_sdf_fix/`, `mc/` = `results/evidence/fc_power_mc/`,
`V/` = `D:/vivado/2026.1/Vivado/data/`, `old/` = `D:/Shoumik/wt-phase3/build/fc_mc/signoff/` (git-ignored).
Labels: power, WNS / WHS = **VIVADO REPORT**; delays, errs, cycles, toggles, skipped entries = **SIMULATION**; energy, % and sums =
**COMPUTED**; gate limits = **DESIGN**. A table has the label in its title.

## 1. Result in brief
- **Cause found and fixed.** 0 cell entries are skipped; CARRY4 outputs do not follow their SDF values (section 5). A gate stops the
  script if an entry is skipped or a checked delay is wrong.
- **FC result unchanged:** 59.24 vs 41.00 nJ, mean **-30.8%** (COMPUTED), before and after (`sf/summary.log:610,622`).

| Figure | Status |
|---|---|
| FC layer, matched clock, -30.8% | **Confirmed** with gated runs, within the limits in section 5 |
| Whole CNN: -23.9% / -16.9% (Phase 3), -28.4% / -25.0% (Phase 4) | **ON HOLD**: same fault in their scripts, not rerun |
| Older whole CNN: -43.3% / -23.0%, -25.6% / -18.0% | **ON HOLD** (same fault) and superseded |
| Older FC, unbuffered clock: -30.3% | Same fault, not rerun, superseded by -30.8% |

The FC result does not prove the whole-CNN figures: the whole CNN has more logic, so glitches can matter more there.

## 2. Cause
`xelab -sdfmax "/tb_nn24/dut=file"` was used together with `-generic_top`. Overriding a parameter renames the elaborated top to
`tb_nn24(PERIOD_PS=6000,LEN=400)` (`sf/probe/B2_annot_ouropts.elab.log:11`), so `/tb_nn24/dut/<cell>` does not exist and every
cell is skipped. xelab still ends with "SDF backannotation was successful" (`sf/probe/A_old.elab.log:616`).

One-factor tests, s24base image 0, elaboration only (SIMULATION; options in `sf/probe/<test>.opt`):
| Test | How the SDF is passed | Skipped cells | Log in `sf/probe/` |
|---|---|---|---|
| A_old | old options: `-sdfmax` and `-generic_top` | 604 | `A_old.elab.log:12-615` |
| C | A, but debug off | 604 | `C_nodebug.elab.log:12-615` |
| D | A, but root without the leading slash | 604 | `D_noslash.elab.log:12-615` |
| E | A, plus `--maxdelay` | 604 | `E_maxdelay.elab.log:12-615` |
| **G** | same `-sdfmax`, values as testbench defaults, **no `-generic_top`** | **0** | `G_sdfmax_nogenerics.elab.log:11-12` |
| **B, B2** | **`$sdf_annotate`** in the netlist, with `-generic_top` | **0** | `B_annot.elab.log:11-12`, `B2_annot_ouropts.elab.log:11-12` |
| H | `-sdfmax` with the renamed top as root | error | `H_sdfmax_paramroot.elab.log:9`: xelab splits at the first `=` in the name |

**Second defect:** `-pulse_e 0 -pulse_int_e 0` were missing. With cell delays on, pulses between the reject and error limits become
X: B2 gives errs=16 done=0 (SIMULATION, `sf/probe/B2_annot_ouropts.sim.log:34`). B3 changes only this, adding the two options to B2
(`B3_pulse_e.opt:2`): errs=0 done=1 (`sf/probe/B3_pulse_e.sim.log:30`). The defect was hidden while no cell delay was applied.

Ruled out:
- **Library / XIL_TIMING.** Cells bind to `simprims_ver`, compiled with `XIL_TIMING` (`V/xsim/verilog/simprims_ver/simprims_ver.rlx`,
  FDRE at line 164); the models have specify blocks (`V/verilog/src/unisims/`); the netlist defines it too (`old/s24base_timesim.v:15`).
- **Names or DIVIDER.** The cells in the SDF and in the netlist are the same set, 604 and 604 (`sf/gate/s24base_sdf_6ns_img0.txt:24`).
- **Delay column.** typ equals max in every triple: 15529 in fbase, 17293 in s24base (`sf/inputs_check.log:6-7`).

**Vivado's own scripts** use no `-sdfmax`, but `--maxdelay` and all four pulse options at 0 (`sf/vivado_flow/elaborate.bat:22`), with
`$sdf_annotate` in the netlist. Result: 0 skipped, gate PASS (`sf/vivado_flow/elaborate.log:11-12`, `sf/vivado_flow/gate.txt:9,84`).

## 3. Fix and gate
- `scripts/signoff_nn24_sdf.tcl`: `$sdf_annotate` in the netlist, Vivado's delay and pulse options, all simulations before any power.
- `scripts/check_sdf_delays.py`: runs after every SDF simulation. It fails on any skipped entry, on an SDF / netlist cell mismatch, on
  timing violations after reset, and on X or Z. It compares **every output transition of every switching cell** with the SDF, not only a
  sample; CARRY4 is only reported (section 5). It never uses the "successful" message as proof.
- Fixed limits (DESIGN, `scripts/check_sdf_delays.py:31-40`): 1 ps tolerance; bus bits at most 60 ps early in at most 10% of transitions;
  dropped wire delay in at most 0.5% of transitions and 3 cells; at least 5 exact flip-flops (3 delay values) and 5 exact LUTs (3 types).
- **0 SDF entries are still skipped**, so there is no list of skipped cells.

Examples, s24base image 0 (SIMULATION, `sf/gate/s24base_sdf_6ns_img0.txt`; LUT = wire + cell):
| Type | Instance | Pin | SDF / simulated (ps) | Line |
|---|---|---|---|---|
| FDRE | `u_core/u_pe/g_pe[0].u_mac/clr1_reg` | C | 362 / 362 | 51 |
| FDRE | `u_core/u_pe/g_pe[0].u_mac/skip1_reg` | C | 340 / 340 | 53 |
| FDRE | `u_core/u_pe/g_pe[1].u_mac/skip1_reg` | C | 303 / 303 | 55 |
| FDRE | `u_core/u_pe/g_pe[5].u_mac/skip1_reg` | C | 322 / 322 | 57 |
| FDRE | `u_core/u_stream/last2_reg` | C | 322 / 322 | 58 |
| LUT1 | `skip_r[3]_i_2` | I0 | 645 / 645 | 59 |
| LUT2 | `done_r_i_2` | I1 | 610 / 610 | 62 |
| LUT3 | `rem_r[9]_i_3` | I1 | 737 / 736 | 64 |
| LUT4 | `len_r[9]_i_1` | I3 | 322 / 322 | 66 |
| LUT5 | `half_r_i_1` | I2 | 970 / 969 | 68 |
| LUT6 | `zero_q_i_2__2` | I4 | 774 / 774 | 69 |

All 84 scalar-output flip-flops that switch and 73 of 74 LUTs are exact on every transition (lines 48-49).

| Negative test (SIMULATION) | Gate | Evidence |
|---|---|---|
| Old setup | FAIL for both reasons: 604 skipped, 34301 transitions do not match | `sf/selftest.log:401,404`, `sf/gate/selftest_oldsetup.txt:79` |
| Wrong SDF, clean elaboration log | FAIL: 5210 transitions do not match | `sf/gate/negative_wrong_sdf.txt:9,84` |

**Violations and X** (SIMULATION):
- Setup / hold violations: 0 before and 0 after reset in all 11 SDF runs (`sf/gate/fbase_sdf_*.txt:70`, `sf/gate/s24base_sdf_*.txt:72`).
- X or Z on connected nets: 0 (`:73-75` and `:75-77`). Excluded: unconnected outputs, 40 / 32 bits (`:76` and `:78`).
- The checks do fire: at 3.0 ns, 86 violation lines (22 of them after reset) and errs=8 (`sf/probe/oc3000.sim.log:15-100,105`).
- `-notimingchecks`, `-nospecify` and `-sdfnowarn` were never used.

## 4. FC rerun, fbase vs s24base, images 0 to 4
- Same routed checkpoints as Phase 3, copied. SHA-256 is equal (`sf/inputs_check.log:2-5`).
- 21 simulations, all errs=0 done=1; 11 SDF runs gated, all PASS (SIMULATION, `sf/signoff_sims.log:372-386,422-438`).
- Nets matched: 1338/1338 and 1429/1429, 100% in all 22 windows (VIVADO REPORT, `sf/power_fbase.log:599-1029`, `sf/power_s24base.log:599-1029`).

Power (VIVADO REPORT, mW at 100 MHz) and energy (COMPUTED, P x cycles x 10 ns). Old and new are equal in every cell, `sf/summary.log:605-610,617-622`:
| Image | Dynamic power, fbase / s24base | Cycles | Energy (nJ), fbase / s24base | Change |
|---|---|---|---|---|
| 0 | 14.40 / 19.50 | 409 / 210 | 58.90 / 40.95 | -30.5% |
| 1 | 14.70 / 19.62 | 409 / 210 | 60.12 / 41.20 | -31.5% |
| 2 | 14.16 / 19.32 | 409 / 210 | 57.91 / 40.57 | -29.9% |
| 3 | 14.64 / 19.62 | 409 / 210 | 59.88 / 41.20 | -31.2% |
| 4 | 14.52 / 19.56 | 409 / 210 | 59.39 / 41.08 | -30.8% |
| **mean** | **14.48 / 19.52** | | **59.24 / 41.00** | **-30.8%** |

Mean by component, mW (VIVADO REPORT; differences COMPUTED), `sf/summary.log:636-648` (old, new) and `:663-675` (zero delay, glitch):
| Part | fbase old / new | zero delay | glitch | s24base old / new | zero delay | glitch |
|---|---|---|---|---|---|---|
| Dynamic | 14.48 / 14.48 | 14.38 | +0.11 (+0.8%) | 19.52 / 19.52 | 19.46 | +0.06 (+0.3%) |
| Clocks | 1.99 / 1.99 | 1.99 | 0.00 | 2.50 / 2.50 | 2.50 | 0.00 |
| Logic | 0.61 / 0.60 | 0.54 | +0.06 (+11.1%) | 0.67 / 0.66 | 0.61 | +0.05 (+7.8%) |
| Signals | 2.02 / 2.02 | 2.02 | 0.00 | 2.46 / 2.46 | 2.46 | 0.00 |
| BRAM | 8.03 / 8.03 | 8.03 | 0.00 | 11.76 / 11.76 | 11.76 | 0.00 |
| DSP | 1.91 / 1.91 | 1.91 | 0.00 | 2.23 / 2.23 | 2.23 | 0.00 |

**Why are the totals identical?** This was checked: the activity files really differ. 75 to 89 nets change per image and the total toggle
count is 0.5 to 0.9% lower (`sf/toggles.log:2-11`). That effect is smaller than one step of the power report, 0.06 mW (`sf/summary.log:594`).

## 5. Limits that remain (xsim 2026.1)
Vivado's own flow has all of them too (`sf/vivado_flow/gate.txt:29,33,35,38-46,80`). Numbers are SIMULATION; s24base = `sf/gate/s24base_sdf_6ns_img0.txt`.
- **Wire delays that end at clocked cells are ignored, also on clock wires:** 445 clock pins (1604 to 1730 ps) and 1548 other pins in s24base
  (`:80`). Test: 4000 ps on the clock wires of the 417 flip-flop C pins only (not BRAM or DSP) left the first 8 switching times after
  2.6 us of one signal, `grp_r_reg`, unchanged (`sf/probe/clock_wire_test.log:1-3`). Nothing else was compared.
- **CARRY4 does not follow the SDF:** 2921 of 2929 transitions differ (`:39`). The outputs seem to share one delay of about 584 ps. That is too
  long for S[0] to O[1] (SDF 427, `:41`) but too short for S[1] to O[1] (SDF 895, `:43`). Ripple glitches in the adders are therefore
  probably partly hidden. **The glitch figure is approximate, and the size of this effect is unknown.**
- **Bus bits switch early:** up to 59 ps in s24base (`:38`), 30 ps in fbase (`sf/gate/fbase_sdf_6ns_img0.txt:36`).
- **One LUT input wire delay is dropped:** `u_core/u_stream/done_r_i_1` (`:38`).

So this is **not a full timing proof**. Setup and hold come from static timing: s24base WNS +1.102 ns, WHS +0.089 ns
(VIVADO REPORT, `mc/s24base_timing.rpt:141`).

## 6. Where the old claims are (nothing edited yet)
FC = FC figure or SDF wording: -30.8% stands, the wording needs the limits of section 5; -30.3% is superseded. CNN = whole-CNN figure: **ON HOLD**.
| File | FC (lines) | CNN, ON HOLD (lines) |
|---|---|---|
| `CLAUDE.md` | 14, 20, 24, 30, 34, 49; 128 (wording) | 12-13, 20, 27, 46, 47, 48, 51 |
| `README.md` | 34, 88; 44-45 (wording, also covers the CNN) | 31, 32, 33 (per layer), 88 |
| `docs/STAGE_C_PLAN.md` | 155 (wording "passed SDF sign-off") | |
| `dashboard/data/hw.js` (generated, all on line 2) | `signoff` (`mean_saving` -30.3), `stagec.fc_result` (-30.3) | `stagec.energy`: `layers`, `total`, `computed.with_static`, `computed.ratio` |
| `dashboard/js/hardware.js` | | 60, 65, 66, 83-84, 88, 91-92, 94, 108-110, 282, 290; 95 (wording "wire delays, glitches included") |
| `dashboard/js/how.js` | | 110-117; 148-149 (wording "real wire delays") |
| `dashboard/js/pipeline.js` | | 199, 245-248, 462-465, 470-472 |

In `results/evidence/` (the dashboard scripts above read their figures from `hw.js`; the dashboard HTML files have no hit):
| File | FC (lines) | CNN, ON HOLD (lines) |
|---|---|---|
| `fc_power_matched_clock.md` | 36-40, 42-50, 92-93, 97, 123 | |
| `fc_clock_check.md` | 4, 12, 32-33, 40-51, 81 | |
| `paper_fact_check.md` | 27, 31, 69 | |
| `stagec_power_matched_clock.md` | | 8, 23, 25, 45-48, 54-59, 64-72 |
| `clock_adjusted_energy.md` | | 4 ("glitch-aware"), 8, 28-32, 39-43, 48 |
| `clock_power_investigation.md` | | 46-47 |
| `clock_power_progress.md` | | 4, 18, 19 |
| `dash_final_progress.md` | 110, 124 (-30.3%) | 4, 49, 51, 67, 97, 110, 115, 124 (-23.0%) |
| `stagec_step7_dashboard.md` | 261, 272 | 116, 119, 121, 123, 128-129, 228, 253-255, 258, 259 (-23.0% incl. static), 264-265, 287-291, 306 |
| `bringup_step16_stagec_hw.md` | | 54 (wording "SDF-confirmed"; the cycle count holds) |
| `docs_precheck.md` | | 42 (quoted commit message) |

`phase4_overnight.md` and `phase4_power.md` are already marked ON HOLD. Raw `.log` / `.rpt` evidence files with these figures are not listed.

**Gating is not affected by this fault.** +1.7..+3.4% and the older +2.3..+3.1% come from zero-delay simulations
(`fc_power_matched_clock.md:52-53,67-69`; method: `scripts/power_nn24_mc.tcl:74`, `scripts/power_nn24.tcl:68`), without an SDF. They contain no glitches.

Scripts with the same fault, not changed (all pass `-sdfmax` with `-generic_top`, without the two `pulse_e` options):
`signoff_nn24.tcl:131`, `signoff_nn24_mc.tcl:137`, `power_stagec.tcl:171`, `power_stagec_mc.tcl:186`, `power_phase4.tcl:183`.
`synth_top.tcl:260,264` (older MAC-array flow) has the same option pair in its SDF mode; its logs were not checked.

## 7. Run notes
- 21 simulations: 744 s in total (COMPUTED: sum of the seconds in `sf/signoff_sims.log:372-386,422-437`; fbase 349, s24base 395).
- Power: 22 windows, 276 s (`sf/summary.log:750`).
- The first power step was stopped by the system for low memory on 2026-12-26, after all simulations had passed. The log ends in the first
  power window (`sf/signoff_sims.log:440,539`); the reason was seen during the work and is not in the log.
- Power was then run per design from the saved files (`-tclargs power <design>`, then `summary`). Each step first re-verified all 21
  simulations (`sf/power_fbase.log:378`, `sf/power_s24base.log:378`, `sf/summary.log:378`).
- Fix attempts used: 1 of 3. This is the main session's own count, not a logged value.
