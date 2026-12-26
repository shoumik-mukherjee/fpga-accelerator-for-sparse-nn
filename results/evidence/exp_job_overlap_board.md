# Job-overlap experiment: board bitstream (built, not programmed)

Design: `board/rtl/basys3_exp.v` = copy of `basys3_stagec.v` with `stagec_top_ov` as the CNN; same pins, weights and UART protocol (v4).
Script `board/build_board_exp.tcl`, output `board/out/exp_job_overlap/basys3_exp.bit` (git-ignored), copy in
`D:\Shoumik\safe\exp-job-overlap\`. SHA-256 `b3d2b06209f9a25e9e3b3bb805f872dc53c09c6c17b62dc696c8aafd558d877e` (both files).
The board was not used. Files named without a folder are in `results/evidence/exp_job_overlap/`.

SIMULATION, before the build, both board testbenches bit-exact, 20 images each: stand-alone errs=0 (`board_exp.log:139`), UART errs=0
(`board_exp_uart.log:143`). Cycles with both models running: **33984 / 26386** (dense / 2:4), Phase 4: 43899 / 36302.
Full regression with the two new tests: 46/46 passed (`regress_full_46.log`).

| VIVADO REPORT (routed, 100 MHz) | Phase 4 | This design | Source (Phase 4 / this design) |
|---|---|---|---|
| WNS / WHS | +1.210 / +0.024 ns | **+1.316 / +0.032 ns** | `../phase4_stagec_build_timing.rpt:141` / `board_build_timing.rpt:141` |
| Slice LUTs | 1822 | 1817 | `../phase4_stagec_build_util.rpt:35` / `board_build_util.rpt:35` |
| Slice Registers | 1979 | 1995 | same files, line 40 |
| Block RAM Tile | 30.5 | 30.5 | same files, line 106 |
| DSPs | 18 | 18 | same files, line 121 |

Timing is met: 0 failing endpoints for setup and hold. DRC: 0 errors, 4 warnings (2 x DPIP-1, 2 x DPOP-2, optional pipelining of the
requant multiplier; `board_build_drc.rpt:31-32`), the same as in Phase 4. No latches (`board_build.log`, `BOARDC_BUILD` line).
Synthesis warnings: the same kinds as in Phase 4 (unused sw[13:5], constant led[8:5], unused `base_g[9]`, one removed state bit).

Each design was placed and routed once, so the small WNS and LUT differences include normal placement variation.
No power or energy figure exists for this design. Board test steps: `docs/BOARD_TEST_EXP.md`.
