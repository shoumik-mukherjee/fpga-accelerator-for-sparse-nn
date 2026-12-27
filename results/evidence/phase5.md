# Phase5: new weights (messy B, seed 0) on the job-overlap design

Branch `phase5` from `exp-job-overlap` (`792afb1`), worktree `D:\Shoumik\wt-phase5`, 2026-12-27. **This bitstream has not run on the board.**
Files named without a folder are in `results/evidence/phase5/`. No RTL file was changed; only memory files, scripts and the dashboard are new.
Labels: cycles, bit-exact checks and monitors = **SIMULATION** (xsim); area and timing = **VIVADO REPORT**; percentages = **COMPUTED**;
accuracy and golden data = Python integer model, not xsim and not the board.

## 1. The network
Chosen in the accuracy study (branch `exp-accuracy`, `results/evidence/exp_accuracy/step4_real.md`). Copies in `D:\Shoumik\safe\messyB_s0\`, equal SHA-256:

| | file | SHA-256 |
|---|---|---|
| dense | `M_B_s0_dense_last.pt` | `5761d4acdaf79d6189d4499ec7717d90e7dd9216cf317525231371ce02a71d19` |
| 2:4 | `M_B_s0_s24_last.pt` | `9a0d068a3a5efaf372c75b229968d765e184104c5b6811c0dcf6009fd9596f07` |
| calibration | `calib_2000.npy` | `91e2f98282de7fdf38bddfbe5c4f00af2458e5b926e3a5953aea1ba4fe1422a8` |

The calibration images (first 2,000 training images of the study) are part of the network: the activation scales, so M, S and B, come from them.
Same layers and sizes as before, conv1 dense in both models.

## 2. Export (`python/export_phase5.py`, `export.log`)
- It runs the unchanged `python/cnn_24.py` with other checkpoints, calibration images and output folders. New folders only: `board/mem_phase5/`,
  `vivado_nn24/stagec_phase5/`, `vivado_nn24/web_phase5/`. `board/mem/` and the older golden data are not touched.
- The exported integer network gives exactly the counts of the study's one test-set run: 18986 (dense) and 18859 (2:4) of 20000 right.
  This repeats that result; nothing was chosen with it.
- 20 stored images by the existing rule (first test image of each class that both models get right). Images 0, 3 and 5 are other pictures than before.

| Check | Result | Source |
|---|---|---|
| Weights, scales, M, S, B worked out again with numpy from the checkpoints | equal | `check_numpy.log` |
| FC memory files read as the cores read them, 800 scores and 40 predictions | equal | `check_numpy.log` |
| Every layer of the golden dumps, 20 + 64 images, numpy only | PASS, 0 failing | `check_step1.log` |
| Conv memory files replayed job by job | PASS, 0 failing | `check_step2.log` |
| Exported network against the study's own integer model (one-off comparison, script not kept) | equal | `check_study_model.log` |

Limits of `requant_pool.v` (needs 2^13 <= M <= 2^14, 1 <= S <= 30). "Largest sum" is the largest |acc + B| that the weights allow, for any input. Every sum up to it
was compared with the exact formula: all equal (`check_numpy.log`).

| | M | S | largest sum (limit 2^24 = 16777216) |
|---|---|---|---|
| dense conv1 / conv2 | 10643 / 15665 | 20 / 21 | 55866 / 169565 |
| 2:4 conv1 / conv2 | 10193 / 9966 | 20 / 20 | 51738 / 128988 |

## 3. Simulation (SIMULATION, xsim)
All result lines of the three whole-CNN runs are the same as in the experiment with the old weights, except the file paths and dates.

| Run, 20 images | Cycles dense / 2:4 | Errors | Source |
|---|---|---|---|
| MODE 0, both models | 33984 / 26386 | 0 in scores, predictions, feature maps, all monitors | `ov_top.log:134` |
| MODE 1, dense alone | 25165 | 0, all monitors 0 | `ov_top_mode1.log:136` |
| MODE 2, 2:4 alone | 17567 | 0, all monitors 0 | `ov_top_mode2.log:136` |
| Board top, stand-alone | 33984 / 26386 | 0 | `board_exp.log:139` |
| Board top, over UART | 33984 / 26386 | 0 | `board_exp_uart.log:143` |

Full regression with the new weights (`python scripts/regress.py --data phase5 -j 4`): **46/46 passed**, 0 skipped (`regress_new_weights.log`).
The same command without `--data` (old weights, checks the changed script): **46/46 passed**, 0 skipped (`regress_old_weights.log`).

## 4. Bitstream (VIVADO REPORT, routed, 100 MHz)
`board/out/phase5/basys3_phase5.bit`, copy in `D:\Shoumik\safe\phase5\`. SHA-256 `9564e97b757bbfae96ccbcf39cb471c6d81e19adf5c9543acc12ced6abf15866`.

| | Experiment, old weights | Phase5 | Source (phase5) |
|---|---|---|---|
| WNS / WHS | +1.316 / +0.032 ns | **+1.436 / +0.024 ns** | `board_build_timing.rpt:141` |
| Slice LUTs | 1817 | 1822 | `board_build_util.rpt:35` |
| Slice Registers | 1995 | 2001 | `:40` |
| Block RAM Tile | 30.5 | 30.5 | `:106` |
| DSPs | 18 | 18 | `:121` |

Timing is met, 0 failing endpoints. No latches. Same DRC warnings (2 x DPIP-1, 2 x DPOP-2) and the same kinds and numbers of synthesis warnings as the experiment build.

## 5. Dashboard (this branch only)
- New weights and self-test data; `node scripts/test_dashboard_v4.js`: ALL PASS, self-test 64/64, the page's 800 scores equal the golden scores that the RTL
  matched on the 20 stored images (`dash_node.log`). Fake board in headless Edge: 21 PASS (`dash_fakeboard.log`). Page pass at 1500x940: no problem (`dash_pages.log`).
- All energy figures are replaced by "being updated". Cycles, area and timing come from the files above (`python scripts/export_dash.py`; its old options are gone).
- The page says that this design has not run on the board. That text must be changed after a passed board test.

## 6. Before using the board
- Steps: `docs/BOARD_TEST_PHASE5.md`. The experiment bitstream (old weights) has the same ping and the same cycles; **only the scores tell them apart**.
- Use the dashboard of this branch; the others hold the old weights.
