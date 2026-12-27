# Accuracy study, step 4: check with real human strokes (rules fixed 2026-12-27, before any drawing or stroke was scored)

**Status: messy B adopted** (both parts of the rule passed). Chosen model: **messy B, seed 0**, dense and 2:4. The test set was run once for it.
Python study only (integer-only models, not xsim or board results): no training and no hardware work in this step. The new weights are not on the board or in the dashboard.

## Chosen model
| | checkpoint | SHA-256 |
|---|---|---|
| dense | `data/exp2/M_B_s0_dense_last.pt` | `5761d4acdaf79d6189d4499ec7717d90e7dd9216cf317525231371ce02a71d19` |
| 2:4 | `data/exp2/M_B_s0_s24_last.pt` | `9a0d068a3a5efaf372c75b229968d765e184104c5b6811c0dcf6009fd9596f07` |

Paths are relative to `D:\Shoumik\wt-acc`; `data/` is git-ignored, so the files exist only on this computer. Seed 0 was fixed before the scoring (stated by the user).

## Change of plan, 2026-12-27 20:27, before any real drawing was collected or scored
`data/real/` was empty and no stroke data had been fetched when this was written and committed. The first plan (adopt messy B at +5 points on at least 200 hand
drawings from at least 2 people; W3 hardware at +3 points on the same drawings) was committed in `06e584d` and is **replaced** by this one, set by the user:

1. **Replay set: "human strokes replayed through the dashboard pen"** (these are not drawings made on the dashboard). Real pen strokes from public datasets are
   replayed through the unchanged `dashboard/js/demo.js`. Doodles: Quick, Draw! simplified strokes, 1,000 per class. Digits: UCI Pen-Based Digits, original files,
   up to 1,000 per class.
2. **Hand-drawn check:** at least 80 drawings from at least 2 people, made with `collect.html` (2 rounds each, then Export JSON).

### Rules
On the 2:4 models, mean of seeds 0, 1, 2, digits and doodles weighted equally (the average of the two accuracies):
- **Adopt messy B** if it beats plain B by at least 5 points on the replay set AND is not worse than plain B on the hand-drawn check.
- **Consider hardware for W3 only if** messy W3 beats messy B by at least 3 points on the replay set.

Fixed now by Claude Code, where the rules leave it open:
- "Not worse" = the difference is 0 or more. The equal weighting also holds for the hand-drawn check. The 95% ranges are reported and decide nothing.
- Until the hand-drawn check has enough drawings, the first rule can only be "not adopted" (replay part failed) or "waiting for the hand-drawn check".
- Partly finished sessions count; all their saved drawings count, skipped ones do not.
- Doodles: the first 1,000 drawings with `recognized: true` from row 100,000 on, per class (used so far: rows 0 to 16,999). Digits: 1,000 per class drawn with a
  fixed random seed from the training and test files together, so that all 44 writers can appear.
- Size: the longest side of the pen path is 50, 70 or 90% of the pad, a third of each class each, given out with a fixed random seed; centred. No drawing is looked at
  or left out because of how it looks.

## The replay set: human strokes replayed through the dashboard pen
Frozen and committed (`a672b72`, 2026-12-27 20:46:52) before the first scoring. `step4_replay_set.npz`, hash `3b8fa055587aafdf`; built by `python/exp_replay.py` and
`scripts/replay_strokes.js`; logs `step4_replay_set.log`, `step4_replay_overlap.log`.

| | source | licence | taken |
|---|---|---|---|
| Digits | "Pen-Based Recognition of Handwritten Digits", original files, E. Alpaydin and F. Alimoglu, UCI, doi 10.24432/C5MG6K | CC BY 4.0 | 1,000 of 1,055 to 1,144 per class, random with a fixed seed, 44 writers in the source |
| Doodles | "The Quick, Draw! Dataset", simplified strokes, Google | CC BY 4.0 | 1,000 per class, the first recognised ones from row 100,000 on |

Changes made to the data: scaled and centred on the pad, redrawn with the dashboard pen, converted to 28x28.
- **Repeatable:** two complete replays give the same 784 values for 20,000 of 20,000 drawings; 400 random drawings replayed by themselves are at their right place.
- **Same as the real pad:** 40 of 40 drawings equal real mouse input. `dashboard/js/demo.js` is unchanged.
- **First attempt dropped, before any scoring:** with the graphics card, 59 of 20,000 drawings differed between two replays, mostly in one value by up to 5 of 255 steps.
  The set is therefore rendered without it. So on a real computer the 784 values can also differ by such tiny amounts from one time to the next.
