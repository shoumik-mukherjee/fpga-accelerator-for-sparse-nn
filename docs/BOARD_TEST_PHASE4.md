# Board test: Phase 4 bitstream on the Basys 3

Planned for Monday 2026-12-28. State when this page was written: **the Phase 4 bitstream has never run on the board.**
So no Phase 4 value below is a board result. Labels are those of `CLAUDE.md` section 5.

Short source names: `RTL` = `board/rtl/basys3_stagec.v`, `TB` = `board/tb/tb_board_stagec.v`, `FRAME` = `scripts/board_frame.py`.
Log and `.md` names without a folder are in `results/evidence/`.

## 1. Purpose and state

Check that the Phase 4 design (activation loading overlapped with compute, same weights, same UART protocol v4) gives
the same answers as Phase 3 on the real board, in 43899 / 36302 cycles (dense / 2:4; SIMULATION,
`phase4_step1_board_stagec.log:123`).

| Item | Value |
|---|---|
| Bitstream | `board/out/phase4/basys3_phase4.bit` (git-ignored, exists only on this laptop) |
| SHA-256 | `827ec6874a8f752b492b689ce9792fbf85afedbc34af0cb434678f882e0c25fa` (`phase4_stagec_board.md:5`) |

If the file is missing, rebuild it. This only builds; it does not touch the board:
```powershell
cd D:\Shoumik\wt-phase4
New-Item -ItemType Directory -Force board\out\phase4 | Out-Null
D:\vivado\2026.1\Vivado\bin\vivado.bat -mode batch -nojournal -log board/out/phase4/build.log -source board/build_board_phase4.tcl
```
Expect a rebuilt file to have a different hash, because a `.bit` file stores its build date. After a rebuild, the hash
check in section 2 therefore prints `False`. Before programming, do all of this:
```powershell
(Get-FileHash board\out\phase4\basys3_phase4.bit -Algorithm SHA256).Hash
(Get-Item board\out\phase4\basys3_phase4.bit).LastWriteTime
Select-String -Path board\out\phase4\build.log -Pattern "^BOARDC_BUILD:"
Select-String -Path board\out\phase4\timing.rpt -Pattern "All user specified timing constraints are met"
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
cd D:\Shoumik\wt-phase4
$py = "D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"
git branch --show-current
(Get-FileHash board\out\phase4\basys3_phase4.bit -Algorithm SHA256).Hash -eq "827ec6874a8f752b492b689ce9792fbf85afedbc34af0cb434678f882e0c25fa"
```
Expected: `el-phase4`, then `True`. `False` is accepted only for a file you rebuilt and checked as in section 1, and its
hash must equal the one you wrote down. Any other `False` means **STOP**: this is not the recorded bitstream, do not program it.

## 3. Commands

### 3a. Program and ping
```powershell
& $py scripts/board_up.py --bit board/out/phase4/basys3_phase4.bit --expect-version 4
```
- `--expect-version 4` is needed. The script knows only file names with `stagec` in them and `basys3_demo.bit`;
  without the option it stops with "unknown bitstream" before it touches the board (`scripts/board_up.py:80-82`).
- Note the port in the line `serial port: COMn (auto-detected, USB VID 0403)`.
- The ping text says `Stage C (basys3_stagec.bit)`. That is normal: Phase 3 and Phase 4 both answer version 04, so
  **the ping cannot tell them apart**. The line `PROGRAM_OK: ... basys3_phase4.bit` and the cycle counts can.
- Programming is over JTAG into SRAM: it is lost at power-off. The flash is not touched.

### 3b. Stand-alone test (no PC traffic)
Do this **before** 3c. For each image 0 to 19: set SW4..SW0 to the image number in binary, press BTNC, then look at
both models (SW15 down = dense, up = 2:4) with SW14 down (class) and up (microseconds).
The display and LD13 / LD14 belong to the last run, so press BTNC after every change of SW4..SW0.

### 3c. UART frames, with a log
`board_frame.py` does **not** find the port by itself (its default is COM15, `FRAME:117`). Use the port from 3a:
```powershell
$port = "COM12"      # change this to the port printed in 3a
& $py -u scripts/board_frame.py --port $port | Tee-Object -Variable lines
$code = $LASTEXITCODE
$lines + "exit $code" | Out-File -Encoding utf8 results\evidence\phase4_board_frame.log
"exit $code"
```
This shows the output live and saves it as UTF-8 (plain `>` or `Tee-Object -FilePath` would write UTF-16 in Windows
PowerShell 5.1). It overwrites an older log, so rename a failed log before running again.
Python error traces appear only on the screen, not in the log; copy them by hand.

