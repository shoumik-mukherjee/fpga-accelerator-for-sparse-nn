# Queued task progress (Part A loose ends, Part B matched-clock power)

## Status
- [x] PART A1: the hologram's dense core shows the 72 real conv1 weights (dense, then 2:4) during conv1. Done in 3bbd86e (dashboard/js/holo.js c1VB).
- [x] PART A2: the browser scripts now live in scripts/: test_demo_fakeboard.js (21 PASS), dash_pages.js + dash_cdp.js (0 problems at 5 sizes), dash_holo_shots.js (8 shots, 0 errors). Commit 59f25e3. Logs: results/evidence/dash_final_check.log.
- [x] PART A3: CLAUDE.md Status (bring-up, dashboard v5, clock-adjusted energy) and the dashboard lines.
- [~] PART B1 investigation: probe 09:57-09:59 (scripts/clock_power_probe.tcl, build/clock_probe/probe.log), route probe 10:15-10:16 (scripts/clock_route_probe.tcl). Finding: neither step-6p build has a clock buffer; clk is an unrouted LOCAL_CLOCK (0 nodes), so the Clocks row is a placement-based estimate (dense 974 loads / 421 sites = 12.7 mW, 2:4 1617 / 708 = 6.2 mW). Write-up pending.
- [~] PART B2 matched-clock builds: scripts/stagec_bufg_wrap.v + scripts/power_stagec_mc.tcl; MODE=1 started 10:16:50 (build/power_stagec_mc/flow_m1.log)
- [ ] PART B3 SDF sim + SAIF + per-layer power
- [ ] PART B5 stagec_power_matched_clock.md

## Decisions

## Failures / skipped
- probe try 1: script bug (get_property on an empty list) -> fixed. Route probe try 1 died at start (previous Vivado still exiting) -> retried OK.
- report_power -xpe needs a higher license tier (Basic license): no XPE export.

## Next step
Wait for MODE=1 matched run, then MODE=2, then the summary and the md files.
