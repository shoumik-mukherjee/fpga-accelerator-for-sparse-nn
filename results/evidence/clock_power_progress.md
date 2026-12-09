# FINAL REPORT (queued task, Part A + Part B, 2026-12-09)
- Part A: done (3bbd86e conv1 weights, 59f25e3 scripts moved, 06b97e1 CLAUDE.md).
- Part B, why the clocks differed: the old builds had no clock buffer and an unrouted clock net (0 nodes); Vivado guessed the Clocks row from the placement, which gave dense 12.7 mW and 2:4 6.2 mW, half the power for 1.7x the loads (clock_power_investigation.md).
- Part B, matched clock (BUFG in both builds, bit-exact SDF 20/20 for both): Clocks 4.1 mW dense, 5.65 mW 2:4; dynamic energy 10465.98 vs 7969.79 nJ = -23.9% (old raw -43.3%, hand-corrected -25.6%); incl. static -16.9% (hand-corrected -18.0%). Per layer conv1 +7.4%, conv2 -42.8%, fc -46.7%. So -25.6% mostly holds (-1.7 points). Details: stagec_power_matched_clock.md.
- Run times: MODE=1 70 min (after the 11:10 shutdown; the build was reused), MODE=2 2 h 12 min, summary 7 s.
- Failures: probe script bug (fixed); route probe died at its first start (retried); laptop shutdown during MODE=1 SDF (that step was rerun from its start; partial output discarded); report_power -xpe needs a higher license tier; the PWRC_CLOCK log line prints "buffers=none" by mistake (cosmetic; the clock reports show the BUFG).
- No dashboard, hw.js or document numbers were changed.

---

# Queued task progress (Part A loose ends, Part B matched-clock power)

## Status
- [x] PART A1: the hologram's dense core shows the 72 real conv1 weights (dense, then 2:4) during conv1. Done in 3bbd86e (dashboard/js/holo.js c1VB).
- [x] PART A2: the browser scripts now live in scripts/: test_demo_fakeboard.js (21 PASS), dash_pages.js + dash_cdp.js (0 problems at 5 sizes), dash_holo_shots.js (8 shots, 0 errors). Commit 59f25e3. Logs: results/evidence/dash_final_check.log.
- [x] PART A3: CLAUDE.md Status (bring-up, dashboard v5, clock-adjusted energy) and the dashboard lines.
- [x] PART B1 investigation: probe 09:57-09:59 (scripts/clock_power_probe.tcl, build/clock_probe/probe.log), route probe 10:15-10:16 (scripts/clock_route_probe.tcl). Finding: neither step-6p build has a clock buffer; clk is an unrouted LOCAL_CLOCK (0 nodes), so the Clocks row is a placement-based estimate (dense 974 loads / 421 sites = 12.7 mW, 2:4 1617 / 708 = 6.2 mW). Write-up pending.
- [x] PART B2 matched-clock builds: scripts/stagec_bufg_wrap.v + scripts/power_stagec_mc.tcl; MODE=1 started 10:16:50: BUFG in (BUFGCTRL_X0Y16, m1_clock_util.rpt:33), WNS +1.233 / WHS +0.028, RTL 20/20 errs=0. The laptop shut down about 11:10 during the SDF simulation (52/60 SAIFs, kept aside as sim_m1_sdf_interrupted_1114, not used). Restarted 12:39 with `reuse mode 1` (implementation reused, SDF from the start).
- [x] PART B3 SDF sim + SAIF + per-layer power (both bit-exact)
- [x] PART B5 stagec_power_matched_clock.md

## Decisions

## Failures / skipped
- probe try 1: script bug (get_property on an empty list) -> fixed. Route probe try 1 died at start (previous Vivado still exiting) -> retried OK.
- The PWRC_CLOCK line in power_stagec_mc.tcl prints buffers=none: its filter looks for PRIMITIVE_GROUP CLOCK. The clock utilization report shows the BUFG. Cosmetic only.
- report_power -xpe needs a higher license tier (Basic license): no XPE export.

## Next step
Done.
