# Board test: phase5 (faster design + new weights) on the Basys 3

No date is set. State when this page was written (2026-12-27): **this bitstream has never run on the board.**
So no value of this design below is a board result. Do the Phase 4 test (`BOARD_TEST_PHASE4.md`) first.
 Labels are those of `CLAUDE.md` section 5.

Short source names: `RTL` = `board/rtl/basys3_exp.v`, `TB` = `board/tb/tb_board_exp.v`, `FRAME` = `scripts/board_frame.py`.
`SA` = `results/evidence/phase5/board_exp.log`, `UA` = `results/evidence/phase5/board_exp_uart.log`.
Other log and `.md` names without a folder are in `results/evidence/`.

## 1. Purpose and state

Check on the real board: the job-overlap design (RTL unchanged from branch `exp-job-overlap`, UART protocol v4) with the **new
weights** ("messy B", seed 0) gives the simulated answers in 33984 / 26386 cycles (dense / 2:4, both models running;
SIMULATION, `SA:139`).

**Three things that are different from the other tests**
- **The experiment bitstream `basys3_exp.bit` (old weights) has the same ping and the same cycle counts.** Only the scores tell
  the two apart: step 3c must be 800/800, with `--mem board/mem_phase5`.
- **Use the dashboard of this folder** (`D:\Shoumik\wt-phase5\dashboard`). The other dashboards hold the old weights and would
  report different scores.
- Images 0, 3 and 5 are other pictures than in the earlier tests (new network, same rule: first test image of the class that both
  models get right).

