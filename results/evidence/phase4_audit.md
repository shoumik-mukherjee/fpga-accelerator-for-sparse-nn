# Audit of the Phase 4 overnight run (2026-12-23 / 24)
**Update 2026-12-26: the Phase 4 whole-CNN energy was rerun with cell delays, see `phase4_power_gated.md`. The text below is unchanged.**

Read-only audit from logs and file timestamps. Nothing was rerun or changed. Paths: `L` = `results/evidence/phase4_step2_conv1_prune.log`,
`p4/` = `results/evidence/phase4_power/` (same content as the originals in `build/power_phase4/`, apart from line endings),
`b4/` = `build/power_phase4/` and `b3/` = `D:/Shoumik/wt-phase3/build/power_stagec_mc/` (both git-ignored).

## Main finding: the "SDF" simulations had no cell delays (WRONG in our reports)
- xelab was given the routed netlist and its SDF, but skipped the annotation of **every cell**: "Unable to find hierarchical path ...
  annotation will be skipped" (XSIM 43-3477). It still ends with "SDF backannotation was successful".

| Run | Cell entries in the SDF | Skipped | Log |
|---|---|---|---|
| Phase 4 MODE 1 | 2068 | 2067 | `b4/sim_m1_sdf/flow.log:37-2103` |
| Phase 4 MODE 2 | 3396 | 3395 | `b4/sim_m2_sdf/flow.log:46-3440` |
| Phase 3 MODE 1 / 2 | 2028 / 3326 | 2027 / 3325 | `b3/sim_m1_sdf/flow.log`, `b3/sim_m2_sdf/flow.log` |
| Phase 3 FC sign-off, 3 designs, img0 | 535 / 604 / 604 | 534 / 603 / 603 | `wt-phase3/vivado_nn24/signoff/sim_*_sdf_6ns_img0/flow.log` |
| Phase 3 FC matched clock, 3 designs, img0 | 536 / 605 / 605 | 535 / 604 / 604 | `wt-phase3/build/fc_mc/signoff/sim_*_sdf_6ns_img0/flow.log` |

  The one entry left is the top level, which holds the net (interconnect) delays.
- Independent check in the SAIFs (img0, conv1 and conv2, whole-CNN runs of both phases): every flip-flop output whose edge time can
  be derived switches 100 ps after the clock, the library default. None switches at its SDF value (303 to 362 ps).
- Net delays do seem to be applied: activity differs from the zero-delay run (MODE 1 img0 conv2: 1848812 vs 1214177 toggles on
  the 1520 common nets) and delays that are not multiples of 100 ps occur.
- What still holds: function (bit-exact, cycle counts), and static timing (WNS / WHS come from Vivado, not from this simulation).
- What does not hold: "SDF timing simulation" and "glitch-aware" as full statements. The simulation shows net delays only, so it is no
  proof that the netlist works with real cell delays, and the glitch part of the energy is not reliable.
- Effect on the energy figures: **unknown**. Phase 3 and Phase 4 used the same method, so they are comparable with each other, but
  -28.4%, -23.9% and the FC -30.8% all carry this problem. The missing cell delays could move them either way.
- The warnings were not copied into any committed evidence, and I did not notice them during the run.

## 1. Timeline
| Job | Start | End | Duration | Source |
|---|---|---|---|---|
| Training script | 21:53:57 | 23:05:26 | 71.5 min | `L:1,128` |
| Train A seed 0 | 21:54:34 | 22:17:15 | 1360 s (519 / 301 / 538) | `L:18,23` |
| Train B seed 0 | 22:18:03 | 22:32:20 | 856 s (260 / 270 / 326) | `L:30,35` |
| Train A seed 1 | 22:32:29 | 22:42:31 | 600 s (223 / 238 / 139) | `L:42,47` |
| Train B seed 1 | 22:42:40 | 22:48:49 | 369 s (123 / 117 / 128) | `L:54,59` |
| Train A seed 2 | 22:48:59 | 22:55:50 | 411 s (131 / 137 / 142) | `L:66,71` |
| Train B seed 2 | 22:56:00 | 23:05:24 | 563 s (126 / 116 / 321) | `L:78,83` |
| Stage B draft, compile + elaborate only | about 22:19 | 22:21:23 | about 2 min | scratch file times |
| Board testbenches (2 in parallel) | about 23:06:34 | 23:06:57 | 23 s | `phase4_stagec_board_tb.log:2-4`, scratch log time |
| Mutation (row 2047) | about 23:06:34 | 23:06:52 | 18 s | `phase4_step1_mutation_row2047.log`, scratch log time |
| Board build | 23:07:09 | 23:09:14 | 125 s | `phase4_stagec_build.log:7,1621` |
| Power MODE 1: build | 23:09:27 | 23:10:43 | 76 s | `p4/flow_m1.log:7`, `run.bat` time |
| - RTL simulation | 23:10:43 | 23:10:54 | 12 s | `p4/flow_m1.log:1690-1691` |
| - SDF simulation | 23:10:55 | 23:45:02 | 2047 s | `p4/flow_m1.log:1698-1699` |
| - zero delay, 10 ns / 0.5 ns clock | 23:45:02 | 23:46:24 | 55 / 27 s | `p4/flow_m1.log:1706-1714` |
| - report_power, 66 windows | 23:46:24 | 23:47:06 | 42 s | `p4/flow_m1.log:2400` |
| Power MODE 2: build | 23:47:07 | 23:48:54 | 107 s | `p4/flow_m2.log:7`, `run.bat` time |
| - RTL simulation | 23:48:54 | 23:49:06 | 12 s | `p4/flow_m2.log:1710-1711` |
| - SDF simulation | 23:49:06 | 00:37:49 | 2923 s | `p4/flow_m2.log:1718-1719` |
| - zero delay, 10 ns / 0.5 ns clock | 00:37:49 | 00:38:53 | 32 / 32 s | `p4/flow_m2.log:1726-1734` |
| - report_power, 66 windows | 00:38:53 | 00:39:42 | 49 s | `p4/flow_m2.log:2440` |
| Power summary | 00:39:43 | 00:39:50 | 7 s | `p4/summary.log:7,441` |
| Clock trial 9.0 ns | 00:40:13 | 00:42:01 | 109 s | `phase4_clock_trial_p9.0_run.log:7,1545` |
| Clock trial 8.5 ns | 00:42:02 | 00:43:43 | 102 s | `phase4_clock_trial_p8.5_run.log:7,1548` |
| Plain regression, 40 tests | 00:44:18 | 00:48:48 | 270 s | `phase4_regress_plain.log:44-45`, file times |
| Last commit (73e3da0) | 00:49:21 | | | git |

