# Tidymodels exit model (F30 formula-parameterized fits, issue #274)

Status: slice A done (decision 0079): the workflow replaced the nnet fits with
parity to 3e-11 on the real folds. Slices B-D open.

## Why

The F30 rubric says modeling functions take the formula and model spec as
arguments, return the same type for any data carrying the formula's columns,
validate the variables, and keep the out-of-time guard. Today
`fit_exit_model()` (`R/model.R`) hard-codes the two formulas (`full`,
`additive`), the `nnet::multinom` call, the per-group split, the `Other`
merge and the constant-share fallback in one body, and
`build_exit_model_predictions()` hand-rolls the fold loop. The analysis
vignette's "Baseline" section describes this model and scores it with the
`exit_model_predictions` table. The goal is a tidymodels harness that
reproduces that baseline first, then makes it cheap to compare alternatives.

## Scope and non-goals

- Replace the fitting, folding and prediction mechanics, not the evaluation
  functions (`exit_calibration()`, `exit_metrics()`, `plot_exit_*()`), which
  consume a predictions tibble and stay as they are.
- Keep the five states (`exit_states()`), the draft-class fold window
  (2022-2026) and the published `exit_model_predictions` /
  `exit_model_scores` schemas (contracts `contract_exit_predictions()` and
  `contract_exit_scores()` must pass unchanged).
- No new engine until parity passes (slice C below). No CFBD calls; track
  mode only.

## Design

### Data

Input is the existing `build_exit_state_rows(forecast_folded_rows(...))`
output: one row per `(playerId, season, draft_class)` with `role`
(`train`/`test`), `state`, `position_group` and the predictors. Censored rows
are already dropped. The outcome `state` is a factor over `exit_states()`
with `continuing` first (the reference level).

### Recipe

One recipe per position group, built from a formula argument:

```r
recipes::recipe(state ~ team + tier + recruiting_status + hs_stars +
                  season_factor, data = train) |>
  recipes::step_novel(recipes::all_nominal_predictors()) |>   # unseen team
  recipes::step_dummy(recipes::all_nominal_predictors()) |>
  recipes::step_interact(~ hs_stars:starts_with("season_factor_"))
```

- `step_novel()` plus `step_unknown` reproduces `align_levels()` (an unseen
  level maps to the training reference level today; the recipe maps it to
  `new`, which has zero training weight. Parity must show this is
  immaterial or document the diff).
- `step_zv()` replaces the per-group `droplevels()` and `factor()` calls.
- The `additive` ablation is a second recipe (`season_index` capped numeric,
  no interaction), not a flag inside the fitter.
- The NA guard (`fit_exit_model()` refuses rows with missing predictors)
  becomes a `contract_schema`-style check at the top of the new fit function,
  not an imputation step.

### Model spec

```r
parsnip::multinom_reg(penalty = 1) |>   # nnet decay, decision 0076
  parsnip::set_engine("nnet", MaxNWts = 1e6, maxit = 200, trace = FALSE) |>
  parsnip::set_mode("classification")
```

`penalty` maps to nnet's `decay`; confirm with `parsnip::translate()` that
the engine receives `decay = 1`, `maxit = 200`, `MaxNWts = 1e6`.

### Workflow and the per-group fit

`workflows::workflow(recipe, spec)` per position group. Two options for the
group structure; decide in slice A with a measurement:

1. **Per-group workflows (parity path).** Split the rows by `model_group`,
   fit one workflow each, via `purrr::map()` over a nested tibble. This is
   exactly the current "every term interacted with position" model.
2. **One workflow with group interactions.** Adds `position_group` terms to
   the recipe. Much larger design matrix; not equivalent. Candidate for the
   comparison phase only.

Keep the current rules as explicit, tested arguments: groups under
`min_group` rows merge into `Other`; a group under `min_fit_rows`, with fewer
than two observed states, or without `continuing` is predicted at its
training share; a failed fit falls back to the share. The fallback becomes a
small constant-probability predictor returning the same columns as
`predict(type = "prob")`, so every group yields one tibble shape.

### Function shape (F30 rubric)

```r
fit_exit_workflow(train, recipe_fn, spec, min_group = 1000L,
                  min_fit_rows = 50L)           # -> exit_fit (list of workflows)
predict_exit_workflow(fit, new)                 # -> tibble, 5 probability cols
```

`recipe_fn` is `function(data) recipe` so one fitter serves the `full` and
`additive` variants and any future feature set. The formula's variables are
validated against `names(train)` with `cli::cli_abort()`. Zero rows in gives
zero rows out. `fit_exit_model()`, `predict_exit_model()`, `align_levels()`
and `exit_model_frame()` are deleted when parity passes (no shims, per F30).

### Out-of-time folds with rsample

`build_forecast_folds()` already yields `(draft_class, role, playerId,
season)`. Convert to an `rsample` object rather than inventing new splits:

```r
rsample::manual_rset(
  splits = purrr::map(classes, \(cls) {
    rsample::make_splits(
      list(analysis = which(rows$draft_class == cls & rows$role == "train"),
           assessment = which(rows$draft_class == cls & rows$role == "test")),
      data = rows)
  }),
  ids = paste0("class_", classes)
)
```

