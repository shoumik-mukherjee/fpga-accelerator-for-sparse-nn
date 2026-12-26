# Accuracy study, steps 5 to 7: messy drawings (2026-12-26 / 27)

Python results of the integer-only models, not xsim or board results. Validation set only (20,000 images), no test images.
Script: `python/exp_messy.py`. Logs in this folder: `step3_sets.log` (sets, line widths, brightness), `step3_eval_step5.log`.
The step 2 rules, networks and names (A, B, C, L4, L6, W3) are in `step2.md`.

**Check of the picture grids.** `step3_stress_grid.png`: the rows clean, thick 1.4 / 2.0 / 2.9, slant, stretch, wobble, gaps and dots were checked by the user.
The rows **bright and bright+ were added after that check: not yet checked by the user**. `step3_train_grid.png` (training images of step 6):
**not yet checked by the user**.

## Step 5: how much do messy drawings hurt?
### The stress sets
Each set is the whole validation set with one change; the same images for every model.

| set | change |
|---|---|
| thick 1.4 / 2.0 / 2.9 | every line thinned to its centre and redrawn 1.4 / 2.0 / 2.9 px wide: the dashboard pen on a drawing that fills 100 / 70 / 49% of the pad |
| slant | sideways shift of 0.35 px per px of height, left or right |
| stretch | one axis shrunk to 0.7 |
| wobble | smooth random bending, 1.0 px rms |
| gaps | 3 holes of 1.3 px radius on the lines |
| dots | 3 stray dots |
| bright | brightest pixel of every image raised to full brightness, as in a dashboard drawing |
| bright+ (my own extra set) | brightened until the lit pixels are on average as bright as in a dashboard drawing (191 of 255) |

The average uses the 8 sets without thick 2.9 (it fills small doodles until nobody can read them; excluded by the user) and without bright+ (not agreed with the user).
Sets and training strengths were frozen and committed (`a45e7dc`) before any model was evaluated on them.

### Brightness, median per image (0..255)
| | brightest pixel | mean of the lit pixels |
|---|---|---|
| training digits | 255 | 189 |
| training doodles | 238 | 123 |
| simulated dashboard drawings (36 simple shapes, not real user drawings) | 255 | 191 |

So in training, digits are bright and doodles are dim. A dashboard drawing is as bright as a digit, also when it is a doodle.

### Accuracy and drop per change, worst first (by B 2:4)
Accuracy in % (change against clean, points). B = mean of 3 seeds; min and max in the log.

| set | current dense | current 2:4 | B dense | B 2:4 |
|---|---|---|---|---|
| clean | 94.72 | 94.49 | 94.86 | 94.92 |
| thick 2.9 (outside the average) | 54.17 (-40.54) | 55.09 (-39.40) | 50.71 (-44.15) | 52.82 (-42.10) |
| thick 2.0 | 54.50 (-40.22) | 57.25 (-37.24) | 50.76 (-44.10) | 53.96 (-40.96) |
| bright+ (my extra, outside the average) | 64.50 (-30.21) | 70.18 (-24.31) | 55.85 (-39.01) | 61.09 (-33.83) |
| thick 1.4 | 67.04 (-27.67) | 73.00 (-21.50) | 55.05 (-39.81) | 62.02 (-32.90) |
| gaps | 91.77 (-2.95) | 91.44 (-3.06) | 91.23 (-3.63) | 90.17 (-4.75) |
| dots | 92.64 (-2.08) | 92.25 (-2.24) | 91.18 (-3.68) | 91.02 (-3.90) |
| bright | 92.50 (-2.22) | 92.90 (-1.60) | 89.15 (-5.71) | 91.43 (-3.49) |
| stretch | 90.61 (-4.11) | 89.74 (-4.75) | 92.59 (-2.27) | 91.62 (-3.30) |
| wobble | 90.66 (-4.06) | 90.25 (-4.24) | 92.74 (-2.12) | 91.78 (-3.14) |
| slant | 91.93 (-2.78) | 91.41 (-3.09) | 93.81 (-1.05) | 93.30 (-1.62) |
| **average of the 8 rule sets** | **83.95 (-10.76)** | **84.78 (-9.72)** | **82.06 (-12.80)** | **83.16 (-11.76)** |