- **No overlap with our images:** 0 of 20,000 pictures are identical to one of our 200,000 training, 20,000 validation or 20,000 test images. In the dataset's own bitmaps the most
  similar doodle pair reaches 0.954 (1 = identical). Positive control: 200 of 200 drawings from rows we did use are found again at exactly their row.

![5 per class, not picked by hand](step4_replay_grid.png)

## Results on the replay set (`step4_replay_score.log`)
Accuracy in %, mean of 3 seeds (current: one model); "both" = digits and doodles weighted equally. Dense and per-class figures are in the log.

| 2:4 | both [min, max of the seeds] | digits | doodles | doodle called digit | digit called doodle |
|---|---|---|---|---|---|
| current | 59.40 | 84.27 | 34.52 | 58.20 | 0.02 |
| B | 52.31 [50.50, 54.24] | 87.13 | 17.48 | 79.01 | 0.02 |
| messy B | 86.54 [85.85, 87.23] | 81.21 | 91.87 | 1.54 | 3.04 |
| W3 | 50.49 [47.90, 52.12] | 90.02 | 10.96 | 88.26 | 0.00 |
| messy W3 | 90.16 [90.04, 90.36] | 85.73 | 94.59 | 0.87 | 2.01 |

| Rule, 2:4 | difference [95% range] | every seed | limit | outcome |
|---|---|---|---|---|
| messy B minus B | **+34.24** [+33.83, +34.64] | +33.00, +33.67, +36.05 | +5.0 | passed; the hand-drawn check passed too (next section): **adopted** |
| messy W3 minus messy B | **+3.62** [+3.37, +3.87] | +2.86, +4.20, +3.81 | +3.0 | **YES, consider hardware for W3** |

- **The brightness problem is real with human strokes:** models trained without messy drawings call 58 to 88% of the doodles digits (2:4). Messy training removes this almost completely.
- **It costs digits:** messy B is 5.92 points below B on digits, messy W3 4.29 below W3. The doodles gain 74.39 and 83.63.
- **The W3 rule passes with little room:** +0.62 above the limit, and seed 0 alone (+2.86) would miss it. "Consider" is not "build": fit, cycles and energy of W3 are unknown.
- **Weak digits in all models:** 9 (32 to 58%), 1 (62 to 81%) and, for messy B, 7 (70%). They are mostly read as 3 (the 9), 4 or 7 (the 1) and 2 (the 7) (`step4_replay_side.log`).
  The wrong ones looked at are a 1 with a long upstroke, a crossed 7 and a hooked 9; that such styles are rare in MNIST is a likely reason, not checked.
- **Side check, not used for the rules:** the same strokes rendered with the graphics card give +34.35 and +3.59.
- **Limits:** the strokes were not drawn on this pad. The digit pen was sampled every 0.1 s, so curves are slightly angular; the doodle strokes are simplified by the dataset. Sizes are
  set by us; at 50% small details run together. The 95% range covers chance in the drawings, not the few writers behind the digits, nor other training runs.

## Results of the hand-drawn check (`step4_hand_score.log`, names replaced by P1 and P2)
132 drawings made by hand in `collect.html` by 2 people: P1 52 (28 digits, 24 doodles), P2 80 (40, 40); none skipped. Scored once (stated by the user).
Accuracy in %, 2:4, mean of 3 seeds (current: one model); "both" = digits and doodles weighted equally.

| 2:4 | both [min, max of the seeds] | digits | doodles | doodle called digit | digit called doodle |
|---|---|---|---|---|---|
| current | 62.27 | 82.35 | 42.19 | 54.69 | 0.00 |
| B | 54.34 [52.07, 57.40] | 86.27 | 22.40 | 73.96 | 0.00 |
| **messy B** | 84.71 [83.41, 86.44] | 80.88 | 88.54 | 2.08 | 6.86 |
| W3 | 51.09 [48.71, 52.62] | 90.20 | 11.98 | 88.02 | 0.00 |
| messy W3 | 88.30 [86.49, 89.61] | 82.84 | 93.75 | 0.52 | 9.80 |

| 2:4 | difference [95% range] | every seed | P1 | P2 | limit | outcome |
|---|---|---|---|---|---|---|
| messy B minus B | **+30.38** [+25.05, +35.34] | +26.01, +32.22, +32.90 | +33.43 | +28.33 | 0 | **passed: messy B adopted** |
| messy W3 minus messy B | +3.58 [+0.98, +6.51] | +5.38, +2.21, +3.17 | +2.78 | +4.17 | none here | the W3 rule uses the replay set only |

- Same picture as on the replay set (+34.24): large gain on doodles (+66.15), some loss on digits (-5.39).
- **More digits are called doodles:** 6.86% with messy B, 0 with B and with the current model.
- **Limits:** 2 people and 6 or 7 drawings per class, so the figures of single classes say little. The 95% range does not cover other people.

