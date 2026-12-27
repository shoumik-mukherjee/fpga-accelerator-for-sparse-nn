# Phase 5 on the EDGE Artix 7 board: final report (2026-12-28)

Board: EDGE Artix 7 (Invent Logics), chip `xc7a50tftg256-1`. Branch `phase5-edge`, worktree `D:\Shoumik\wt-phase5`.
**The bitstream has not run on the board.** No board was programmed and no flash was written.
Files named without a folder are in `results/evidence/phase5_edge/`.
Labels: cycles, bit-exact and UART checks = **SIMULATION** (xsim); timing, area, DRC = **VIVADO REPORT**; energy and % = **COMPUTED** from Vivado power.

## 1. Bitstream
| | |
|---|---|
| File | `D:\Shoumik\wt-phase5\board\out\phase5_edge\edge_phase5.bit` (copy: `D:\Shoumik\safe\phase5-edge\`) |
| SHA-256 | `8983cea77e0d3b614ccd9883c50d22ecbde6e3847e634e141d98b9e9acce7739` (`edge_phase5.bit.sha256`) |
| Timing at 100 MHz | met: WNS +1.361 ns, WHS +0.036 ns, 0 failing of 6821 endpoints (`board_build_timing.rpt:141`). First build, default strategy |
| Size | 1828 Slice LUTs, 2017 registers, 30.5 BRAM tiles, 18 DSPs (`board_build_util.rpt:35,40,106,121`) |

## 2. Done
| Part | Result | Source |
|---|---|---|
| Board top, simulated from the 50 MHz pin | 20 of 20 images right, 33984 (dense) / 26386 (2:4) cycles, both models running | `edge_board.log:156` |
| UART, PC side simulated | 20 frames, 21 runs, 0 errors; includes bad checksum, broken-off frame, old frame type | `edge_board_uart.log:157` |
| Pins | 49 of 49 placed as in the official pin file; no signal left out | `pins_routed.log` |
| Programming script (JTAG only, never flash) | offline tests pass; never used on a real board | `test_board_up_edge.log`, `test_program_edge.log` |
| Dashboard and hologram | Node test, fake-board test and page checks at 4 sizes pass | `dash_node.log`, `dash_fakeboard.log`, `dash_pages.log` |
| Screenshots | `D:\Shoumik\wt-phase5\results\evidence\phase5_edge\screenshots\` | |
| Lab guide | `docs/BOARD_TEST_EDGE.md` | |
| Energy, chip xc7a35t | 2:4 against dense: dynamic -29.9%, with static -29.5%. Both limits PASS: 20921.33 nJ (limit 23293.69), -29.895% (limit -27.1%) | `../phase5_power_gated.md` |
| Energy, chip xc7a50t | 2:4 against dense: dynamic 10047.00 -> 7043.40 nJ (-29.9%), with static 29675.70 -> 20921.33 nJ (-29.5%) | `../phase5_edge_power_gated.md` |
| Full regression, new weights | 48/48 passed, 0 skipped, 0 failed | `regress_final_new_weights.log` |
| Full regression, old weights | 48/48 passed, 0 skipped, 0 failed | `regress_final_old_weights.log` |
| README.md, CLAUDE.md | drafts on this branch: EDGE is the main board, not yet tested | |

The two energy runs give equal figures. This was checked and is not a mix-up of files: Vivado gives the same netlist and delays for both chips.
The second run is therefore not an independent confirmation (`../phase5_edge_power_gated.md`, section 2).
All energies are Vivado estimates from simulated activity, for builds with one model and without clock generator, UART and display. They are not energies of the EDGE board.

## 3. Not done, not known
- The board test itself.
- Not known until the board is connected: whether Vivado recognises the board's USB chip as a programming cable, and which COM port is the UART.
- The dashboard still says "being updated" for energy. Its own test forbids energy figures until they are switched on on purpose.
  Place: `energy()` in `scripts/export_dash.py`.
- No picture of the ADDC board's underside was made for the hologram comparison.

## 4. Decisions made without the user (all easy to undo)
- **Reset warnings left as they are.** The build has 0 critical warnings and 25 DRC warnings; 21 of them (REQP-1839 / REQP-1840) say that a flip-flop with asynchronous
  reset drives block RAM inputs. If the clock fails while the design runs, stored weights could be damaged. The ping would still pass, and the reset button does not repair
  it: program the board again. An extra register stage would remove the warning, but the reset test (reset at once when the clock is lost) would have to be loosened.
- The energy note of the xc7a35t is committed on both branches, without a merge.
- In the energy flow, xsim dropped the wire delays into vector ports; `scripts/sdf_add_vector_delays.py` puts them back. No limit was changed.

## 5. Unchanged
`git diff 792afb1 -- rtl_nn rtl board/mem board/rtl/basys3_top.v board/rtl/basys3_stagec.v board/basys3.xdc` prints nothing.
Pushed branches: `phase5` and `phase5-edge` only. No merge, no force push.

## 6. First steps in the lab
1. Connect only the EDGE board, USB on U9, SW2 on USB. Close Vivado and the dashboard.
2. Double-click `1_Program_Board.bat` and wait for `BOARD READY`.
3. Follow `docs/BOARD_TEST_EDGE.md` from there. Keep the SHA-256 above with the results.
