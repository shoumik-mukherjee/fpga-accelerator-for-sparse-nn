# Phase 4 step 2: 2:4 pruning on conv1 (accuracy experiment)

**Result: REJECTED.** Pruning conv1 as well costs 0.320 points of integer-only accuracy (mean of 3 seeds). The limit, fixed
before the runs, was 0.3 points. conv1 stays dense.

All figures are Python results on the 20,000 mix20 test images (`python/exp_conv1_24.py`), not xsim and not the board; same
kind as `results/evidence/mix20_eval.log`. Line numbers refer to `results/evidence/phase4_step2_conv1_prune.log`.

- A (control): conv2 + fc pruned, as today. B: conv1 + conv2 + fc pruned (5 of 9 weights kept per conv1 filter).
- Every run starts from `data/cnn20_dense.pt` and uses the settings of `cnn_24.py` (3 epochs, lr 5e-4, cosine).

| Run | FP32 | INT8 | Integer-only | Digits | Doodles | Digit-or-doodle | Lines |
|---|---|---|---|---|---|---|---|
| A seed 0 | 94.42% | 94.36% | 94.360% | 97.82% | 90.90% | 99.52% | 24-28 |
| B seed 0 | 94.09% | 94.07% | 94.075% | 97.70% | 90.45% | 99.57% | 36-40 |
| A seed 1 | 94.34% | 94.16% | 94.145% | 97.70% | 90.59% | 99.48% | 48-52 |
| B seed 1 | 93.98% | 93.86% | 93.840% | 97.61% | 90.07% | 99.46% | 60-64 |
| A seed 2 | 94.51% | 94.50% | 94.460% | 97.78% | 91.14% | 99.54% | 72-76 |
| B seed 2 | 94.02% | 94.11% | 94.090% | 97.59% | 90.59% | 99.56% | 84-88 |
| **A mean** (min / max) | 94.422% | 94.337% | **94.322%** (94.145 / 94.460) | 97.767% | 90.877% | 99.517% | 98-103 |
| **B mean** (min / max) | 94.030% | 94.015% | **94.002%** (93.840 / 94.090) | 97.633% | 90.370% | 99.532% | 104-109 |

| Paired difference B - A, integer-only | Images | Points | Line |
|---|---|---|---|
| seed 0 | -57 | -0.285 | 120 |
| seed 1 | -61 | -0.305 | 121 |
| seed 2 | -74 | -0.370 | 122 |
| mean | -64 | **-0.320** | 123 |

- Decision (line 125): 57 + 61 + 74 = 192 images lost; the limit of 0.3 points is 180 images over 3 x 20,000. It is a narrow
  miss, but B is worse than A for every seed.
- Per doodle (mean of seeds, lines 110-119): the largest losses are clock -1.07, sun -1.03 and car -0.90 points.
- The 2:4 pattern was asserted on every pruned layer in FP32 and INT8. conv1 INT8 non-zero weights: A 72 of 72, B 40 of 72.
- `requant_pool` precondition (2^13 <= M <= 2^14, 1 <= S <= 30) holds on all runs (line 124); M and S per run are in the
  "requant" lines (28, 40, 52, 64, 76, 88).
- A and B of one seed saw the same batches and augmentation: the random state after training is identical (lines 120-122).
- `data/cnn20_dense.pt` and `data/cnn20_24.pt` are unchanged: SHA-256 before (lines 2-3) = after (lines 126-127).
- The script first reproduces the archived accuracy of the two existing models (94.64% / 94.45%, lines 8 and 13).
- Training time 4159 s in total (line 128). The runs took 369 to 1360 s each, because other programs were using the CPU.

Limits: three seeds, one fine-tune setting, and the test set that is also used for reporting. The rule compares means only; it
is not a significance test.
