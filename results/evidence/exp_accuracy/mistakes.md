# Accuracy study, step 1: what do the current models get wrong? (2026-12-26)

All figures are Python results of the integer-only model (`IntNet` in `python/cnn_24.py`), run by `python/exp_mistakes.py`.
They are not xsim and not board results. No training was done. Log: `mistakes.log` in this folder (quoted as `log:line`).

**Check first.** The integer networks are identical to `dashboard/data/model.js`, and the known accuracy is reproduced:
dense **94.64%** (18927 / 20000), 2:4 **94.45%** (18889 / 20000) (`log:8-9`; reference `results/evidence/mix20_eval.log:10`).
Both checkpoints have the same SHA-256 before and after (`log:1-2,324-325`), here and in wt-phase4.

## 1. Accuracy per class, worst first
Sources: dense `log:12-31`, 2:4 `log:51-70`. Doodles: 1000 test images each. Digits: 892 to 1135 each.

| # | dense | | 2:4 | |
|---|---|---|---|---|
| 1 | smiley face | 78.80% | smiley face | 79.50% |
| 2 | flower | 83.30% | flower | 83.40% |
| 3 | sun | 88.80% | sun | 88.00% |
| 4 | fish | 91.60% | tree | 92.60% |
| 5 | tree | 91.70% | fish | 93.40% |
| 6 | clock | 94.70% | house | 93.80% |
| 7 | star | 94.80% | star | 94.10% |
| 8 | apple | 95.30% | apple | 95.00% |
| 9 | house | 95.40% | clock | 95.40% |
| 10 | 9 | 96.23% | car | 96.00% |
| 11 | car | 96.60% | 9 | 96.13% |
| 12 | 8 | 96.82% | 8 | 96.71% |
| 13 | 2 | 97.38% | 4 | 97.15% |
| 14 | 6 | 97.81% | 7 | 97.37% |
| 15 | 4 | 98.47% | 2 | 97.58% |
| 16 | 7 | 98.54% | 6 | 97.91% |
| 17 | 1 | 98.94% | 5 | 98.21% |
| 18 | 5 | 99.10% | 3 | 98.51% |
| 19 | 3 | 99.11% | 1 | 98.68% |
| 20 | 0 | 99.29% | 0 | 99.39% |

Mistakes: dense 1073 (183 digits, 890 doodles), 2:4 1111 (223 digits, 888 doodles) (`log:11,50`).
Smiley face, flower and sun make 491 of 1073 (45.8%) and 491 of 1111 (44.2%) of them (COMPUTED: 212+167+112 and 205+166+120).

## 2. The 10 most common mix-ups (true -> predicted)
Sources: `log:33-42` and `log:72-81`.

| dense | count | 2:4 | count |
|---|---|---|---|
| smiley face -> clock | 128 | smiley face -> clock | 131 |
| flower -> tree | 66 | flower -> tree | 77 |
| sun -> star | 65 | sun -> star | 65 |
| fish -> car | 40 | fish -> car | 32 |
| flower -> star | 32 | flower -> star | 24 |
| tree -> flower | 24 | smiley face -> fish | 23 |
| smiley face -> car | 22 | tree -> flower | 22 |
| fish -> star | 20 | car -> fish | 21 |
| smiley face -> fish | 20 | smiley face -> car | 18 |
| tree -> star | 19 | star -> fish | 16 |

The ten together: 40.6% (dense) and 38.6% (2:4) of all mistakes (`log:43,82`). The confusion goes one way: an answer
"smiley face" is right 97% of the time, an answer "clock" only 85 to 86% (precision, `log:12,17,51,59`).

## 3. Shared mistakes (`log:90`)
| | images |
|---|---|
| both models wrong | 886 (797 with the same wrong answer) |
| only dense wrong | 187 |
| only 2:4 wrong | 225 |
| at least one wrong | 1298 |

Most mistakes are shared (79.7% of the 2:4 mistakes, COMPUTED 886/1111), so 2:4 pruning is not their main cause.

## 4. Score gap between 1st and 2nd choice
The gap is in logit units (integer score x the output scale), so both models compare directly. My limits: **close** = gap below 1
(1st choice less than 2.7x as likely as the 2nd by softmax), **confident** = gap 3 or more (at least 20x).
Sources: `log:45-47,84-86`.

| | answers | median gap | close | middle | confident |
|---|---|---|---|---|---|
| dense, right | 18927 | 6.64 | 574 (3.0%) | 2167 (11.4%) | 16186 (85.5%) |
| dense, wrong | 1073 | 1.01 | 532 (49.6%) | 430 (40.1%) | 111 (10.3%) |
| 2:4, right | 18889 | 6.34 | 594 (3.1%) | 2314 (12.3%) | 15981 (84.6%) |
| 2:4, wrong | 1111 | 0.95 | 581 (52.3%) | 419 (37.7%) | 111 (10.0%) |

About half of the mistakes are close calls and a tenth are confident. The true class was the 2nd choice in 61.3% of the
mistakes of either model (`log:47,86`).

