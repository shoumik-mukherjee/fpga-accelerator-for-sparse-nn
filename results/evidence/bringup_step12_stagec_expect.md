# Board bring-up step 12: what to expect from `basys3_stagec.bit`

Date: 2026-11-30. Investigation only: nothing was programmed, rebuilt or simulated, and COM15 was not touched.
Labels: **[M]** = measured (file:line or command output). **[E]** = expected (read from RTL source, not seen on hardware).
**[U]** = unconfirmed. Sources: `board/rtl/basys3_stagec.v` (lines "l.N") and the modules it instantiates (`stagec_top`,
`uart_rx`, `uart_tx`, `bin2bcd_seq`, `seg7_mux`, l.73,125,176,232,239). Section 3 of `bringup_step3_bitstreams.md` confirms this
bitstream is current.

## Summary
- **Stand-alone:** the board is used like Stage A/B, but the display shows **microseconds** (whole µs, rounded down),
  not cycles. Expected values: **dense 0689, 2:4 0613** for every stored image, and **image k → class k** on both models.
- **Ping:** the reply should be **`5A 00 47 4B 04 14 AA`**. It was not tested on hardware, but the xsim UART testbench checks it.
- **Current dashboard (protocol v3):** it **fails safely**. It connects (shows "design version 4"), but every board read
  is rejected as a transfer error, and the page then shows its own simulation answer labelled "Simulation". It cannot
  corrupt the board or run a wrong inference. It also tests nothing about Stage C, so there is no reason to connect it
  for this bring-up. Use the switches and pyserial instead.

---

## 1. Switches, buttons, display, LEDs

| Control | Function | Source |
|---|---|---|
| SW4..0 | stored image 0..19 (pixels from `board/mem/sc_pix.mem`, image k at k·784). Values ≥ 20 clamp to 19 | l.3, 88-89, 105 |
| BTNC | run the selected image through the whole CNN, both models (debounced ~10.5 ms, rising edge) | l.40-52, 104-105 |
| BTNU | reset. The weights reload, then the display returns to `----` | l.51 |
| SW15 | display model: 0 = dense, 1 = 2:4 | l.227-230 |
| SW14 | display: 0 = class, 1 = **microseconds** | l.228, 236-238 |
| SW13..5 | unused | — |

**Power-up / idle [E].** After reset, the sequencer waits in M_INIT for `stagec_top.init_done` (l.103) while the weights load
into the cores. The TB comment gives 1362 rows (`tb_board_stagec.v:61`), about 14 µs at 100 MHz [E]. During this time LD12 is
lit (too briefly to see). Until the first run completes, the display shows **`----`** (l.236) and LD11 is off. The xsim TB
checks the `----` (`tb_board_stagec.v:63`, passed in the run below).

**7-segment** (`seg7_mux.v:2-3`: `digits[15:12]` = leftmost)
- SW14=0: the class 0..19 on the **two left digits** (tens blank for 0..9). The right two digits are blank (l.238).
- SW14=1: **µs per inference**, 4 digits, = cycles / 100 by repeated subtraction, **rounded down** (l.87, 111-115).
- Decimal point is lit only when SW15=1 and a result is valid: in class mode after the 2nd digit from the left (mask 0100),
  in µs mode on the rightmost digit (mask 0001) (l.240).
- The display holds the last result until the next run or reset.

**LEDs** (l.241-249). These are the same assignments as Stage A/B.
| LED | Meaning |
|---|---|
| LD4..0 | selected image (= SW4..0 after the clamp) |
| LD8..5 | always off |
| LD9 | the last result came from a UART pixel frame |
| LD10 | UART frame being received |
| LD11 | result valid |
| LD12 | busy (not idle). On for about 0.7 ms per run, so it barely flickers [E, from the cycle counts below] |
| LD13 | the shown model's prediction equals the label (stored images only) |
| LD14 | dense and 2:4 predictions agree |
| LD15 | = SW15 |

**Expected per stored image**
- Labels: `board/mem/labels.mem` = 00..13 hex, so image k has label k [M, file]. The TB reads its expected predictions from
  `board/mem/expect.mem`, whose lines `{label, pred_dense, pred_2:4}` are `000000` … `131313` (`tb_board_stagec.v:58`).
  So **image k → class k on both models**, with LD13, LD14 and LD11 lit.
- xsim of this design: all 20 images gave dense pred = 2:4 pred = label, with `agree 1`
  (`results/evidence/stagec_step6_sim.log:97-116`). Result: `BOARDC_RESULT: images=20 errs=0`
  (`stagec_step6_sim.log:117`) [M, in sim]. After the MODE change, the rerun is identical:
  `build/regress/board_stagec/regress.log:123` [M, in sim].
- Class names (`board/mem/board_info.txt`): 0-9 digits, 10 house, 11 sun, 12 fish, 13 car, 14 star, 15 clock, 16 tree,
  17 apple, 18 flower, 19 smiley face [M, file].

**Expected 7-seg timing (SW14=1)**
| Model (SW15) | Cycles per inference (xsim) | Display | Decimal point |
|---|---|---|---|
| dense (0) | **68973** (`stagec_step6_sim.log:97-117`) | **`0689`** | off |
| 2:4 (1) | **61376** (`stagec_step6_sim.log:97-117`) | **`0613`** | rightmost lit |