## Test set, one run for the chosen model (`step4_test_once.log`, `python/exp_test_once.py`)
Run 2026-12-27 21:17:32, after the choice, so it had no part in it. 20,000 images: 10,000 MNIST digits, 1,000 Quick, Draw! drawings per doodle class. Integer-only.
Before it, the same code rebuilt the validation images exactly and gave the known validation figures. The script refuses a second run.

| | test accuracy | digits | doodles | doodle called digit | digit called doodle | smiley -> clock |
|---|---|---|---|---|---|---|
| **messy B seed 0, dense** | **94.930%** (18986 / 20000) | 97.06 | 92.80 | 0.55 | 1.71 | 40 of 1000 |
| **messy B seed 0, 2:4** | **94.295%** (18859 / 20000) | 96.52 | 92.07 | 0.62 | 1.88 | 47 of 1000 |
| current, dense (`mistakes.log:48`) | 94.64% | 98.17 | 91.10 | | | |
| current, 2:4 (`mistakes.log:87`) | 94.45% | 97.77 | 91.12 | | | |

- **On clean test images the chosen model is about level with the current one:** dense +0.29 points, **2:4 -0.16 points**. Digits get worse (-1.11 and -1.25), doodles better
  (+1.70 and +0.95). The gain of messy B is on pen drawings, not on the test set.
- **Weakest class: 0**, 89.18% dense and 88.47% 2:4.
- 2:4 against dense: -0.64 points.
- The test images were not new to the study: step 1 looked at the current model's mistakes on them. Messy B was not run on them before this.

## Collecting: `collect.html`
- 20 classes, up to 5 rounds in random order; **2 rounds (40 drawings) per person are enough**, then Export JSON. It names the class in words and shows no example picture and no prediction:
  the model and the network code are not loaded.
- It loads the dashboard's own `dashboard/js/demo.js` unchanged and uses its canvas, pen and 28x28 conversion.
- "Undo last" removes the last saved or skipped drawing and asks for it again. "Clear" empties the pad.
- Drawings stay in the browser after every step. `collect.html?fake=1` is a trial mode; its files are marked as fake and are refused by the scoring.
- The JSON files belong in `data/real/`, which git ignores: names and drawings are not pushed.

## Scoring: `python/exp_real.py`
- 26 models: the current checkpoints (one dense, one 2:4, no seeds) and B, messy B, W3, messy W3 with seeds 0, 1, 2, dense and 2:4.
  **Fingerprint of the model files: `d093a08d978183cc`.** The report prints it again; a different value means that a model has changed.
- Accuracy per person and per class, doodles called digits, digits called doodles, smiley -> clock.
- Paired differences: the same drawings for both models, digits and doodles weighted equally. 95% range from 10,000 random redraws, digits and doodles of each person (or size) separately.
- `exp_real.py replay` scores the replay set and refuses any other set or models. `exp_real.py` scores the hand-drawn check and then prints the final decision.
- It stops at any file that is damaged, fake or has wrong labels. An older export of the same session is not counted twice.

## Checks (made-up drawings only)
- `step4_test_collect.log` (`node scripts/test_collect.js`, headless Edge, real mouse input): the same strokes give exactly the same 784 values in
  `collect.html` as in the dashboard's Demo page, 9 different test drawings in each of 3 window setups. Counter-test, not in the log: with a pen of 39 instead
  of 40 units none of the 9 matched. Buttons, reload, a second tab, 100 drawings, export and "no network access" are checked too.
- `step4_selftest.log` (`python/exp_real.py selftest`): stand-ins made from validation images, marked FAKE and deleted afterwards; **its figures are not results**.
  All 26 models give the saved answers of steps 5 and 6; both rule limits, the 95% range and the refusal of bad files are checked.
- Not covered: touch and pen input, and browsers other than Edge.

- **Reviewer:** the new code and the five earlier fixes were reviewed before the set was frozen. Four of the five held; the rule self-tests were incomplete and were completed.
  Also added then: the replay figures' way into the rules is tested, the overlap proof fails on any identical picture, and the order of the set is checked. These last changes were tested, not reviewed again.

## Hand-drawn check: practical (as given before the collecting)
- At least 80 drawings from at least 2 people. Two people with 2 rounds give exactly 80: after a skip, draw a few of round 3, or ask a third person.
- The rule counts totals only: it does not require 40 from everybody. The report shows the number per person.
- Everybody needs a different name or number, also on different computers; the scoring stops if two sessions share one.
- Score once, when all files are there. Looking in between and then collecting more would weaken the rule.