- **Line width and brightness are the big problem:** 22 to 44 points lost on thick 1.4 and 2.0. Every other change costs 1 to 6 points.
- The current models were trained on the validation digits (not on the doodles), so their digit half is flattered. A, same recipe on the new split, is the fair one.

### What goes wrong: bright doodles are called digits
2:4 models; share of the 10,000 doodles that got a digit as the answer, and of the 10,000 digits that got a doodle.

| set | doodle called digit: current | A | B | W3 | digit called doodle: current | A | B | W3 |
|---|---|---|---|---|---|---|---|---|
| clean | 0.71% | 0.67% | 1.41% | 1.66% | 0.06% | 0.14% | 0.01% | 0.00% |
| bright | 2.62% | 1.94% | 7.16% | 9.05% | 0.06% | 0.14% | 0.01% | 0.00% |
| bright+ | 48.28% | 36.65% | 70.66% | 82.42% | 0.01% | 0.06% | 0.01% | 0.00% |
| thick 1.4 | 41.60% | 30.72% | 66.72% | 81.41% | 0.28% | 0.34% | 0.07% | 0.00% |
| thick 2.0 | 74.92% | 64.17% | 85.93% | 92.78% | 0.04% | 0.04% | 0.00% | 0.00% |
| thick 2.9 | 76.93% | 67.97% | 87.11% | 90.58% | 0.05% | 0.04% | 0.00% | 0.00% |

- **Bright doodles are called digits; digits are almost never called doodles.** This is nearly the whole loss.
- **Brightness alone is enough to cause it:** bright+ keeps the drawing and mostly raises its brightness, and 37 to 82% of the doodles turn into digits.
  Thick 1.4 has about the doodles' own line width (1.64 against 1.43 px, same measure) but is brighter (170 against 114), and does the same.
  bright+ also widens the lines to 2.0 px, so the two effects are not fully separated.
- The "bright" set alone understates it: it raises the brightest pixel only, and the mean of the lit pixels just from 114 to 134.
- Reading of the result: the networks partly learned "bright = digit, dim = doodle" from the training data. This is an explanation that fits, not proven.
- **For the dashboard:** its drawings are bright, so doodles drawn there may be hit by this. That is a prediction from simulated drawings; it was not tested with real ones.

### Better on clean images, not better on messy ones

| 2:4 | clean | average of the 8 rule sets [min, max] | thick 1.4 | thick 2.0 | bright |
|---|---|---|---|---|---|
| current | 94.49 | 84.78 | 73.00 | 57.25 | 92.90 |
| A | 94.27 | 85.43 [85.05, 86.03] | 76.34 | 61.33 | 92.51 |
| B | 94.92 | 83.16 [82.52, 83.61] | 62.02 | 53.96 | 91.43 |
| L4 | 94.61 | 82.66 [81.29, 83.36] | 57.85 | 51.47 | 89.62 |
| C | 94.66 | 82.79 [80.87, 83.94] | 58.41 | 52.20 | 90.60 |
| L6 | 94.44 | 82.34 [81.80, 83.25] | 57.26 | 50.86 | 89.44 |
| W3 | 96.25 | 83.91 [82.85, 84.69] | 57.53 | 51.94 | 92.52 |

- **Longer training makes the brightness problem worse:** B is 0.65 points better than A on clean images and 2.27 points worse on the stress average.
- W3 has the best clean accuracy, and on thick 1.4 and 2.0 it is worse than A.

### Limits
- The changes are artificial and applied one at a time; real drawings combine them.
- Thinning turns filled areas (a filled star, a thick blob) into lines, so the thick sets also lose some shape.

![stress sets](step3_stress_grid.png)

## Step 6: train for messy drawings (`step3_runs.log`, `step3_eval_step6.log`)
Networks B and W3 (W3 because step 2 recommended it), 30 + 10 epochs, seeds 0, 1, 2; everything as in step 2 except the training images:
half of them redrawn with a random line width (1.2 / 1.8 / 2.4 / 3.0 px), then slant up to 0.25, one axis 0.8 to 1.0, wobble up to 0.7 px rms,
1 or 2 gaps in part of the images, and a random peak brightness (0.5 to 1.0, same range for digits and doodles). No stray dots.
Training grid `step3_train_grid.png`: **not yet checked by the user**.

2:4 models, accuracy in %, mean [min, max] of 3 seeds (the dense models are in the log):

