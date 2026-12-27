# Accuracy study, step 4: check with real human strokes (rules fixed 2026-12-27, before any drawing or stroke was scored)

**Status: no real drawing collected or scored yet. No model has been accepted.** Python study only: no training, no hardware work, no test set.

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

## Collecting: `collect.html`
- 20 classes, 5 rounds in random order, 100 drawings per person. It names the class in words and shows no example picture and no prediction:
  the model and the network code are not loaded.
- It loads the dashboard's own `dashboard/js/demo.js` unchanged and uses its canvas, pen and 28x28 conversion.
- "Undo last" removes the last saved or skipped drawing and asks for it again. "Clear" empties the pad.
- Drawings stay in the browser after every step. `collect.html?fake=1` is a trial mode; its files are marked as fake and are refused by the scoring.
- The JSON files belong in `data/real/`, which git ignores: names and drawings are not pushed.

## Scoring: `python/exp_real.py`
- 26 models: the current checkpoints (one dense, one 2:4, no seeds) and B, messy B, W3, messy W3 with seeds 0, 1, 2, dense and 2:4.
  **Fingerprint of the model files: `d093a08d978183cc`.** The report prints it again; a different value means that a model has changed.
- Accuracy per person and per class, doodles called digits, digits called doodles, smiley -> clock.
- Paired differences: the same drawings for both models. 95% range from 10,000 random redraws of the drawings, separately for each person.
  It covers chance in the drawings, not other people or other training runs.
- It stops at any file that is damaged, fake or has wrong labels. An older export of the same session is not counted twice.

## Checks (made-up drawings only)
- `step4_test_collect.log` (`node scripts/test_collect.js`, headless Edge, real mouse input): the same strokes give exactly the same 784 values in
  `collect.html` as in the dashboard's Demo page, 9 different test drawings in each of 3 window setups. Counter-test, not in the log: with a pen of 39 instead
  of 40 units none of the 9 matched. Buttons, reload, a second tab, 100 drawings, export and "no network access" are checked too.
- `step4_selftest.log` (`python/exp_real.py selftest`): stand-ins made from validation images, marked FAKE and deleted afterwards; **its figures are not results**.
  All 26 models give the saved answers of steps 5 and 6; both rule limits, the 95% range and the refusal of bad files are checked.
- Not covered: touch and pen input, and browsers other than Edge.

## Practical
- Two people give exactly 200 drawings only if nobody skips one. A third person gives a margin.
- Everybody needs a different name or number, also on different computers; the scoring stops if two sessions share one.
- Score once, when all files are there. Looking in between and then collecting more would weaken the rule.
