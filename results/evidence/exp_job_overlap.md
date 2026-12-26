# Experiment: overlapped core jobs (stage 1)

Branch `exp-job-overlap` from tag `phase4-final` (`d250339`), worktree `D:\Shoumik\wt-exp`, 2026-12-26. Not pushed.
Not done, as agreed: board, power or energy runs, place and route, loader changes. The Phase 4 design stays the reference.
Files named without a folder are in `results/evidence/exp_job_overlap/`.

**Result: all gate conditions pass.** The 2:4 model alone needs 17567 cycles (Phase 4: 23429), 30.2% fewer than the dense
model alone (Phase 4: 24.5%), with 10 LUTs less than Phase 4 and the same WNS after synthesis.

## 1. Gate (fixed before the work, not changed)

| Condition | Limit | Result | Verdict |
|---|---|---|---|
| 2:4 alone (MODE 2), cycles, SIMULATION | <= 19900 | **17567** | PASS |
| 2:4 vs dense, one model alone, COMPUTED 17567/25165 - 1 | <= -27.0% | **-30.2%** | PASS |
| `stagec_top` Slice LUTs, VIVADO REPORT (out-of-context synthesis) | <= 1650 (1500 + 10%) | **1490** (-0.7%) | PASS |
| WNS at 10 ns, VIVADO REPORT (out-of-context synthesis) | >= 0 | **+2.586 ns** | PASS |

Cycles run from `run` to `done`, counted as in the Phase 4 figures 31026 / 23429 (`TOP_DONE` lines). The design's own counters
`cyc_d` / `cyc_s` stop one clock earlier (25164 / 17566).

## 2. Is the idea right? Where the clocks of a job go (from the RTL)

`sparse_mac` has three stages (operand registers, product, accumulator) and `clear` passes through the same three. So a clear on
one empty beat resets the accumulator after the last beat of the old job and before the first beat of the new one.
The old job's `acc` is then final for exactly one clock.

Phase 4 job of L beats, clock 0 = `c_go` high:

| Clocks, dense core | Count | What | Needed when jobs overlap? |
|---|---|---|---|
| 0 | 1 | go accepted (`accel_ctrl` S_IDLE) | no |
| 1 | 1 | clear (S_CLEAR) | yes: the one empty beat |
| 2 | 1 | start (S_KICK) | no |
| 3 .. L+2 | L | reads | yes |
| L+3 | 1 | last beat enters the MACs | no, pipeline |
| L+4 | 1 | reader done | no |
| L+5 .. L+7 | 3 | drain; `acc` is final from L+6 on | no, pipeline |
| L+8 | 1 | done, runner captures | no |
| L+9 | 1 | runner S_GO | no |

The sum is L + 10. The 2:4 reader has one more stage (weight and index first, then activation): L + 11.

| Job | L | Phase 4 | Overlapped: job limit L + 1 | Loader, clocks per patch | Now, accept to accept |
|---|---|---|---|---|---|
| conv1, both models | 9 | 19 | 10 | 13 (9 rows + 4) | 13 (**loader is the limit**) |
| conv2 dense, 2 jobs per patch | 72 | 82 | 73 | 76 per patch (72 + 4) | 73 (jobs are the limit, 146 per patch) |
| conv2 2:4, 2 jobs per patch | 36 | 47 | 37 | 76 per patch | 37 and 39 = 76 per patch (**loader is the limit**, jobs need 74) |

The last column is SIMULATION (`TOP_PERIODS` in `ov_top.log`).

## 3. Cycles per layer, before and after

SIMULATION. Runner start to done, one model alone; "FC + control" is COMPUTED as total minus the two conv layers.
Before: `../phase4_step1_stagec_top_mode1.log`, `..._mode2.log`, totals from `../phase4_step1_mode1_bounds.log`, `..._mode2_bounds.log`.

| | Dense before | Dense after | 2:4 before | 2:4 after |
|---|---|---|---|---|
| conv1 | 12873 | 8819 | 12873 | 8819 |
| conv2 | 16492 | 14697 | 9492 | 7696 |
| FC + control | 1661 | 1649 | 1064 | 1052 |
| **Total** | **31026** | **25165** (-18.9%) | **23429** | **17567** (-25.0%) |

Both models running (MODE 0, `cyc_d` / `cyc_s`): 43899 / 36302 before, 33984 / 26386 after; COMPUTED 26386/33984 - 1 = -22.4% (before -17.3%).
Sources: `TOP_CYCLES` lines in `ov_top.log` and `../phase4_step1_stagec_top.log`.
FC gains 12 clocks (3 jobs, 4 clocks each) because the result arrives without the drain and done states; `fc_runner.v` is unchanged.

Both models save almost the same number of clocks: 5861 (dense) and 5862 (2:4). The better percentage (-24.5% -> -30.2%) comes from
removing the same overhead from both totals, not from more sparsity.

## 4. The change

