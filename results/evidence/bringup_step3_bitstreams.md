# Board bring-up step 3: which bitstream to program first

Date: 2026-11-30. Investigation only: nothing was programmed, rebuilt or simulated, and COM15 was not opened.
Labels: **[M]** = measured (I checked a file or ran a command, cited). **[E]** = expected or read from source
(not yet seen on hardware). **[U]** = unconfirmed.

## Verdict
- **Both bitstreams are current.** No file that feeds either one has changed in a way that alters it.
  No rebuild is needed.
- **Program `board/out/basys3_demo.bit` (Stage A/B) first**, as planned. Then `board/out/stagec/basys3_stagec.bit`.
- One gap remains in the Stage A/B evidence (see 1a). The board itself closes it: if all 20 stored images
  show their own class number with LD13 lit, the ROMs are the committed ones.

---

## 1. What each .bit is

| | `board/out/basys3_demo.bit` | `board/out/stagec/basys3_stagec.bit` |
|---|---|---|
| Header design name [M] | `basys3_top` | `basys3_stagec` |
| Header part [M] | `7a35tcpg236` | `7a35tcpg236` |
| Header date/time [M] | `2026/10/31 17:58:26` | `2026/11/27 00:50:13` |
| Header tool [M] | `Version=2026.1`, `COMPRESS=TRUE` | `Version=2026.1`, `COMPRESS=TRUE` |
| SHA-256 [M] | `dcfbe5bb…9305f5` | `f1226a06…b330cd` |
| Build log [M] | `board/build_board.log` (session 17:53:55, `BOARD_BUILD: LUT=1885 FF=2690 DSP=16 BRAM=36 WNS=2.172 WHS=0.030`, line 1443; bitstream written, line 1472) | `board/out/stagec/build.log` (session 00:47:27, `BOARDC_BUILD: LUT=2235 FF=1939 DSP=18 BRAM=39 latches=0 WNS=1.314 WHS=0.036`, line 1587; bitgen OK, line 1610) |
| Reports | `board/out/util.rpt`, `timing.rpt` are **byte-identical** (CR stripped) to `results/evidence/board_ab_util.rpt`, `board_ab_timing.rpt` [M, diff] | `board/out/stagec/util.rpt`, `timing.rpt` differ from `results/evidence/stagec_step6_*.rpt` **only in the `Date` line** (00:50 vs 00:21) [M, diff] |
| Util (Slice LUTs / BRAM tiles / DSPs) [M] | 1501 / 30 / 16 (`board_ab_util.rpt:35,106,121`) | 1797 / 30.5 / 18 (`board/out/stagec/util.rpt:35,106,121`) |
| WNS / WHS at 100 MHz [M] | +2.172 / +0.030 ns (`board_ab_timing.rpt:141`) | +1.314 / +0.036 ns (`board/out/stagec/timing.rpt:141`) |
| Matching commit | **97435b7** (2026-10-31 18:01:44) | **fd5baac** content (stagec_top MODE param); board top = **32057cc** |

(The BUILD-line LUT/BRAM figures count primitives. Per CLAUDE.md, the Slice LUTs / Block RAM Tile rows are the utilization numbers.)

### 1a. Stage A/B bitstream ↔ commit 97435b7
- The build ran from 17:53:55 to 17:58:35 (`board/build_board.log` mtime). Commit 97435b7 came 3 min later. Its message
  says "board: 3 passes, 20 stored images, UART reply 169 B, 100 MHz WNS +2.172 ns", which matches the log's WNS=2.172 [M].
- The RTL read by that build (`build_board.log:37-50`): rtl_nn/{accel24_top, accel_ctrl, accel_top, pe_array,
  simple_dp_bram, sparse_mac, stream_rd_24, stream_rd_ctrl}.v + board/rtl/{basys3_top, bin2bcd_seq, seg7_mux,
  uart_rx, uart_tx}.v. Every one has mtime ≤ 2026-10-31 16:00:44, which is before the build. Every one is unchanged in git from 97435b7 to HEAD [M].
- `$readmem` in the build log reads from `basys3_top.v:81-88` (`build_board.log:67-74`). These line numbers match the committed file [M].
- No `basys3_demo.dcp` exists in `board/out/`. That fits: `write_checkpoint` was only added by d81eb3c (18:45), after this build [M].
- **Gap [U]:** the ROM bytes *at build time* cannot be proven from files. The `.mem` files were rewritten on 2026-11-16
  (mtime) and no `.dcp` exists to read the BRAM INIT back. The current ROMs are byte-identical to 97435b7 (section 2). The Stage A
  check in section 4 closes this gap on hardware.

