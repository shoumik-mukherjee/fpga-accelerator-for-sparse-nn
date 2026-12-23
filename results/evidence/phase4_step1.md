# Phase 4 step 1: load the next patch while the core computes (conv layers)

Change: `conv_runner` uses two activation banks (rows 0.. and 128..). The next patch loads into one bank while the core
computes from the other. The bank is selected with the cores' existing inputs (`base_d` 0 / 128, `base_g` 0 / 32). The cores,
`patch_gen`, `requant_pool` and `fc_runner` are unchanged. Files below are in `results/evidence/`, prefix `phase4_step1_`
unless a full name is given. The board was not used and no power run was made.

## Cost of one position before the change (SIMULATION, `baseline_split.log:76-79`, image 0)
| Layer | Period | Load | Job |
|---|---|---|---|
| conv1 (both models) | 32 | 13 | 19 |
| conv2 dense | 240 | 76 | 2 x 82 |
| conv2 2:4 | 170 | 76 | 2 x 47 |

## Clock cycles before and after (SIMULATION; change is COMPUTED = after / before - 1)
| | Before | After | Change | Source before | Source after |
|---|---|---|---|---|---|
| conv1, dense model | 21648 | 12873 | -40.5% | `baseline_split.log:83` | `conv_runner.log:109` |
| conv1, 2:4 model | 21648 | 12873 | -40.5% | same | same |
| conv2 dense | 24016 | 16492 | -31.3% | same | same |
| conv2 2:4 | 17016 | 9492 | -44.2% | same | same |
| MODE 0, dense model's last score | 68973 | 43899 | -36.4% | `baseline_regress.log:4` | `stagec_top.log:115` |
| MODE 0, 2:4 model's last score | 61376 | 36302 | -40.9% | same | same |
| MODE 1 (dense alone), run to done | 47325 | 31026 | -34.4% | `stagec_step6p_summary.log:345` (Phase 3) | `mode1_bounds.log:75` |
| MODE 2 (2:4 alone), run to done | 39728 | 23429 | -41.0% | same | `mode2_bounds.log:75` |

2:4 vs dense, one model alone (COMPUTED): 23429 / 31026 - 1 = -24.5% (before: 39728 / 47325 - 1 = -16.1%).

Against the COMPUTED targets (12850 / 16400 / 9400): +0.2% / +0.6% / +1.0%. Where the cycles go (COMPUTED, exact):
conv1 676 x 19 + 13 + 16 = 12873; conv2 dense 100 x 164 + 76 + 16 = 16492; conv2 2:4 100 x 94 + 76 + 16 = 9492
(first load, which nothing can overlap, + 16 clocks of layer start and final drain). The job time is now the limit.

## Checks (SIMULATION)
- `tb_conv_runner`: 80 runs, 70080 values, errs=0, weight rows unchanged (`conv_runner.log:107-110`).
- `tb_stagec_top` MODE 0: 800 scores, 40 predictions, every map, errs=0 (`stagec_top.log:112-116`); MODE 1 and MODE 2: 400
  scores and 20 predictions each, errs=0 (`stagec_top_mode1.log:117`, `stagec_top_mode2.log:117`).
- Monitors (`tb/act_bank_mon.v`, on the core pins, one per core): (a), (b), (c), (d) and "leftover patch" all 0
  (`conv_runner.log:108`, `stagec_top.log:113`, `stagec_top_mode1.log:114`, `stagec_top_mode2.log:114`). The overlap is really
  exercised: 385560 (dense core) and 140580 (2:4 core) load clocks happened while that core was computing.
- Mutation, both banks forced to bank 0, on a scratch copy: both testbenches FAIL (`mutation.log:140,142,278,281`):
  (a) 526160, (b) 5940, (c) 32960. The conv1 outputs stayed bit-exact under this mutation, so for conv1 only the
  monitors catch it. (d) did not fire: this mutation does not touch weight addresses, so (d) has only been seen at 0.
- Board testbenches, simulation only: `board_stagec.log:123`, `board_stagec_uart.log:127`, errs=0.
- Regression: 40/40 passed (`regress_full.log:42`); baseline before any edit 29/29 (`baseline_regress.log:31`). Both were run
  through a small parallel front end that calls the `tests()` and `run_test()` of `scripts/regress.py`, several at a time.

## Out-of-context synthesis (VIVADO REPORT, `scripts/synth_ooc.tcl`, 10 ns, post-synthesis)
| | conv_runner before | after | stagec_top before | after |
|---|---|---|---|---|
| Slice LUTs | 417 | 430 | 1471 | 1500 |
| Slice Registers | 602 | 621 | 1513 | 1553 |
| Block RAM Tile / DSPs | 0 / 1 | 0 / 1 | 26 / 18 | 26 / 18 |

Sources: `synth_conv_runner[_before]_util.rpt:34,39,77,90`, `synth_stagec_top[_before]_util.rpt:34,39,77,92`.
Latches 0; WNS +3.328 ns (`synth_conv_runner.log:381`) and +2.586 ns (`synth_stagec_top.log:819`; +2.586 before,
`synth_stagec_top_before.log:808`). Warnings: conv_runner 0; stagec_top 1, "Port base_g[9] in module stream_rd_24 is
unconnected or has no load" (`synth_stagec_top.log:132`), which the old RTL also gives (`synth_stagec_top_before.log:132`).

## Old cycle counts in the repo
- Updated: `scripts/board_frame.py` (68973 / 61376 -> 43899 / 36302). It now fits a Phase 4 bitstream, not the Phase 3 one.
- No testbench hard-coded an old count.
- Left alone, because they describe the Phase 3 dashboard and board run: `scripts/test_dashboard_v4.js`,
  `scripts/test_demo_fakeboard.js`, `dashboard/`. Also left: the `SLOTS` comments in `scripts/power_stagec.tcl:30` and
  `scripts/power_stagec_mc.tcl:41` (the slots themselves are still long enough).

The Phase 3 energy figures belong to the old RTL and do not apply to this design.
