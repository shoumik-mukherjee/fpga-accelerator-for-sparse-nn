# Paper fact check (2026-12-09)

Read-only check of 13 claims in the research paper against committed evidence. No RTL/TB/script change, no Vivado or
xsim run. The only command executed besides reading files was `python scripts/regress.py --list` (prints test names,
runs no simulation: `scripts/regress.py:375-378`). Paths are relative to `results/evidence/` unless they start with a
repo folder. Verdict per item: **CONFIRMED**, **CORRECT THE PAPER**, or **NOT FOUND**.

## 1. FC power study: model, task, images — CONFIRMED, with one detail to add
- Model: the **MNIST 10-class CNN**, FC layer **400 -> 10**. DESIGN: `python/cnn_24.py:3` (`--task mnist` (default) =
  "the 10-digit benchmark behind every reported power/energy number"), `:13` (`flatten 400 -> fc 400->10`), `:43`
  (default `mnist`), `:343` (`N, LEN = 8, 400`).
- **Detail to add:** the hardware computes neurons **0..7** only, the 8 PE lanes. DESIGN: `python/cnn_24.py:24`,
  `:343`, `:370`. Sign-off length is 400 (DESIGN: `scripts/signoff_nn24.tcl:21`).
- Weights per design:
  - fbase: the unpruned INT8 network (`wfull/dfull/expfull`), run on the pbase netlist. DESIGN: `scripts/signoff_nn24.tcl:8,32`; `python/cnn_24.py:27,397-399`.
  - pbase / pgated: the 2:4-pruned weights stored dense. DESIGN: `python/cnn_24.py:25,392`.
  - s24base / s24gated: the 2:4 compressed weights. DESIGN: `python/cnn_24.py:26,395-396`.
- Images: img0..4 are the **first 5 images of the MNIST test set** (torchvision `MNIST(train=False)`, `xte[:5]`).
  DESIGN: `python/cnn_24.py:46` (`--nimg` default 5), `:84`, `:366-367`.
  - Their labels are 7, 2, 1, 0, 4, each predicted correctly with `acc match OK`. SIMULATION (Python model, not xsim): `mnist_eval.log:13-17`.
  - That log is a re-export to a scratch folder from the same trained models (`mnist_eval.log:2-3,12`). The ignored build copies `vivado_nn24/cnn/img0..4/stats.txt` show the same labels; they are not committed.

## 2. Matched-clock FC run: power ratio, cycle ratio — CONFIRMED (1.348x, 0.513x, 0.692)
- Power during the job, s24base vs fbase, img0..4:
  - fbase: 14.40 / 14.70 / 14.16 / 14.64 / 14.52 mW.
  - s24base: 19.50 / 19.62 / 19.32 / 19.62 / 19.56 mW.
  - Source: VIVADO REPORT, `fc_power_mc/signoff.log:989-993` (also `:384-556`, `:684-856`).
  - Mean 14.484 vs 19.524 mW, ratio **1.348x**; per image 1.335..1.364x (+33.5..+36.4%, same lines). COMPUTED.
- Cycles: fbase window **409** (`run_cycles=408`), s24base window **210** (`run_cycles=209`). SIMULATION: `fc_power_mc/signoff.log:252-256` and `:293-297`.
  - Ratio 210/409 = **0.513x**. COMPUTED.
- Product: 1.348 × 0.513 = **0.692**. This equals the energy ratio, Σ E_s24 / Σ E_fbase = 205.00 / 296.20 = 0.692, i.e. −30.8% (`fc_power_mc/signoff.log:995`). COMPUTED.
- The paper's "~1.35x power, 0.51x cycles, product ~0.69" agrees.

## 3. FC builds: LUTs, registers, BRAM — CONFIRMED; the builds are **s24base vs pbase**, and old = matched-clock
| | s24base | pbase | Source (VIVADO REPORT) |
|---|---|---|---|
| Slice LUTs | 88 | 91 | `fc_power_mc/s24base_util.rpt:35`, `fc_power_mc/pbase_util.rpt:35` |
| Slice Registers | 417 | 350 | same files, `:38` |
| Block RAM Tile | 5.5 | 4 | same files, `:104` |
- The old (unbuffered-clock) reports `s24base_util.rpt` and `pbase_util.rpt` give exactly the same values at the same lines (35, 38, 104).
- The comparison is s24base vs **pbase**. fbase is not a separate build: it runs on the pbase netlist (`scripts/signoff_nn24.tcl:8,32`), so fbase utilization = pbase utilization.
- The matched-clock builds also contain 1 BUFGCTRL, which the old builds did not (`fc_power_matched_clock.md:28`).

## 4. WNS at 6.0 ns for every FC build — **CORRECT THE PAPER**: +1.102 ns is s24base only, not the minimum
All four matched-clock builds (VIVADO REPORT, `fc_power_mc/<build>_timing.rpt:141`, period 6.000 ns at `:154`):