### 1b. Stage C bitstream ↔ commits 32057cc / fd5baac
- `board/out/stagec/` holds three builds of the same design: `build_18448.backup.log` (00:05), `build_37784.backup.log`
  (00:13; byte-identical to `results/evidence/stagec_step6_build.log` [M, cmp]) and `build.log` (00:47, **this .bit**).
  All three give the same BOARDC_BUILD line [M].
- The 00:47 build elaborated `stagec_top` at `stagec_top.v:15` with `$readmem` at lines 50-55. The step-6 build has 12 and 46-51 [M, log diff].
  Lines 15 and 50-55 are the fd5baac version (MODE parameter added) [M, `git show fd5baac:rtl_nn/stagec_top.v`].
  `rtl_nn/stagec_top.v` mtime is 2026-11-27 00:39:47, before the build, and it is unchanged since then (git clean) [M].
- So this .bit is the **"default MODE=0 unchanged" rebuild** recorded in `results/evidence/stagec_step6p_default_unchanged.log`.
  That log shows only the date line differs, the BOARDC_BUILD line is identical, and both builds have 28 warnings [M].

---

## 2. Is basys3_demo.bit current? (since 97435b7)

Commits after 97435b7 that touch board/rtl, board/mem, board/basys3.xdc, board/build_board.tcl or rtl_nn [M, `git log 97435b7^..HEAD -- …`]:

| Commit | Files | Affects Stage A/B .bit? |
|---|---|---|
| d81eb3c | `board/build_board.tcl`: +`write_checkpoint` line | **No.** It only writes a .dcp. Synthesis and implementation commands are unchanged [M, `git show`] |
| 409d539 | `board/mem/sc_*.mem`, `sc_info.txt` (new) | **No.** No `$readmem` in `basys3_top.v` (lines 81-88) reads an `sc_*` file. `read_mem [glob …]` would pull them in, but nothing uses them [E, source] |
| 3b3b1a5, 8d57414, 1792d7b, 8c84c94 | new `rtl_nn/requant_pool.v`, `patch_gen.v`, `conv_runner.v`, `fc_runner.v`, `stagec_top.v` | **No.** These are new modules that `basys3_top` does not instantiate. Its only sub-modules are `accel_top`, `accel24_top`, `uart_rx`, `uart_tx`, `bin2bcd_seq`, `seg7_mux` (`basys3_top.v:162,178,247,300,356,364`) [M]. `glob rtl_nn/*.v` reads them, but `synth_design -top basys3_top` does not use them [E] |
| 32057cc | new `board/rtl/basys3_stagec.v` | **No** (separate top, not instantiated) |
| fd5baac | `rtl_nn/stagec_top.v` (MODE param) | **No** (not in the basys3_top hierarchy) |

- `git diff --quiet 97435b7 HEAD` over every file the build used (13 RTL files + `basys3.xdc`) shows no change [M].
  `basys3.xdc` was last changed in d2c5e56, before the build [M].
- Worktree: `git diff HEAD -- board rtl_nn` shows no change [M].
- **ROMs, byte-for-byte vs `git show 97435b7:<path>`** [M, `cmp`]:

| File | Result | Size |
|---|---|---|
| actd.mem | IDENTICAL | 49152 B |
| acts.mem | IDENTICAL | 49152 B |
| biasd.mem | IDENTICAL | 288 B |
| biass.mem | IDENTICAL | 288 B |
| board_info.txt | IDENTICAL | 203 B |
| expect.mem | IDENTICAL | 140 B |
| idx24.mem | IDENTICAL | 3000 B |
| labels.mem | IDENTICAL | 96 B |
| scores.mem | IDENTICAL | 7200 B |
| w24.mem | IDENTICAL | 10200 B |
| wd.mem | IDENTICAL | 20400 B |

- The latest RTL sim of this design passed with the current tree: `build/regress/board_demo/regress.log:118`
  `BOARD_RESULT: images=20 errs=0 dense_cycles=1227 s24_cycles=630` and `board_uart/regress.log:121`
  `UART_RESULT: frames=20 errs=0`. The regression also shows 38/38 passed: `results/evidence/regress_after_stagec_step6p.log:29-30,42` [M, xsim run of 2026-11-27 00:45].