Note `rows` here is the stacked fold table, so the same player-season can
appear in several folds; build each split from that fold's own rows
(`make_splits(data = fold_rows, ...)`) rather than indexing one shared table.
The out-of-time guard is unchanged and gets a dedicated test: for every
split, `max(analysis draft_year) < assessment draft_class`, and no
`(playerId, season)` is in both sets.

Because the five folds are few and large, use plain `purrr::map()` over the
`rset` for the baseline and only reach for `tune::fit_resamples()` once the
workflow set is in play (slice C).

### Metrics

- `yardstick::mn_log_loss()` on the five probability columns reproduces the
  joint log loss. Check against `exit_metrics()`'s `joint` row; yardstick
  clips probabilities at 1e-15 and averages per row, so state any
  difference.
- Calibration, expected-versus-observed exit counts, bootstrap intervals
  (`exit_metrics_interval()`) and top-N precision stay as the custom
  functions, fed the same predictions tibble (columns `probability_*`,
  `status_end_of_season`, `draft_class`, `position_group`).
- Weighting stays player-season (a four-year starter counts four times), as
  the vignette describes.

## Parity test (the gate)

New `tests/testthat/test-exit-workflow-parity.R`, run on the fixtures
(`load_fixture("model_table")`, `"person_season"`, `"outcomes"`), with no
dependence on the full pipeline.

1. **Probabilities match the current baseline.** Build predictions with the
   old `build_exit_model_predictions()` and the new path on the same
   fixtures; join on `(playerId, season, draft_class)`; expect equal row
   counts and keys, and
   `max(abs(old - new)) < 1e-4` for each `probability_*` column. nnet is
   seeded by the RNG, so set the seed identically in both calls and, if drift
   remains, compare joint log loss within `1e-3` instead and record why.
2. **Metrics match.** Joint log loss from `yardstick::mn_log_loss()` equals
   the `joint` row of `exit_metrics()` within `1e-6` on identical
   probabilities (isolates the metric from the fit).
3. **Group rules.** A group below `min_group` merges into `Other`; a group
   below `min_fit_rows` returns its training share; a failed fit falls back
   to the share.
4. **Guards.** Out-of-time (no analysis row on or after the assessed class),
   missing predictor aborts, unknown formula variable aborts, unseen team at
   prediction time yields a valid probability row summing to 1, zero-row
   input gives a zero-row output with the right columns.
5. **Contracts.** `contract_exit_predictions()` and `contract_exit_scores()`
   pass on the new output.

The old test stays until parity passes in CI, then the old functions and this
comparison are removed in the same PR (parity test converts to a snapshot of
the new baseline's joint log loss per fold).

## Slices

A. **Harness and parity (one PR).** Add `tidymodels` pieces (`recipes`,
   `parsnip`, `workflows`, `rsample`, `yardstick`) to DESCRIPTION Imports;
   write `fit_exit_workflow()`, `predict_exit_workflow()` and the
   `rset` builder; point `build_exit_model_predictions()` and
   `build_exit_model_scores()` at them; parity test green; regenerate the
   fixtures only if the schema moves (it should not). Record the choice in
   `decisions/` (0078 or next free number), including the `penalty` to
   `decay` mapping and the `step_novel` difference.
B. **Vignette update.** Baseline section in `vignettes/analysis.qmd` names the
   recipe and spec instead of the formula in a code fence; the figures are
   unchanged because the predictions are. Run `check_card_style()` and the
   vignette-reviewer agent.
C. **Comparison.** `workflowsets::workflow_set()` over feature sets (baseline;
   plus recruiting rating; plus prior-season stats; plus conference or
   coaching change features that `model_table` already carries) and engines
   (nnet baseline; `glmnet` multinomial with penalty tuned within training
   seasons only; optionally xgboost). Scoring is the same out-of-time folds.
   Tuning must happen inside each fold's analysis set (nested resampling over
   earlier draft classes), never on the assessed class. Selection criterion:
   joint log loss, with calibration and top-N precision as checks, since the
   baseline's weak spot is ranking (see the vignette summary).
D. **Fit-time and target hygiene.** One target per spec, `qs2` format for the
   fitted workflows (F30 slice 5), butchered (`butcher::butcher()`) so the
   store stays small, timing recorded against the pre-change
   `exit_model_predictions` seconds in `tar_meta()`.

## Risks and open questions

- Interaction columns from `step_interact()` can be fragile when a group
  lacks a season level; `step_zv()` before it, and test the thin groups.
- `parsnip::multinom_reg` with nnet errors on a response with a never-seen
  level; the constant-share fallback must keep working for those groups.
- Position-group fit time: nnet per group is cheap, but a `workflow_set` with
  tuning multiplies it by folds x grid x groups. Budget before enabling crew.
- Does the 5-state response need the `continuing` reference level
  explicitly? nnet uses the first level; keep `continuing` first.
- Whether to replace `Other` merging with a hierarchical or penalized
  position effect is a modeling question for slice C, not for parity.
