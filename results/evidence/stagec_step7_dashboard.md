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

---

## Measured on hardware 2026-11-30 (reported by the user)
These results were reported by the user at about 12:38. I did not observe them and there is no log file.
- Setup: Stage C bitstream, dashboard at commit c84405a, opened in **Brave** from `file:///D:/Shoumik/wt-phase3/dashboard/index.html#/demo`.
  **Web Serial worked in Brave from file://**, with no web server.
- It connected as **v4**. A drawn **star** gave:
  - the answer "star" and "Both cores agree";
  - "Read by the FPGA, whole CNN from the pixels. Its 40 scores match this page's model bit for bit";
  - cycles **68973 / 61376**, "Whole CNN on the chip. Same answer. 11% sooner", **689 µs vs 613 µs**;
  - **0613** on the board's 7-seg;
  - **no Simulation fallback**.
- This closes the first item of §4 (live Web Serial link to Stage C) and the UI-rendering item for the v4 agree case.
  It does not cover the v3 rerun on `basys3_demo.bit` or the disagree case, which is only tested offline (§5).
- The commit after c84405a changes the wording: a v4 agree result now says "Both models agree." instead of "Both cores agree."

## Follow-up (same day): honest taglines and Hardware-page labels
Offline only; no board access. `cnn.js`, model data, RTL and Python are unchanged [M, `git diff --quiet HEAD`].

### Wording changes
| Where | Before | After |
|---|---|---|
| `demo.js` reveal, v4 tagline | "Whole CNN on the chip. Same answer. N% sooner." (always) | "Same answer." only if pred_d == pred_s; otherwise "Different answers: the 2:4 model is a slightly different model." |
| `demo.js` reveal, v3 tagline | "Half the work. Same answer. N% fewer cycles." (always) | same rule: "Half the work. Same answer. …" or "Half the work. Different answers: …" |
| `demo.js` reveal kicker | "The board read" (also for **simulation** results) | "The board read" for board results, "The simulation read" for simulation results |
| `demo.js` agree line, v4 | "Both cores agree." / "The standard core read …" | "Both models agree." / "The standard model read …" (in Stage C both models share the dense core for conv1). v3 is unchanged |
| `hardware.js` page title | "Whole CNN on the FPGA, same answer. 25.6% less energy from sparsity." | "Whole CNN verified on the Basys 3, same answer. 25.6% less energy from sparsity." plus a lead line: "25.6% [computed] is computed from the Vivado power estimate (raw −43.3% [measured], split to sparsity alone), not measured on the board." |
| `hardware.js` kicker | "… every number marked measured or computed" | "… every number marked measured, computed or measured on the board" |
| `hardware.js` footer | "…so energy is measured in Vivado on the same design that runs on the board." | "…so every energy figure is a Vivado power estimate for the same design that runs on the board, not a board measurement." |
| Whole CNN tab, hero text | "dynamic energy per inference … from sparsity alone [computed]" | the same, plus "— a Vivado power estimate from simulated activity, not measured on the board". The computed tag tooltip adds "split of the raw −43.3% Vivado estimate" |
| Whole CNN tab, badge | "Bit-exact: 20/20 images, 800 scores + 40 predictions, errs = 0" | "Bit-exact **in simulation**: …" plus a new badge "Verified on the Basys 3: 20/20 stored images, 800 scores bit-exact over UART, plus a live drawing" [measured on the board → `bringup_step18_uart_frames_rerun.log`; live drawing → this file] |
| Whole CNN tab, list | "−43.3% raw Vivado dynamic energy" | "−43.3% raw Vivado dynamic energy estimate" |
| Whole CNN tab, heading | "The whole CNN runs on the FPGA design" | "The whole CNN runs on the FPGA (verified on the Basys 3)". The note adds the on-board 20/20 + 800 scores + live drawing line [measured on the board] |
| Whole CNN tab, energy note | "Timing simulation of the routed design …" | "Vivado power estimate from a timing simulation of the routed design … The Basys-3 has no power sensor, so none of these energy numbers is measured on the board." |
| Whole CNN tab, latency table | "Latency, one inference: 47,325 / 39,728 cycles (0.473 / 0.397 ms) [measured], at 100 MHz" | "Latency, one model alone … [measured], simulation, 100 MHz; not shown on the board", plus a new row "On the board, both models sharing it (time until each model finishes; the dense core runs both conv1s): 68,973 cycles / 689 µs vs 61,376 cycles / 613 µs [measured on the board]" |
| Whole CNN tab, last line | "Live board link for the whole-CNN bitstream: Phase 3. The Demo page's board link still runs the Stage B bitstream …" (no longer true) | "The Demo page's board link detects the bitstream from its ping: Stage A/B (v3, …) or Stage C (v4, the whole CNN from the pixels)." |

