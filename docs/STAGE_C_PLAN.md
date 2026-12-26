# Stage C plan: whole CNN on the FPGA

> Note (2026-12-08): this is the original plan, written before the build. Option C and steps 1-8 were all completed; results and evidence are in the README.

Goal: run conv1 → pool → conv2 → pool → FC on chip (xsim first, Basys-3 later), bit-exact with IntNet.
Status: **decision confirmed by the user: option C** (see section 4). Nothing here has been built or simulated yet.
Labels: **[file]** = read from the cited file; **[computed]** = arithmetic on [file] facts; **[estimate]** = rests on a stated assumption.

## 1. Model inventory

All four models use one architecture, `Net` (`python/cnn_24.py:135-146`); only the number of FC outputs differs.

| Model | Checkpoint [file] | Classes | Role |
|---|---|---|---|
| MNIST dense | `data/cnn24_dense.pt` | 10 | Step 5/6 power reference (fbase) |
| MNIST 2:4 | `data/cnn24_24.pt` | 10 | Step 5/6 power numbers (s24base) |
| mix20 dense | `data/cnn20_dense.pt` | 20 | board "dense" core, unpruned (`board/rtl/basys3_top.v:4`) |
| mix20 2:4 | `data/cnn20_24.pt` | 20 | board "2:4" core (`basys3_top.v:5`) |

Classes 0..9 are digits and 10..19 are house, sun, fish, car, star, clock, tree, apple, flower, smiley face (`board/mem/board_info.txt`).
"Both models" in the open decision means the mix20 dense model and the mix20 2:4 model. They have **different conv
weights** (`cnn_24.py:411`: "the two models have different conv layers").

Layers (shapes from `Net`, valid 3×3 convs, floor 2×2 max-pool; MACs are [computed]):

| Layer | In → out | Weights | MACs dense | MACs 2:4 | 2:4-pruned? |
|---|---|---|---|---|---|
| conv1 3×3 | 1×28×28 → 8×26×26 | 72 + 8 bias | 48,672 | 48,672 | no, dense in both (`cnn_24.py:296`, header :17-18) |
| pool | 8×26×26 → 8×13×13 | | | | |
| conv2 3×3 | 8×13×13 → 16×11×11 | 1,152 + 16 bias | 139,392 | 69,696 | yes, groups of 4 along flattened [in][kh][kw] (`cnn_24.py:148-156,296`) |
| pool | 16×11×11 → 16×5×5 | | | | floor pool **drops row/col 10** |
| fc | 400 → NCLS | 400·NCLS + NCLS bias | 8,000 (mix20) / 4,000 (MNIST) | 4,000 / 2,000 | yes (`cnn_24.py:296`) |
| **total** | | | **196,064** (mix20) / 192,064 | **122,368** / 120,368 | |

- **Saving [computed]:** the floor pool only reads conv2 positions 0..9 × 0..9, so 100 of 121 conv2 outputs are needed.
  The needed conv2 MACs are 115,200 dense and 57,600 2:4. Skipping the rest doesn't change the result.
- **2:4 groups cross channel boundaries:** 72 = 8 ch × 9 taps, and 9 isn't a multiple of 4. An on-chip patch must
  use exactly the same [in][kh][kw] flatten order as the mask.
- **Non-zero weights [file]** (`dashboard/data/model.js`, mix20):

  | Model | conv1 | conv2 | fc |
  |---|---|---|---|
  | dense | 71/72 | 1130/1152 | 7818/8000 |
  | 2:4 | 72/72 | 576/1152 | 3984/8000 |

  2:4 kept slots that rounded to 0 stay as zero weights (`cnn_24.py:348`).

Quantization (IntNet, `cnn_24.py:248-279`; the same rule is in `model.js` "about"):
- **Input:** pixels 0..255 → `q0 = (254p+255)//510` (0..127).
- **Weights:** symmetric per layer, int8 in [-127, 127] (`qw`, `:199-201`).
- **Activations:** unsigned 0..127, calibrated at the 99.99th percentile on 2,000 train images (`:204-214`).
- **conv layers:** `q = clamp(((acc + B) * M + 2^(S-1)) >> S, 0, 127)`, then 2×2 max-pool (requant **before** pool, `:268-274`).
- **fc:** `score = Σ q·w + B` (int32); prediction = first argmax.
- **Constants [file]** (`model.js`, mix20):

  | Model | conv1 M / S | conv2 M / S | conv1 B range | conv2 B range | fc B range |
  |---|---|---|---|---|---|
  | dense | 10819 / 22 | 14462 / 22 | -6199..6765 | -1053..801 | -352..308 |
  | 2:4 | 12358 / 22 | 9126 / 21 | -6093..6376 | -1073..867 | -442..352 |