## 5. Looking at the pictures: MY OWN JUDGEMENT, not a measurement
Grids (each 28x28 image enlarged 6x, exactly what the network gets; tile lists with test indices in `log:92-322`):
`random40_*.png`, `confident40_*.png`, `worst3_*.png`, with `dense` and `s24` (= 2:4) versions.

I (Claude, an AI model, not a person) first judged the 40 random 2:4 mistakes without labels (`random40_s24_blind.png`) and
compared afterwards. I did know that every image was a mistake of the model. My guess was right for 31 of 40.

| 40 random 2:4 mistakes | tiles | count |
|---|---|---|
| clear, the model should get it right | 1 6 8 11 12 13 16 17 18 20 21 22 24 30 33 35 36 40 | 18 (45%) |
| sloppy but readable | 4 10 14 26 34 37 39 | 7 (18%) |
| unclear, or it looks like another class | 2 3 5 7 9 15 19 23 25 27 28 29 31 32 38 | 15 (38%) |

"Unclear" = I marked it unclear before seeing the label (9), or I read it as another class (6 more: 5, 19, 28, 29, 32, 38).
Tiles 19 and 28 looked like clear fish to me but are labelled sun.
Scaled to all 1111 mistakes of the 2:4 model that is roughly 500 clear and 420 unclear, but 40 tiles is a small sample: the 95%
ranges are about 31 to 60% clear and 24 to 53% unclear (COMPUTED, Wilson interval).

The other grids I judged with the labels visible, so these counts are weaker:
- 40 random dense mistakes: about 17 clear, 8 sloppy, 15 unclear. The same picture.
- 40 most confident 2:4 mistakes: about 15 clear, 8 sloppy, 17 unclear or doubtful label. The two most confident ones (a "star" that looks
  like a sun, a "sun" that looks like a star) seem to be the label's fault. Clear failures: smiley faces called clock, spiky suns called star.
- 3 worst classes, 2:4: clear are about 6 of 10 smiley faces, 3 of 10 flowers, 4 of 10 suns. Smiley face is the class with
  most to win. Several flowers are hard to tell from a tree.

## 6. Training images now
**Augmentation** (`augment()`, `python/cnn_24.py:160-168`, used for every mix20 training batch):

| Kind | Now |
|---|---|
| tilt | yes, -10 to +10 degrees |
| scale | yes, 0.85 to 1.10, same in x and y |
| shift | yes, up to 2 px in x and y |
| line thickness | **no** |
| slant (shear) | no |
| stretch in one direction | no |
| wobble (elastic deformation) | no |
| gaps, missing strokes, stray dots | no |
| line brightness or blur | no (only the slight blur of resampling) |
| mirror image (doodles only, never digits) | no |

**Line thickness is the notable gap.** Digits have thick lines and doodles thin ones: median stroke width 2.00 against 1.00 px (`log:5-6`).
On the dashboard one pen draws everything: 40 units on a 560 pad, then scaled so that the longest side is 20 px
(`dashboard/js/demo.js:12-13,36`), so its line is 1.4 px for a drawing that fills the pad and 2.9 px for one half that size
(COMPUTED: 40 x 20/560 and 40 x 20/280). Demo doodles are therefore thicker than nearly all training doodles (90th percentile 1.36 px).
This test set cannot show whether that costs accuracy, because its doodles are thin too.

**Validation set: none exists.** `cnn_24.py` has only train and test (`:69,83-84,122`) and prints the test accuracy after each epoch (`:191`).
The code does not pick an epoch by it, but the Phase 4 conv1 decision was made on test accuracy.

Proposal, 20,000 images with the same class mix as the test set:
- Doodles: rows 16000 to 16999 of each Quick, Draw! file. Training uses 0 to 14999 and the test 15000 to 15999, so these were never used;
  every file has more than 120,000 drawings (`log:7`).
- Digits: the last 10,000 of the 60,000 MNIST training images, taken out of training (50,000 stay).
- The current models were trained on those digits, so the baseline must be retrained on the reduced training set for a fair comparison.
- Choose everything on validation accuracy, with several seeds. Run the test set once, for the final model.

## 7. Main cause and what to try first
**Main cause, my reading: the network is underfitted, not overfitted.** On 20,000 images it was trained on, it is no better
than on the test images: dense 94.07% against 94.64%, 2:4 93.89% against 94.45% (`log:48,87`). Smiley face reaches only about 81%
even on training images (`log:12,51`). So it has not learned the small details (eyes and mouth against clock hands,
rays against star points). Either training was too short (6 + 3 epochs, `cnn_24.py:70`) or this small network cannot hold more;
this step cannot tell which. The second cause is the data: over a third of the mistakes look unclear or wrongly labelled to me,
and no model will fix most of those.

**Try first: train the same network longer** (for example 30 epochs instead of 6, then a longer 2:4 fine-tune), judged on the new validation set.
It needs no RTL change, only new weights, and it answers the open question. If accuracy hardly moves, the network size is the limit;
then a larger teacher network (same hardware) or more conv2 channels (new hardware) come next.
More drawings or stronger augmentation alone mainly fight overfitting, which is not what we see. Thickness augmentation is still worth
a separate test for the live demo.
