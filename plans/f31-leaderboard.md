# F31 model leaderboard: every task in one PR (#299, #300, #301, #302)

Status 2026-12-31: implemented on `model/f31-leaderboard` (results in decision 0087's outcome; the build budget overrun is a maintainer call). Branch `model/f31-leaderboard`
from `main`. One PR closes #299 to #302 and ticks F31's boxes in
`product/features.md`. The branch is a stack of self-contained commits, one per
step, each leaving the gate green (tests, `contract_gate`, `tar_validate()`),
so the PR can be reviewed one commit at a time.

## Where `main` stands

- Decision 0083 built the interface F31 needs: `inst/models/candidates.yml`
  (two rows, `exit_full` and `exit_additive`), `forecast_task()`/`exit_task()`,
  `fit_candidate()`, `predict_candidate()`, `score_candidate()`, and the
  targets `forecast_candidates` → `exit_forecast_task` → `forecast_fold_grid`
  → `forecast_fold_fits` (one branch per class × candidate) →
  `forecast_fold_scores` → `exit_model_scores`, plus `exit_model_predictions`.
- `exit_model_scores` and `exit_model_predictions` are **published** (DuckDB
  bundle, `inst/dict`, `contract_exit_scores()` hard-codes the variants
  `full`/`additive`). The leaderboard must not change them.
- Only one engine exists: `candidate_spec()` aborts on anything except
  `nnet`, and `check_candidates(engines = "nnet")`. `glmnet`, `ranger` and
  `xgboost` are not installed locally.
- Folds (exit task): train 55,584 to 94,503 rows, test 8,774 to 11,958 rows
  per class (2022 to 2026). Measured branch times: fit 44 to 104 s per
  class × candidate, score 15 to 25 s per branch (per-position bootstrap).
- **Published intervals are not paired.** `score_forecast_fold()` seeds each
  branch with `seed + 10 * class + seed_offset`, so two candidates get
  different bootstrap draws. The leaderboard needs its own paired bootstrap
  (Step 4); the published scores keep theirs.
- **The nnet start comes from the targets branch seed.** `fit_candidate()`
  sets no seed, so `nnet`'s random starting weights depend on the branch name,
  and the branch name is a hash of the grid row. Adding registry columns
  renames every branch, so `exit_full`'s probabilities can move in the last
  digits. Step 2 deals with this.

## Fixed constraints (every step)

- 0 CFBD calls (track mode, `CFBD_API_KEY` unset, `CFB2NFL_CALL_LOG` empty).
- No new published table: the leaderboard targets are target-only (decision
  0041), kept out of the DuckDB, the dicts and `data-model.md`.
- `exit_model_scores` and `exit_model_predictions` stay `identical()` to
  `parity/f30-exit-oracle.rds`, or the diff is measured, reviewed and recorded
  (Step 2 only).
- **Rules before results.** The decision record (Step 1) is committed before
  any new candidate is scored, and nobody looks at a leaderboard number
  before then. The commit order is how the PR shows that the rule was fixed
  before the results existed.
- Every new exported function gets a roxygen `@family model stage` (or
  `contracts`), `@return`, a `\dontrun{}` example on a real fixture, and a
  direct test. The 0085 rule applies: no private single-caller helper that
  would read better inlined.
- `air format . --check` clean; `check_card_style()` clean; NEWS.md updated.

## Step 0. Baseline measurements

The cold scratch-copy build was not allowed (copying 900 MB of `data/`), so
by the maintainer's choice the budget is judged on the exit chain in the main
store: the summed `tar_meta()` seconds of the branches F31 adds, divided by
the four crew workers. Baseline (2026-12-31, `main` at `a4c0c893`): fit
branches 709 s summed, score branches 181 s summed, 10 branches each.

## Step 1. Decision record 0087 (#299)

`decisions/0087-model-leaderboard-rules.md` (0084 to 0086 are taken; the card
and #299 still say "0083 to 0085" or "0086", fix both). Link it from F31's
card. It fixes the following before any score exists:

- **Primary metric:** joint multinomial log loss (the `joint` row of
  `exit_metrics()`).
- **Secondary metrics** (reported, never ranked on): the calibration slope of
  the `drafted` state, and the top-N precision of the NFL-entry ranking (the
  `national_football_league_entry` row).
- **Selection window:** the 2022 to 2025 classes. The ranking statistic is
  the mean of the four per-class joint log losses (the same equal-class
  convention as the across-classes row of `exit_model_scores`).
- **Paired bootstrap:** B = 1000 draws, resampling persons
  (`person_identifier`) once over the test rows of all five classes, so a
  person whose seasons fall in two classes moves as one cluster; one draw set
  serves every window. Every candidate is scored on the
  same draws. Intervals are 2.5%/97.5% percentiles of each metric and of each
  candidate's difference from the baseline.
- **Multiplicity rule:** only the single best non-baseline candidate on the
  selection window is tested on the 2026 holdout. It replaces the baseline
  only if its paired 2026 difference in joint log loss has an interval wholly
  below zero. No other candidate is tested on 2026, so one comparison spends
  the holdout. 2026 is the holdout for this round only; a later round needs a
  new rule in a new record.
- **Switch and freeze:** a switch is its own decision record and lands before
  F17's `forecast-2027-after-season` freeze (#235). A switch not decided by
  the freeze date the maintainer sets is dropped and the baseline ships. A
  frozen release never changes; after the freeze the leaderboard only scores
  new candidates.
- **Candidate settings fixed in advance** (no tuning, F31 is out of scope for
  that): the glmnet `penalty` and `mixture`, the ranger `trees`, `min_n` and
  `seed`, each written down here with a one-line reason.
- **Build budget:** at most **10 minutes** added, measured as in Step 0. Over budget, registry rows
  marked `expensive: true` are fitted only with
  `CFB2NFL_LEADERBOARD_FULL=true`, and the card prints which candidates
  that leaves out.

Commit: `docs(decisions): leaderboard primary metric, multiplicity rule and
switch rule (F31)`.

## Step 2. Engines and registry columns (#300, part 1)

Adding the first non-`nnet` candidates means teaching the code new engines
once. After that, a new candidate on a supported engine is a registry row
only, which is what the criterion asks for.

1. `read_candidates()`: new optional columns, all defaulting to `NA`/`FALSE`:
   `mixture`, `trees`, `min_n`, `seed` (integer), `baseline` (logical),
   `publish` (logical: whether the row feeds `exit_model_scores`),
   `expensive` (logical). Document them in the YAML header.
2. `candidate_spec()` becomes one `switch()` over the engines:
   - `nnet`: as today.
   - `glmnet`: `parsnip::multinom_reg(penalty, mixture)`, engine `glmnet`.
   - `ranger`: `parsnip::rand_forest(trees, min_n)`, engine `ranger` with
     `seed` and `probability = TRUE`.
   - `null`: `parsnip::null_model()`, engine `parsnip`, which predicts the
     training shares. Check that the recipe accepts the null model's
     formula; if `state ~ 1` breaks `recipe()`, use a one-predictor formula
     the null model ignores, and say so in the row's `description`.
3. `check_candidates()`: `engines` defaults to `c("nnet", "glmnet",
   "ranger", "null")`. New checks: exactly one `baseline: true` per task; the
   per-engine required arguments are present (`penalty` for nnet/glmnet,
   `mixture` for glmnet, `trees`/`min_n`/`seed` for ranger); a `ranger`/`null`
   row has no `interaction`; `publish` rows are exactly the variants
   `contract_exit_scores()` expects. The existing `rlang::check_installed()`
   of the engine packages already fails loudly when one is missing; map
   `null` to `parsnip` there.
4. `build_forecast_fold_grid()`: drop `description` from the grid row, so
   rewording a description does not rename a branch and force a refit.
5. **Pin the fit seed.** `fit_forecast_fold()` seeds the fit from the row
   (`seed`, or a value derived from `candidate` and `draft_class` when `NA`)
   and restores the caller's stream, as `score_forecast_fold()` does. The
   result no longer depends on the branch name, so later registry edits cannot
   perturb an unchanged candidate.
6. `fit_forecast_fold()` also returns `fit_seconds` (elapsed
   `proc.time()` around `fit_candidate()`) and carries `publish`.
   `score_forecast_fold()` returns `NULL` for a row with `publish = FALSE`:
   the per-position bootstrap only feeds the published table, and skipping it
   saves about 20 s per leaderboard-only branch.
7. Mark `exit_full` `baseline: true, publish: true` and `exit_additive`
   `publish: true`.
8. **Parity.** Rebuild, then compare `exit_model_scores` and
   `exit_model_predictions` with `parity/f30-exit-oracle.rds`. If pinning the
   seed changes the nnet starts, measure the largest absolute difference in
   probabilities and in each score column, record it in decision 0087's
   consequences, and cut a new oracle `parity/f31-exit-oracle.rds`. The diff
   is reviewed, not hidden.
9. `DESCRIPTION` Suggests: `glmnet`, `ranger`. `check.yaml` and `site.yaml`
   install dependencies with `setup-r-dependencies`; confirm that Suggests is
   covered (`dependencies: '"all"'` or the `extra-packages` list) and add the
   two packages if not.
10. Tests (`tests/testthat/test-candidates.R`): `candidate_spec()` builds
    each engine; `check_candidates()` rejects two baselines, a ranger row with
    an interaction, a glmnet row without `mixture`; `fit_candidate()` and
    `predict_candidate()` run end to end on the fixture for each engine
    (`skip_if_not_installed()`), and the probabilities sum to 1; the null
    model's probabilities equal the training shares.

Commit: `feat(model): glmnet, ranger and null engines for model candidates (F31)`.

## Step 3. The first candidate set (#300, part 2)

1. Append four rows to `inst/models/candidates.yml`. **Append only**:
   `seed_offset` is the registry position, and the published candidates must
   keep 0 and 1.
   - `exit_pooled`: nnet, `grouping: pooled`, the `exit_full` formula plus
     `position_group` as a predictor, same interaction. It shows what fitting
     one model per position group buys.
   - `exit_lasso`: glmnet, pooled, same formula and interaction as
     `exit_pooled`. Engine effect against the pooled nnet.
   - `exit_forest`: ranger, pooled, same formula, no interaction (the trees
     find interactions themselves); `expensive: true` until Step 6 measures it.
   - `exit_null`: null engine, pooled, the training shares.
2. Rebuild. Confirm with `tar_outdated()` before the rebuild that
   `exit_full`/`exit_additive` fit branches are **not** outdated by the new
   rows (only the new 20 branches are), and after it that a no-op rerun
   refits nothing.
3. Test: a temporary registry copy with one extra glmnet row (different
   `penalty`) is fitted and scored through `build_forecast_fold_grid()` →
   `fit_forecast_fold()` on the fixture with no code change.
4. `exit_model_scores` still `identical()` to the (Step 2) oracle: the new
   candidates are `publish: false`.

Commit: `feat(model): register the first exit-model candidates (F31)`.

## Step 4. Paired leaderboard scores (#300 contract, #301 table)

New code in `R/candidates.R` (task-generic, so stage 2, #234, reuses it):

1. Target `forecast_fold_probs`: `pattern = map(forecast_fold_fits)`, each
   branch the fit row without its `fit` column (`draft_class`, `candidate`,
   `variant`, `fit_seconds`, `probs`). The leaderboard reads this slim stack
   instead of the 105 MB of stored fits.
2. `score_leaderboard_candidate(task, probs, candidate, windows, draws,
   seed)`: one candidate's metric value per draw, for each window: each class
   on its own (`class_2022` … `class_2026`), `selection` (2022 to 2025, the
   mean of per-class metrics) and `holdout` (2026). The draws are
   **regenerated from the seed and the window's sorted person list**, never
   stored, so every candidate gets the same draws without a 100 MB index
   matrix. Draw 0 is the point estimate. It returns a long tibble: `task`,
   `candidate`, `window`, `metric`, `draw`, `value`, plus `n_rows` and a
   `draw_hash` (a digest of the window's resample indices) for the contract.
   For speed, joint log loss is computed from per-row losses (one matrix
   product per draw). Calibration and top-N go through `exit_metrics()`
   through the task's `metrics` function, so the definitions are not copied.
3. Target `leaderboard_draws`: `pattern = map(forecast_candidates_task)` (the
   task's registry rows), reading the whole `forecast_fold_probs`. It re-runs
   when any candidate changes; that costs bootstrap time only, never a refit.
   Record its time in Step 6.
4. `build_leaderboard(draws, candidates, probs)`: per task and window, one row
   per candidate and metric: `estimate` (draw 0), `lower`/`upper`
   (percentiles over draws 1 to B), `difference`, `difference_lower`,
   `difference_upper` (paired, candidate minus baseline on the same draw;
   0 and NA for the baseline itself), `fit_seconds` (summed over the window's
   classes), and `rank` (by the selection estimate of the primary metric,
   within the task). It refuses input that mixes tasks unless grouped by
   `task`, and ranks never cross tasks. Two targets from it:
   `forecast_leaderboard` (windows `selection`, `holdout`) and
   `forecast_leaderboard_by_class` (the five class windows), the companion
   table the by-class figure reads.
5. `select_forecast_candidate(leaderboard, primary = "joint_log_loss")`:
   one row per task: `baseline`, `runner_up` (best non-baseline on
   `selection`), its `selection` and `holdout` differences with intervals,
   and `verdict` (`keep_baseline` / `switch_candidate`), computed exactly as
   decision 0087 states. Target `forecast_selection`.
6. Contracts (rows in `targets/contracts.R`, so the gate picks them up):
   - `contract_leaderboard_pairing(draws, task)`: every candidate of a task
     has all five class windows, the same `n_rows` per window as the task's
     test fold, and the same `draw_hash` per window; fails otherwise (#300's
     "same rows, folds and draws" criterion).
   - `contract_leaderboard(leaderboard, selection)`: one baseline per task,
     intervals bracket estimates, log losses non-negative, precisions in
     [0, 1], ranks unique within task and window, the baseline's difference
     is 0, the verdict is one of the two values and agrees with the rule
     recomputed from the table.
7. Tests (`tests/testthat/test-leaderboard.R`):
   - The same seed gives the same draws for two candidates, and a different
     candidate order does not change them.
   - A fixture where the runner-up wins on 2022 to 2025 but not on 2026 keeps
     the baseline; one where it wins both switches; one where it wins on 2026
     with an interval that crosses zero keeps the baseline.
   - Two tasks are never ranked together.
   - Zero-row input gives zero-row output with the same columns.
   - The pairing contract fails when one candidate lacks a fold or was scored
     on different rows.
8. Fixtures: add the leaderboard targets to `data-raw/make-fixtures.R` (small,
   derived from the exit fixture) for the examples.
9. Check that `exit_full`'s per-class joint log-loss `estimate` equals the
   `joint`/`pooled` row of `exit_model_scores` for the same class (#300:
   "`exit_full` scores equal the published scores"). Same rows and same
   metric function, so they should match exactly; make it a test on the
   fixture and a one-off check on the real build.

Commits: `feat(model): paired leaderboard draws and pairing contract (F31)`,
then `feat(model): leaderboard table and selection rule (F31)`.

## Step 5. The card (#302)

`new_card("model-leaderboard", "Which model forecasts best, and did any beat
the published one?")` → `vignettes/cards/model-leaderboard/index.qmd`.

1. The setup chunk reads the targets with `targets::tar_read()`
   (`forecast_leaderboard`, `forecast_leaderboard_by_class`,
   `forecast_selection`): decision 0041 allows a contract-checked target that
   one card reads. None is lazy-format.
2. **Figure 1:** paired difference in joint log loss from the baseline on
   the 2022 to 2025 window, one pointrange per candidate, ordered by rank,
   with a zero line. The baseline is highlighted and the rest dark grey. The
   card palette has no "published model" colour, so add one meaning with one
   colour to `R/viz.R` (a hue none of the fixed meanings use) and record it
   in the card rules. The title and subtitle are computed from
   `forecast_selection`: whether any alternative beat the published model,
   by how much (log loss per hundred rows or as a share of the baseline,
   whichever reads better), and the 2026 holdout result. No typed numbers.
3. **Figure 2 (finer grain):** joint log loss by draft class, one line per
   candidate from `forecast_leaderboard_by_class`, baseline highlighted, the
   2026 holdout class marked, so a reader sees whether a lead holds every
   year.
4. A `kable` table (caption, reader-facing `col.names`): the leaderboard
   with every metric's estimate and interval, the paired difference and fit
   time. It adds the secondary metrics the figures leave out.
5. The rule and both results must appear in figure text or the table caption
   (no narrative prose): ranked on 2022 to 2025, one test on 2026, and which
   model the published forecast uses. If candidates sit behind the flag, the
   caption names them.
6. Glossary (`inst/cards/terms.yml`): `joint-log-loss`, `paired-difference`,
   `holdout-class`, `candidate-model` (reuse `log-loss`, `top-n-precision`,
   `out-of-time`, `confidence-interval`). Tags: `Exit forecast` from
   `inst/cards/questions.yml`, a position tag ("Position: All positions"),
   and any new tag added to `inst/cards/tags.yml` in this PR.
7. Render locally, commit `thumb.png`/`thumb.json`, add the card URL to
   `site/urls.txt`, run `check_card_style()` and then the `vignette-reviewer`
   agent, and address its findings.

Commit: `docs(cards): which model forecasts best, and did any beat the
published one? (F31)`.

## Step 6. Budget, docs, close-out

1. Re-time the cold build. If the increase is over the 0087 budget, set
   `expensive: true` on the costliest rows (start with `exit_forest`), gate
   them behind `CFB2NFL_LEADERBOARD_FULL`, and re-time. The flag is read
   once in `_targets.R` and passed in, so no compute function reads the
   environment (decision 0085 addendum). Record before/after in
   `plans/refactor-baseline.md` and decision 0087.
2. Update `R/` layer docs if a file was added (none planned: everything lives
   in `R/candidates.R`), the AGENTS.md model paragraph (leaderboard targets,
   `baseline`/`publish` columns, append-only registry, pinned fit seed),
   `product/features.md` (tick F31's criteria, fix the decision number,
   `sync_feature_tasks()`), and NEWS.md linking decision 0087 by full URL.
3. Run the `task-reviewer` agent on the branch diff against F31, then
   `devtools::test()`, `devtools::check()`, `air format .`, and confirm 0 CFBD
   calls.
4. Open one PR closing #299, #300, #301 and #302, its description listing the
   commits, the timings and the verdict.

## The verdict

If `forecast_selection` says `switch_candidate`, **stop before merging and
ask the maintainer.** Decision 0087 makes a switch its own decision record,
and switching the published model changes `exit_model_predictions` and the
F17 pages. By default the switch is a follow-up PR before the #235 freeze,
and this PR ships the leaderboard with the card saying a switch is pending.
It is folded into this PR only if the maintainer says so. If the verdict is
`keep_baseline`, the card says the baseline stays, and that is the whole
outcome.

## Risks

- **Ranger cost on about 95k rows × about 280 dummy columns.** That could be
  several minutes per fold. Mitigations: `num.threads` from the crew worker
  count, `expensive: true`, or fewer trees fixed in 0087 before scoring
  (never after seeing results).
- **Seed pinning breaks byte parity** with the F30 oracle. Expected and
  handled in Step 2.8. The alternative, keeping branch-name seeds, would let
  any registry edit perturb published numbers.
- **The leaderboard bootstrap re-runs for every candidate when one is
  added** (each branch reads the whole probability stack). No refit; if it
  gets slow, map over (candidate × window) instead.
- **Review size.** Six commits touching the model code, the registry,
  contracts, a card and docs. If a step blows its budget, cut it to a
  follow-up issue rather than let the PR slip, and leave its F31 box
  unticked.
