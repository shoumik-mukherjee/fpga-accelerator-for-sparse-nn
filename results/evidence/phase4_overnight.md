# Phase 4 overnight run (2026-12-23 to 2026-12-24)

## Log
- 22:14 Start. Power scheme 381b4222-f694-41f0-9685-ff5bb260df2e (Balanced). Plugged-in values before any change:
  sleep after 418 s (0x1a2), hibernate after 2147482265 s (0x7ffffa99). Set both to 0 for the night.
  Restore: `powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE 418`,
  `powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE 2147482265`, `powercfg /setactive SCHEME_CURRENT`.
- 22:21 While the training runs (A seed 0 done, 1360 s), stage B code was drafted in a scratch copy and only compiled and
  elaborated (0 errors, 0 warnings). Nothing of it is in the repo; it is used only if stage A passes.
- 23:01 The waiter (not the training) was stopped by the system for low memory; ffmpeg jobs of another program were using it. Training unaffected.
- 23:05 **Stage A: rule NOT passed.** Mean integer-only drop 0.320 points, limit 0.3 (`phase4_step2_conv1_prune.log:123,125`).
  Decision: conv1 stays dense; stage B skipped; C, D and E use the step 1 design with the existing weights (`board/mem`).
  The unused stage B draft (compiled only, never simulated) is kept outside git in `build/stage_b_draft/`.
- 23:07 Extra check: a mutation on a scratch copy (conv1 weight base at row 2043) makes the row-2047 monitor (d) fire 13500
  times (`phase4_step1_mutation_row2047.log`). In step 1 this monitor had only been seen at 0.
- 23:09 **Stage C: PASS.** Board testbenches bit-exact, bitstream built in 127 s, timing met (`phase4_stagec_board.md`). Not programmed.
- 23:09 Stage D started: MODE 1, then MODE 2, detached.
- 00:40 **Stage D: PASS.** SDF simulation bit-exact 20/20 in both modes. Dynamic energy 10064.52 (dense) vs 7204.44 nJ (2:4), -28.4%
  (Phase 3: -23.9%); including static -25.0% (Phase 3: -16.9%). `phase4_power.md`.
- 00:45 **Stage E: PASS (trial).** Timing met at 9.0 ns (WNS +0.587) and 8.5 ns (WNS +0.602). `phase4_clock_trial.md`.
- 00:46 Decision: one plain `python scripts/regress.py` run, because the 40/40 of step 1 came from a parallel front end around the
  same tests. Not required by a stage (it was part of stage B), but there is time.
