# FINAL REPORT (unattended dashboard run, 2026-12-09)

## 1. NUMBERS THAT DIFFER
- fc clock-adjusted energy: the evidence gives **-46.5%** (COMPUTED by scripts/clock_adjusted_energy.py from the 2:4 fc Clocks rows 6.10..6.15 mW, mean 6.1075, VIVADO REPORT `results/evidence/stagec_step6p_summary.log:334`); the plan said -46.7% (that comes from the rounded 6.2 mW). The dashboard uses -46.5%. All other plan figures match: conv1 -0.5%, conv2 -42.2%, total dynamic -25.6%, incl. static -18.0% (`results/evidence/clock_adjusted_energy.md:28-32, :46-48`).

## 2. Skipped / not working / not verified
- Nothing was run on the real board (not allowed). The v4/v3 board paths were checked only with the fake board through the real board.js.
- WebGL was checked only in headless Edge with SwiftShader (software). Not checked on the laptop GPU.
- The final screenshots skip the hologram "answer" stage: the only way to show it without a board is the fake board, and it looks like a hardware result.
- Screenshots are JPEG (quality 82, 6.8 MB) instead of PNG (30 MB).

## 3. Decisions
See "Decisions" below. Main ones: v4 failures never show an answer; the conv1 weights come from model.js (dense, then 2:4); there are three page passes with fixes (table and phone overflow, "Both models agree" in simulation, thousands separators); the browser scripts are now in scripts/.

## 4. Commits and test counts
- c523ed6 PART 1, 6a2d8c1 PART 2, 6c1fbee + 3bbd86e PART 3, 59f25e3 PART 4, and the PART 5 commit (this file).
- Node `scripts/test_dashboard_v4.js`: 45 PASS, ALL PASS, selftest 64/64 (`results/evidence/dash_final_check.log:13,52`).
- xsim `regress.py -k nn`: SIMULATION, 23/23 passed (`results/evidence/dash_final_check.log:81`).
- Headless Demo tests `scripts/test_demo_fakeboard.js`: ALL PASS (21) (`results/evidence/dash_final_check.log:165`).
- Page passes: 0 problems at 1280x800, 1366x768, 1920x1080, 390x844 and reduced motion (`results/evidence/dash_final_check.log`, section 4).
- Verified modules: `git diff --stat dash-before-holo` is empty for rtl_nn, rtl, board, tb, python, cnn.js, board.js, model.js and selftest.js (section 3).

## 5. What to test with the real board
1. Run `scripts/board_up.py`, open the dashboard (no `?fakeboard`) and press Connect. The hologram should form only after the ping (v04, 20 classes).
2. Draw and press OK. The replay plays for 6.5 s, then the answer appears, labelled MEASURED ON THE BOARD, with cycles 68,973 / 61,376 and the note "0.69 ms dense, 0.61 ms 2:4".
3. Check that skip, Esc and a click all jump to the answer.
4. Unplug the USB during a replay: the board should dissolve and no answer should be shown. Reconnect and draw again.
5. Draw 10 times in a row, then leave the page during a replay and come back.
6. Check frame rate and smoothness on the laptop GPU at 1280x800, with no scrolling.
7. Load `basys3_demo.bit` (v3): the board forms with no replay, and the result is the same as before.

---

# Dashboard final pass: progress (unattended run, started 2026-12-09)

## Status checklist
- [x] START: git clean at f407212 (hologram prototype already committed); tag `dash-before-holo` = f407212
- [x] PART 1 clock-adjusted energy (scripts/clock_adjusted_energy.py -> results/evidence/clock_adjusted_energy.md)
- [x] PART 2 whole-CNN figures only (tests 41 PASS: results/evidence/dash_part2_tests.log)
- [x] PART 3 hologram in Demo (+ real conv1 weights during conv1). Node tests 45 PASS (dash_part3_tests.log), browser tests 21 PASS (dash_part3_demo_tests.log)
- [x] PART 4 page passes (3 passes): 1280x800, 1366x768, 1920x1080, 390x844 and 1280x800 reduced motion with 0 layout problems and 0 console errors (scripts/dash_pages.js); Demo browser tests 21 PASS (dash_part4_demo_tests.log)
- [x] PART 5 final checks (results/evidence/dash_final_check.log, results/evidence/dash_final/), CLAUDE.md, commit, open Edge