- **Doc mismatch:** the `fixmul` docstring says M ∈ [2^14, 2^15), but the code (`S = floor(14 - log2 m)`) gives
  M ∈ (2^13, 2^14], and all four M values above fall in that range. M fits 15 bits unsigned.
- **Widths [computed]:** |conv2 acc| ≤ 72·127·127 = 1,161,288 (22 bits signed), so (acc+B)·M fits one DSP48E1
  (25×18 multiplier).

## 2. mix20 retrain status

- **Retrain code:** `results/evidence/train_longer.zip` (2026-10-31 16:24) holds the longer-training `cnn_24.py` (mix20: 6+3 epochs,
  cosine LR, `:68,171`). It differs from HEAD only by the `score_scale` export lines (`diff`, HEAD `:514-515`).
- **Weights:** `data/cnn20_dense.pt` (17:04) and `data/cnn20_24.pt` (17:20) are newer than that zip. Re-exported to
  `board/mem/*` and `dashboard/data/model.js` on 2026-11-16 01:17, committed in `6f19315`.
- **Accuracy [file]** (`results/evidence/mix20_eval.log`, evaluation-only run by the user; models loaded, not trained, `:2-3`):
  FP32 dense 94.61% / 2:4 94.51% (`:7`); INT8 94.69% / 94.43% (`:8`); integer-only dense 94.64% / 2:4 94.45% (`:10`);
  digit-or-doodle 99.59% for both models (`:11`, `:13`), on 20,000 test images (`:5`).
- **Cross-check:** `dashboard/data/model.js` and `scripts/export_dash.py:23` agree with the log on every value they record.
- **Verdict:** the retrain finished and was exported; the exported accuracy reproduces from the saved weights.

## 3. Budget

Current Stage A/B board design, routed (`results/evidence/board_ab_util.rpt`, copy of `board/out/util.rpt`, 2026-10-31 17:57, design state Routed, `:10`).
WNS +2.172 ns at 100 MHz (`results/evidence/board_ab_timing.rpt:141`). Both files match commit `97435b7`.

| Resource | Used [file] | Device | Free [computed] |
|---|---|---|---|
| Slice LUTs | 1,501 (`:35`) | 20,800 | 19,299 |
| Slice registers | 2,690 (`:40`) | 41,600 | 38,910 |
| DSP48E1 | 16 (`:121`) | 90 | 74 |
| BRAM tiles (RAMB36 equivalent) | 30 = 24 RAMB36 + 12 RAMB18 (`:106-109`) | 50 | 20 |

Storage per model [computed; byte data, 1 BRAM36 = 4,096 B at ×8, ideal packing]:

| Model | conv1 w | conv2 w (+idx) | fc w (+idx) | Total | BRAM36 |
|---|---|---|---|---|---|
| mix20 dense | 72 | 1,152 | 8,000 | 9,224 B | 2.25 → 3 |
| mix20 2:4 | 72 | 576 + 144 | 4,000 + 1,000 | 5,792 B | 1.41 → 2 |
| MNIST dense | 72 | 1,152 | 4,000 | 5,224 B | 1.28 → 2 |
| MNIST 2:4 | 72 | 576 + 144 | 2,000 + 500 | 3,292 B | 0.80 → 1 |

- **Biases:** (8 + 16 + NCLS) × 4 B = 176 B per mix20 model, small enough for registers or LUTRAM.
- **Feature maps per image:** input 784 B (shared by both models), conv1 pooled 1,352 B per model, conv2 pooled
  400 B per model. Both models together need 4,288 B → 1.05 → 2 BRAM36 [computed].