**Result: current [M]. Only one point is unconfirmed: the ROM bytes at build time (1a).**

## 3. Is basys3_stagec.bit current? (32057cc and after)

| Commit | Files | Affects Stage C .bit? |
|---|---|---|
| f68b6b9, 4de4e5a | none of the inputs (no hits in the path filter) | No |
| fd5baac | `rtl_nn/stagec_top.v`: MODE parameter (default 0) | **Already in this .bit** (1b). With MODE=0 the logic is unchanged: `ph` stays 0→1→2 and `done` waits for `d_fin && s_fin` [E, diff]. The util report is identical to step 6 [M] |
| later commits (b2972cd … b0ab08c) | scripts/, dashboard/ only | No |

- `git diff --quiet 32057cc HEAD -- board/rtl/basys3_stagec.v board/basys3.xdc board/build_board_stagec.tcl` shows no change [M].
- All 20 files in `board/mem/` are byte-identical to `git show 32057cc:<path>`, including `sc_pix.mem` and all `sc_*` [M, `cmp`].
- The RTL sim after the MODE change passed: `build/regress/board_stagec/regress.log:123` `BOARDC_RESULT: images=20 errs=0
  dense_cycles=68973 s24_cycles=61376` and `board_stagec_uart/regress.log:127` `UARTC_RESULT: frames=20 runs=21 errs=0` [M].

**Result: current [M].**

No rebuild is needed. If you want one anyway (e.g. to get a `.dcp` for Stage A/B), these are the commands, run from the project root:
```powershell
vivado -mode batch -nojournal -log board/build_board.log -source board/build_board.tcl
vivado -mode batch -nojournal -log board/out/stagec/build.log -source board/build_board_stagec.tcl
```

---

## 4. Stage A/B: what the board should do (`basys3_demo.bit`)

The source is `board/rtl/basys3_top.v`. Lines are cited. Everything here is **[E]** until it is seen on the board.

**Power-up.** A 15-cycle power-on reset (l.57-58) is followed by a weight load of DROWS = 3×400 = 1200 cycles (l.138, ~12 µs).
The display shows `----` until the first run (l.361). LD11 is off.

**Inputs** (pins: `board/basys3.xdc`)
| Control | Function | Source |
|---|---|---|
| SW4..0 | stored image 0..19. Values ≥ 20 clamp to 19 | l.130 |
| BTNC | run the selected stored image on both cores (debounced ~10.5 ms, rising edge) | l.30, 65-69, 139-140 |
| BTNU | reset (held + debounced). Reloads the weights and returns to `----` | l.68 |
| SW15 | display core: 0 = dense, 1 = 2:4 (decimal point lit when a result is valid) | l.351-354, 365 |
| SW14 | display: 0 = class, 1 = clock cycles of the shown core | l.352, 361-363 |
| SW13..5 | unused | — |

**7-segment** (`seg7_mux.v:2-3`: `digits[15:12]` = leftmost)
- SW14=0: the class 0..19 on the **two left digits** (tens blank for 0..9). The right two digits are blank. With SW15=1 the
  decimal point after the 2nd digit from the left is lit (dp_mask 0100).
- SW14=1: the cycle count as 4 decimal digits. With SW15=1 the rightmost decimal point is lit (0001).
- Expected cycles for every stored image: **dense 1227, 2:4 630**. These come from the xsim run, not the board:
  `build/regress/board_demo/regress.log:98-117` [M in sim]. They are counted from the first `go` to the last `done` (l.186).

**LEDs** (l.367-375)
| LED | Meaning |
|---|---|
| LD4..0 | selected image (= SW4..0 after the clamp) |
| LD8..5 | always off |
| LD9 | result came from the PC (UART) |
| LD10 | UART frame being received |
| LD11 | result valid |
| LD12 | busy (sequencer not idle; on for ~12 µs after reset and during a run, so too short to see) |
| LD13 | the shown core's prediction equals the label (stored images only) |
| LD14 | dense and 2:4 predictions agree |
| LD15 | = SW15 |

