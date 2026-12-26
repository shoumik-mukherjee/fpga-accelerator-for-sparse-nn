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
<!-- NEXT -->