**Overlaps.** (a) The stage B compile and elaboration ran during training B seed 0. (b) The two board testbenches and the mutation ran at
the same time, about 18 s. Both go against "one heavy job at a time". The six trainings, the builds, power runs, trials and the
regression did not overlap.

**Trainings finished 1.5 h early.** The 00:35 forecast assumed that all six take as long as A seed 0 (1360 s). Later runs took 369 to 856 s
for the same work. The cause of the slow start is NOT PROVEN; other load on the PC (video encoding) is likely.

**Power run: 90 min against 3 h 22 min.** Nearly all of the difference is the SDF simulation: 4970 s against 11559 s.
| | Phase 3 | Phase 4 | Why |
|---|---|---|---|
| Cycles per image slot, MODE 1 / 2 | 50000 / 42000 | 34000 / 26000 | the design is faster: 32% / 38% fewer cycles to simulate |
| Seconds per image, MODE 1 | 125 to 357 | 95 to 107 | SAIF file times |
| Seconds per image, MODE 2 | 222 to 581 | 136 to 149 | SAIF file times |

- PROVEN: fewer cycles. That alone gives about 2685 / 4711 s (COMPUTED: 3949 x 0.68, 7610 x 0.619); the runs took 2047 / 2923 s.
- PROVEN that Phase 3 ran unevenly: in MODE 1 its images slowed from about 130 s to 174-357 s at about 13:13, when the charger was
  unplugged (Windows event 105 at 13:13:50); the slowest MODE 2 images also follow an unplugging (15:36:34).
- NOT PROVEN: why Phase 3 MODE 2 was slow on mains power too. Files show other work then (browser tests 13:51-14:07, board 14:52).
- No image, window or check was dropped (section 2).

## 2. Power run
| Check | Result | Evidence |
|---|---|---|
| Built from step 1 RTL | PROVEN | `git diff 560b879` is empty for `rtl_nn`, `board/mem`, the testbench and the BUFG wrapper. Newest RTL file 21:02:01, builds 23:09:27 and 23:47:07. Both logs read `wt-phase4/rtl_nn` (`p4/flow_m1.log:136,162`, `p4/flow_m2.log:136,162`). The netlists contain the new loader state machine `FSM_onehot_ls`; the Phase 3 netlists do not |
| Script version | PROVEN | `power_phase4.tcl` last changed 23:06:13, before the run. It was committed at 23:12:32 (`bdaef44`), during MODE 1, with identical content |
| Routed netlist and SDF given to the simulator | PROVEN | `b4/sim_m1_sdf/run.bat:3,5`, `b4/sim_m2_sdf/run.bat:3,5`; netlist written after route_design |
| SDF delays applied | **WRONG** | cell delays skipped, see the main finding |
| 20 images, errs=0, done 31026 / 23429 | PROVEN | `p4/flow_m1.log:1694,1700`, `p4/flow_m2.log:1714,1720` |
| SAIFs and windows | PROVEN | per mode 66 SAIFs (60 SDF + 6 zero-delay) and 66 power reports, same as Phase 3; 132 in total |
| All new, none reused | PROVEN | SAIF times 23:12:04 to 23:46:23 and 23:51:02 to 00:38:52; 66 of 66 hashes per mode are unique, 0 shared with Phase 3; no "reusing" line in the logs |
| Nets annotated from SAIF | PROVEN | 100% in all 120 SDF windows (2793/2793 and 4784/4784); 99% in all 12 zero-delay windows (2773/2793 and 4760/4784) |
| One BUFG | PROVEN | `p4/m1_clock_util.rpt:34,50`, `p4/m2_clock_util.rpt:34,50` (934 / 1572 loads). The `buffers=none` log line is a faulty query |
| WNS / WHS | PROVEN | MODE 1 +1.547 / +0.036 ns (`p4/flow_m1.log:1480`), MODE 2 +1.594 / +0.020 ns (`p4/flow_m2.log:1500`) |