### 3d. Back to Phase 3 (after the test)
```powershell
cd D:\Shoumik\wt-phase3
& $py scripts/board_up.py                        # board/out/stagec/basys3_stagec.bit, which exists in wt-phase3
& $py scripts/board_frame.py --port $port        # optional check
```
Use the `board_frame.py` in **wt-phase3** for that bitstream: it expects 68973 / 61376 cycles. The one in wt-phase4
expects 43899 / 36302 and would report every image as FAIL.

## 4. Expected results

### Ping and stand-alone
| What | Expected | Label | Source |
|---|---|---|---|
| Display after programming | `----` | DESIGN | `RTL:236` |
| LEDs after programming, before a run | LD4..LD0 = SW4..SW0, LD15 = SW15, all others off | DESIGN | `RTL:241-249` |
| Ping reply | `5a 00 47 4b 04 14 aa` | DESIGN | `RTL:197-200` (last byte = sum, `RTL:218`) |
| Class, image k | k on both models, all 20 images | SIMULATION | `phase4_step1_board_stagec.log:103-123` |
| Where the class is shown | two left digits: image 5 = blank, `5`, blank, blank; image 13 = `13`, blank, blank | DESIGN | `RTL:238` |
| LD13 and LD14 after each stored-image run | both lit, for both positions of SW15 | SIMULATION | checked at `TB:79-84`, errs=0 at `phase4_step1_board_stagec.log:123` |
| Decimal point | 2:4 only: after the 2nd digit (class) or the last digit (time) | DESIGN | `RTL:240` |

### Time on the display (SW14 up)
Shown value = cycles / 100, rounded down, in microseconds (`RTL:112-116`). The leading zero is shown (`RTL:237`: no blanking).

| Model | Phase 4 display | Label | Formula and source | Phase 3 display | Label | Source |
|---|---|---|---|---|---|---|
| Dense (SW15 down) | `0438` | COMPUTED | floor(43899 / 100), `phase4_step1_board_stagec.log:123` | `0689` | MEASURED ON THE BOARD | reported by the user, `bringup_step16_stagec_hw.md:22` |
| 2:4 (SW15 up) | `0363` | COMPUTED | floor(36302 / 100), same line | `0613` | MEASURED ON THE BOARD | same line |

The testbench reads these digits from the display pins and compares them with cycles / 100 (`TB:50-52`; errs=0).

**If you see `0689` / `0613`, the old Phase 3 bitstream is still loaded.** Repeat 3a and check the file name in `PROGRAM_OK`.

### Worked example: image 13, 2:4 model, class view
Switches: SW3, SW2, SW0 and SW15 up, all others down (13 = binary 01101). Press BTNC.
Display: `13.` then two blank digits. With SW14 up: `0363.`. All LEDs (label: DESIGN; class 13 correct on both models
comes from `phase4_step1_board_stagec.log:116`):

| LED | State | Meaning | Source |
|---|---|---|---|
| LD0 | on | image bit 0 | `RTL:241` |
| LD1 | off | image bit 1 | `RTL:241` |
| LD2 | on | image bit 2 | `RTL:241` |
| LD3 | on | image bit 3 | `RTL:241` |
| LD4 | off | image bit 4 | `RTL:241` |
| LD5, LD6, LD7, LD8 | off | never used | `RTL:242` |
| LD9 | off | result did not come from the PC | `RTL:243` |
| LD10 | off | no UART frame arriving | `RTL:244` |
| LD11 | on | result valid | `RTL:245` |
| LD12 | off | not busy | `RTL:246` |
| LD13 | on | shown class = stored label | `RTL:247` |
| LD14 | on | both models agree | `RTL:248` |
| LD15 | on | follows SW15 (2:4 shown) | `RTL:249` |