- **Stored test images:** 20 × 784 B = 15,680 B → 4 BRAM36 [computed]. Today's FC-input ROMs `rom_actd`/`rom_acts`
  are 2 × 16,384 × 8 bit (`basys3_top.v:75-76`) = 8 BRAM36 [computed], and Stage C no longer needs them.
- **Conv weights inside the existing cores [computed]:**
  - dense core: 1,200 FC rows + 9 + 9 (conv1, both models) + 144 (conv2) = 1,362 ≤ 2,048 (ADDR_W 11, `basys3_top.v:52`).
  - 2:4 core: 600 + 72 = 672 ≤ 1,024 beats (ADDR_W 10, `:53`).
- **Tiles freed or added [estimate]:** depends on how Vivado maps each array; there's no per-module util report to
  attribute tiles. Expect net BRAM ≤ today's 30.
- **UART [computed]:** a 787-byte pixel frame (A5 + cmd + 784 + chk) at 115,200 baud 8N1 takes 68.3 ms. That is about
  100× longer than any option's compute time below, so latency doesn't decide between the options.

## 4. Options for the open decision

- **Latency inputs [computed]:** 100 MHz, using the "needed" MACs from section 1.
- **Per-job overhead [estimate]:** ~10 cycles, taken from Stage A cycle counts 818 = 2×400+18 and 420 = 2×200+20
  (commit `b082ca3`, not a file).

**(A) One shared conv engine, configurable for conv1/conv2 of both models; FC stays on the existing cores.**
- **Fit:** +8 DSP (8 output-channel lanes) +1..2 for requant, about 26 of 90 DSPs in total. BRAM: weights 1, maps 2 [computed].
- **Latency:** conv1 2×6,084 + conv2 14,400 + 7,200 + FC ≈ 1.2k → ~40k cycles ≈ 0.40 ms (a lower bound, assumes
  no stalls) [estimate].
- **RTL:** high. It needs a new engine with line buffers, dense and 2:4 modes, and 2:4 index handling across channel
  boundaries. It doesn't reuse the verified datapath.
- **Verification:** high. One engine must be proven in every layer×model mode.
- **Risk:** medium-high. The new 2:4 conv datapath carries none of the Step 5/6 sign-off.

**(B) A separate conv engine per model (dense conv engine + 2:4 conv engine), running in parallel.**
- **Fit:** +16 DSP +2..4 requant, about 34 of 90 DSPs. BRAM about 3 [computed].
- **Latency:** max(6,084 + 14,400, 6,084 + 7,200) + FC ≈ 22k cycles ≈ 0.22 ms [estimate]. The board can show the conv
  cycle difference live.
- **RTL:** high, two new engines (the 2:4 one is the hard one).
- **Verification:** highest, two engines.
- **Risk:** medium-high, and it duplicates option A's hardest part.

**(C) Reuse the two verified FC cores as conv engines.** A new im2col loader feeds each conv output position to a
core as one FC-style job:
- **How it maps:** the job is a dot product of length 9 (conv1) or 72 (conv2), 8 lanes = 8 output channels, every lane
  gets the same patch. That matches how the board already feeds the cores (`{8{q_actd}}`, `basys3_top.v:167`).
  Results hold until the next `go` (`accel24_top.v:8`), so the requant of job k overlaps the load of job k+1.
