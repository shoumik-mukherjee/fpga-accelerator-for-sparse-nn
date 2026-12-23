# Phase 4 stage C: board bitstream of the step 1 design (built, not programmed)

Design: `basys3_stagec` with overlapped activation loading; same weights and same UART protocol (v4) as Stage C.
Script `board/build_board_phase4.tcl`, output `board/out/phase4/basys3_phase4.bit` (git-ignored),
SHA-256 `827ec6874a8f752b492b689ce9792fbf85afedbc34af0cb434678f882e0c25fa`. The board was not used.

SIMULATION, before the build: stand-alone and UART board testbenches, 20 images each, errs=0, 43899 / 36302 cycles
(`phase4_stagec_board_tb.log:2-3`).

| VIVADO REPORT (routed, 100 MHz) | Phase 3 Stage C | Phase 4 | Source (Phase 3 / Phase 4) |
|---|---|---|---|
| WNS / WHS | +1.314 / +0.036 ns | +1.210 / +0.024 ns | `stagec_step6_timing.rpt:141` / `phase4_stagec_build_timing.rpt:141` |
| Slice LUTs | 1797 | 1822 | `stagec_step6_util.rpt:35` / `phase4_stagec_build_util.rpt:35` |
| Slice Registers | 1939 | 1979 | same files, line 40 |
| Block RAM Tile | 30.5 | 30.5 | same files, line 106 |
| DSPs | 18 | 18 | same files, line 121 |

Timing is met: 0 failing endpoints. DRC: 0 errors, 4 warnings (2 x DPIP-1, 2 x DPOP-2: optional pipelining of the requant
multiplier, `phase4_stagec_build_drc.rpt`). No latches. Synthesis warnings: unused switches sw[13:5], constant LEDs led[8:5],
the unused port base_g[9], and one removed state bit of the display converter (`phase4_stagec_build.log`).