**Script differences** (`diff power_stagec_mc.tcl power_phase4.tcl`): header comments; image slots 50000/42000 -> 34000/26000;
output folder; one added line that stops below 99% matched nets. Unchanged: 20 images, 3 windows per image (their lengths come
from the RTL run), time scaling (20x, 0.5 ns analysis clock, x0.05), 10 ns clock, BUFG wrapper, default synth / place / route,
40 C junction temperature.

**Energy recomputed from the 120 raw SDF power reports** (Dynamic row x 0.05 x window length, mean of 20 images, nJ, COMPUTED):
| | conv1 | conv2 | fc | Total | In phase4_overnight.md |
|---|---|---|---|---|---|
| MODE 1 (dense) | 3721.87 | 5944.49 | 398.16 | 10064.52 | 10064.52 |
| MODE 2 (2:4) | 3819.39 | 3171.37 | 213.67 | 7204.44 | 7204.44 |
| 2:4 vs dense | +2.6% | -46.7% | -46.3% | **-28.42%** | -28.4% |

PROVEN: the arithmetic matches. phase4_overnight.md gives only totals; the layer values match `phase4_power.md`. The same method on the
Phase 3 reports gives 10465.98 / 7969.79 nJ, as published. Static power is 0.078 / 0.079 W in all SDF windows, so the totals including
static (34264.8 / 25713.4 nJ, -25.0%) also match. The activity behind all of these has the problem in the main finding.

## 3. Training
| Check | Result | Evidence |
|---|---|---|
| 6 checkpoints, all different | PROVEN | SHA-256 starts: A0 dc703d20, A1 e22272ad, A2 da455774, B0 c8ae39b1, B1 633a1f49, B2 5d327e32 |
| 3 epochs each | PROVEN | 3 epoch lines per run in `L`, 3 epoch times in each checkpoint |
| Full training set (210,000 images) | PROVEN from code and log | `L:4`; `train()` in `python/cnn_24.py` (unchanged) loops over a permutation of all images. The number of batches is not logged |
| Seeds 0, 1, 2 for A and B | PROVEN | checkpoint metadata and `L`; the final random state is the same for A and B of a seed and differs between seeds (`L:23,35,47,59,71,83`) |
| Original models unchanged | PROVEN | hashes now = before = after (`L:2-3,126-127`) = the copies in wt-phase3; files dated 2026-10-31 |
| Pruning pattern | PROVEN | conv1 zeros: 0 of 72 in A, 32 of 72 in B; conv2 and fc half zero in all six |

## 4. Board bitstream
| Check | Result | Evidence |
|---|---|---|
| Built overnight | PROVEN | `basys3_phase4.bit` written 23:09:05, SHA-256 827ec687... |
| Commit | PROVEN, with a note | RTL, ROMs and constraints equal `560b879`. HEAD was `f173cab` (no RTL change). The build script was not yet committed; it went in with `bdaef44`, unchanged since 23:06:13 |
| Both board testbenches passed before the build | PROVEN | `phase4_stagec_board_tb.log:2-3`, finished 23:06:57, build started 23:07:09; no RTL file changed after 21:02:01. Only the summary lines remain, the detailed logs were overwritten by the regression. Full logs of the step 1 runs: `phase4_step1_board_stagec.log:123`, `phase4_step1_board_stagec_uart.log:127` |

## 5. wt-phase3 (nothing changed there)
- `readme_claude_md_update.log`: 5 added lines, the output of the successful `git push origin el-phase3` of 2026-12-09 22:41
  (6a17b3e..6f4287a), marked "not committed".
- Ahead of origin by 2 commits: `0498089` paper fact check evidence, `e255b1b` board hierarchical utilization (both 2026-12-09).

## Corrections needed
`phase4_overnight.md`:
1. Stage D and the "Not verified" list: "SDF simulation bit-exact" must say that only net delays were applied, not cell delays.
2. Stage E ended 00:43:43, not 00:45. The regression started 00:44:18, not 00:46. The run ended 00:49:21, not 00:50.
3. Missing: the two overlaps in section 1.
4. Missing: the laptop ran on battery from 22:25:01 to 23:05:12 (Windows event 105). Only the plugged-in sleep settings had been changed.

`phase4_power.md`: the same SDF correction; and all 12 zero-delay windows matched 99%, not "99% or 100%".

Phase 3 evidence, CLAUDE.md, dashboard and documents: every "SDF sign-off" or "glitch-aware" statement for the whole CNN and the FC
layer has the same problem.