Sources of the numbers:
- 25.6% = `stagec.energy.computed.equal_clock.d_pct` = −25.607… in `dashboard/data/hw.js`. It is computed by `scripts/export_dash.py`: "2:4 dynamic energy with each layer's clock power replaced by the dense design's (C4, img0), vs dense".
- The raw −43.3% is from `results/evidence/stagec_step6p_summary.log:402`.
- 68973 / 61376 are measured on the board (`bringup_step18_uart_frames_rerun.log`; sim `stagec_step6_sim.log:117`). 689 / 613 µs = floor(cycles/100) [computed].
- 47325 / 39728 are from simulation (`hw.js` latency src).

Not changed:
- The general claim "Half the work. Same answer." on the Welcome page (`app.js:23, 65`) and the How-it-works page (`how.js:187`). These are design-level statements, not per-drawing ones.
- The board and simulation show the two models agreeing on 20/20 stored images, but a live drawing can disagree. Changing those pages was not requested; say if you want them reworded.

New test hooks: `GKDEMO.answerLine` / `GKDEMO.revealHTML` and `GKHWPAGE.cnnPanelHTML()`. These are read-only, used by the offline test only.

## 5. Offline tests after the follow-up [M]
```powershell
$env:PYTHON = "D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"; node scripts/test_dashboard_v4.js
```
The output is saved in `results/evidence/stagec_step7b_dashboard_tests.log` (25 lines, ASCII), exit code 0: **21/21 PASS** (corrected; first reported as 23/23), including
`selftest: 64/64 images bit-exact`. The new tests render the real `revealHTML` and Hardware page in Node, with real `model.js` + `hw.js`:
```
PASS  wording v4 board, agree: has 5 phrases, none of 2 forbidden
PASS  wording v4 board, differ: has 2 phrases, none of 2 forbidden
PASS  wording v3 board, agree: has 2 phrases, none of 2 forbidden
PASS  wording v3 board, differ: has 2 phrases, none of 1 forbidden
PASS  wording sim, agree: has 2 phrases, none of 2 forbidden
PASS  hardware headline: has 5 phrases, none of 1 stale
PASS  hardware cnn tab: has 9 phrases, none of 2 stale
```
- The "differ" cases use a synthetic result (pred_d 3, pred_s 14) and must not contain "Same answer." or "agree.".
- The "sim" case must not contain "The board read" or "Read by the FPGA".
- The exact phrases checked are in `scripts/test_dashboard_v4.js` §7.
- Not tested on hardware: the new wording itself. In particular, a live disagreeing drawing has not been seen on the board.

## Follow-up 2 (same day): general taglines true for the whole CNN
Offline only; no board access. `cnn.js`, model data, RTL and Python are unchanged.

**Facts behind the new wording**
- **MACs [computed]:** `docs/STAGE_C_PLAN.md` §1 table, l.24-31: conv1 48,672 / 48,672; conv2 139,392 / 69,696; fc 8,000 / 4,000 (mix20);
  total **196,064 → 122,368**. I re-checked the arithmetic from the layer shapes: 26·26·8·9 = 48,672; 11·11·16·72 = 139,392 (2:4: half);
  400·20 = 8,000 (2:4: half). 1 − 122,368/196,064 = **−37.6%**. The test `tagline MACs` recomputes this and checks the table.
- Caveat [computed, same table l.33-34]: the hardware skips the 21 conv2 positions the floor pool drops. The MACs actually done on
  chip are therefore 171,872 dense vs 110,272 2:4 (−35.8%). The tagline uses the model-level count from the table, as requested.
- **Accuracy [measured]:** `results/evidence/mix20_eval.log:10`: integer-only **dense 94.64%, 2:4 94.45%** on 20,000 test images, a
  difference of 0.19 points [calc]. The two are different models (different conv weights, `STAGE_C_PLAN.md:19-20`), so they do not always agree.