- The cycle counts are the same for all 20 images [M, sim].
- 689 and 613 are integer division of those counts by 100 (l.113-114).
- The TB checks the shown µs against `cyc/100` for every image and both models (`tb_board_stagec.v:52, 82, 85`), and the run
  passed with errs=0. So 689 / 613 are **sim-checked** [M, sim]. They match your notes.
- The leading zero is **shown**. `bin2bcd_seq.v` outputs plain BCD digits with no blanking, and `basys3_stagec.v:237` passes
  `{th,h,t,o}` straight to the display, where code 0 = '0' (`seg7_mux.v:24`). So the display reads **`0689` / `0613`** [E, source].
  (By the same logic, Stage A/B showed `0630` for the 2:4 core.)

---

## 2. UART

Settings: 115200 baud, 8N1 (`CLKS_PER_BIT=868`, l.21). The checksum is the sum mod 256 of the bytes after the marker, not counting
the checksum byte (l.7, 218). A frame that stops for > ~84 ms is dropped (l.22, 139).

| PC → board | Board → PC | Source |
|---|---|---|
| `A5 00` ping | `5A 00 47 4B 04 14 <chk>` | l.190, 199-200 |
| `A5 02 <784 px 0..255, row-major 28×28> <chk>` | result `5A 00 <pred_d> <pred_s> <cyc_d:3> <cyc_s:3> <20×score_d:4> <20×score_s:4> <chk>`: **171 B**, big-endian, scores signed | l.9-13, 203-213 |
| `A5 02 …` with wrong chk | `5A 01 <168×00> <chk>` (171 B), no run | l.159, 188, 201 |
| `A5 01 <800 B> <chk>` (Stage B frame) | `5A 02 <168×00> <chk>` (171 B), **no run**. The pixel buffer is not written (l.153 writes only when `pcmd=0`) | l.10, 148, 157, 202 |

**Ping reply, worked out from the RTL [E, untested on hardware]:** `00+47+4B+04+14 = AA` →
**`5A 00 47 4B 04 14 AA`**. The xsim UART TB checks the ping's bytes 1-5 (`tb_board_stagec_uart.v:94-96`) and the reply checksum
(`:62`). It printed `ping OK: board id GK v4, 20 classes` (`stagec_step6_sim.log:217`) with `UARTC_RESULT: … errs=0`
(`:241`) [M, in sim]. A pyserial check (the same one-liner that worked for Stage A/B) should therefore print `5a 00 47 4b 04 14 aa`.

### Will the CURRENT dashboard (protocol v3) work against this bitstream?
**It will not work, but it fails safely. It will not misbehave.** Reasoning from source [E]; the board side is also checked in sim [M]:
1. **Connect:** `board.js:50-55` checks only `'G' 'K'` (bytes 2-3), not the version byte. `demo.js:128` checks only the class count
   (20 = 20). So it **connects and says "design version 4, 20 classes"**. That is the only misleading part: it looks
   like a working link.
2. **Classify:** the page sends `A5 01 <800 B> <chk>` (`board.js:86-90`). The board consumes exactly those 803 bytes and replies
   with status 02 (171 B, all zeros after the status, chk = `02`). It does **not** run. This is verified in xsim: "Stage B frame answered
   unsupported OK", with the run counter unchanged (`tb_board_stagec_uart.v:124-128`, `stagec_step6_sim.log:239`) [M, in sim].
3. **Page side:** `expect(169)` (`board.js:94-95`) takes the first 169 bytes. Its checksum over bytes 1..167 is `02`, but byte 168 is `00`.
   So it rejects with "checksum". `demo.js:153-156` catches this, shows **"The board reported a transfer error, so this answer
   comes from the simulation."** in red, and shows the browser's own result labelled **"Simulation: …"** (`demo.js:181-183`).
   The 2 leftover reply bytes are discarded because the next classify clears `rx` first (`board.js:91`).
4. No status-02 reply could be mistaken for a board answer. With status 02 the checksum never matches a 169-byte read, and
   `board.js:97` would reject status ≠ 0 anyway.

**Recommendation:** do not use the current dashboard with this bitstream. It can't do harm, but every read falls back to
the browser simulation, so it tells you nothing about Stage C. A pixel-frame (`A5 02`, 171-byte reply) dashboard is still
future work (CLAUDE.md: "defer dashboard frame", commit 9fb4a51). For this bring-up use the switches, the pyserial ping, and
(if wanted) a pyserial `A5 02` frame built from `sc_pix.mem`. No script for that exists yet [M, grep in step 3].

---

## 3. Hardware checklist for Stage C (all [E] until done)
1. Program `board/out/stagec/basys3_stagec.bit`. After DONE, the display shows `----` and LD11 is off.
2. For k = 0..19: set SW4..0 = k and press BTNC.
   - SW14=0: the display shows k; LD11, LD13 and LD14 are lit. With SW15=1, LD13 is still lit.
   - SW14=1: the display shows 0689 (SW15=0) or 0613 (SW15=1, rightmost decimal point lit).
3. Ping with pyserial: expect `5a 00 47 4b 04 14 aa`.
4. The board does not keep this design after a power cycle (JTAG is volatile); flash still holds the old design [E].