| Build | WNS | WHS |
|---|---|---|
| pbase (= fbase, the same netlist) | **+1.202 ns** | +0.081 ns |
| pgated | **+0.507 ns** | +0.072 ns |
| s24base | **+1.102 ns** | +0.089 ns |
| s24gated | **+0.540 ns** | +0.099 ns |

- +1.102 ns is **s24base only**.
- The minimum over all FC builds is **+0.507 ns (pgated)**. Over the two sign-off designs (fbase/pbase and s24base) it is +1.102 ns. COMPUTED (min).
- Suggested wording: "worst setup slack +1.102 ns for the 2:4 FC core (+0.507 ns worst over all four FC builds)".
- The old unbuffered s24base build had +1.377 ns (`s24base_timing.rpt:141`). The old pbase/pgated/s24gated timing reports are not committed.

## 5. Full regression — CONFIRMED (38 of 38), with a caveat about its date
- `python scripts/regress.py --list` lists **38** tests, run 2026-12-09 for this check. The names include `nn_*` (10), `nn24_*` (10), `pnn_*` (2), `stagec_*` (5), `board_*` (4) and `bench_*` (3).
- Latest committed full run: `SUMMARY: 38/38 passed, 0 skipped, 0 failed in 261s`. SIMULATION: `regress_after_stagec_step6p.log:42`, header `:1` (`38 test(s), simulator=xsim`).
- That run is from commit fd5baac (2026-11-27).
  - It is also the last commit that touched `rtl_nn/`, `rtl/`, `board/rtl/`, `board/tb/`, `tb/`, `python/cnn_24.py` or `board/mem/` (`git log -1 -- <those paths>`).
  - Later runs were `-k nn` only: 23/23 (`readme_claude_md_update.log`, `final_check_phase3.log`).
  - A full 38-test run after the dashboard work would need xsim, so it was not run here.

## 6. Annotation of switching activity, matched-clock runs — CONFIRMED (at least 99%)
- Stage C: `SAIF annotation: lowest Design Nets Matched over all windows = 99 %`. VIVADO REPORT: `stagec_power_mc/summary.log:351`.
- FC, matched clock: every SDF power window matched **100%** (fbase and s24base, img0..4 and the zero-delay run).
  - VIVADO REPORT: `fc_power_mc/signoff.log:384,427,470,513,556,599,684,727,770,813,856,899`; summary `:1010` (`fbase 100% / s24base 100%`).
  - The 4-design runs in `fc_power_mc/power_cnn.log` and `fc_power_mc/power_nn24.log` print `strip ... matched 100%` on all 45 lines.
- Minimum over all matched-clock runs: **99%** (Stage C). COMPUTED.

## 7. saif_prep.py vs the old Tcl steps — CONFIRMED (byte-identical)
- `RESULT: 66 files, 66 byte-identical, 0 different -> PASS`, for both models. SIMULATION/tool check (tclsh + Python, no Vivado power): `stagec_step6p_saif_prep_check_m1.log:86`, `stagec_step6p_saif_prep_check_m2.log:86`.
- Each file is listed as `IDENTICAL` at lines 20-85.
- Scope: the check ran on the step-6p SAIFs, i.e. the earlier unbuffered-clock builds. It was not repeated on the matched-clock SAIFs. The same `scripts/saif_prep.py` was used there (`stagec_power_mc/flow_m1.log:356`).

## 8. board_up.py recovery time — **CORRECT THE PAPER**: 17 s is the JTAG programming step, not a timed power-cycle recovery
- `vivado exit code 0, 17 s`. MEASURED ON THE BOARD (Vivado programming step run by `board_up.py`): `board_up_test.log:11`.
  - That covers program_board.tcl only (launching Vivado, connecting, programming, the EOS check).
  - The ping that follows (`:12-22`) has no time printed.
  - The log records no total time for `board_up.py`.
- The log does not say this run followed a power cycle. A power-cycle recovery was never timed: **NOT FOUND**.
- Suggested wording: "reprogramming over JTAG took 17 s (Vivado step of board_up.py), followed by a ping".

## 9. Table IV counts — CONFIRMED, with a note on what "15,520" counts
| Claim | Evidence (SIMULATION) |
|---|---|
| 35,040 jobs, cores as conv engines | `STAGEC_CORES_RESULT: images=20 cases=35040 values=280320 errs=0 PASS`, `regress_after_stagec_step6p.log:31`. `cases` = the sum of the four job counts (conv1/conv2 × dense/2:4): `tb/tb_stagec_cores.v:171,175-176` (DESIGN) |
| 70,792 requant_pool cases | `RQP_RESULT: cases=70792 values_in=281032 errs=0 PASS`, `regress_after_stagec_step6p.log:32` |
| 31,040 patch_gen positions | `PG_RESULT: positions=31040 values=531360 errs=0 PASS`, `regress_after_stagec_step6p.log:33` |
| Mutant caught 15,520 times | `stagec_step4_mutation.log:3`: `order=15520` |
| Weight-row mutant corrupted 72 rows | `stagec_step5a_mutation.log:8`: `weight_rows_changed=72`, result `FAIL` at `:9` |

