# Accuracy study, step 2: longer training, then a deeper network (2026-12-26)

Python results of the integer-only models, not xsim or board results. Every decision uses the validation set; no model was run on the test set.
Scripts: `python/exp_deeper.py`, `python/exp_step2_audit.py`. Logs in this folder: `step2_data.log`, `step2_check.log`,
`step2_runs.log`, `step2_audit.log`.

<!-- RESULTS -->
## Plan and rules
Data, split and training settings are the same for every run; seeds 0, 1, 2; the last epoch is used, never the best one.

| Run | Network | Epochs, dense + 2:4 |
|---|---|---|
| A | current 3-layer | 6 + 3 |
| B | current 3-layer | 30 + 10 |
| C | 5-layer: conv 8, conv 8, pool, conv 16, conv 16, pool, fc 256 -> 20 | 30 + 10 |
| L4 | conv 8, pool, conv 16, conv 16, pool, fc 256 -> 20 | 30 + 10 |
| L6 | conv 8, conv 8, pool, conv 16, conv 16, conv 16, pool, fc 144 -> 20 | 30 + 10 |
| W3 | wide 3-layer: conv 16, pool, conv 32, pool, fc 800 -> 20 | 30 + 10 |

Rules, set by the user on 2026-12-26 before any final B or C result, on the 2:4 mean over 3 seeds. (The user had not seen B or C figures;
I had already seen their accuracy per epoch in the running log. I did not choose the rules.) They replace two earlier versions of the rule for repeats.
- Longer training is worth it if B beats A by at least 0.5 points.
- A bigger network is worth considering only if it beats B by at least 1.0 point AND its worst seed beats B's best seed.
- If several pass, the one with the fewest 2:4 MACs is recommended.

**Data** (`step2_data.log`): training 200,000 images (50,000 digits + 150,000 doodles), validation 20,000 (last 10,000 MNIST training images + doodle
rows 16000 to 16999 per class). No source row and no identical picture is shared between training, validation and test. Test images were only hashed.

**Networks** (`step2_check.log`; shapes, weights and MACs compared in code with values worked out by hand, again before every run).
MACs count what the current hardware computes: positions that a layer's own pooling drops are left out.

| Network | weights, dense / 2:4 | MACs dense | MACs 2:4 | saving | conv1's share, dense / 2:4 |
|---|---|---|---|---|---|
| A, B | 9,224 / 4,648 | 171,872 | 110,272 | 35.8% | 28.3% / 44.1% |
| L4 | 8,648 / 4,360 | 340,640 | 194,656 | 42.9% | 14.3% / 25.0% |
| C | 9,224 / 4,648 | 648,224 | 348,448 | 46.2% | 7.5% / 14.0% |
| L6 | 9,288 / 4,680 | 728,928 | 388,800 | 46.7% | 6.7% / 12.5% |
| W3 | 20,752 / 10,448 | 574,144 | 335,744 | 41.5% | 17.0% / 29.0% |

The integer-only model for the new networks (`DeepInt`) gives exactly the scores of `IntNet` on the current 3-layer weights (20,000 scores per model).

## Group 1: A, B, C with seed 0 (`step2_report_group1.log`)
One seed is only a first look; the rules are applied to three seeds further down.

| seed 0 | A dense | A 2:4 | B dense | B 2:4 | C dense | C 2:4 |
|---|---|---|---|---|---|---|
| validation accuracy | 94.39% | 94.16% | 94.66% | 95.11% | 96.08% | 95.50% |
| digits | 98.05% | 97.80% | 98.38% | 98.22% | 98.62% | 98.32% |
| doodles | 90.73% | 90.52% | 90.94% | 92.00% | 93.54% | 92.68% |
| training set, not augmented | 92.22% | 92.09% | 92.63% | 93.25% | 94.56% | 93.80% |
| smiley -> clock (of 1000) | 108 | 100 | 102 | 79 | 73 | 74 |

- 2:4, seed 0: B is 0.95 points above A, C is 0.39 above B. Dense: +0.27 and +1.42.
- The training set is three quarters doodles, the validation set half, so its accuracy is lower. Do not read that as "worse on seen images".
- Accuracy jumps between epochs (`step2_epochs.png`, `step2_runs.log`): up to 3.7 points early in C, still about 1 point near the end. Single results are noisy.
- Accuracy per class: `step2_report_group1.log`. Best gain from A to C in 2:4: sun 83.2 -> 89.7%, smiley face 83.7 -> 88.4%.

