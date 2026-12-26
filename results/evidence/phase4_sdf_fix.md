# Phase 4: missing SDF delays, causes, fixes and FC reruns (2026-12-26)

Follows `phase4_audit.md`. Paths: `sf/` = `results/evidence/phase4_sdf_fix/`, `fa/` = `sf/fc_all_delays/` (the valid FC run),
`cf/` = `results/evidence/phase4_power_gated/faults/`, `mc/` = `results/evidence/fc_power_mc/`,
`V/` = `D:/vivado/2026.1/Vivado/data/`, `old/` = `D:/Shoumik/wt-phase3/build/fc_mc/signoff/` (git-ignored).
Labels: power, WNS / WHS = **VIVADO REPORT**; delays, errs, cycles, toggles, skipped entries = **SIMULATION**; energy, % and sums =
**COMPUTED**; gate limits = **DESIGN**. A table has the label in its title.

## 1. Result in brief
- **FC layer, 2:4 vs dense: 59.24 vs 41.00 nJ, mean -30.8%** (COMPUTED, `fa/summary.log:747`). Post-route simulation with all cell delays
  and all wire delays except those into vector ports of DSP and BRAM cells (section 5).
- Two faults were found and fixed: all cell delays were skipped (section 2), then 69 to 73% of the wire delays were still lost (section 2b).
- The value is the same as in both earlier runs. The activity did change, but by less than the power report can show (section 4).

| Figure | Status |
|---|---|
| FC layer, matched clock, -30.8% | **Confirmed** by the run in `fa/`, within the limits in section 5 |
| Whole CNN, Phase 4: -27.1% dynamic, -24.6% including static | **Done** with cell delays, `phase4_power_gated.md`; the first Phase 4 values (-28.4% / -25.0%) are superseded |
| Whole CNN, Phase 3: -23.9% / -16.9% | **Superseded** (no cell delays), not rerun |
| Older whole CNN: -43.3% / -23.0%, -25.6% / -18.0% | **Superseded** (same fault) |
| Older FC, unbuffered clock: -30.3% | **Superseded** by -30.8% (same fault, not rerun) |

## 2. First fault: all cell delays skipped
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

## 2b. Second fault: wire delays lost (SIMULATION)
- **What:** xsim drops, without a message, every wire delay that ends at a cell whose name contains an escaped slash (`u_core\/...`).
  These are the registers, BRAMs and DSPs, so their clock wire delays were lost too.
- **How found:** the first whole-CNN probe with cell delays still had the slash names and gave more than 18000 hold violations (session
  record, no log kept). A small circuit then showed the cause: only the names differ, and with a slash the net switches 1700 ps earlier
  and 4 violations appear instead of 0 (`cf/slash_name_test.txt:12-13,24-25`).

| Run (SDF given to xsim) | Wires | Lost | Clock / scalar / vector pins | Line in `cf/lost_wires.txt` |
|---|---|---|---|---|
| Phase 3 FC matched clock, fbase / s24base | 2489 / 2754 | 1718 (69.0%) / 1999 (72.6%) | 366 / 928 / 424, 445 / 1072 / 482 | 3-4 |
| First FC rerun, fbase / s24base | 2489 / 2754 | 1718 (69.0%) / 1999 (72.6%) | same | 5-6 |
| Phase 3 whole CNN, MODE 1 / 2 | 8408 / 14109 | 4321 (51.4%) / 7258 (51.4%) | 986 / 2372 / 963, 1641 / 3732 / 1885 | 7-8 |
| Phase 4 whole CNN, first run, MODE 1 / 2 | 8535 / 14259 | 4373 (51.2%) / 7327 (51.4%) | 1006 / 2404 / 963, 1670 / 3768 / 1889 | 9-10 |
| Phase 4 whole CNN, gated run, MODE 1 / 2 | 8055 / 13514 | **0 / 0** | 0 | 11-12 |
| **FC run in `fa/`**, fbase / s24base | 2177 / 2442 | **0 / 0** | 0 | `fa/gate/fbase_sdf_6ns_img0.txt:13`, `s24base_sdf_6ns_img0.txt:13` |

- **Fix:** `scripts/sdf_flat_names.py` renames these cells the same way in netlist and SDF. CARRY4 is simulated with our own model
  `scripts/carry4_td.v` (its wires are inside the model, so the last two rows have fewer wires).
- **New gate:** `scripts/check_sdf_fc.py`. It counts such names in the SDF, and compares every transition at every input pin of the clocked
  cells and at every cell output, CARRY4 included, with the SDF.
- **Negative tests**, s24base image 0: the gate rejects both older setups (`fa/selftest.log:719`). Setup of the first rerun: 1999 lost wires
  counted in the SDF, and 445 clock pins and 872 scalar pins switch without their wire delay (`fa/gate/selftest_prevsdf.txt:14,124`).
  Oldest setup, all cells skipped: also rejected (`fa/gate/selftest_oldsdf.txt:15,114`).