- **15,520:** this is the count of the dy/dx-swap mutant's **2x2-window-order** check failures.
  - The same run has `seq=265680 value=125720` failures (`stagec_step4_mutation.log:3`) and `errs=406920` in total (`:5`).
  - If the paper means "the window-order check flagged it 15,520 times", it is right. If it means "the testbench caught it 15,520 times", the total is 406,920.
- **72 rows:** the same weight-row run also flags `act_loads_not_row2047=38736` (`stagec_step5a_mutation.log:8`).

## 10. Table VII per-layer cycles, one model alone — CONFIRMED
| | conv1 | conv2 | fc | Total |
|---|---|---|---|---|
| dense (MODE=1) | 21,649 | 24,017 | 1,659 | 47,325 |
| 2:4 (MODE=2) | 21,649 | 17,017 | 1,062 | 39,728 |

- Per-layer cycles: SIMULATION (the cycle windows of the power runs), `stagec_power_mc/summary.log:387-392`.
- Cumulative layer ends: `MODE=1: 21649 45666 47324 47325`, `MODE=2: 21649 38666 39727 39728`. SIMULATION: `stagec_step6p_summary.log:345`.
- 45,666 − 21,649 = 24,017; 47,325 − 45,666 = 1,659; 38,666 − 21,649 = 17,017; 39,728 − 38,666 = 1,062. COMPUTED.

## 11. Round trip, UART share, Fig. 4 photo — partly **NOT FOUND**
- **96 ms per image, all 20 images.** MEASURED ON THE BOARD: `bringup_step18_uart_frames_rerun.log:4-23` (UTF-16).
  - This is the **pyserial** round trip from `scripts/board_frame.py`, **not the browser**.
  - Browser round trip: **NOT FOUND**. `stagec_step7_dashboard.md:83` only says it was *expected* to be about the same. No browser timing is committed.
- **~83 ms on the UART line.** COMPUTED: (787 + 171) bytes × 10 bits / 115200 baud = **83.2 ms**.
  - Frame sizes from DESIGN `board/rtl/basys3_stagec.v`:
    - `:9`: classify frame A5 02 + 784 pixels + checksum = 787 bytes.
    - `:13`: 171-byte reply.
    - `:7,21`: 115200 8N1, so 10 bits per byte.
  - It is a theoretical line time, not measured.
- **Fig. 4 photo showing 613 µs: NOT FOUND.**
  - No committed photo shows the 7-seg reading 0613.
  - The only committed board photo is in `holo_board_compare.png` (photo 2, with the 7-seg dark). The 12 photos from the zip are in the git-ignored `build/board_photos/` (`basys3_layout.md:3`).
  - The reading itself: `0689` dense / `0613` 2:4 µs. MEASURED ON THE BOARD (reported by the user): `bringup_step16_stagec_hw.md:22,49`.
  - Cross-check: 68973 / 100 = 689 and 61376 / 100 = 613 (`:49`). COMPUTED.

## 12. Board design hierarchical utilization — **NOT FOUND**
- No hierarchical utilization report of `basys3_stagec` is committed.
  - The board build writes only a flat `report_utilization` (DESIGN: `board/build_board_stagec.tcl:26`).
  - `stagec_step6_util.rpt` is flat: 1,797 LUT / 1,939 FF / 30.5 BRAM / 18 DSP for the whole design, at `:35,40,106,121`.
  - `stagec_step6_build.log:636-665` lists only the synthesis RAM mapping per instance (u_cnn, u_cnn/u_dense, u_cnn/u_s24), with no LUT/FF counts.
- So these are **NOT FOUND**: accel_top and accel24_top LUTs inside basys3_stagec; u_cnn 1,514 LUT / 1,513 FF / 26 BRAM / 18 DSP; u_rx 70; u_bcd 56.
- (A search for "1514" in `results/evidence/` hits only `power_nn24.log` and `signoff.log`, the FC flow, which are unrelated.)
- Checking these needs `report_utilization -hierarchical` on the routed board checkpoint (a Vivado run), so it stops here.

## 13. MNIST accuracy 97.58 / 97.83 — CONFIRMED, the separate 10-class MNIST model pair
- `integer-only (board / dashboard / Stage C arithmetic):  dense 97.58%   2:4 97.83%`. SIMULATION (Python model `cnn_24.py`, not xsim): `mnist_eval.log:10`.
- It is the 10-class MNIST pair, separate from mix20:
  - `data (mnist, 10 classes): train 60000, test 10000 images` (`mnist_eval.log:1`).
  - Models `data\cnn24_dense.pt` / `data\cnn24_24.pt` (`:2-3`).
  - mix20 uses `data/cnn20_*.pt` (DESIGN: `python/cnn_24.py:5`).
  - The accuracy table is over 10,000 test images (`mnist_eval.log:5`).
- INT8 (float requant) gives the same 97.58 / 97.83 (`mnist_eval.log:8`).
