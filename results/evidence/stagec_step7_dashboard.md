# Stage C step 7: dashboard sends pixel frames (A5 02) to the whole-CNN bitstream

Date: 2026-11-30. This step was **code + offline tests only**. COM15 was not touched, nothing was programmed or rebuilt, and the hardware test is left to the user.

Labels:
- **[M]** = measured (file:line or command output).
- **[E]** = expected.
- **[U]** = unconfirmed / not tested.

## 1. How a drawing reached the board before this change (v3), and where the raw pixels are
- `demo.js:20-40` `toPixels()`: the pad is cropped to the ink, the longest side is scaled to 20 px, and the result is centred in 28×28.
  **The raw pixels exist here**, as `pix[784]` = canvas alpha, integers 0..255 (`demo.js:37-38`).
- `demo.js:143-146` `read()`: `pix` goes to `GKCNN.classify(model, pix)` (`cnn.js:66-71`), which returns `fcDense` / `fcSparse`
  (400 values 0..127 each, via `features()`, `cnn.js:46-50`) plus the page's own 40 scores.
- `board.js` `classify(fcDense, fcSparse, ncls)` builds `A5 01 <400 B dense> <400 B 2:4> <chk>` (803 B) and reads the
  169-byte v3 reply. So the v3 board only ever received FC inputs computed by the page.
- `pix` is also kept in the result (`res.pix`) for the 28×28 grid animation.

**q0 rule check (no stop needed) [M]:**
- Page `cnn.js:10`: `Math.floor((254*p + 255) / 510)`.
- Python `cnn_24.py:271`: `(254*pix + 255) // 510`.
- Board `stagec_top.v:93-97`: `((254p+255)*32897) >> 24`, low 7 bits.
- All three agree for all 256 pixel values (test `q0` below).