## Decisions
- `dash-before-holo` tagged at f407212 (prototype committed, nothing of this run applied yet).
- MNIST 97.83/97.58 had no evidence log (only commit b37ada3's message). Re-ran `python/cnn_24.py --task mnist` (eval of the saved models, export to the scratchpad) -> results/evidence/mnist_eval.log:10 confirms dense 97.58 / 2:4 97.83.
- Accuracy badge: "computed" (Python integer model on the test set; not Vivado, xsim or board).
- Gating aside cites the energy table power_cnn.log:2806-2810 (+2.3..+3.1% vs fbase) and the area row :2868 (+22.0% LUTs, pgated vs pbase). The old page's 3.4% was pgated vs pbase energy.
- Dashboard per-layer adjusted fc uses the evidence -46.5% (not -46.7%).
- Simulation mode in the Demo now shows the whole-CNN one-model-alone cycles 47,325 / 39,728 (SIMULATION) instead of 1227/630; v3 board readouts unchanged.
- Pipeline: only text changed (static-power line now -18.0% same clock power; was -23.0%).
- Demo "not-board" error now says run scripts/board_up.py instead of naming basys3_demo.bit.
- PART 3: in the fake board's 'different answers' mode the 2:4 prediction is its second-best class with the two scores swapped, so the reply stays self-consistent; the page then says the scores differ from its model (correct: it is a test reply).
- PART 3: v4 failures never fall back to a simulated answer (v3 keeps its old fallback, as asked: 'show the result as now').
- PART 3: conv1 on the dense core shows model.dense.conv1.w for the first half of the conv1 window, then model.s24.conv1.w; brightness = |w| / max|w|, laid out as eight 3x3 kernels.
- PART 3: c1 = 43296 cycles (both conv1s) stays a simulation constant in holo.js; the reply only gives the two finish counts.
- PART 4 pass 1 fixes: source-path cells in the Hardware tables wrap (tables ran 25-53 px past the right edge at 1280); on phones (<=760 px) the tab bar, badges and hero shrink, wide tables scroll inside themselves, the Vivado drawer's commands scroll inside their box; the simulation reveal says "Both models agree" (it is the whole CNN); the Demo race counters use thousands separators (47,325) like the other pages.
- PART 4 pass 3: phones clip horizontal overflow (html, body overflow-x: clip under 760 px); the Guide was 392-400 px wide at 390.
- PART 4: the page pass and hologram screenshot scripts now live in scripts/ (dash_cdp.js, dash_pages.js, dash_holo_shots.js), so they can be rerun.
- Hardware "See it in Vivado" drawer now opens the Stage C board checkpoint; FC core checkpoints no longer mentioned.

## Skipped / not verified
- Arrow keys on Hardware checked in headless Edge (cnn -> area -> timing -> area).
- No real-board run; WebGL only with SwiftShader; hologram answer stage not in the final screenshots (it needs the fake board).

## Numbers that differ
- fc clock-adjusted: evidence gives **-46.5%**, message says -46.7%. The 2:4 fc windows have Clocks 6.10..6.15 mW (mean 6.1075, stagec_step6p_summary.log:334), not 6.2. With the rounded 6.2 mW the script reproduces -46.7%. conv1 -0.5, conv2 -42.2, total dyn -25.6, incl. static -18.0 all match. Dashboard uses -46.5%.

## Next step
Run done. Queued task (Parts A/B) next: results/evidence/clock_power_progress.md.

---
## The plan (user message, copied verbatim)

UNATTENDED RUN. I am asleep for 3 to 4 hours and cannot answer. Work in D:\Shoumik\wt-phase3, branch el-phase3. Follow CLAUDE.md, except where this message overrides it: do ALL parts in order without stopping, and commit after each part.

NEVER WAIT FOR ME
- No questions, no plan mode, no "shall I continue". If something is unclear, take the safest option, write it in the progress file and go on.
- If a command is denied or fails twice, don't retry it forever. Find another allowed way, or skip that item, log it and continue.
- No command that waits for input. Give every command a timeout. Run long ones in the background with a log and poll it.
- You have my permission to run xsim yourself in this run.
- Keep results/evidence/dash_final_progress.md updated with a checklist, decisions, skipped items and the next step. After a context compaction, reread it and this plan, and continue. Copy this whole message into it first.

HARD LIMITS
- Do NOT push, merge, rebase, reset --hard or delete branches. Don't change system settings or install software.
- Do NOT program the board, open a serial port or open the hardware manager.
- Don't modify verified modules: rtl_nn/, rtl/, board/, tb/, python/, dashboard/js/cnn.js, dashboard/js/board.js, dashboard/data/model.js, dashboard/data/selftest.js. If you find a bug there, report it and leave it.
- dashboard/data/hw.js changes only through scripts/export_dash.py. Check that its diff has only the intended changes.
- Never invent a number. Every number keeps one of the five labels and a source. If evidence disagrees with a number below, use the evidence and list it under "NUMBERS THAT DIFFER" in the report.
- The Pipeline page animation stays exactly as it is. Only wrong text there may be fixed.

START
Show git status and git log -5 --oneline. Finish and commit the hologram prototype if it isn't committed. Create a local tag dash-before-holo so I can go back. Leave unrelated changes alone.

=== PART 1: clock-adjusted energy evidence ===
Write scripts/clock_adjusted_energy.py. It reads results/evidence/stagec_step6p_summary.log (and committed power logs if needed) and gives the 2:4 build the dense build's clock power. Use per-layer Clocks rows if the evidence has them, otherwise 12.7 and 6.2 mW. Save the formula, inputs with file:line and results to results/evidence/clock_adjusted_energy.md.
Expected (COMPUTED): conv1 -0.5%, conv2 -42.2%, fc -46.7%, total dynamic -25.6%, total including static -18.0%. My PPT, report and paper already use these, so put any difference at the very top of the final report.

=== PART 2: only current whole-CNN figures in the dashboard ===
Remove old FC-only and core-only results from everything shown on screen. Keep the old evidence files. Keep v3 bitstream support in the Demo page: if a v3 board is connected, show what it really returns.

Guide
- "Load the design": use scripts/board_up.py, which loads the Stage C design by default, not basys3_demo.bit.
- Race picture: 68,973 and 61,376 cycles with true proportions, "both models sharing the board", MEASURED ON THE BOARD.

How it works
- 02: title "Every drawing takes a lot of multiply-adds". Text: "The dense network does 171,872 multiply-adds on the chip for every drawing. Most of them are in the second filter layer, conv2." Picture: three bars, conv1 48,672, conv2 115,200, fc 8,000, with 171,872 as the big number. COMPUTED.
- 03: say the 2:4 pattern is used in conv2 and fc. Accuracy 94.45%, against 94.64% for the full network, on 20 classes.
- 05: title "Fewer clock cycles". Bars 47,325 and 39,728, -16.1%, one model alone, SIMULATION. Text: the first layer is not pruned and takes the same time in both; on the pruned layers (conv2 and fc) 2:4 needs 29.6% fewer cycles (25,676 -> 18,079, COMPUTED). Small line: on the board both models share the chip, 68,973 and 61,376 cycles (-11.0%).
- 06: whole-CNN boxes: power x0.886, time x0.839, energy x0.744 = -25.6% (COMPUTED from the Vivado power estimate, same clock power for both). The text must say 2:4 draws less power AND finishes sooner. Remove x1.36, x0.51, x0.70 and -30.3%.
- "What we tried and dropped": label it as an earlier test of the cores alone. My documents say gating cost +2.3% to +3.1% energy (results/evidence/power_cnn.log:2806-2810); the page says 3.4%. Use the documents' figure if the log confirms it. Keep "22% more logic" only if you find its source.

Hardware
- Remove the "FC layer (Phase I/II)" tab. Arrow keys must still work.
- Whole CNN: replace -23.0% with -18.0% including static power, same clock power for both, COMPUTED. Mark the per-layer -24.5 / -55.8 / -59.5% as raw Vivado and show the adjusted -0.5 / -42.2 / -46.7% beside them.
- Wherever it says the energy is for the same design that runs on the board: the energy comes from routed out-of-context builds, one per model, of the same CNN RTL, not from the board bitstream.
- Area: whole board design, holding both models. Headline 8.6% of the chip's LUTs. Bars: 1,797 of 20,800 LUTs, 1,939 of 41,600 flip-flops, 18 of 90 DSPs, 30.5 of 50 block RAM tiles. Remove 88 vs 91, the "under 15% extra" badge and the Stage B numbers.
- Timing: headline +1.314 ns at 100 MHz, hold +0.036 ns, 0 failing endpoints of 6,715 (verify in the timing report). Remove the 167 MHz core rows and the Stage B row.
- Accuracy: headline 94.45% (dense 94.64%), badge "Only 0.19 points lower". Keep the digits-only network (97.83% vs 97.58%) as a small second row marked as a separate network that is not on the board. Remove "No accuracy lost" and "costs no accuracy".

Everywhere
- The top bar must be solid enough that page content never shows through it when scrolling.
- Fix the outdated live_board text in scripts/export_dash.py and regenerate hw.js.
- Add tests that fail if the text shown on screen contains 1227, 1,227, 630 as a cycle count, 48.7%, 30.3%, 1.377, "88 vs 91", 23.0%, "No accuracy lost" or "basys3_demo.bit" as the main instruction. Live v3 readouts are exempt. Update existing tests that expect the old content; don't weaken the honesty checks.

=== PART 3: merge the hologram into the Demo page ===
Look
- My one complaint about the prototype: it looks split into two halves, with a visible vertical edge where the left panel meets the darker hologram area. Remove it. One continuous background with the same colour and diagonal pattern behind both sides, a transparent canvas, and the glow fading out softly on all sides. No seam, border or colour step. Fix it in holo_demo.html too. Everything else about the look stays: I love it.
- Fit it into the existing Demo page so the drawing pad, buttons, hologram and answer work together at 1280x800 without scrolling during the replay. Keep all existing Demo features and the existing button names.

Behaviour, using the same holo.js in both pages
- The 3D board forms only after a real successful ping. It dissolves when the board disconnects.
- When I send a drawing to a v4 board: send the frame immediately as now, play the 6.5 s replay, and hold the answer until the reveal. Use the real predictions, scores and cycle counts from the reply, labelled MEASURED ON THE BOARD, never the "recorded 30 Nov" text. Take the 2:4 vs dense finish ratio from the real cycle counts.
- Timeout, bad reply or USB drop: stop the replay at once, show the existing error, never show an answer.
- v3 board: form the board but skip the whole-CNN replay, because that design runs only the fc layer. Show the result as now.
- No board: simulation mode works as today, with no hologram board.
- Skip button, Esc or a click on the hologram jumps to the answer. "Same answer" only when both predictions are equal.
- Stop rendering when another page or tab is showing. If WebGL is missing or holo.js fails, the Demo page must still work fully without it.
- Keep the "slowed-down replay, stages not to scale" line. Say "pixel data", never "bitstream", for the moving bits.

Fake board for testing
- index.html?fakeboard=4 and ?fakeboard=3 use a fake serial port in a new separate file, going through the real board.js code path. Without the parameter the file must do nothing.
- With it, a large banner that cannot be hidden says "FAKE BOARD: TEST MODE, NOT HARDWARE", and results are labelled FAKE BOARD, never MEASURED ON THE BOARD.
- Add test cases for a USB drop in the middle of the replay, no reply, a bad reply, and two different predictions.

=== PART 4: go through every page, debug and fix ===
Use a headless browser from file://. Open Welcome, Guide, Demo, Hardware (every tab and table), How it works (every step) and Pipeline (play, step, restart, speeds, all 8 stages).
- Sizes: 1280x800, 1366x768, 1920x1080 and 390 px wide. Also test reduced motion.
- Look at the screenshots yourself: overlaps, clipped letters, text outside cards, seams, unreadable text, empty areas, things under the top bar.
- Click every button, link and tab. No console errors, no broken navigation.
- Check every number and label on every page against results/evidence. Pages must not contradict each other.
- Demo: simulation, fake v4, fake v3, skip, Esc, USB drop, no reply, bad reply, different predictions, 10 drawings in a row, and leaving the page in the middle of a replay and coming back.
- Fix what you find in the dashboard files, then do a full pass again. Stop when a pass is clean, or after 4 passes, and list what is left.

=== PART 5: final checks ===
1. scripts/test_dashboard_v4.js in full: all pass, selftest 64/64.
2. xsim bit-exact check: python scripts/regress.py -k nn (xsim only, never iverilog): all selected tests pass.
3. git diff --stat dash-before-holo: no verified module changed.
4. Save the output of 1 to 3 and the Part 4 results to results/evidence/dash_final_check.log (UTF-8), and final 1920x1080 screenshots of every page, tab and replay stage to results/evidence/dash_final/. My report will use these screenshots, so don't use fake-board ones for anything that looks like a hardware result.
5. Update the dashboard lines in CLAUDE.md. Commit. Do NOT push.
6. Open the dashboard for me in Edge, with file:///D:/Shoumik/wt-phase3/dashboard/index.html?fakeboard=4 as the address.

FINAL REPORT, also saved at the top of dash_final_progress.md:
1. NUMBERS THAT DIFFER from this message
2. Anything skipped, not working or not verified
3. Decisions you took for me
4. Commits, and test counts with log lines
5. What I must test with the real board
Then stop.
