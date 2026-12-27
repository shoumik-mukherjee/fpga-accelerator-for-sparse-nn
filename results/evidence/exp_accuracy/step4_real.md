# Accuracy study: check with real drawings (rules fixed 2026-12-27, before any drawing was collected)

**Status: no real drawing collected or scored yet. No model has been accepted.** Python study only: no training, no hardware work, no test set.

## Rules, set by the user
On the 2:4 models, mean of seeds 0, 1, 2, with at least 200 real drawings from at least 2 people (skipped drawings do not count):
- **Adopt messy B** if it beats plain B by at least 5 points.
- **Consider hardware for W3 only if** messy W3 beats messy B by at least 3 points.

How `exp_real.py` applies them, also fixed now: accuracy over all drawings pooled, so every drawing counts the same; the difference itself decides;
the 95% range is reported next to it and does not change the outcome. With fewer drawings or people the answer is "NO DECISION".
These rules replace the clean-accuracy rule of step 6 for choosing a model; the result of step 6 stays as it is reported in `step3_messy.md`.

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
