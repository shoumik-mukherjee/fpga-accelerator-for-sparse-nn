# Basys 3 Stage C bitstream: LEDs, switches and display (`board/rtl/basys3_stagec.v`)

Every row is **DESIGN** (fixed in the RTL), cited as `board/rtl/basys3_stagec.v:<line>`.

## LEDs
| LED | Lit when | Line |
|---|---|---|
| LD4..LD0 | the image chosen with SW4..SW0, in binary (values above 19 are capped at 19) | 241, 88 |
| LD8..LD5 | never (always off) | 242 |
| LD9 | the last result came from a PC frame over UART (`valid & src_u`) | 243 |
| LD10 | a UART frame is arriving | 244 |
| LD11 | a result is valid | 245 |
| LD12 | busy (running) | 246 |
| LD13 | the shown prediction equals the stored label; **only for stored-image runs** (`valid & ~src_u & pred == label`) | 247 |
| LD14 | both models give the same answer (`valid & pred_d == pred_s`) | 248 |
| LD15 | mirrors SW15 | 249 |

## Switches and buttons that change the display
| Control | Effect | Line |
|---|---|---|
| SW15 | which model is shown: 0 dense, 1 = 2:4 (decimal point lit) | 227, 229-230, 239 |
| SW14 | what is shown: 0 the class, 1 microseconds per inference (cycles / 100) | 228, 236-238, 87 |
| SW4..SW0 | which stored image the next BTNC run uses (the display changes only after the run) | 88, 105 |
| BTNC | run the stored image (stand-alone self-test) | 3, 105 |
| BTNU | reset | 3 |
| (no result yet) | the display shows `----` | 236 |

There is no LED for SW14: LD14 is the "both models agree" light.

## What the user saw on 2026-12-09
LD9, LD11, LD14 and LD15 lit, LD13 off; the display showed 0689 / 0613 (microseconds, dense / 2:4).

**Verdict: a correct result, but from a UART run, not the stand-alone self-test.**
- LD9 lit: the last result came over UART (`src_u = 1`, line 107). LD13 is forced off in that case (line 247), so it being
  off is expected. A drawing sent from the PC has no stored label to compare with.
- LD11 lit: the result is valid. LD14 lit: both models agree. LD15 lit: SW15 is on, so the 2:4 model is shown.
- 0689 / 0613 µs match the board's UART cycle counts, 68973 / 61376 cycles ÷ 100 (MEASURED ON THE BOARD,
  `results/evidence/bringup_step18_uart_frames_rerun.log:4`, UTF-16).
- To see the self-test light: set SW4..SW0 to an image and press BTNC. LD9 should go off and LD13 light if the shown
  prediction is correct (all 20 stored images are, `results/evidence/bringup_step16_stagec_hw.md:14-45`).
