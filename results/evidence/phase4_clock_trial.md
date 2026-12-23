# Phase 4 stage E: clock trial (place and route only, no bitstream)

Same sources and steps as the stage C board build, only the clock period in a copy of `board/basys3.xdc` is changed
(`scripts/clock_trial_phase4.tcl`). All values are **VIVADO REPORT**, one run per period.

| Period | Frequency (COMPUTED) | WNS | WHS | Timing met | Slice LUTs / Registers | Source |
|---|---|---|---|---|---|---|
| 10.0 ns (stage C build) | 100.0 MHz | +1.210 ns | +0.024 ns | yes | 1822 / 1979 | `phase4_stagec_build_timing.rpt:141,144` |
| 9.0 ns | 111.1 MHz | +0.587 ns | +0.036 ns | yes | 1823 / 1979 | `phase4_clock_trial_p9.0_timing.rpt:141,144` |
| 8.5 ns | 117.6 MHz | +0.602 ns | +0.020 ns | yes | 1824 / 1979 | `phase4_clock_trial_p8.5_timing.rpt:141,144` |

- BRAM tiles 30.5 and DSPs 18 in all three. The limit was not searched; 8.5 ns is the shortest period tried.
- Worst path in both trials: accumulator of the 2:4 core to the best-class register of its FC runner
  (`phase4_clock_trial_p8.5_worst_paths.rpt:15-18`).
- Trial only. The board clock stays 100 MHz. A faster clock would need a clock generator (MMCM), whose jitter also takes some
  slack, and new UART dividers. No faster design was simulated, built as a bitstream or run on the board.