**Wording changes**
| Where | Before | After |
|---|---|---|
| Welcome subtitle `app.js:23` | "Half the work. Same answer." | "Half the multiplies where it counts. Almost the same accuracy." plus a small line "−37.6% MACs for the whole CNN (computed); accuracy 94.64% → 94.45%" |
| Welcome note `app.js:26` | "…once the standard way, once with half the work." | "…once the standard way, once with half the multiplies in conv2 and fc." |
| Guide step "Read" `app.js:65` | "The board reads your drawing twice: once on the standard core, once on our 2:4 core. Same answer, in about half the clock cycles." | "The board reads your drawing twice: once with the standard model, once with our 2:4 model. They usually give the same answer, but not always: the 2:4 model is slightly different (accuracy 94.45% vs 94.64%). With the fc layer on the FPGA the 2:4 core needs about half the clock cycles; with the whole CNN on the FPGA it finishes 11% sooner." |
| How-it-works title `how.js:187` | "Half the work. / Same answer." | "Half the multiplies where it counts. / Almost the same accuracy." plus the same small line |
| How-it-works chart caption `how.js:82` | "…counted on the board design. Both cores give the same answer." | "…counted on the board design. On the 20 stored images both cores give the same answer." |
| `css/app.css` | `.how-head .hw-title` clamp(60px, 8vw, 128px) | clamp(48px, 6.4vw, 104px) for the longer title; new `.sub-note` / `.how-note` styles for the small line |

Sources for the numbers in the new text:
- 11% sooner: on the board 68973 / 61376 cycles (`bringup_step18_uart_frames_rerun.log`) [measured], 1 − 61376/68973 [computed].
- About half the clock cycles: 630 vs 1227 (Stage A/B, measured on the board and reported by the user in `bringup_step3_bitstreams.md`).
- The guide art still shows 1227 / 630; these are the Stage A/B board values.
- The 20 stored images agree on both cores: `stagec_step6_sim.log:97-116`, and on the board per the user report and the step-18 log.

**Not changed:**
- The per-drawing taglines in `demo.js` (conditional, as before).
- `how.js:90, 117` ("half the cycles"): these describe the fc-layer core comparison (630 vs 1227).
- `app.js:59` ("simulation mode with exactly the same answers"): this is the bit-exact claim, browser vs board.
- `hardware.js:365` "Whole CNN verified on the Basys 3, same answer." Here "same answer" means the board's scores are bit-exact with
  the model. Say if you want it reworded.

**Tests [M]:** `node scripts/test_dashboard_v4.js` → `results/evidence/stagec_step7c_dashboard_tests.log`, exit code 0, **25/25 PASS** (corrected; first reported as 27/27),
including `selftest: 64/64`. The new tests are `tagline MACs`, `tagline accuracy`, `tagline welcome (app.js source)` and
`tagline how-it-works (rendered)`. The Welcome check reads the source text only, because `app.js` drives the DOM when it loads.
The new layout (title size, small line) has not been viewed in a browser.

## Correction: test counts
I miscounted the PASS lines in my earlier reports. These are the counts from the saved logs [M, `grep -c '^PASS'`; 0 FAIL in each]:

| Log | Reported | Actual |
|---|---|---|
| `stagec_step7_dashboard_tests.log` | 16/16 | **14/14** |
| `stagec_step7b_dashboard_tests.log` | 23/23 | **21/21** |
| `stagec_step7c_dashboard_tests.log` | 27/27 | **25/25** |

Every test passed in each run; only the totals were wrong. The commit messages c84405a ("16/16"), d0bcebd ("23/23") and 2c6d037
("27/27") carry the wrong totals. They are left as they are, because rewriting history needs your OK.

## Follow-up 3 (same day): on-chip MAC count, Hardware title
Offline only; no board access. `cnn.js`, model data, RTL and Python are unchanged.

**On-chip MACs [computed]**, from `docs/STAGE_C_PLAN.md` §1:
- conv1 48,672 (table l.26, dense in both models);
- conv2 only for the positions the floor pool reads: **115,200 dense / 57,600 2:4** (l.33-34; = 10·10·16·72, the 21 pool-dropped positions of 11×11 are skipped by both models);
- fc 8,000 / 4,000 (l.30).

