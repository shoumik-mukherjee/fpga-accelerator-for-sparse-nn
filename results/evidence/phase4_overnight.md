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