| 2:4 | B plain | B messy | change | W3 plain | W3 messy | change |
|---|---|---|---|---|---|---|
| clean | 94.92 [94.71, 95.11] | 94.48 [94.36, 94.67] | -0.44 | 96.25 [95.82, 96.57] | 95.86 [95.73, 95.93] | -0.39 |
| **average of the 8 rule sets** | 83.16 [82.52, 83.61] | 91.55 [91.43, 91.75] | +8.39 | 83.91 [82.85, 84.69] | 93.61 [93.50, 93.72] | +9.70 |
| thick 1.4 | 62.02 [59.69, 64.02] | 91.66 [91.41, 91.95] | +29.64 | 57.53 [54.46, 59.98] | 93.76 [93.50, 93.99] | +36.23 |
| thick 2.0 | 53.96 [53.23, 54.45] | 92.45 [92.38, 92.53] | +38.49 | 51.94 [50.24, 53.66] | 94.12 [93.93, 94.36] | +42.18 |
| slant | 93.30 [93.00, 93.45] | 92.82 [92.72, 93.00] | -0.48 | 95.54 [95.24, 95.76] | 95.10 [94.92, 95.28] | -0.44 |
| stretch | 91.62 [91.25, 91.91] | 90.96 [90.81, 91.23] | -0.66 | 94.20 [93.84, 94.53] | 93.54 [93.31, 93.70] | -0.66 |
| wobble | 91.78 [91.46, 92.03] | 90.26 [90.01, 90.69] | -1.52 | 94.14 [93.97, 94.47] | 92.73 [92.38, 92.98] | -1.41 |
| gaps | 90.17 [89.63, 90.50] | 90.70 [90.58, 90.80] | +0.53 | 92.02 [90.94, 92.75] | 92.93 [92.88, 92.99] | +0.91 |
| dots | 91.02 [90.45, 91.67] | 89.11 [88.92, 89.34] | -1.91 | 93.40 [92.72, 93.94] | 90.81 [90.40, 91.21] | -2.59 |
| bright | 91.43 [90.21, 92.15] | 94.44 [94.33, 94.66] | +3.01 | 92.52 [91.36, 93.80] | 95.86 [95.74, 95.96] | +3.34 |
| thick 2.9 (outside the average) | 52.82 [52.25, 53.70] | 91.61 [91.53, 91.71] | +38.79 | 52.06 [51.03, 53.20] | 93.57 [93.26, 93.87] | +41.51 |
| bright+ (my extra, outside the average) | 61.09 [60.38, 61.78] | 94.28 [94.08, 94.51] | +33.19 | 57.27 [53.09, 60.48] | 95.66 [95.57, 95.75] | +38.39 |
| smiley -> clock of 1000, clean | 62 | 31 | -31 | 34 | 24 | -10 |
| doodle called digit, clean | 1.41% | 0.57% | -0.84 | 1.66% | 0.40% | -1.26 |
| doodle called digit, bright | 7.16% | 0.61% | -6.55 | 9.05% | 0.43% | -8.62 |
| doodle called digit, thick 2.0 | 85.93% | 2.50% | -83.43 | 92.78% | 1.85% | -90.93 |
| digit called doodle, clean | 0.01% | 1.60% | +1.59 | 0.00% | 1.32% | +1.32 |
| digit called doodle, bright | 0.01% | 1.60% | +1.59 | 0.00% | 1.32% | +1.32 |
| digit called doodle, thick 2.0 | 0.00% | 1.13% | +1.13 | 0.00% | 0.85% | +0.85 |

| Rule, 2:4 mean of 3 seeds | average of the 8 rule sets (at least +2.0) | clean (at least -0.3) | result |
|---|---|---|---|
| B messy vs B plain | +8.39, yes | -0.44, **no** | **DO NOT ADOPT** |
| W3 messy vs W3 plain | +9.70, yes | -0.39, **no** | **DO NOT ADOPT** |

- **Not adopted, because of the clean limit:** missed by 0.14 points (B) and 0.09 points (W3). The rule was fixed before the runs and is applied as it stands.
- **It does fix the brightness problem:** doodles called digits on thick 2.0 fall from 86 to 2.5% (B) and from 93 to 1.9% (W3).
- **The whole gain comes from line width and brightness.** Over slant, stretch, wobble, gaps, dots and bright the mean change is only -0.17 (B) and -0.14 (W3)
  points, and that includes +3 for bright. Slant, stretch, wobble and dots get slightly worse.