## 2. What changed
| File | Change |
|---|---|
| `dashboard/js/board.js` | `ping()` returns `protocol` (3 / 4 / null) and `stage` ("Stage A/B (v3)" / "Stage C whole CNN (v4)"). `connect()` **refuses any other version** (disconnects, error `bad-version`), so nothing can be classified on an unknown design. New pure codec `buildPixelFrame(pix)` → `A5 02 <784 px> <chk>` (787 B; pixels must be integers 0..255) and `parsePixelReply(r, ncls)` (171 B: length, marker 5A, checksum, status 00 else throws `board-checksum` (01) / `board-status-N`, then pred_d, pred_s, cyc_d:3, cyc_s:3, 40 signed big-endian scores; layout per `basys3_stagec.v:177-213`). New `classifyPixels(pix, ncls)` for v4. The v3 `classify()` is unchanged except for one guard that refuses it on a non-v3 board (`wrong-protocol`). `expect()`, `readLoop()` and `disconnect()` are unchanged. The file also loads in Node (codec only) for tests. |
| `dashboard/js/demo.js` | `read()` picks the path from `info.protocol`: 4 → `classifyPixels(pix)`, 3 → `classify(fcDense, fcSparse)` (unchanged), else no board call. On any board error, the result is the **simulation**, labelled "Simulation…", with a red note (status 01 now has its own note). No partial board answer is kept. The bit-exact check (preds + 40 scores vs `cnn.js`) is the same for v3 and v4. The connect note and the status chip show the stage. **Cycle panel:** v3 keeps "Clock cycles for this drawing" / "Half the work. Same answer. N% fewer cycles." For **v4 board results** it shows "Clock cycles until each model finishes" / "Whole CNN on the chip. Same answer. N% sooner." plus "Both models share the board: the standard core runs both conv1 layers first, then each model runs its conv2 and FC layer on its own core. At 100 MHz: X µs vs Y µs." (N, X, Y are computed from the board's cycles; X, Y = floor(cycles/100), as on the 7-seg). |
| `dashboard/js/hardware.js` | The "Your last drawing" line adds "(whole CNN, time until each model finishes on the shared board)" for v4 board results. |
| `scripts/test_dashboard_v4.js` | New offline test (below). |
| Not changed [M, `git diff --quiet HEAD`] | `dashboard/js/cnn.js`, `dashboard/data/*` (model, selftest, hw), `rtl_nn/`, `board/`, `python/` |

With the board's cycles 68973 / 61376 [M, `stagec_step6_sim.log:117`; on hardware `bringup_step18_uart_frames_rerun.log`], the v4 panel would show
**11% sooner** (1 − 61376/68973 = 11.0% [calc]) and **689 µs vs 613 µs** [E, same arithmetic as the 7-seg].

## 3. Offline tests [M]
Command (project root):
```powershell
$env:PYTHON = "D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"; node scripts/test_dashboard_v4.js
```
The output is saved in `results/evidence/stagec_step7_dashboard_tests.log` (18 lines). Exit code 0. Node v24.16.0.
```
      image 0: page frame 787 bytes, chk 98 | board_frame.py: frame image 0: 787 bytes, chk 98
PASS  frame: 20/20 images byte-identical to board_frame.py --build-only
PASS  q0: page == board == python for 256/256 pixel values
PASS  model: cnn.js on sc_pix.mem == scores.mem + expect.mem for 20/20 images (40 scores + 2 preds each)
PASS  fake-board accept: 20/20 good replies accepted with exact preds, cycles 68973/61376 and 40 scores
      (golden scores include negatives, min -66572: signed decoding exercised)
      status-01 reply: 5a 01 00 00 ... 00 01 (171 B)
PASS  fake-board reject status 01: parser -> "board-checksum" (want "board-checksum")
PASS  fake-board reject corrupted checksum: parser -> "checksum" (want "checksum")
PASS  selftest: 64/64 images bit-exact
PASS  browser v4 connect: protocol 4, stage "Stage C whole CNN (v4)", classes 20
PASS  browser v4 classifyPixels: 20/20 stored images through the mocked port, exact
PASS  browser v4 rejects v3 call: classify() (A5 01) refused on a v4 board
PASS  browser v4 dropped byte: reply with one byte lost -> "timeout" (no board answer returned)
PASS  browser v3 connect: stage "Stage A/B (v3)"
PASS  browser v3 rejects pixel call: classifyPixels() refused on a v3 board
PASS  browser unknown version: connect -> "bad-version:5", connected=false
ALL PASS
```
What each test covers:
- **frame:** the page's `buildPixelFrame` on the stored images vs `scripts/board_frame.py --build-only k`, the frame builder
  that passed on hardware in step 17/18. Covers all 20 images, not only image 0.
- **model:** the page's own `cnn.js` + `data/model.js` give exactly the scores the board sends (`board/mem/scores.mem`). On a
  correct board, the page's bit-exact check should therefore say "match".
- **fake-board:** replies are encoded independently in the test, following the RTL byte layout, and fed to `parsePixelReply`.
- **selftest:** the same `GKCNN.selfTest(GK_MODEL, GK_SELFTEST)` call that `dashboard/selftest.html` makes, run headless in Node.
  To check it in the browser too, open `dashboard/selftest.html`; it should say "PASS — 64/64".
- **browser:** `board.js` loaded as in the page (not the Node codec branch), with a mocked `navigator.serial` port that acts as the
  board. This exercises `connect()`, `ping()`, `expect()` (marker resync, checksum, 2 s timeout) and `classifyPixels()`.

## 4. Not yet tested on hardware [U]
- The real Web Serial port with `basys3_stagec.bit` (connect note "Stage C whole CNN (v4)", live drawing → A5 02 → 40 scores
  "match"). The codec is equivalent to `board_frame.py`, which passed on hardware (`bringup_step18_uart_frames_rerun.log`). The
  browser I/O itself is only mock-tested.
- **The v3 path against `basys3_demo.bit` after this change.** Its frame code is unchanged and its connect path is mock-tested, but it has not been re-run live.
- **`demo.js` UI rendering:** the reveal panel wording, the status chip and the notes. These need a DOM and were only syntax-checked (`node --check`).
  The page was not opened in a browser in this step.
- **Simulation mode still shows the v3 cycle numbers 1227 / 630 with the v3 wording** (`demo.js:10` `SIM_CYCLES`, unchanged). The page does not
  simulate Stage C timing, so that wording is correct for what it shows, but it is not Stage C.
- **Round-trip time in the browser:** expected to be about the 95-97 ms measured with pyserial (step 17 log) [E].

Suggested hardware check (for the user): open `dashboard/index.html` in Chrome or Edge and connect.
- The note should read "Connected to the board: Stage C whole CNN (v4), 20 classes".
- Draw a digit and press OK. The result should say "Read by the FPGA, whole CNN from the pixels. Its 40 scores match…", with 68973 / 61376 cycles,
  "11% sooner" and "689 µs vs 613 µs".