So the chip runs **171,872** (dense) vs **110,272** (2:4) MACs: 1 − 110,272/171,872 = **−35.8%**. The test `tagline MACs` now recomputes these three
values and checks the plan rows. The **model-level** figure (all 121 conv2 positions, table l.31) is 196,064 → 122,368 = −37.6%. It
stays in this report only and is no longer on the page.

| Where | Before | After |
|---|---|---|
| Welcome small line (`app.js:23-24`) and How-it-works small line (`how.js:187-188`) | "−37.6% MACs for the whole CNN (computed); accuracy 94.64% → 94.45%" | "−35.8% multiplies on the chip for the whole CNN (computed); accuracy 94.64% → 94.45%" |
| Hardware page title (`hardware.js:365`) | "Whole CNN verified on the Basys 3, same answer." | "Whole CNN verified on the Basys 3, bit-exact." |

The second line of the title ("25.6% less energy from sparsity.") and its computed / Vivado-estimate lead line are unchanged.

**Tests [M]:** `node scripts/test_dashboard_v4.js` → `results/evidence/stagec_step7d_dashboard_tests.log`, exit code 0, **25/25 PASS**,
0 FAIL, including `selftest: 64/64`. The checks now also forbid "37.6%" on the Welcome page, the How-it-works page and the Hardware title,
and forbid "Basys 3, same answer" in the title. The layout has not been viewed in a browser.

## Follow-up 4 (same day): evidence badges — "measured" only means the board
Offline only; no board access. `cnn.js`, model data, RTL and Python are unchanged. The badge text is set in one place per page
(`LABEL` in `hardware.js` and `pipeline.js`) and rendered uppercase by `.mtag`:

| Badge (shown) | Class | Meaning |
|---|---|---|
| MEASURED ON THE BOARD | `board` | seen on the Basys 3 |
| VIVADO REPORT | `vivado` | read from a Vivado report/log: power estimates, utilization, WNS/WHS |
| SIMULATION | `sim` | from an xsim run |
| COMPUTED | `computed` | arithmetic on the above |
| DESIGN | `design` | a constant fixed in the RTL/Python source. **Pipeline page only; kept by the user's decision (2026-11-30)** |

`tag()` now throws on any other kind. There is no plain "MEASURED" badge any more.

### Every badge, before → after
`hardware.js` (Hardware page):

| Where | Number | Source | Before | After |
|---|---|---|---|---|
| Page lead line | raw −43.3% | `stagec_step6p_summary.log:402` | MEASURED | VIVADO REPORT |
| Page lead line | 25.6% | `hw.js` computed.equal_clock | COMPUTED | COMPUTED |
| Whole CNN hero | −25.6% from sparsity alone | computed.equal_clock | COMPUTED | COMPUTED |
| Whole CNN hero | Bit-exact in simulation 20/20, 800 + 40, errs 0 | `stagec_step5b_sim.log:103` | (badge, no tag) | + SIMULATION |
| Whole CNN hero | Verified on the Basys 3: 20/20, 800 scores, live drawing | `bringup_step18_uart_frames_rerun.log`, this file | MEASURED ON THE BOARD (gold "measured" class) | MEASURED ON THE BOARD (own paragraph, see note) |
| Whole CNN list | −43.3% raw, 14,563 vs 8,251 nJ | `stagec_step6p_summary.log:402` | MEASURED | VIVADO REPORT |
| Whole CNN list | −23.0% incl. static (mW) | computed.with_static; static from `*_power.rpt:37` | COMPUTED | COMPUTED |
| Whole CNN list | clock 12.7 vs 6.2 mW | `stagec_step6p_summary.log:414,417` | MEASURED | VIVADO REPORT |
| Whole CNN list | Phase I/II FC −30.3% | `signoff.log:994` | MEASURED | VIVADO REPORT |
| Whole CNN note | both models run every layer | `stagec_step5b_sim.log:103` | MEASURED | SIMULATION |
| Whole CNN note | 20/20 + 800 scores over UART + live drawing | `bringup_step18_uart_frames_rerun.log` | MEASURED ON THE BOARD | MEASURED ON THE BOARD |
| Per-layer bar tooltips | nJ per layer | `stagec_step6p_summary.log:383-388` | text "(measured, …)" | text "(Vivado report, …)" |
| Energy note | total nJ | `stagec_step6p_summary.log:402` | MEASURED | VIVADO REPORT |
| Latency table | one model alone 47,325 / 39,728 cycles | `stagec_step6p_run1_killed_flow.log:2874,2881` (xsim `PWRC_BOUND` / `PWR_RESULT`) | MEASURED | SIMULATION |
| Latency table | on the board 68,973 / 61,376 cycles, 689 / 613 µs | `bringup_step18_uart_frames_rerun.log` | MEASURED ON THE BOARD | MEASURED ON THE BOARD |
| Latency table | conv2 layer cycles | `stagec_step5a_sim.log:93` | MEASURED | SIMULATION |
| Latency table | one conv2 job cycles | `stagec_step2_sim.log:83` | MEASURED | SIMULATION |
| Board design table | LUT / FF / DSP / BRAM | `stagec_step6_util.rpt:35,40,121,106` | MEASURED ×4 | VIVADO REPORT ×4 |
| Board design table | WNS / WHS | `stagec_step6_timing.rpt:141` | MEASURED | VIVADO REPORT |
| FC energy tab | −30.3% energy per inference | `signoff.log:994` | MEASURED | VIVADO REPORT |
| Area tab | Stage B board LUTs | `board/out/util.rpt` | MEASURED | VIVADO REPORT |
| Area tab | whole-CNN board LUTs | `stagec_step6_util.rpt:35` | MEASURED | VIVADO REPORT |
| Timing tab | timing summary | `board/out/timing.rpt`, `stagec_step6_timing.rpt:141` | MEASURED | VIVADO REPORT |

