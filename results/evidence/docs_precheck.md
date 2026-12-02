# Docs pre-check (read-only), 2026-12-02

Worktree `D:\Shoumik\wt-phase3`, branch `el-phase3`, HEAD `76cd39e`. No files changed except this report; nothing committed, nothing pushed, board not touched.

## 1. git status
```
On branch el-phase3
Your branch is ahead of 'origin/el-phase3' by 33 commits.

Untracked files:
	board_stageA.zip
	board_stageB.zip
	dash_demo.zip
	dash_guide.zip
	dash_hardware.zip
	dash_how.zip
	dash_step1.zip
	dash_welcome.zip
	doodles20.zip
	results/evidence/stagec_step6p_m1_flow_try1_tclbug.log
	results/evidence/stagec_step6p_run1_killed_flow.log
	results/evidence/stagec_step6p_run1_m1_sdf_xsim.log
	train_longer.zip

nothing added to commit but untracked files present
```
No modified or staged tracked files. (This report itself is a new untracked file.)

## 2. Commits not on origin/el-phase3
Upstream exists: `origin/el-phase3` (`32057cc`). HEAD is 33 ahead, 0 behind.
```
76cd39e CLAUDE.md: §4 result sources by label (VIVADO REPORT / SIMULATION / MEASURED ON THE BOARD); §2 repo map lists Stage C RTL, board tools, test scripts
65f5138 CLAUDE.md §1: ping run by Claude Code; -11.0% as 61376/68973 - 1
37dfaa9 CLAUDE.md §1: board bring-up DONE (2026-11-30) with five evidence labels; FC results relabelled VIVADO REPORT / SIMULATION
eda9941 CLAUDE.md: utilization rule (Slice LUTs / Block RAM Tile rows, not cell counts)
c74f17a board_up.py: auto-detect the FTDI (VID 0403) serial port, --port override; program_board.tcl: exactly one Digilent target; offline tests; CLAUDE.md Demo recovery
bd1578a scripts: program_board.tcl (JTAG/SRAM only) + board_up.py (program + ping, BOARD READY line); CLAUDE.md Demo recovery
24f9ad0 cite single-model latency to stagec_step6p_summary.log:345 (export_dash.py, hw.js regenerated); CLAUDE.md five-label honesty rule; tests 29/29
e8435e9 dashboard: evidence badges MEASURED ON THE BOARD / VIVADO REPORT / SIMULATION / COMPUTED (+ DESIGN on Pipeline); no plain measured; badge tests 28/28
3f8827e dashboard: on-chip MACs -35.8% (171,872 -> 110,272) in the taglines, Hardware title 'bit-exact'; tests 25/25; correct earlier test counts (14, 21, 25)
2c6d037 dashboard: general taglines true for the whole CNN (-37.6% MACs computed, accuracy 94.64% -> 94.45%); tests 27/27
d0bcebd dashboard: record Stage C live drawing (user, Brave file://); 'Same answer' only when preds agree, sim never labelled board; Hardware page labels (25.6% computed Vivado estimate, verified on the Basys 3); tests 23/23
c84405a stage C step 7: dashboard picks protocol from ping version, v4 sends A5 02 pixel frames; offline tests 16/16
e72e7a5 evidence: step 18 Stage C UART frame rerun log (user, UTF-16 as captured); step 17 note points to it
7cb1fa8 evidence: step 17 fix cnn_24.py assert line reference
512a031 bring-up step 17: scripts/board_frame.py, Stage C UART pixel frames on hardware: 20/20 images, 800/800 scores bit-exact, bad checksum rejected
f9c0b02 bring-up step 16: scripts/board_ping.py; Stage C hardware results, ping 5a 00 47 4b 04 14 aa matches
bedf10d evidence: bring-up step 12, Stage C what-to-expect sheet; record Stage A/B hardware results
9876f0c evidence: bring-up step 3, bitstream identity and currency check (both current)
b0ab08c dashboard: Pipeline tab, animated step-by-step illustration of the whole-CNN flow
6942c5d dashboard: whole-CNN (Stage C) results on the Hardware page
1f06794 sim_waves.tcl: reopen the saved .wcfg after run all so its zoom and cursor apply
adefb3a sim_1 saved wave view: scripts/sparse_nn_accel.wcfg (zoom on first conv2 jobs), never overwritten
cdbd2ee sim_1 without NIMG generic, real xsim names for g_pe lanes, saved wcfg as xsim.view
88bb7cd rename project scripts: make_project.tcl, sim_waves.tcl; project vivado_proj/sparse_nn_accel.xpr
424254c demo_waves.tcl: real (escaped) top scope, all g_pe lanes, namespace-safe marker search
15eb8ac scripts: Vivado demo project (make_demo_project.tcl) + sim_1 waveform script (demo_waves.tcl)
7e6296b demo_gui.tcl: check every signal with get_objects before add_wave/get_value
f23d1cc demo_gui.tcl: find markers by stepping + get_value, DEMO_WARN on marker/zoom failure
d26a1f2 demo_gui.tcl: pass the -tclbatch path to xsim with forward slashes
b2972cd scripts/demo_gui.tcl: xsim GUI demo, dense core vs 2:4 core on mix20 conv2
fd5baac stage C step 6p: 2:4 whole-CNN energy, MODE parameter, power testbench
4de4e5a stage C step 6p: fast SAIF pre-pass + power-only option for power_stagec
f68b6b9 stage C step 6p: dense whole-CNN energy (partial)
```
Note: the remote-tracking ref is as of the last fetch; no fetch was run.

## 3. CLAUDE.md
No uncommitted changes: `git diff -- CLAUDE.md` and `git diff --cached -- CLAUDE.md` are both empty. CLAUDE.md is committed at `76cd39e` (not yet pushed).

## 4. Evidence files (`results/evidence/`)
| File | Exists | Size (bytes) | Tracked | Uncommitted changes |
|---|---|---|---|---|
| bringup_step16_stagec_hw.md | yes | 3721 | yes | none |
| bringup_step18_uart_frames_rerun.log | yes | 4060 | yes | none |
| board_up_test.log | yes | 1030 | yes | none |
| stagec_step6p_summary.log | yes | 40617 | yes | none |
| stagec_step6_util.rpt | yes | 11651 | yes | none |
| stagec_step6_timing.rpt | yes | 20331 | yes | none |
| mix20_eval.log | yes | 849 | yes | none |
| signoff.log | yes | 67341 | yes | none |

All 8 exist, are tracked (`git ls-files --error-unmatch`), and are clean. Three other step-6p logs in `results/evidence/` are untracked (listed in §1).
