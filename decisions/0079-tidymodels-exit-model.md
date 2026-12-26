# 0079 — Fit the exit model with a tidymodels workflow (F30, #274)

- **Status:** Accepted
- **Date:** 2026-12-25

## Context

Decision 0076 made the stage-1 exit model one `nnet::multinom` per position
group over five mutually exclusive states. `fit_exit_model()` builds both
formulas (`full`, `additive`), the group merge, the constant-share fallback and
the `nnet` call in one body, and `build_exit_model_predictions()` hand-rolls
the fold loop. F30 (#274) asks that modeling functions take the formula and
model spec as arguments, return one type for any data carrying the formula's
columns, validate their variables and keep the out-of-time guard. The analysis
vignette's baseline section also wants candidate models compared on the same
folds, which the current structure makes expensive: each candidate means a new
fitter and a new loop.

The plan is in `plans/tidymodels-exit-model.md`.

## Decision

**1. Tidymodels carries the fit.** Each position group gets a `workflows`
workflow: a `recipes` recipe for the predictors and a `parsnip::multinom_reg()`
spec on the `nnet` engine, with `penalty = 1` standing in for the current
`decay = 1` (decision 0076's measured plateau), `maxit = 200` and
`MaxNWts = 1e6`. The recipe is a function argument (`recipe_fn`), so the `full`
and `additive` variants and any later feature set go through one fitter.

**2. Folds are an `rsample` object.** The existing fold table
(`build_forecast_folds()`) becomes a `manual_rset`, one split per draft class
2022-2026. Each split trains on seasons whose label settled before that class
and assesses on the class. The out-of-time rule is unchanged and tested
directly.

**3. The group rules stay explicit.** Groups under `min_group` merge into
`Other`; groups under `min_fit_rows`, with fewer than two observed states or no
`continuing` state, or whose fit fails, are predicted at their training share.
The share predictor returns the same columns as the fitted workflows.

**4. Metrics.** `yardstick::mn_log_loss()` supplies the joint log loss.
Calibration, expected-versus-observed counts, bootstrap intervals and top-N
precision stay as the existing functions over the predictions tibble. The
published `exit_model_predictions` and `exit_model_scores` schemas and their
contracts do not change.

**5. Parity before anything new.** The first change must reproduce the
current baseline's predictions on the fixtures (probabilities within 1e-4, or
joint log loss within 1e-3 with the cause recorded). Only then are
`fit_exit_model()`, `predict_exit_model()`, `align_levels()` and
`exit_model_frame()` deleted, with no shims (F30 policy), and alternative
feature sets or engines compared with `workflowsets`.

**Alternatives not picked.** Keep the hand-written `nnet` code and only
parameterize the formula: smallest change, but every new candidate still needs
its own fold loop and prediction code. A single workflow with position-group
interactions: a much larger design matrix and not equivalent to the current
per-group fits, so it is a comparison candidate, not the parity path. `mlr3` or
`caret`: the repo already uses tidyverse conventions, and tidymodels composes
with the existing tibbles and `|>` style.

## Hypotheses / expectations

- The tidymodels path reproduces the 0076 baseline closely enough to pass the
  parity test with the same seeds, so the vignette figures do not change.
- `step_novel()` (unseen team becomes `new`) and `align_levels()` (unseen team
  becomes the first training level) differ only for teams absent from the
  training seasons, a small share of test rows.
- A workflow set over feature sets and engines runs within the existing
  pipeline time budget, since the fits are small. This is untested and depends
  on folds x grid x groups once tuning starts.
- The baseline's weak ranking (top-N precision) is a feature problem more than
  an engine problem, so most of any gain will come from added features, not
  from a different engine.

## Consequences

- Adds `recipes`, `parsnip`, `workflows`, `rsample` and `yardstick` to
  DESCRIPTION Imports (and later `workflowsets`, `tune`, `glmnet`, `butcher`
  for the comparison slice).
- Fitted workflows are larger than raw `multinom` objects; store them with
  `qs2` and `butcher` them (F30 slice 5) rather than keeping them in the DuckDB.
- Tuning must stay inside each fold's training seasons. Choosing a penalty or
  feature set on the assessed class would leak, so selection uses nested
  resampling over earlier draft classes.
- Decision 0076's model and metrics stay in force; this record changes the
  mechanics, not the question, the states or the scoring.
- Adds a dependency surface and a parity test to maintain until the old path
  is removed.

## Outcome / what we learned

Slice A (2026-12-25): on the real `model_table`, every draft class 2022-2026
(9,206 to 11,958 scored rows per fold, nine position groups, all fitted)
matched the decision 0076 predictions to a maximum absolute difference of
3e-11, so the figures did not move. `step_novel()` and `align_levels()` score
an unseen team identically, since the `new` dummy is dropped by `step_zv()`.
Fit time is about the same as the hand-written path (roughly five minutes for
the five folds). `fit_exit_model()`, `predict_exit_model()` and `align_levels()`
were deleted; the parity comparison became a frozen-values test. A two-state
group exposed a parsnip quirk (one wide row of probabilities), handled in
`predict_exit_workflow()`; the old predictor could not score such a group at
all. Comparing feature sets and engines (slice C) is still to do.