`pipeline.js` (Pipeline page):

| Where | Number | Source | Before | After |
|---|---|---|---|---|
| Banner | one model alone 0.473 / 0.397 ms ("one real inference" → "one model alone") | `stagec_step6p_run1_killed_flow.log:2874,2881` | MEASURED | SIMULATION |
| Step "conv2" | go → done cycles per job | `stagec_step2_sim.log:83` | MEASURED | SIMULATION |
| Step "answer" | both models say "0" (image 0) | `bringup_step18_uart_frames_rerun.log:4` (+ sim `stagec_step6_sim.log:97`) | MEASURED (sim log only) | MEASURED ON THE BOARD |
| Step "answer" | the 40 scores shown | `board/mem/scores.mem:1-40`, returned bit for bit by the board (step 18, score_errs=0) | MEASURED | MEASURED ON THE BOARD |
| Step "answer" | 68973 / 61376 cycles on the board | `bringup_step18_uart_frames_rerun.log:4` (+ sim `stagec_step6_sim.log:97`) | MEASURED (sim log only) | MEASURED ON THE BOARD |
| Step "answer" | 689 / 613 µs, +extra conv1 cycles | floor(cycles/100); cycles − one-model latency | COMPUTED | COMPUTED |
| Step "energy" caption | per-layer nJ ("Dynamic energy per inference" → "… (Vivado power estimate)") | `stagec_step6p_summary.log:399-401` | MEASURED | VIVADO REPORT |
| Step "energy" caption | raw −43.3% | `stagec_step6p_summary.log:402` | MEASURED | VIVADO REPORT |
| Step "energy" caption | −25.6%, −23.0% | computed | COMPUTED | COMPUTED |
| Energy legend | total nJ | `stagec_step6p_summary.log:402` | MEASURED | VIVADO REPORT |
| Energy panel (animation) | raw total | `stagec_step6p_summary.log:402` | MEASURED | VIVADO REPORT |
| Energy panel (animation) | clock-tree mW | `stagec_step6p_summary.log:414,417` | MEASURED | VIVADO REPORT |
| Frame counter / UART time | bytes, ms | `basys3_stagec.v:9`, 787 × 10 / 115200 | COMPUTED | COMPUTED |
| 16 + 2 call sites | pixels, grid, baud, lanes, beats, positions, channels, pool order | RTL / Python lines | DESIGN | DESIGN (unchanged, user decision) |

Other text:
- The Hardware kicker now reads "every number marked: measured on the board, Vivado report, simulation or computed".
- The Vivado-steps hint now reads "hover the badge: measured on the board, Vivado report, simulation or computed".
- Pipeline banner: "Live whole-CNN board link: Phase 3." (stale) → "On the board both models share it; the live whole-CNN board
  link is the Demo page (Stage C bitstream, v4)."
- How it works: "show the measured energy here" → "show the Vivado energy estimate here"; button "See the measured numbers" →
  "See the numbers". This page has no badges.