| Item | Value |
|---|---|
| Bitstream | `board/out/phase5/basys3_phase5.bit` (git-ignored; copy in `D:\Shoumik\safe\phase5\`) |
| SHA-256 | `9564e97b757bbfae96ccbcf39cb471c6d81e19adf5c9543acc12ced6abf15866` (`phase5.md`) |
| Build | WNS +1.436 ns, WHS +0.024 ns at 100 MHz (VIVADO REPORT, `phase5/board_build_timing.rpt:141`) |

If the file is missing, rebuild it. This only builds; it does not touch the board:
```powershell
cd D:\Shoumik\wt-phase5
New-Item -ItemType Directory -Force board\out\phase5 | Out-Null
D:\vivado\2026.1\Vivado\bin\vivado.bat -mode batch -nojournal -log board/out/phase5/build.log -source board/build_board_phase5.tcl
```
Expect a rebuilt file to have a different hash, because a `.bit` file stores its build date. After a rebuild, the hash
check in section 2 therefore prints `False`. Before programming, do all of this:
```powershell
(Get-FileHash board\out\phase5\basys3_phase5.bit -Algorithm SHA256).Hash
(Get-Item board\out\phase5\basys3_phase5.bit).LastWriteTime
Select-String -Path board\out\phase5\build.log -Pattern "^BOARDC_BUILD:"
Select-String -Path board\out\phase5\timing.rpt -Pattern "All user specified timing constraints are met"
```
- Write down the new SHA-256, the date and the `BOARDC_BUILD: LUT=... WNS=... WHS=...` line with the test record.
- The last command must print a line, and WNS and WHS must not be negative. If not, STOP: do not program this file.
- Mark row 1 of section 5 as "rebuilt".

## 2. Before starting

- [ ] Only **one** Basys 3 is plugged in and switched on.
- [ ] The dashboard is closed (it holds the COM port).
- [ ] Vivado is closed (`board_up.py` refuses to run while Vivado is open).
- [ ] Driver: if no COM port appears but Device Manager shows USB Serial Converter A and B, open
  USB Serial Converter B > Properties > Advanced, tick **Load VCP**, then replug (`CLAUDE.md`, "Demo recovery").

Open PowerShell, keep the **same window** for the whole test, and run:
```powershell
cd D:\Shoumik\wt-phase5
$py = "D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"
git branch --show-current
(Get-FileHash board\out\phase5\basys3_phase5.bit -Algorithm SHA256).Hash -eq "9564e97b757bbfae96ccbcf39cb471c6d81e19adf5c9543acc12ced6abf15866"
```
Expected: `phase5`, then `True`. `False` is accepted only for a file you rebuilt and checked as in section 1, and its
hash must equal the one you wrote down. Any other `False` means **STOP**: this is not the recorded bitstream, do not program it.

## 3. Commands

### 3a. Program and ping
```powershell
& $py scripts/board_up.py --bit board/out/phase5/basys3_phase5.bit --expect-version 4
```
- `--expect-version 4` is needed. The script knows only file names with `stagec` in them and `basys3_demo.bit`;
  without the option it stops with "unknown bitstream" before it touches the board (`scripts/board_up.py:80-82`).
- Note the port in the line `serial port: COMn (auto-detected, USB VID 0403)`.
- The ping text says `Stage C (basys3_stagec.bit)`. That is normal: Phase 3, Phase 4, the experiment and this design all answer
  version 04, so **the ping cannot tell them apart**. The line `PROGRAM_OK: ... basys3_phase5.bit` and the scores of 3c can.
- Programming is over JTAG into SRAM: it is lost at power-off. The flash is not touched.

### 3b. Stand-alone test (no PC traffic)
Do this **before** 3c. For each image 0 to 19: set SW4..SW0 to the image number in binary, press BTNC, then look at
both models (SW15 down = dense, up = 2:4) with SW14 down (class) and up (microseconds).
The display and LD13 / LD14 belong to the last run, so press BTNC after every change of SW4..SW0.

### 3c. UART frames, with a log
`board_frame.py` does **not** find the port by itself (its default is COM15, `FRAME:124`). Use the port from 3a:
```powershell
$port = "COM12"      # change this to the port printed in 3a
& $py -u scripts/board_frame.py --port $port --cycles 33984/26386 --mem board/mem_phase5 | Tee-Object -Variable lines
$code = $LASTEXITCODE
$lines + "exit $code" | Out-File -Encoding utf8 results\evidence\phase5_board_frame.log
"exit $code"
```
`--cycles` and `--mem` are both needed: without them the script expects the Phase 4 counts (43899 / 36302) and the old weights,
and reports every image as FAIL.
This shows the output live and saves it as UTF-8 (plain `>` or `Tee-Object -FilePath` would write UTF-16 in Windows
PowerShell 5.1). It overwrites an older log, so rename a failed log before running again.
Python error traces appear only on the screen, not in the log; copy them by hand.

### 3d. Live drawing with the dashboard (after 3c)
```powershell
Start-Process msedge "file:///D:/Shoumik/wt-phase5/dashboard/index.html"
```
1. Check the address bar: the path must contain `wt-phase5`. Open **Demo**, press the connect button and choose the port from 3a. The note must name
   Stage C (v4) with 20 classes.
2. Draw one after the other: `1`, `7`, `9`, `4`, a house, a star, a flower, a smiley face. Press **OK** after each one.
3. For every drawing check two **different** things and write both down:
   - **Bit-exact (pass / fail):** the page says that the board's 40 scores match its own calculation, with 33984 / 26386 cycles.
     A single difference is a real FAIL.
   - **Recognised (not a pass / fail item):** was the class right? The network makes mistakes. In the accuracy study (Python, not a
     board result) 2:4 models of this kind scored 84.71% on 132 hand drawings (digits and doodles weighted equally, mean of
     3 seeds). On a second set, replayed strokes of other people, the digits 9, 1 and 7 were weak (Python model:
     `results/evidence/exp_accuracy/step4_real.md` on branch `exp-accuracy`). A wrong class with matching scores is a network mistake, not a hardware fault.
4. Close the page, or disconnect, before using `board_up.py` or `board_frame.py` again: it holds the port.

### 3e. Back to Phase 4 (after the test)
```powershell
cd D:\Shoumik\wt-phase4
& $py scripts/board_up.py --bit board/out/phase4/basys3_phase4.bit --expect-version 4
& $py scripts/board_frame.py --port $port        # optional check, expects 43899 / 36302
```
This part uses the Phase 4 folder, and there also its own dashboard. For the Phase 3 demo bitstream see section 3d of `BOARD_TEST_PHASE4.md`.

## 4. Expected results

### Ping and stand-alone
| What | Expected | Label | Source |
|---|---|---|---|
| Display after programming | `----` | DESIGN | `RTL:239` |
| LEDs after programming, before a run | LD4..LD0 = SW4..SW0, LD15 = SW15, all others off | DESIGN | `RTL:244-252` |
| Ping reply | `5a 00 47 4b 04 14 aa` | DESIGN | `RTL:200-203` (last byte = sum, `RTL:221`) |
| Class, image k | k on both models, all 20 images | SIMULATION | `SA:119-139` |
| Where the class is shown | two left digits: image 5 = blank, `5`, blank, blank; image 13 = `13`, blank, blank | DESIGN | `RTL:241` |
| LD13 and LD14 after each stored-image run | both lit, for both positions of SW15 | SIMULATION | checked at `TB:79-84`, errs=0 at `SA:139` |
| Decimal point | 2:4 only: after the 2nd digit (class) or the last digit (time) | DESIGN | `RTL:243` |

### Time on the display (SW14 up)
Shown value = cycles / 100, rounded down, in microseconds (`RTL:115-119`). The leading zero is shown (`RTL:240`: no blanking).

| Model | This design | Label | Formula and source | Phase 4 display (not yet seen on the board) | Phase 3 display (MEASURED ON THE BOARD) |
|---|---|---|---|---|---|
| Dense (SW15 down) | `0339` | COMPUTED | floor(33984 / 100), `SA:139` | `0438` | `0689` |
| 2:4 (SW15 up) | `0263` | COMPUTED | floor(26386 / 100), same line | `0363` | `0613` |

Phase 4 values: COMPUTED, `BOARD_TEST_PHASE4.md` section 4. Phase 3: reported by the user, `bringup_step16_stagec_hw.md:22`.
The testbench reads these digits from the display pins and compares them with cycles / 100 (`TB:50-52`; errs=0).

**If you see `0438` / `0363` (Phase 4) or `0689` / `0613` (Phase 3), an older bitstream is loaded.** Repeat 3a and check the
file name in `PROGRAM_OK`.

### Worked example: image 13, 2:4 model, class view
Switches: SW3, SW2, SW0 and SW15 up, all others down (13 = binary 01101). Press BTNC.
Display: `13.` then two blank digits. With SW14 up: `0263.`. All LEDs (label: DESIGN; class 13 correct on both models
comes from `SA:132`):

| LED | State | Meaning | Source |
|---|---|---|---|
| LD0 | on | image bit 0 | `RTL:244` |
| LD1 | off | image bit 1 | `RTL:244` |
| LD2 | on | image bit 2 | `RTL:244` |
| LD3 | on | image bit 3 | `RTL:244` |
| LD4 | off | image bit 4 | `RTL:244` |
| LD5, LD6, LD7, LD8 | off | never used | `RTL:245` |
| LD9 | off | result did not come from the PC | `RTL:246` |
| LD10 | off | no UART frame arriving | `RTL:247` |
| LD11 | on | result valid | `RTL:248` |
| LD12 | off | not busy | `RTL:249` |
| LD13 | on | shown class = stored label | `RTL:250` |
| LD14 | on | both models agree | `RTL:251` |
| LD15 | on | follows SW15 (2:4 shown) | `RTL:252` |

### UART frames (`board_frame.py`)
| What | Expected | Label | Source |
|---|---|---|---|
| Images | 20/20 lines `OK`, label = both predictions | SIMULATION | `UA:120-139` |
| Scores | 800/800 match: 20 lines `40 scores match`, `score_errs=0` | SIMULATION | errs=0 at `UA:143` (20 images x 40 scores) |
| Cycles | `cyc 33984/26386` on every line | SIMULATION | `UA:120-139` |
| Bad checksum frame: rejected | status 01, byte 2 (dense class) = 0, no new CNN run | SIMULATION | `UA:140`, checked at `board/tb/tb_board_exp_uart.v:118-122` |
| Bad checksum frame: script line | `neg   OK`, payload all zero, 0 extra bytes (the simulation does not check these two) | DESIGN | `FRAME:200-207` |
| Next good frame (image 13) | `follow OK`, pred 13/13, cyc 33984/26386 | DESIGN | `FRAME:208-222`; cycles from `--cycles` (3c) |
| Last line of the script | `images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0` | DESIGN | `FRAME:224-225` |
| Exit code | 0 | DESIGN | `FRAME:226` |
| LEDs afterwards | LD9, LD11, LD14 on; **LD13 off by design** (a PC frame has no stored label) | DESIGN | `RTL:246-251`, `led_map.md:34-36` |

For comparison, Phase 3 (MEASURED ON THE BOARD, `bringup_step18_uart_frames_rerun.log:4-26`): 20/20 images,
`score_errs=0`, 68973 / 61376 cycles, bad checksum rejected.

## 5. Pass / fail checklist

Date: ____________  Tester: ____________  Port: COM____  Bitstream hash checked: [ ]

| Step | Expected | Seen | Pass / fail |
|---|---|---|---|
| 1. Hash check | `True`; or "rebuilt": hash = the one written down, timing met (section 1). Any other `False`: STOP | | [ ] pass [ ] rebuilt, pass [ ] fail |
| 2. Programming (3a) | `PROGRAM_OK: End of startup status: HIGH (..., basys3_phase5.bit)` | | [ ] pass [ ] fail |
| 3. Ping (3a) | `5a 00 47 4b 04 14 aa` and `BOARD READY (version 04, 20 classes)` | | [ ] pass [ ] fail |
| 4. Display before the first run | `----` | | [ ] pass [ ] fail |
| 5. LEDs before the first run | LD9..LD14 off, LD4..LD0 and LD15 follow the switches | | [ ] pass [ ] fail |
| 6. Images 0-19, dense | class k, LD13 + LD14 lit, 20 of 20 | | [ ] pass [ ] fail |
| 7. Images 0-19, 2:4 | class k with decimal point, LD13 + LD14 lit, 20 of 20 | | [ ] pass [ ] fail |
| 8. Time, dense | `0339` | | [ ] pass [ ] fail |
| 9. Time, 2:4 | `0263` with the last decimal point | | [ ] pass [ ] fail |
| 10. Image 13 example | all 16 LEDs as in section 4 | | [ ] pass [ ] fail |
| 11. UART images | 20/20 `OK` | | [ ] pass [ ] fail |
| 12. UART scores | 800/800, `score_errs=0` | | [ ] pass [ ] fail |
| 13. UART cycles | exactly 33984 / 26386 on every line, `cyc_errs=0` | | [ ] pass [ ] fail |
| 14. Bad checksum + next frame | `neg   OK` and `follow OK`, `neg_errs=0` | | [ ] pass [ ] fail |
| 15. Exit code | `exit 0` | | [ ] pass [ ] fail |
| 16. LEDs after UART | LD9, LD11, LD14 on, LD13 off | | [ ] pass [ ] fail |
| 17. Live drawing, 8 drawings (3d) | 40 scores match and 33984 / 26386 cycles, 8 of 8 | | [ ] pass [ ] fail |
| Live drawing, recognised (for information only) | no limit | dense __ of 8, 2:4 __ of 8 | not a pass / fail item |

**Overall: [ ] PASS [ ] FAIL.** PASS only if every row passes. A cycle count that differs by even 1 is a FAIL.

## 6. If something fails

| Symptom | Check first |
|---|---|
| `unknown bitstream ... give --expect-version` | `--expect-version 4` is missing |
| `no FTDI ... serial port found` | cable, power switch, then the Load VCP note in section 2 |
| `2 FTDI serial ports found` | unplug the other board or USB-serial adapter |
| `another Vivado is running` | close Vivado and its Hardware Manager |
| `cannot open COMn` | close the dashboard; check that `$port` is the port from 3a |
| `ABORT: no valid ping reply` | was the board power-cycled? Repeat 3a |
| `0438` / `0363`, or cycles 43899 / 36302 | the Phase 4 bitstream is loaded: repeat 3a |
| `0689` / `0613`, or cycles 68973 / 61376 | the Phase 3 bitstream is loaded: repeat 3a |
| Got 33984 / 26386 but the script expects 43899 / 36302 | `--cycles 33984/26386` is missing |
| Cycles right, but many scores differ | `--mem board/mem_phase5` is missing, or the experiment bitstream `basys3_exp.bit` (old weights) is loaded: repeat 3a |
| The dashboard reports different scores, 3c passed | the wrong dashboard is open: the address must contain `wt-phase5` |
| Any other cycle count | real FAIL: check the bitstream hash, keep the log, do not change the expected value |
| Scores or classes differ | real FAIL: check the hash, repeat 3a once, keep both logs |
| LD13 off after a stored-image run | is LD9 lit? Then the last result came from the PC: press BTNC. If LD9 is off, real FAIL |
| `STOP: transport failure` | USB cable; close other programs on the port; run again |

**Record:** the date, `results/evidence/phase5_board_frame.log`, the screen text of 3a, the filled table of section 5, and
photos of image 13 with SW15 up (class view, and `0263.` with SW14 up) and of `0339` with SW15 down.

**Update afterwards, only after the user confirms the result:** `results/evidence/phase5.md` (board result).
Only then may the seen values be labelled MEASURED ON THE BOARD.
