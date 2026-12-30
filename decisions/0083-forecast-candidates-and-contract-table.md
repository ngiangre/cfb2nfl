# 0083 — Model candidates as registry rows, stored fits, contracts as a table (F30, #274)

- **Status:** Accepted (the task/candidate interface is partly built; see
  "Not yet")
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

**2. One fit function.** `fit_candidate(train, candidate)` builds the
workflow from the row, slims it, and records the candidate and the training
`playerId`/`season` rows. The slimming is `axe_data()`, `axe_env()`,
`axe_call()` and `axe_ctrl()`, not `butcher::butcher()`: its `axe_fitted()`
step removes what `nnet` needs to predict. The four kept steps leave
predictions identical and take a fit from about 177 MB to 34 MB (the prepped
recipe holds the training data).

**3. Fits are targets.** `forecast_candidates` (the checked registry) and
`exit_fold_fits` (one branch per draft class and candidate) feed
`exit_fold_probs`, which only predicts. A fold fits once, and a stored fit can
be explained later (F32) from its own training rows without leaking the
assessed class. The published `exit_model_scores` and `exit_model_predictions`
are unchanged: identical to the frozen oracle (`parity/f30-exit-oracle.rds`),
maximum difference 0.

**4. Contracts are a table.** `targets/contracts.R` holds each contract's
command in a list and expands it with `tarchetypes::tar_map()`; `tar_combine()`
feeds the gate. Each target is still `ok_<id>` with the same dependencies
(217 edges before and after), so the audit log, the oracle scripts and the gate
message are unchanged.

**5. Single-consumer intermediates fold into their consumer** (eight targets,
and two constants became plain code) when no card or `R/` code reads them,
bringing `_targets.R` to 141 target calls (236 at baseline).

## Consequences

- A new exit-task model is a registry row; F31's leaderboard and F32's
  explanations build on stored fits without changing `fit_candidate()`.
- The store grows by about 310 MB for ten stored fits. Candidates marked
  `keep_fit: false` should skip storage when the registry grows; today every
  row keeps its fit.
- `tarchetypes` and `butcher` become dependencies.
- Dropping `exit_model_frame()` and `exit_workflow_frame()` (decision 0079
  said to delete them after parity) waits for the task interface below.

## Not yet

The plan (`plans/f30-close-out.md`, Step 5) also has a `forecast_task()`
object, generic `predict_candidate()`/`score_candidate()` names, the deletion
of the stub `fit_draft_model()` and the exit-prefixed generic helpers, and a
pooled grouping. They are not built; the registry above is the part F31 needs
first. `fit_draft_model()` is still a stub.

## Alternatives not picked

`butcher::butcher()` as is: breaks prediction (measured). Storing only the
probabilities, as before: no explanation without a refit. One `tar_target` per
contract written out: what the table replaces.