- Demo and Welcome pages have no badges, and no text there calls a Vivado or simulation number "measured".

Layout fix found by the new test: the two Whole CNN badge lines ("Bit-exact in simulation", "Verified on the Basys 3") were inline,
so the board badge sat in the same block as the next list item, "−43.3% raw Vivado dynamic energy estimate". Each line is now its own
`<p class="hw-badges">`.

CSS (`app.css`): `.mtag.measured` → `.mtag.board` (same gold), new `.mtag.vivado` (violet) and `.mtag.sim` (green). `.mtag.computed` and
`.mtag.design` are unchanged.

### Proposal for CLAUDE.md (not applied)
Replace the "Honesty" rule in §5 with:
> - Honesty: label every number with exactly one of
>   **MEASURED ON THE BOARD** (seen on the Basys 3; cite the log or say "reported by the user"),
>   **VIVADO REPORT** (read from a Vivado report/log: power and energy estimates, utilization, WNS/WHS; cite file:line),
>   **SIMULATION** (from an xsim run: bit-exact checks, cycle counts, latency; cite the log line),
>   **COMPUTED** (arithmetic on the above; state the formula and inputs), or
>   **DESIGN** (a constant fixed in the RTL/Python source; cite file:line).
>   Never call a Vivado or simulation number "measured", and never put "estimate" next to MEASURED ON THE BOARD.
>   Never invent or estimate numbers and present them as results.

### Tests [M]
`node scripts/test_dashboard_v4.js` → `results/evidence/stagec_step7e_dashboard_tests.log`, exit code 0, **28/28 PASS**, 0 FAIL,
including `selftest: 64/64`. The new tests:
- `badges source`: scans every `dashboard/js/*.js`. Allows only board / vivado / sim / computed kinds (design on Pipeline only), and no
  `mtag measured`.
- `badges rendered`: 16 rendered views (Hardware title + 5 tabs, Pipeline banner + every step caption, How it works). The badges
  seen were `{"computed":10,"vivado":17,"sim":7,"board":6,"design":17}`. There was no plain "measured" badge, and no "estimate" in the
  same paragraph, list item, table row or line as a board badge.
- `badges check self-test`: the check catches both failure kinds.

The first run of `badges rendered` failed on the inline-badge layout above, and passed after the fix.

Not covered by the rendered test: the Pipeline animation panels that are written into the DOM while it plays (energy total, clock mW,
frame counter). Those are checked by the source scan only. Nothing has been viewed in a browser.

## Follow-up 5 (same day): latency citation, CLAUDE.md honesty rule
- **Single-model latency, re-cited [SIMULATION]:** the source was `stagec_step6p_run1_killed_flow.log:2874,2881` and is now
  **`results/evidence/stagec_step6p_summary.log:345`**. I verified that line before changing anything: "layer windows (cycles, c1 c2 fc done):
  MODE=1: 21649 45666 47324 **47325** | MODE=2: 21649 38666 39727 **39728**". So it holds both done cycles (47,325 / 39,728).
  - The change is in `scripts/export_dash.py`, which now reads that summary line. `dashboard/data/hw.js` was regenerated with
    `python scripts/export_dash.py`.
  - A field-by-field diff of `hw.js` shows only three changes: `generated` (2026-11-28 06:59 → 2026-11-30 13:37) and
    `stagec.latency.{dense,s24}.src`. The cycle values and every other field are unchanged.
  - This affects the Hardware latency row, the Pipeline banner, and the Pipeline "extra conv1 cycles" tooltip, which all read this source.
  - The Follow-up 4 table above still names the old file; this entry supersedes it.
- **CLAUDE.md §5:** the old "Honesty:" rule (measured / expected) is replaced with the five-label rule exactly as proposed in Follow-up 4.
  Only that change is committed. The user's two other uncommitted CLAUDE.md edits are still uncommitted: the "Stage C dumps + check"
  heading line and the utilization rule.
- **Tests [SIMULATION of the page code, offline]:** `node scripts/test_dashboard_v4.js` → `results/evidence/stagec_step7f_dashboard_tests.log`,
  exit code 0, **29/29 PASS**, 0 FAIL, including `selftest: 64/64`. The new test `latency citation` checks that both `hw.js` latency
  sources are `stagec_step6p_summary.log:345` and that the line's done cycles are 47325 / 39728.