![accuracy per epoch](step2_epochs.png)

## Group 2: A, B, C with seeds 0, 1, 2 (`step2_report_group2.log`)
Mean [min, max] over three seeds, validation set.

| | dense | 2:4 | 2:4 digits | 2:4 doodles | 2:4 smiley -> clock |
|---|---|---|---|---|---|
| A | 94.43% [94.20, 94.71] | 94.27% [94.16, 94.45] | 97.83% | 90.71% | 81 [59, 100] |
| B | 94.86% [94.66, 95.16] | 94.92% [94.71, 95.11] | 98.18% | 91.66% | 62 [53, 79] |
| C | 95.08% [94.32, 96.08] | 94.66% [93.17, 95.50] | 98.21% | 91.12% | 72 [45, 98] |

- **Longer training, B vs A: PASS.** 2:4 mean +0.65 points, limit +0.5. B's worst seed is above A's best.
- **5 layers, C vs B: FAIL.** 2:4 mean -0.26 points, limit +1.0; C's worst seed 93.17% is far below B's best 95.11%. The gain seen with seed 0 did not repeat.
- **C is uneven:** its 2:4 seeds spread over 2.3 points, B's over 0.4.
- Part of C's loss comes from turning it into integers: integer-only is 0.35 points (2:4) and 0.44 points (dense) below FP32, for B only 0.03 and 0.16
  (COMPUTED from the per-run lines). The integer rules are those of the current model and were not tuned for C.

## Group 3: depth sweep, L4 and L6 with seeds 0, 1, 2 (`step2_report_group3.log`)
Mean [min, max] over three seeds, validation set. B and C are repeated from group 2.

| layers | dense | 2:4 | 2:4 digits | 2:4 doodles | 2:4 smiley -> clock | 2:4 MACs |
|---|---|---|---|---|---|---|
| 3 (B) | 94.86% [94.66, 95.16] | 94.92% [94.71, 95.11] | 98.18% | 91.66% | 62 [53, 79] | 110,272 |
| 4 (L4) | 94.29% [92.64, 95.59] | 94.61% [93.76, 95.06] | 98.29% | 90.92% | 83 [45, 107] | 194,656 |
| 5 (C) | 95.08% [94.32, 96.08] | 94.66% [93.17, 95.50] | 98.21% | 91.12% | 72 [45, 98] | 348,448 |
| 6 (L6) | 95.13% [94.72, 95.50] | 94.44% [94.23, 94.70] | 98.16% | 90.72% | 76 [63, 91] | 388,800 |