New files; no verified module was edited: `accel_ctrl_ov.v`, `stream_rd_ctrl_ov.v`, `stream_rd_24_ov.v`, `accel_top_ov.v`,
`accel24_top_ov.v`, `conv_runner_ov.v`, `stagec_top_ov.v`. `sparse_mac`, `pe_array`, `patch_gen`, `requant_pool` and `fc_runner` are
used unchanged, with the same weights.

- **Handshake.** `go` is held until `rdy`. A job is accepted at the earliest one clock after the last weight read of the job before.
- **Capture.** `res_v` marks the one clock in which `acc` is final (last beat + 3). The runner captures there.
- **Serializer.** The old rule "every job takes at least 17 clocks" is gone. The core counts the clocks since the last read and
  holds `rdy` back until the next result would come at least 8 clocks after the previous one. This works for any length >= 1.
- **Banks.** A bank is released by the last activation read of its last pass. The job carries its own tag (pass, window
  position, bank), so the metadata of a reloaded bank is never read at capture time.
- Unchanged: row 2047 rule, `patch_gen` never stepped while busy.
- New limit: a job of length 0 is never accepted (`go` would wait for ever). No runner uses it.

## 5. Checks (SIMULATION, xsim)

- Whole CNN, MODE 0 / 1 / 2, 20 images, both models: every score, prediction and feature map bit-exact; all bank monitors 0;
  weight rows unchanged; no activation load outside row 2047; no step while busy (`ov_top.log`, `ov_top_mode1.log`, `ov_top_mode2.log`).
- Cores alone (`ov_core.log`): 4000 random jobs per core, lengths 1..80 (dense) and even lengths 2..80 (2:4), back-to-back and with gaps, 1000 of them
  very short. Sums compared with the testbench's own copy of the memories; accept distance exact.
- Full regression: `python scripts/regress.py -j 4`, 44/44 passed, 0 skipped (`regress_full.log`). The result lines of the
  40 original tests, cycle counts included, are identical to `../phase4_regress_plain.log`. `-j` (new) only runs tests side by side.
- Mutations (`mutations.log`): the three unmutated baselines pass, and all six broken copies are caught by the named counter.

| Mutation | Monitor that must see it | Count |
|---|---|---|
| result pulse one clock late | capture on the right clock (`e_cap`) | 24000 |
| no empty beat between jobs | beats of one job added to another (`e_mix`) | 4928 |
| result spacing removed | serializer overlap (`e_ser`), short jobs | 8790 |
| serializer at half speed | serializer overlap (`e_ser`), whole CNN | 1351 |
| bank released after pass 0 | load into a bank still needed (`a_load_into_read_bank`) | 6662 |
| last-read pulse too early | read count per job (`e_r`) | 406 |

With the early bank release, the scores of the tested image are still right. Only the bank monitor shows the fault
(6662 loads into a needed bank, 196 jobs on an incomplete bank: `mutation_bank_released_early.log`).

## 6. Synthesis, out-of-context, 10 ns (VIVADO REPORT)

Same script (`scripts/synth_ooc.tcl`), same machine, both designs synthesised on 2026-12-26.

| | Phase 4 `stagec_top` | `stagec_top_ov` |
|---|---|---|
| Slice LUTs | 1500 | 1490 |
| Slice Registers | 1553 | 1569 |
| Block RAM Tile | 26 | 26 |
| DSPs | 18 | 18 |
| WNS | +2.586 ns | +2.586 ns |
| Latches | 0 | 0 |

Sources: `synth_*_util.rpt`, `synth_*_timing.rpt`, `synth_*.log` (`OOC_SYNTH` line). The worst path is the same in both designs
(`u_fD/lane_reg` to `u_fD/best_reg`, in the unchanged FC runner), so the equal WNS says nothing about the new paths except that they are not worse.
Each design gives the known warning about the unused bit `base_g[9]`.

## 7. What the reviews and first runs caught

- RTL review: no defect. Test review, two rounds: no must-fix. Two optional points were taken up: unknown (X) operands now count as an
  error, and the accept distance is now checked for short jobs too.
- The first `ov_core` run failed (`e_left=1 e_ser=1`). Cause: the testbench ended 64 clocks after the last accept, but a job can have
  80 beats. The wait is now 160 clocks; no check was loosened.
- The first mutation run missed the early bank release. It was tested in MODE 2, where it has no effect: the loader (76 clocks) is slower than
  the jobs (74), and the cycle counts were identical. It now runs in MODE 1, where it is caught.
- The two failed first runs above were test-side faults; their logs were overwritten by the reruns and are not kept.
- Design attempts used: 1 of 3. The RTL was not changed after its first version.

## 8. Limits

- Timing is after synthesis only. There is no place and route, no board build and no board run of this design.
- No energy figure exists for this design. The Phase 4 energy results do not apply to it. Fewer cycles do not give the same
  percentage of energy: the same work is done in a shorter time.
- The loader limits conv1 and the 2:4 conv2. It was not optimised.
- The 2:4 conv2 has no spare clocks: the bank is released just when the loader needs it, so one extra clock there would slow every patch.
- The monitors look at the core pins and the capture register in simulation. They are not a formal proof.