- **The price is paid by the digits:** clean digits fall by 1.44 (B) and 1.12 (W3) points, clean doodles rise by 0.55 and 0.34.
  Digits are now sometimes called doodles (1.3 to 1.6%, before 0.0%): the network can no longer use brightness to tell them apart.
- The dense models lose nothing on clean images (+0.01 and +0.02); the loss appears in the 2:4 models.
- Limit of this test: training and the thick sets use the same redrawing method (other widths), which may help the messy models there.
  bright+ does not use it and gains as much (+33 and +38), but random brightness was trained too. Real dashboard drawings are the missing test.

**Point for the user to decide:** the clean validation images are as dim as the training doodles, so they do not show the brightness problem at all. If bright
dashboard drawings matter, the messy-trained W3 (clean 95.86%, messy 93.61%) looks like the better choice in spite of the rule. I did not change the rule or the result.

## Step 7: a "not sure" output (`step3_unsure_W3.log`)
Idea: if the best score is less than a limit above the second best, answer "not sure". Analysis only, nothing was built.
Model: **plain W3, 2:4**, the network the rules recommend (messy training was not adopted). Mean of seeds 0, 1, 2, figures per 20,000 images.
The gap is in logit units, so each model needs its own integer limit in hardware. "Stress" is the average of the 8 rule sets.

| limit | clean: mistakes caught | clean: right answers rejected | clean: accuracy of answers given | stress: mistakes caught | stress: right answers rejected | stress: accuracy of answers given |
|---|---|---|---|---|---|---|
| 0.5 | 181 (24.1%) | 154 (0.8%) | 97.10% | 503 (15.6%) | 262 (1.6%) | 85.89% |
| 1.0 | 330 (43.9%) | 345 (1.8%) | 97.82% | 923 (28.7%) | 568 (3.4%) | 87.60% |
| 1.5 | 438 (58.4%) | 567 (2.9%) | 98.35% | 1266 (39.3%) | 907 (5.4%) | 89.05% |
| 2.0 | 517 (68.8%) | 825 (4.3%) | 98.75% | 1564 (48.6%) | 1294 (7.7%) | 90.35% |
| 3.0 | 629 (83.8%) | 1495 (7.8%) | 99.32% | 2021 (62.8%) | 2230 (13.3%) | 92.40% |

Without a limit: clean 96.25% (751 wrong), stress 83.91% (3,218 wrong).

- **On clean images it works well:** limit 1.0 catches 44% of the mistakes and rejects 1.8% of the right answers; limit 2.0 catches 69% and rejects 4.3%.
- **On messy drawings it works much less well:** limit 1.0 catches 29%, limit 2.0 49%. 73% of the mistakes there are doodles called digits, and 60% of those
  have a gap of 2.0 or more (`step3_unsure_check.log`), so "not sure" does not replace fixing the brightness problem.
- The limits were not chosen or tuned on anything else; pick one on validation before any test-set run.

![not sure, plain W3](step3_unsure.png)

**Extra, not asked for: messy-trained W3** (`step3_unsure_W3_messy.log`). Without a limit: clean 95.86% (829 wrong), stress 93.61% (1,279 wrong).

| limit | clean: mistakes caught | clean: right answers rejected | clean: accuracy of answers given | stress: mistakes caught | stress: right answers rejected | stress: accuracy of answers given |
|---|---|---|---|---|---|---|
| 0.5 | 200 (24.2%) | 157 (0.8%) | 96.80% | 316 (24.7%) | 253 (1.4%) | 95.05% |
| 1.0 | 357 (43.1%) | 318 (1.7%) | 97.56% | 557 (43.5%) | 547 (2.9%) | 96.18% |
| 1.5 | 469 (56.5%) | 535 (2.8%) | 98.10% | 744 (58.1%) | 895 (4.8%) | 97.08% |
| 2.0 | 556 (67.1%) | 789 (4.1%) | 98.54% | 885 (69.2%) | 1298 (6.9%) | 97.79% |
| 3.0 | 682 (82.2%) | 1392 (7.3%) | 99.18% | 1071 (83.7%) | 2286 (12.2%) | 98.75% |

The messy-trained model is unsure when it is wrong more often: on the stress sets limit 1.0 catches 44% and limit 2.0 catches 69%, about as on clean images.

![not sure, messy-trained W3](step3_unsure_messy.png)