## 3. Fix of the first fault and first gate
Script and gate of the first rerun (commit 0dab721). `signoff_nn24_sdf.tcl` now uses the setup of section 2b instead.
- `scripts/signoff_nn24_sdf.tcl`: `$sdf_annotate` in the netlist, Vivado's delay and pulse options, all simulations before any power.
- `scripts/check_sdf_delays.py`: runs after every SDF simulation. It fails on any skipped entry, on an SDF / netlist cell mismatch, on
  timing violations after reset, and on X or Z. It compares **every output transition of every switching cell** with the SDF, not only a
  sample; CARRY4 was only reported. It did not check wire delays into clocked cells. It never uses the "successful" message as proof.
- Fixed limits (DESIGN, `scripts/check_sdf_delays.py:31-40`): 1 ps tolerance; bus bits at most 60 ps early in at most 10% of transitions;
  dropped wire delay in at most 0.5% of transitions and 3 cells; at least 5 exact flip-flops (3 delay values) and 5 exact LUTs (3 types).
- **0 SDF entries are still skipped**, so there is no list of skipped cells.

Examples of the first rerun, **superseded: 69 to 73% of the wire delays were lost, same energy**. s24base image 0 (SIMULATION, `sf/gate/s24base_sdf_6ns_img0.txt`; LUT = wire + cell):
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

## 4. FC run with all delays, fbase vs s24base, images 0 to 4 (valid run, `fa/`)
- 21 simulations, all errs=0 done=1; all 11 with cell delays pass the new gate (SIMULATION, `fa/full.log:550-564,603-618`).
- Timing violations 0; X or Z on connected nets 0 (`fa/gate/fbase_sdf_*.txt:80,113,116,120`, `fa/gate/s24base_sdf_*.txt:83,121,124,128`).
- Nets matched: 1338/1338 and 1429/1429, 100% in all 22 windows (VIVADO REPORT, `fa/full.log:833-1263,1307-1737`).

Power (VIVADO REPORT, mW at 100 MHz) and energy (COMPUTED, P x cycles x 10 ns), `fa/summary.log:742-747`:
| Image | Dynamic power, fbase / s24base | Cycles (SIMULATION) | Energy (nJ), fbase / s24base | Change |
|---|---|---|---|---|
| 0 | 14.40 / 19.50 | 409 / 210 | 58.90 / 40.95 | -30.5% |
| 1 | 14.70 / 19.62 | 409 / 210 | 60.12 / 41.20 | -31.5% |
| 2 | 14.16 / 19.32 | 409 / 210 | 57.91 / 40.57 | -29.9% |
| 3 | 14.64 / 19.62 | 409 / 210 | 59.88 / 41.20 | -31.2% |
| 4 | 14.52 / 19.56 | 409 / 210 | 59.39 / 41.08 | -30.8% |
| **mean** | **14.48 / 19.52** | | **59.24 / 41.00** | **-30.8%** |

Old = first rerun, new = this run. Mean by component, mW (VIVADO REPORT; glitch = with cell delays minus zero delay, COMPUTED),
`fa/summary.log:775-786,804-815`:
| Part | fbase old / new | glitch old / new | s24base old / new | glitch old / new |
|---|---|---|---|---|
| Dynamic | 14.48 / 14.48 | +0.11 / +0.11 | 19.52 / 19.52 | +0.06 / +0.06 |
| Clocks | 1.99 / 1.99 | 0.00 / 0.00 | 2.50 / 2.50 | 0.00 / 0.00 |
| Logic | 0.60 / 0.61 | +0.06 / +0.07 | 0.66 / 0.66 | +0.05 / +0.05 |
| Signals | 2.02 / 2.02 | 0.00 / 0.00 | 2.46 / 2.46 | 0.00 / 0.00 |
| BRAM | 8.03 / 8.03 | 0.00 / 0.00 | 11.76 / 11.76 | 0.00 / 0.00 |
| DSP | 1.91 / 1.91 | 0.00 / 0.00 | 2.23 / 2.23 | 0.00 / 0.00 |

Mean toggles in the window (SIMULATION, % COMPUTED), `fa/summary.log:842,848`:
| Design | Old | New | Change | Above zero delay, old / new |
|---|---|---|---|---|
| fbase | 54677 | 55091 | **+0.76%** | 4504 / 4918 |
| s24base | 36495 | 36649 | **+0.42%** | 1652 / 1806 |

**Why is the power the same?** The activity is new: all files are later and have other hashes, and 33 to 61 nets change per image
(`fa/summary.log:837-849`). The effect is below one step of the power report, 0.06 mW (`:731`), or 0.25 nJ (fbase) and 0.13 nJ (s24base)
per inference (`:873,879`). Only the mean Logic power of fbase moves, by +0.01 mW (`:777`).