- **Who runs what:**
  - conv1 (dense in both models, length 9 isn't a multiple of 4): both models' conv1 on the dense core, one after the other.
  - conv2: dense model on the dense core, 2:4 model on the 2:4 core, in parallel.
  - fc: unchanged.
- **Fit:** +2 DSP (one serial requant per core), about 18 of 90 DSPs. BRAM: maps 2, pixel ROM 4, and the 8-tile FC-input
  ROMs are dropped. The cores' weight memories already have room.
- **Latency:**
  - conv1: 2 × 676 jobs × (9 load + 9 run + 10) = 37,856 cycles.
  - conv2: max(100 × (72 + 2×(72+10)), 100 × (72 + 2×(36+10))) = max(23,600, 16,400) = 23,600 cycles.
  - fc ≈ 1.6k cycles.
  - Total ≈ 63k cycles ≈ 0.63 ms [estimate].
- **RTL:** medium-low. The cores stay **unchanged**. New parts: layer sequencer, patch address generator, requant +
  ReLU + pool unit, feature-map buffers, and a pixel frame in the UART path.
- **Verification:** medium. The cores are already verified; the new blocks are checked against IntNet intermediates
  (q1, q2).
- **Risk:** lowest. The MAC datapath is the one that passed post-route simulation.
- **Possible add-on:** run the 2:4 model's conv1 on the 2:4 core by copying each group of 4 activations into two
  groups with indices {0,1} and {2,3}. That halves conv1 wall time but complicates the loader, so leave it out of
  the first version.

**Decision (confirmed by the user): (C).** Dense core runs both conv1s; each model's own core runs its conv2 and fc;
the 21 conv2 positions dropped by the final pool are skipped. Original recommendation: It answers the open decision with "shared where the layer is dense (conv1), separate where
it is 2:4 (conv2, fc)" and needs no new MAC datapath or changes to the cores. It also uses the fewest DSPs and the
least verification effort. Its latency (~0.6 ms) is under 1% of the 68 ms UART frame. Choose A or B only if Stage C
must also show a faster or more parallel conv engine; that would be a new design with its own power sign-off.

## 5. Work list in build order (assuming C; each step ends with the regression)

1. **Python golden dumps.** `cnn_24.py --stagec` writes, per test image, q0, conv1 acc, q1, conv2 acc, q2 and scores.
   *Done:* reloading the dumps reproduces `IntNet.scores` for all 20 board images and the 64 self-test images.
2. **Python export of the conv weights in core layouts** (dense rows, 2:4 beats + idx, B/M/S, pixel ROM `sc_pix.mem`;
   the dashboard pixel frame moved to step 7 because the Stage B bitstream doesn't understand it).
   *Done:* a NumPy replay of each core's job sequence equals the step-1 dumps, bit for bit.
3. **RTL `requant_pool`:** (acc+B)·M rounding shift, clamp 0..127, 2×2 max over 4 consecutive samples per channel.
   *Done:* matches step-1 q1/q2 for all images. No latches, 0 synth warnings in an OOC run.
4. **RTL `patch_gen` (im2col address generator):** [in][kh][kw] order, conv2 positions 0..9 × 0..9 only, with `tb_patch_gen`.
   **Hard requirement:** positions in 2×2-pool-window order (4 consecutive = one window); `requant_pool` assumes it.
   *Done:* the generated address stream equals a Python reference for both layers, and the TB checks the window order.
5. **RTL `conv_seq`** (layer sequencer driving the existing cores + feature-map BRAMs), with `tb_stagec_core` running
   all layers for both models in xsim. **Hard rules:**
   - `accel_top` writes a weight row and a data row on the same `ld_we`: every activation load must point `ld_addr_w`
     at the reserved unused row (currently 2047).
   - Never send `step` to `patch_gen` while its `busy` is high; the TB asserts this and fails on any violation.
   - Feature-map BRAMs have 1-cycle read latency: the sequencer delays `a_row`/`a_last` by one cycle to align with the
     data, and step 5 is verified with a registered-read BRAM model, never a combinational one.

   *Done:* q1, q2 and the scores are bit-exact for every image; the cycle counts are logged; after a full inference
   the testbench reads back every weight row and confirms none changed.
6. **Board integration:** `basys3_top` gets the pixel ROM, `cmd 02` pixel frame and a Stage C mode. Update `tb_board`
   and `tb_board_uart`.
   *Done:* both TBs pass with errs=0, `regress.py` passes, `build_board.tcl` meets 100 MHz (WNS ≥ 0), util is recorded.
7. **Dashboard:** send the 784 B pixel frame (`dashboard/js/board.js`, moved here from step 2 because the Stage B
   bitstream doesn't understand it) instead of FC inputs; the self-test stays 64/64.
   *Done:* the browser self-test passes, and a UART emulation in the TB gives the same scores.
8. **Hardware (only after the user OKs bring-up).** Program the board, then ping, then run the stored images, then
   the live drawing.
   *Done:* board predictions = `expect.mem` for all 20 images.

**Blockers and open items:**
- **Decision confirmed: option C.** Work proceeds one step at a time from step 1, per the rules in `CLAUDE.md`.
- **Bring-up hasn't started.** Stage C step 8 depends on bring-up of the existing Stage A/B design first.