- **No deeper network passes.** 2:4 mean against B: L4 -0.31, C -0.26, L6 -0.48 points; the limit is +1.0, and every worst seed is below B's best.
- **More layers do not help here:** with about the same number of weights, no deeper network has a higher 2:4 mean than the 3-layer one, at 1.8 to 3.5 times its 2:4 MACs.
- The min-max ranges overlap for most pairs and there are only three seeds, so the order among the deeper networks is not settled.
- This is with one fixed training recipe (the 3-layer network's settings). It does not show that deeper networks cannot do better with their own settings.
- The integer step is not the whole reason: the FP32 2:4 means are 94.95 (B), 94.66 (L4), 95.02 (C), 94.66% (L6) (COMPUTED from the per-run lines).

![accuracy against number of layers](step2_depth.png)

## Group 4: wide 3-layer network W3, and the final result of step 2 (`step2_report_group4.log`)
Mean [min, max] over seeds 0, 1, 2; integer-only models; validation set.

| network | model | accuracy % | digits % | doodles % | smiley -> clock of 1000 |
|---|---|---|---|---|---|
| A, 3 layers, 6+3 epochs | dense | 94.43 [94.20, 94.71] | 97.96 [97.86, 98.05] | 90.91 [90.43, 91.56] | 78 [42, 108] |
| A, 3 layers, 6+3 epochs | 2:4 | 94.27 [94.16, 94.45] | 97.83 [97.76, 97.93] | 90.71 [90.46, 91.14] | 81 [59, 100] |
| B, 3 layers | dense | 94.86 [94.66, 95.16] | 98.42 [98.36, 98.51] | 91.30 [90.94, 91.81] | 77 [61, 102] |
| B, 3 layers | 2:4 | 94.92 [94.71, 95.11] | 98.18 [98.07, 98.24] | 91.66 [91.18, 92.00] | 62 [53, 79] |
| L4, 4 layers | dense | 94.29 [92.64, 95.59] | 98.53 [98.47, 98.62] | 90.05 [86.80, 92.56] | 78 [46, 110] |
| L4, 4 layers | 2:4 | 94.61 [93.76, 95.06] | 98.29 [98.26, 98.32] | 90.92 [89.26, 91.81] | 83 [45, 107] |
| C, 5 layers | dense | 95.08 [94.32, 96.08] | 98.58 [98.48, 98.64] | 91.57 [90.00, 93.54] | 72 [70, 73] |
| C, 5 layers | 2:4 | 94.66 [93.17, 95.50] | 98.21 [97.92, 98.39] | 91.12 [88.43, 92.68] | 72 [45, 98] |
| L6, 6 layers | dense | 95.13 [94.72, 95.50] | 98.47 [98.19, 98.74] | 91.79 [90.69, 92.81] | 58 [47, 66] |
| L6, 6 layers | 2:4 | 94.44 [94.23, 94.70] | 98.16 [97.80, 98.62] | 90.72 [89.83, 91.36] | 76 [63, 91] |
| **W3, wide 3 layers** | dense | 96.10 [95.67, 96.49] | 98.88 [98.78, 98.97] | 93.32 [92.55, 94.10] | 31 [28, 35] |
| **W3, wide 3 layers** | 2:4 | 96.25 [95.82, 96.57] | 98.68 [98.48, 98.84] | 93.81 [93.16, 94.30] | 34 [26, 46] |

Accuracy per class is in the log. Weights, MACs, saving and conv1's share: table "Networks" above.

| Rule, 2:4 mean over 3 seeds | difference | worst seed above B's best (95.11%)? | result |
|---|---|---|---|
| longer training, B vs A (at least +0.5) | +0.65 | not required | **PASS** |
| L4 vs B (at least +1.0) | -0.31 | no, 93.76% | FAIL |
| C vs B | -0.26 | no, 93.17% | FAIL |
| L6 vs B | -0.48 | no, 94.23% | FAIL |
| W3 vs B | **+1.33** | yes, 95.82% | **PASS** |

**Recommendation by the rules: W3**, the only bigger network that passes.
- **Price:** 335,744 instead of 110,272 2:4 MACs per image (3.0 times) and 10,448 instead of 4,648 2:4 weights (2.2 times).
  2:4 saves 41.5% of W3's MACs (B: 35.8%). Whether it fits the FPGA, and its cycles and energy, were not looked at: no hardware work was done.
- **Without changing the network:** longer training alone (B) gives +0.65 points with the same number of weights and MACs.
- **Biggest gains of W3 over B in 2:4:** sun 85.8 -> 92.3%, smiley face 87.8 -> 91.2%, flower 85.3 -> 88.2%. Smiley -> clock 62 -> 34.
- W3 needs fewer 2:4 MACs than C or L6 and is more accurate, but it also has 2.2 times their weights, so this is not a clean test of "width against depth".
- These are validation figures and the network was chosen on them, so a later test-set figure may be a little lower. The test set was not used.

![accuracy against 2:4 MACs](step2_macs.png)


## Why is an epoch so fast? Is this still the same training?

**Short answer:** it is the same training, not a shortcut and not a faster implementation. The machine is simply less busy at times.
The "10 s per epoch" I gave first was only a projection from 100 of the 1563 batches (6.4% of the training set), on a free machine.

### 1. Side by side
| | `cnn_24.py` (current model) | step 2, run A | run B | run C |
|---|---|---|---|---|
| training images | 210,000 (60,000 digits + 150,000 doodles) | **200,000** (50,000 + 150,000) | same as A | same as A |
| batch size | 128 | 128 | 128 | 128 |
| weight updates per epoch | 1641 (COMPUTED, 210,000 / 128) | 1563 (counted by Adam, `step2_audit.log`) | 1563 | 1563 |
| epochs, dense + 2:4 | 6 + 3 | 6 + 3 | **30 + 10** | **30 + 10** |
| optimiser | Adam, PyTorch defaults | same | same | same |
| start rate, dense / 2:4 | 1e-3 / 5e-4 | same | same | same |
| schedule | cosine per epoch down to 5% | same | same, stretched over 30 and 10 | same as B |
| augmentation | `augment()` on every batch | the same function, executed from `cnn_24.py` | same | same |
| pruning | `mask_24` on conv2 + fc, mask re-applied after every update | same | same | conv2, conv3, conv4 + fc |
| network | 3-layer `Net` | same class | same class | **5-layer** |

All other differences between the scripts:
- **Fine-tune random numbers:** `cnn_24.py` continues the random stream after the dense training; step 2 sets the seed again (as
  `exp_conv1_24.py` did), so that a run can resume.
- **Threads:** 4 instead of all 14.
- **Accuracy after each epoch:** validation set, FP32 and integer-only, instead of test set, FP32. This never influences the training.
- **Checkpoint** after every epoch; `cnn_24.py` saves only the end.
- **Calibration:** still the first 2,000 shuffled training images, but other images, because the training set differs.

**Proof** (`python/exp_step2_audit.py same`, `step2_audit.log`): `cnn_24.py`'s own `train()` and the step 2 loop, from the same seed on
12,800 images, 3 + 2 epochs, end with **bit-identical weights** in all six tensors after 500 updates, dense and 2:4.
On the full training set, one epoch of the original `train()` gives loss 0.9351, the same as epoch 1 of runs A and B.

### 2. Is augmentation new in every epoch?
Yes. Images are loaded once, but shuffled, tilted, scaled and shifted again for every batch of every epoch. In the proof run all 300 dense
batches differ, and the same 128 images augmented three times give three different results.

### 3. Speed
- The 10 s / 11 s test used 100 batches (12,800 images), not the full set. Do not read it as an epoch time.
- Real times of full epochs are in `step2_runs.log`. Run A took 32 to 162 s per epoch. Run B started at 29 to 54 s and then dropped to 7 to 9 s.
  The first epochs of A and B are the same computation (same loss, same accuracy) and took 80 s and 45 s. So the time depends on the machine, not on the work.
- The **original** `train()`, one full epoch while run B was also training: **31 s with 14 threads, 14 s with 4 threads**.
- Why 116 to 540 s on 23 December? That log shows the same swings (116 to 538 s for equal epochs). Known causes: it used all 14 threads, which
  is slower than 4 when other programs are running (above); part of it ran on battery (22:25 to 23:05); a compile overlapped it for about 2 minutes; and
  another program was using a lot of memory (`results/evidence/phase4_overnight.md:74-78`). **Not proven:** how much each one cost, and
  why the first run (1360 s) was slowest, because the machine load was not recorded then. The same applies to the slow epochs of run A today.

### 4. Does run A reproduce the current model?
Doodle half of the validation set, 10,000 images that none of the models trained on:

| integer-only | current model | run A | difference |
|---|---|---|---|
| dense | 91.15% | 90.73% | -0.42 points |
| 2:4 | 91.02% | 90.52% | -0.50 points |

Close, but not equal: A is about half a point lower. It cannot be identical, because it trained on 10,000 fewer digits in another order.
Phase 4 saw a similar spread between seeds of one recipe (doodles 90.59 to 91.14%, `phase4_step2_conv1_prune.log:92,94,96`; test set, 2:4 fine-tune seeds only).
So A follows the current recipe and is a weak-side draw of it, but one run cannot show how much of the gap is chance.

### Fair or not?
- **A, B and C against each other: fair.** Same images, batch size, updates per epoch, optimiser and kind of augmentation. Only the
  epochs (B) and the network (C) differ, as planned. (C has more start weights to draw, so with the same seed it gets another random
  shuffle and augmentation than B. That is normal chance, like another seed.) Nothing had to be fixed or rerun.
- **Against the current model:** only the doodle half is a fair test, since the current model trained on the validation digits. Because A is
  a little below the current model, "B beats A" does not by itself mean "B beats the current model by the same amount".
- **Important for the rules:** about 0.5 points between two runs of the same recipe is as large as the limit for B vs A. One seed cannot settle a gain of that size.
