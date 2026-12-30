# 0083 — Model candidates as registry rows, stored fits, contracts as a table (F30, #274)

- **Status:** Accepted
- **Date:** 2026-12-30
- **Amends:** 0079 (tidymodels exit model), 0082 (parallel pipeline), 0023
  (contract gate)

## Context

The exit model's designs were a hard-coded `variants = c("full", "additive")`
mapped to formulas in function bodies, the fitted workflows were thrown away
after predicting, and the 75 data contracts were 75 hand-written `tar_target()`
calls plus a 75-line gate list. A new model, or a new contract, meant editing
code in several places, which is the opposite of what F30 asks, and F31 (a model
leaderboard) and F32 (explanations of stored fits) need models that are data and
fits that persist.

## Decision

**1. A candidate is a row.** `inst/models/candidates.yml` lists each model:
id, task, variant label, formula, optional interaction, penalty, `maxit`,
grouping and `keep_fit`. `read_candidates()` reads it at the boundary and
`check_candidates()` fails a bad row before any fit (duplicate id, unknown task
or grouping, unparsable formula, missing engine package). `exit_full` and
`exit_additive` reproduce today's two designs. Adding a candidate touches only
the registry (a test adds one in a temporary copy).

**2. A task says what is predicted.** `forecast_task()` (a plain list with a
class) holds the rows every fold trains and scores on, the response and its
levels (the first is the reference a fitted group must have seen), the draft
classes, the metric set with the metrics that get bootstrap intervals, the
scoring scope, the bootstrap cluster and the group rules (`min_group`,
`min_fit_rows`). `exit_task()` is the stage-1 task; `fold_rows()` returns a
fold's training or test rows, and `forecast_rset()` the folds as an
`rsample` `manual_rset` on demand (each split copies its rows, so the task
does not store them). Only task-specific code keeps the `exit_` prefix:
`exit_states()`, `build_exit_state_rows()` (which now encodes the design
columns once, replacing `exit_model_frame()`/`exit_workflow_frame()`),
`exit_task()`, `exit_metrics()`, `build_exit_model_predictions()` and the
contracts. `exit_formula()`/`exit_interaction()` are gone: the registry is
the one place a design lives.

**3. One fit, one predict, one score.** `fit_candidate(train, candidate,
task)` builds the recipe and the parsnip spec (`candidate_spec()`) from the
row, checks the formula against the rows (two-sided, the task's response on
the left, every variable present, none missing) and the out-of-time guard (no
training row drafted at or after its class), fits one workflow per group of
the row's `grouping` (a column, or `pooled`), slims each with `axe_data()`,
`axe_env()`, `axe_call()` and `axe_ctrl()`, and records the task, candidate
and training `playerId`/`season` rows. Not `butcher::butcher()`: its
`axe_fitted()` step removes what `nnet` needs to predict; the four kept steps
leave predictions identical and take a fit from about 177 MB to 34 MB (the
prepped recipe holds the training data). `predict_candidate(fit, new)`
returns one column per response level, the same for fitted and share-fallback
groups. `score_candidate(probs, test, train, task)` runs the task's metric
set pooled and per scope with person-clustered bootstrap intervals, and
`summarise_candidate_scores()` adds the across-classes rows. The published
scores keep their wide schema (`exit_model_scores` and its contract are
unchanged), so the plan's long `metric, estimate, lower, upper` table waits
for F31's leaderboard. `fit_exit_workflow()`, `predict_exit_workflow()`,
`exit_model_spec()`, `exit_recipe()` and the other exit-named generics are
deleted with no shims, and so is the stub `fit_draft_model()` with its
`model_fit` target: the draft-round model (#234) will be a second task
through the same functions.

**4. Fits are targets.** `forecast_candidates` (the checked registry),
`exit_forecast_task`, `forecast_fold_grid` (draft class by candidate, each
row carrying its registry columns and a `seed_offset`) and
`forecast_fold_fits`, one branch per grid row that fits once and predicts the
class's test rows. The fit is stored only for registry rows with
`keep_fit: true` (`exit_full`); every branch keeps its probabilities.
`forecast_fold_scores` bootstraps each branch with the seed
`seed + 10 * class + seed_offset` (0 for `exit_full`, 1 for `exit_additive`,
the old `variant == "additive"` offset). `read_candidate_fit()` reads one
stored fit back for interactive use (F32). The published
`exit_model_scores` and `exit_model_predictions` are identical to the frozen
oracle (`parity/f30-exit-oracle.rds`), `identical()` on both, 0 CFBD calls.

**5. Contracts are a table.** `targets/contracts.R` holds each contract's
command in a list and expands it with `tarchetypes::tar_map()`; `tar_combine()`
feeds the gate. Each target is still `ok_<id>` with the same dependencies
(217 edges before and after), so the audit log, the oracle scripts and the gate
message are unchanged.

**6. Single-consumer intermediates fold into their consumer** (eight targets,
and two constants became plain code) when no card or `R/` code reads them,
bringing `_targets.R` to 141 target calls (236 at baseline).

## Consequences

- A new model for a task is a registry row; a new target is a new task
  through the same functions. F31's leaderboard and F32's explanations build
  on the grid and the stored fits without changing `fit_candidate()`.
- The store keeps one slimmed fit per fold for `exit_full` only
  (104.7 MB for the five `exit_full` folds, from about 310 MB when every fit was kept); `exit_additive` stores only its probabilities.
- `tarchetypes` and `butcher` become dependencies.

## Alternatives not picked

`butcher::butcher()` as is: breaks prediction (measured). Storing only the
probabilities, as before: no explanation without a refit. One `tar_target` per
contract written out: what the table replaces.
