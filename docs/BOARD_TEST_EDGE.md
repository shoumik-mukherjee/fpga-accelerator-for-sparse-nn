# Lab guide: first test on the EDGE Artix 7 (xc7a50tftg256-1)

**This design has never run on the EDGE board.** All expected values below come from the design source or from simulation.
Do one step at a time. If a step fails, stop there, go to section 9, and write down what you see.

Bitstream: `board\out\phase5_edge\edge_phase5.bit`, copy in `D:\Shoumik\safe\phase5-edge\`.
SHA-256: `8983cea77e0d3b614ccd9883c50d22ecbde6e3847e634e141d98b9e9acce7739`
Built for 100 MHz, timing met: WNS +1.361 ns, WHS +0.036 ns (VIVADO REPORT, `results/evidence/phase5_edge/board_build_timing.rpt`).

## 1. Get ready
1. Connect **only** the EDGE board. Unplug the Basys 3 and other USB-serial adapters.
2. USB cable into the USB Type-B port **U9**. Set the power switch **SW2** to USB. The power LED lights up.
3. All 16 slide switches down (off).
4. Close Vivado and the dashboard.

## 2. Program the board
Double-click **`1_Program_Board.bat`** in `D:\Shoumik\wt-phase5`. It checks the file's hash, checks that the chip is an xc7a50t, programs
over JTAG only (never the flash), finds the COM port and pings.

Expected at the end: **`BOARD READY`**, and above it the ping `5a 00 47 4b 04 14 aa`. Write down the COM port.

The same from PowerShell:
```powershell
cd D:\Shoumik\wt-phase5
$py = "D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"
& $py scripts/board_up_edge.py
```
The design is lost when the board is switched off. Then do this step again.

## 3. Look at the board before any run
- Display: **`----`** on all four digits.
- LEDs: all off (with all switches down).

## 4. Where things are
| What | Label on the board | Meaning |
|---|---|---|
| Image number, 5 rightmost switches | SW3 (= 1), SW4 (= 2), SW5 (= 4), SW6 (= 8), SW7 (= 16) | stored image 0 to 19, class = same number |
| Leftmost switch | SW18 | down = dense model, up = 2:4 model |
| Switch SW16 (next to SW18) | SW16 | down = class, up = time in microseconds |
| Centre button | SW22 | run |
| Top button | SW21 | reset, back to `----` |

| LED | Meaning | LED | Meaning |
|---|---|---|---|
| D3, D4, D5, D6, D8 | image number (1, 2, 4, 8, 16) | D16 | busy (too short to see) |
| D9 to D12 | not used, always off | D17 | shown class is correct (stored images only) |
| D13 | the result came from the PC | D18 | both models agree |
| D14 | a frame from the PC is arriving | D19 | follows SW18 |
| D15 | a result is shown | D7 | Bluetooth LED, not ours |

## 5. First run: image 13
1. SW3, SW5, SW6 up (1 + 4 + 8 = 13). All others down. Press the **centre** button.
2. Display: **`13`** on the **left two** digits, the right two dark. LEDs on: D3, D5, D6, D15, D17, D18.
3. SW16 up: **`0339`** (dense: 33984 cycles = 339 us).
4. SW18 up too: **`0263.`** with the last point lit (2:4: 26386 cycles = 263 us). D19 lights up.
5. SW16 down: **`13.`** (point after the 3). Then SW18 down.

**If the display reads mirrored (`31` on the right) or garbled, only the display wiring is wrong:** take a photo and go on with step 7. The
UART test does not need the display.

## 6. All 20 stored images
For k = 0 to 19: set SW3..SW7 to k, press the centre button, look with SW18 down and up.
Expected every time: class k on both models (below 10: one digit, in the second place), D17 and D18 lit.

## 7. UART test: scores and cycles
Put in the COM port of step 2:
```powershell
cd D:\Shoumik\wt-phase5
$py = "D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"
$port = "COM5"
& $py -u scripts/board_frame.py --port $port --cycles 33984/26386 --mem board/mem_phase5 | Tee-Object -Variable lines
$lines + "exit $LASTEXITCODE" | Out-File -Encoding utf8 results\evidence\phase5_edge\board_frame_edge.log
```
Expected: 20 lines `OK` with `cyc 33984/26386` and `40 scores match`; `neg   OK` (bad checksum rejected); `follow OK`; last line
`images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0`.
The ping cannot tell which weights are loaded. **Only this step can.** Afterwards D13, D15, D18 are lit and D17 is off: that is right.

## 8. Live drawing
1. Double-click **`2_Open_Dashboard.bat`**. The address must contain `wt-phase5`.
2. **Demo** page: connect, choose the COM port of step 2. The hologram of the EDGE board forms.
3. Draw one at a time: 1, 7, 9, 4, a house, a star, a flower, a smiley face. Press **OK** after each.
4. For each one write down two different things:
   - **Bit-exact:** the page says that all 40 scores match its own calculation, with 33984 / 26386 cycles. Must be 8 of 8.
   - **Recognised:** was the class right? No pass limit. In the study (Python model, not a board result) 2:4 networks of this kind scored 84.71% on 132
     hand drawings (digits and doodles weighted equally, mean of 3 seeds). On a second set, replayed strokes of other people, the digits 9, 1 and 7
     were weak. Source: `results/evidence/exp_accuracy/step4_real.md` on branch `exp-accuracy`.
5. Close the page before you run a script again: it holds the COM port.

## Result sheet
Date ________ COM ____ Hash checked by the script [ ]

| Step | Expected | Pass | Fail |
|---|---|---|---|
| 2 Program + ping | `BOARD READY`, `5a 00 47 4b 04 14 aa` | [ ] | [ ] |
| 3 Before a run | `----`, LEDs off | [ ] | [ ] |
| 5 Image 13 | `13`, `0339`, `0263.`, `13.`, LEDs | [ ] | [ ] |
| 6 20 images | class k on both, D17 + D18, 20 of 20 | [ ] | [ ] |
| 7 UART | 800 scores, 33984 / 26386, bad checksum rejected | [ ] | [ ] |
| 8 Live drawing | bit-exact 8 of 8 (recognised: __ of 8) | [ ] | [ ] |

Keep: `board_frame_edge.log`, the text of step 2, photos of `13`, `0339`, `0263.`. A cycle count that differs by 1 is a FAIL. Never change an expected value.

## 9. If something fails
| What you see | Do this |
|---|---|
| `another Vivado is running` | an energy run may still be going: see the morning report. Else close Vivado |
| `no JTAG target found` | SW2 on USB? cable in U9? Replug. Then install the cable drivers: right-click `D:\vivado\2026.1\Vivado\data\xicom\cable_drivers\nt64\install_drivers_wrapper.bat`, Run as administrator, replug |
| `wrong board ... xc7a35t` | the Basys 3 is connected: unplug it |
| `no FTDI serial port found` | Device Manager > USB Serial Converter B > Properties > Advanced > tick **Load VCP**, replug |
| `more than one FTDI board` | unplug the others, or add `--port COMn` |
| Programmed, but no ping answer | top button (reset), close the dashboard, run step 2 again; then try the other COM port with `--port COMn` |
| Display stays dark after programming | switch the board off and on, program again. Still dark and no ping: write it down, stop |
| Display shows wrong shapes or order | photo; go on with step 7 |
| Button does nothing | hold it for a quarter of a second; use the centre button, not the top one |
| Step 2 passes but stored images are wrong, after a power dip or cable knock | program again (a clock fault can damage the stored weights; the reset button does not restore them) |
| D17 off after a stored image | D13 lit? Then the result came from the PC: press the centre button. Else a real FAIL |
| Many scores differ | `--mem board/mem_phase5` missing, or another bitstream: do step 2 again |
| Cycles 33984 / 26386 "expected 43899" | `--cycles 33984/26386` missing |
| Any other cycle count or score | real FAIL: keep the log, change nothing |
| The dashboard shows other scores, step 7 passed | wrong dashboard: the address must contain `wt-phase5` |

Sources: `board/rtl/edge_phase5.v` and `board/edge_artix7.xdc` (display, LEDs, labels, DESIGN); classes, scores and cycles SIMULATION
(`results/evidence/phase5_edge/edge_board.log`, `edge_board_uart.log`); times COMPUTED (cycles / 100, rounded down).
Only after a passed test may these values be called MEASURED ON THE BOARD.