## 4b. First rerun, SUPERSEDED: 69 to 73% of the wire delays were lost, same energy
In this section "old" = Phase 3 run without cell delays, "new" = first rerun.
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
**Correction.** An earlier version of this section said that xsim ignores all wire delays into clocked cells. That was the wrong cause: the
slash in the cell names was the reason (section 2b), and the wire delays into clock and scalar pins are now simulated. The library CARRY4,
which did not follow the SDF, is replaced by our own model, and all its transitions are now exact.

Numbers are SIMULATION, run in `fa/`, image 0: F = `fa/gate/fbase_sdf_6ns_img0.txt`, S = `fa/gate/s24base_sdf_6ns_img0.txt`.
- **Vector ports:** wire delays into DSP and BRAM vector ports (A, B, addresses) are not simulated: 332 active pins in fbase, 384 in s24base
  (F`:108-110`, S`:116-118`). The nets, and so the SAIF, are not affected, because the outputs of these cells depend only on the clock pin.
- **Bus bits switch early:** up to 30 ps in fbase, 37 ps in s24base (F`:41`, S`:43`).
- **Coverage of the gate:** not sampled. The delay checks cover the whole simulation after reset, one window per run (F`:27-28`, S`:28-29`). They
  use a second run of the same snapshot. Settled logic: 820 clock edges, 0 wrong; 333 (fbase) and 167 (s24base) checks
  could not be judged, because an input edge was still on its way (F`:91`, S`:94`).
- **Input timing changed:** the testbench copies change the inputs 0.5 periods after the clock edge, not 0.25, because with real clock wire delays
  0.25 periods would fall inside the setup window. The SAIF window moved with it, by 0.25 periods. It still has 409 / 210 cycles (F`:118`,
  S`:126`). DESIGN, `scripts/signoff_nn24_sdf.tcl:12-16`. This also holds for the zero-delay runs.

So this is **not a full timing proof**. Setup and hold come from static timing: s24base WNS +1.102 ns, WHS +0.089 ns
(VIVADO REPORT, `mc/s24base_timing.rpt:141`).

## 6. Where the old claims are
**Done:** `CLAUDE.md`, `README.md`, `docs/STAGE_C_PLAN.md` (updated 2026-12-26). **Still open:** the dashboard, and the Phase 3 evidence files below.
FC = FC figure or SDF wording: -30.8% stands, -30.3% is superseded. CNN = Phase 3 whole-CNN figure: **superseded**.
| File | FC (lines) | CNN, superseded (lines) |
|---|---|---|
| `dashboard/data/hw.js` (generated, all on line 2) | `signoff` (`mean_saving` -30.3), `stagec.fc_result` (-30.3) | `stagec.energy`: `layers`, `total`, `computed.with_static`, `computed.ratio` |
| `dashboard/js/hardware.js` | | 60, 65, 66, 83-84, 88, 91-92, 94, 108-110, 282, 290; 95 (wording "wire delays, glitches included") |
| `dashboard/js/how.js` | | 110-117; 148-149 (wording "real wire delays") |
| `dashboard/js/pipeline.js` | | 199, 245-248, 462-465, 470-472 |

In `results/evidence/` (the dashboard scripts above read their figures from `hw.js`; the dashboard HTML files have no hit):
| File | FC (lines) | CNN, superseded (lines) |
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

`phase4_overnight.md` and `phase4_power.md` have the new Phase 4 figures; Phase 3 is marked ON HOLD there. Raw `.log` / `.rpt` evidence files with these figures are not listed.

**Gating is not affected by this fault.** +1.7..+3.4% and the older +2.3..+3.1% come from zero-delay simulations
(`fc_power_matched_clock.md:52-53,67-69`; method: `scripts/power_nn24_mc.tcl:74`, `scripts/power_nn24.tcl:68`), without an SDF. They contain no glitches.

Scripts with the same fault, not changed (all pass `-sdfmax` with `-generic_top`, without the two `pulse_e` options):
`signoff_nn24.tcl:131`, `signoff_nn24_mc.tcl:137`, `power_stagec.tcl:171`, `power_stagec_mc.tcl:186`, `power_phase4.tcl:183`.
`synth_top.tcl:260,264` (older MAC-array flow) has the same option pair in its SDF mode; its logs were not checked.

## 7. Run notes
Run in `fa/` (tool run times): negative tests 393 s, full run 1,586 s, summary 4 s (`fa/chain.log:2,7,9`). First rerun, superseded:
- 21 simulations: 744 s in total (COMPUTED: sum of the seconds in `sf/signoff_sims.log:372-386,422-437`; fbase 349, s24base 395).
- Power: 22 windows, 276 s (`sf/summary.log:750`).
- The first power step was stopped by the system for low memory on 2026-12-26, after all simulations had passed. The log ends in the first
  power window (`sf/signoff_sims.log:440,539`); the reason was seen during the work and is not in the log.
- Power was then run per design from the saved files (`-tclargs power <design>`, then `summary`). Each step first re-verified all 21
  simulations (`sf/power_fbase.log:378`, `sf/power_s24base.log:378`, `sf/summary.log:378`).
- Fix attempts used: 1 of 3. This is the main session's own count, not a logged value.