### UART frames (`board_frame.py`)
| What | Phase 4 expected | Label | Source |
|---|---|---|---|
| Images | 20/20 lines `OK`, label = both predictions | SIMULATION | `phase4_step1_board_stagec_uart.log:104-123` |
| Scores | 800/800 match: 20 lines `40 scores match`, `score_errs=0` | SIMULATION | errs=0 at `phase4_step1_board_stagec_uart.log:127` (20 images x 40 scores) |
| Cycles | `cyc 43899/36302` on every line | SIMULATION | `phase4_step1_board_stagec_uart.log:104-123` |
| Bad checksum frame: rejected | status 01, byte 2 (dense class) = 0, no new CNN run | SIMULATION | `phase4_step1_board_stagec_uart.log:124`, checked at `board/tb/tb_board_stagec_uart.v:118-122` |
| Bad checksum frame: script line | `neg   OK`, payload all zero, 0 extra bytes (the simulation does not check these two) | DESIGN | `FRAME:189-196` |
| Next good frame (image 13) | `follow OK`, pred 13/13, cyc 43899/36302 | DESIGN | `FRAME:197-211`, `FRAME:30-31` |
| Last line of the script | `images=20 score_errs=0 pred_errs=0 cyc_errs=0 neg_errs=0` | DESIGN | `FRAME:213-214` |
| Exit code | 0 | DESIGN | `FRAME:215` |
| LEDs afterwards | LD9, LD11, LD14 on; **LD13 off by design** (a PC frame has no stored label) | DESIGN | `RTL:243-248`, `led_map.md:34-36` |

For comparison, Phase 3 (MEASURED ON THE BOARD, `bringup_step18_uart_frames_rerun.log:4-26`): 20/20 images,
`score_errs=0`, 68973 / 61376 cycles, bad checksum rejected.

## 5. Pass / fail checklist

Date: ____________  Tester: ____________  Port: COM____  Bitstream hash checked: [ ]

| Step | Expected | Seen | Pass / fail |
|---|---|---|---|
| 1. Hash check | `True`; or "rebuilt": hash = the one written down, timing met (section 1). Any other `False`: STOP | | [ ] pass [ ] rebuilt, pass [ ] fail |
| 2. Programming (3a) | `PROGRAM_OK: End of startup status: HIGH (..., basys3_phase4.bit)` | | [ ] pass [ ] fail |
| 3. Ping (3a) | `5a 00 47 4b 04 14 aa` and `BOARD READY (version 04, 20 classes)` | | [ ] pass [ ] fail |
| 4. Display before the first run | `----` | | [ ] pass [ ] fail |
| 5. LEDs before the first run | LD9..LD14 off, LD4..LD0 and LD15 follow the switches | | [ ] pass [ ] fail |
| 6. Images 0-19, dense | class k, LD13 + LD14 lit, 20 of 20 | | [ ] pass [ ] fail |
| 7. Images 0-19, 2:4 | class k with decimal point, LD13 + LD14 lit, 20 of 20 | | [ ] pass [ ] fail |
| 8. Time, dense | `0438` | | [ ] pass [ ] fail |
| 9. Time, 2:4 | `0363` with the last decimal point | | [ ] pass [ ] fail |
| 10. Image 13 example | all 16 LEDs as in section 4 | | [ ] pass [ ] fail |
| 11. UART images | 20/20 `OK` | | [ ] pass [ ] fail |
| 12. UART scores | 800/800, `score_errs=0` | | [ ] pass [ ] fail |
| 13. UART cycles | exactly 43899 / 36302 on every line, `cyc_errs=0` | | [ ] pass [ ] fail |
| 14. Bad checksum + next frame | `neg   OK` and `follow OK`, `neg_errs=0` | | [ ] pass [ ] fail |
| 15. Exit code | `exit 0` | | [ ] pass [ ] fail |
| 16. LEDs after UART | LD9, LD11, LD14 on, LD13 off | | [ ] pass [ ] fail |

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
| `0689` / `0613`, or cycles 68973 / 61376 | old bitstream loaded: repeat 3a |
| Got 43899 / 36302 but the script expects 68973 / 61376 | wrong script: run it from `D:\Shoumik\wt-phase4` |
| Any other cycle count | real FAIL: check the bitstream hash, keep the log, do not change the expected value |
| Scores or classes differ | real FAIL: check the hash, repeat 3a once, keep both logs |
| LD13 off after a stored-image run | is LD9 lit? Then the last result came from the PC: press BTNC. If LD9 is off, real FAIL |
| `STOP: transport failure` | USB cable; close other programs on the port; run again |

**Record:** the date, `results/evidence/phase4_board_frame.log`, the screen text of 3a, the filled table of section 5, and
photos of image 13 with SW15 up (class view, and `0363.` with SW14 up) and of `0438` with SW15 down.

**Update afterwards, only after the user confirms the result:** `results/evidence/phase4_stagec_board.md` (board result),
`results/evidence/phase4_overnight.md` (it says nothing ran on the board), then `CLAUDE.md` and `README.md` (status).
Only then may the seen values be labelled MEASURED ON THE BOARD.
