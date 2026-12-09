# Why the step-6p Clocks rows differ (dense 12.7 mW vs 2:4 about 6.1 mW)

Date: 2026-12-09. The probes only read the step-6p results: they open the routed checkpoints
`build/power_stagec/impl_m1.dcp` (MODE=1, dense) and `impl_m2.dcp` (MODE=2, 2:4), and do not rebuild anything.
- Scripts: `scripts/clock_power_probe.tcl` and `scripts/clock_route_probe.tcl`.
- Logs and reports: copied to `results/evidence/clock_probe/` (from `build/clock_probe/`).
- Every power figure is a **VIVADO REPORT** in mW at 100 MHz: report_power runs at a 0.5 ns analysis clock and the result is
  multiplied by 0.05, as in step 6p (`scripts/power_stagec.tcl`).

## The difference (old run)
| | dense (MODE=1) | 2:4 (MODE=2) | source |
|---|---|---|---|
| Clocks row, img0 conv1 / conv2 / fc | 12.700 / 12.700 / 12.700 | 6.200 / 6.200 / 6.100 | `results/evidence/stagec_step6p_summary.log:414-419` |

## Findings
1. **Neither build has a clock buffer.** Both have 0 BUFGCTRL (`clock_probe/m1_clock_util.rpt:29`, `m2_clock_util.rpt:29`),
   and no clock primitive at all (`clock_probe/probe.log:195`, `:647`).
   - The clock net `clk` is a `LOCAL_CLOCK` driven straight from the out-of-context port (route status HIERPORT):
     `clock_probe/probe.log:155`, `:589`.
   - `HD.CLK_SRC = BUFGCTRL_X0Y0` is set on both ports (`probe.log:196`, `:648`). It only tells the out-of-context tools where a
     buffer will be. It does not put one in the design.
2. **The clock net is not routed at all.** The `clk` net has 0 routing nodes and 0 PIPs in both builds
   (`clock_probe/route.log:91`, `:131`).
   - So report_power has no clock tree to analyse. Its Clocks row is an estimate from the placed loads only: the
     "By Clock Domain" table shows Buffer N/A for both builds.
   - dense: bel fanout 974 on 421 sites, 0.254 W at 2 GHz = **12.70 mW** (`clock_probe/m1_B_saif_power.rpt:171`).
   - 2:4: bel fanout 1617 on 708 sites, 0.124 W = **6.20 mW** (`clock_probe/m2_B_saif_power.rpt:163`).
3. **The estimate goes the wrong way for the hardware.** The 2:4 build clocks more of everything, yet it is charged half the
   clock power:
   - clock loads: 1641 vs 986 (`probe.log:589` vs `:155`);
   - clock regions: 4 vs 2 (`probe.log:590` vs `:156`);
   - flip-flops: 1451 vs 864 (`probe.log:649` vs `:197`);
   - BRAM tiles: 25 vs 14.5 (`clock_probe/m2_B_saif_power.rpt:71` vs `m1_B_saif_power.rpt:71`).
4. **The SAIF activity is not the cause.**
   - Vivado ignores SAIF activity on clock nets (`probe.log:201`, WARNING Power 33-330). The clock rate comes from create_clock.
   - With no SAIF at all (vectorless) the gap stays: dense 13.10 mW, 2:4 6.85 mW (`probe.log:383`, `:827`).
5. **Clock enables move the estimate, but do not explain the gap.**
   - Forcing every flip-flop clock-enable net to 1 (31 nets in the dense build, 47 in the 2:4 build) raises the Clocks row.
     (The BRAM enable pins were not forced, because the probe's BRAM filter found no cells.)
   - dense: 12.70 -> 16.00 mW (`probe.log:207` -> `:376`).
   - 2:4: 6.20 -> 12.00 mW (`probe.log:659` -> `:820`).
   - So Vivado scales the clock-leaf power by how often the loads are enabled. Even with every enable on, the 2:4 build
     is still charged less (12.0 vs 16.0 mW) for 1.7x the clock loads.
6. **Conclusion.** The two Clocks rows come from Vivado's estimate for an unbuffered, unrouted out-of-context clock.
   - That estimate is not consistent between two different placements: more loads in more regions get half the power.
   - It is a modelling artifact, not a property of 2:4 sparsity. Comparing the two raw totals (-43.3%) therefore credits
     2:4 with clock savings it does not have. The step-6p hand correction (charging 2:4 the dense Clocks row, -25.6%)
     was the workaround.
   - The fix is to give both builds the same real clock network: one BUFG inside the design, routed by Vivado, for both
     MODE=1 and MODE=2 (`scripts/stagec_bufg_wrap.v`, `scripts/power_stagec_mc.tcl`). The results of that run are in
     `results/evidence/stagec_power_matched_clock.md`.

## Not available
- `report_power -xpe` (per-clock modelling detail) needs a higher Vivado license tier than the installed Basic license
  (`probe.log:367`, WARNING Power 33-737).