**Expected per stored image.** `board/mem/expect.mem` holds one line per image, `{label, pred_dense, pred_2:4}` in hex
(byte order from `tb_board.v`'s `{lab, ed, es} = expl[k]`). Lines 1-20 are `000000`, `010101`, … `131313` [M, file].
So **image k → class k on both cores, for k = 0..19**, with LD13 and LD14 on. The xsim run agrees for all 20 images
(`regress.log:98-117`, all `agree 1`) [M in sim].
Class names (`board/mem/board_info.txt`): 0-9 digits, 10 house, 11 sun, 12 fish, 13 car, 14 star, 15 clock,
16 tree, 17 apple, 18 flower, 19 smiley face [M, file].
→ **Hardware check (closes gap 1a):** step SW4..0 through 0..19 and press BTNC each time. The display should show k,
LD13, LD14 and LD11 should be lit, and SW14=1 should show 1227 (SW15=0) and 630 (SW15=1).

**UART (Stage B)**: 115200 baud, 8N1 (`CLKS_PER_BIT=868` @ 100 MHz, l.32; header l.18). The checksum is the sum mod 256 of
the bytes after the marker, not counting the checksum byte (l.18, 339).
| Direction | Frame |
|---|---|
| PC→board ping | `A5 00` |
| board→PC ping | `5A 00 47 4B 03 14 <chk>`: 'G','K', version 03, NCLS=20 (l.21, 322-323). The checksum I worked out by hand from l.339 is `00+47+4B+03+14 = A9`, so the full reply is **`5A 00 47 4B 03 14 A9`** [E, not run] |
| PC→board classify | `A5 01 <400 B dense FC inputs> <400 B 2:4 FC inputs> <chk>`, values 0..127 (l.20) |
| board→PC result | `5A <status> <pred_d> <pred_s> <cyc_d:2> <cyc_s:2> <20×score_d:4> <20×score_s:4> <chk>`: 169 B, big-endian, scores signed. Status 00 = ok, 01 = bad checksum (rest 0) (l.22-24) |
| timeout | a frame that stops for > ~84 ms is dropped (l.33, 261-263) |

The Stage C ping replies with version **04** instead of 03 (`basys3_stagec.v:11`). So the 5th reply byte tells you which
bitstream is loaded [E, source]. Stage C classify uses `A5 02 <784 pixels>` and replies with 171 B; `A5 01` gets status 02 (l.9-14).

**pyserial ping script: none exists [M].** `grep` for `import serial` / `serial.Serial` in `python/` and `scripts/` finds nothing.
pyserial is only listed in `python/requirements.txt`. The only ping implementation is the dashboard's Web Serial code:
`dashboard/js/board.js:50-55` (sends `A5 00`, expects 7 bytes, checks `'G' 'K'`) and `:61-62` (FTDI VID 0x0403, 115200 8N1).
A minimal pyserial check, **written by me and never run** [E]:
```powershell
& D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe -c "import serial; s=serial.Serial('COM15',115200,timeout=1); s.reset_input_buffer(); s.write(bytes([0xA5,0x00])); print(s.read(7).hex(' '))"
```
Expected output: `5a 00 47 4b 03 14 a9` for Stage A/B, or `5a 00 47 4b 04 14 ..` for Stage C.

**Other notes**
- JTAG programming is volatile. After a power cycle, the old design in flash loads again (per the context: the
  device currently holds an old design from flash) [E].
- JTAG and the USB-UART share the PROG micro-USB (CLAUDE.md §3). I have not checked whether the Hardware Manager and COM15
  can be used at the same time [U].

---

## Measured on hardware 2026-11-30 (Stage A/B, `basys3_demo.bit`)
These results were **reported by the user**. I did not observe them and have no log file for them.
- The bitstream programmed OK.
- **20/20** stored images were correct on both cores, with LD13 and LD14 lit.
- 7-seg cycle counts were **dense 1227 / 2:4 630**. This equals the xsim values (`build/regress/board_demo/regress.log:98-117`).
- pyserial ping `A5 00` returned **`5a 00 47 4b 03 14 a9`**. This equals the reply worked out by hand in section 4.
- The dashboard connected over Web Serial with the note "design version 3, 20 classes". A live drawing of "3" was read as 3 by both
  cores, and all 40 scores were bit-exact with the page model.
- So the open point in 1a is closed: the ROMs in `basys3_demo.bit` behave like the committed ROMs on all 20 stored images
  (user-reported).
