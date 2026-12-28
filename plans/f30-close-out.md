# F30 close-out: every remaining criterion in one PR (issue #274)

Status 2026-12-28: plan, nothing implemented. Branch `refactor/f30-close-out`
from `main` at `5a182836` (slice 5, #297, and the formula/design-check PR,
#298, are both merged). Slice 5 already meets the cold-build criterion
(11 m 49 s against a 19 m 14 s ceiling); this PR closes the other seven and
ticks all eight boxes in `product/features.md`.

## Where `main` stands (2026-12-28, `5a182836`)

Measured on the checkout with no pipeline run; Step 0 re-measures with the
committed count script.

| Measure | Slice 0 | Now | Criterion |
|---|---|---|---|
| Cold track-mode `tar_make()` | 38 m 27 s | 11 m 49 s (#297, decision 0082) | at most 19 m 14 s: **met** |
| `tar_target`-family calls in `_targets.R` | 236 | 223 (regex count; the card's 218 used a narrower one) | at most 141 |
| Targets in `tar_manifest()` | not recorded | 251 (246 at slice 3; #297 split the exit model into per-fold targets) | not the criterion's count |
| `_targets.R` lines | 2,751 | 2,831 | reads as a table of contents |
| Top-level functions in `R/` | 661 (another count) | 637 (parse count), **up** from 616 at slice 3: #298 added validation helpers (`check_columns()`, `check_connection()`) and #297 split the exit-model builders | about 350 |
| Design check | none | `data-raw/check-function-design.R --strict` in `lint.yaml`: `no_env` and `no_file_io` gate, with 25 exemptions; `validates` gates **exported** functions only; non-exported `validates` and `zero_rows` are reported, not gated | 0 violations, every mechanical rule gated |
| Exit model | `fit_exit_model()` with internal formulas | `fit_exit_workflow(train, formula, interact, spec, ...)` takes the formula and validates it (`check_exit_formula()`); fitted once per draft class and variant, shared by scores and predictions; the fit is **not stored** (only probabilities); bootstrap seeded per fold | the task/candidate interface of Step 5 |
| `fit_draft_model()` | stub | still a stub | deleted (decision 0083) |
| `exit_model_frame()`, `exit_workflow_frame()` | present | both still present (decision 0079 said delete after parity) | delete in Step 5 |
| `test-examples.R` | not recorded | about 72 s (2026-12-27, not re-timed after #298 added examples) | under 30 s |
| `R/examples.R` toy world | 2,077 lines | gone (slices 1a and 1b) | gone: **this part met** |
| Site render (CI) | 22.7 to 33.9 min | 6.1 min warm, about 27.9 min cold freeze (not re-measured since #281) | under 8 cold, under 3 warm |
| Card architecture | per-card `load_all()` | unchanged | one folder per card |

One PR is a review-size risk (it will touch most of `R/`, `_targets.R`, the
cards and the CI). Mitigation: the branch is a stack of **self-contained
commits, one per step below**, each leaving the gate green (tests, contract
gate, `tar_validate()`, parquet oracle), so the review reads commit by commit.
If any step blows its budget, cut it to a follow-up issue rather than slip the
PR; the card then says so and the criterion stays unticked.

## Fixed constraints (every step)

- 0 CFBD calls (track mode, `CFBD_API_KEY` unset, `CFB2NFL_CALL_LOG` empty).
- Published parquet identical to the oracle (`parity/slice4-oracle.rds`,
  extended at each step by `data-raw/slice4-oracle.R`) or the diff reviewed.
- `contract_gate` passes; no shims, aliases or compatibility wrappers.
- `air format . --check` clean; NEWS.md updated before merge.
- Count functions and targets with **one script** (step 0) so numbers compare.

## Step 0. Fix the measuring sticks

1. Add `data-raw/count-codebase.R`: functions defined in `R/` (top-level
   `name <- function` via `getParseData`, the dead-code sweep method), target
   calls in `_targets.R` (after `tar_map()` expansion count manifest rows too,
   report both), lines per file. Record the baseline on `main` in
   `plans/refactor-baseline.md` ("close-out baseline"): about 637 functions
   and 223 target calls (251 manifest rows). The criteria use **functions by
   the script and targets as `tar_target`-family calls in `_targets.R`**:
   the slice 0 figure of 236 was that call count (slice 3's table), not a
   manifest count, so the goal is at most 141 calls. Report manifest rows
   beside it so dynamic branching stays visible.
   Also re-run `data-raw/check-function-design.R` in report mode and record
   the non-exported `validates` and the `zero_rows` backlogs, and time
   `test-examples.R` three times.
2. Snapshot the **reader-facing oracle** before anything changes (feeds step 6):
   every card's computed numbers (see step 6), the URL list from
   `docs/` plus every `aliases:`, the man-page example list, and
   exit-model out-of-time metrics.
3. Freeze the exit model's out-of-time probabilities and scores per
   variant and fold (`parity/f30-exit-oracle.rds`), which step 5 reproduces.

## Step 1. Function count: 637 to at most 350 (the biggest cut)

This is most of the work, so it goes first; every later step is cheaper on
less code. About 287 functions must go. The count rose by about 20 since
slice 3, so new helpers (#298's validation helpers among them) must earn
their place under the same rules.

1. **Dead-code sweep round 3** with the slice 2 rules, re-run on the current
   tip (slices 3 to 5 orphaned helpers). Delete outright; delete their tests.
2. **Collapse near-duplicates** found by the source inventory in
   `plans/refactor-baseline.md`: group `R/` functions by name stem and
   signature (`contract_*`, `build_*` card builders, `plot_*`, `explorer_*`,
   `card_*`, `read_*`) and rank groups by function count. Expected big
   wins, each verified against the inventory before committing:
   - `contract_*` (generated schema contracts exist; hand-written ones that
     only check columns/ranges become spec rows read by `contract_schema()`).
   - Per-card builders called by exactly one card (decision 0041 keeps them in
     the card, not `R/`): inline into the card or delete with the card's
     old shape.
   - Explorer and app helpers with a single call site.
   - Thin wrappers (`f <- function(x) g(x, fixed_arg)`), which become an
     argument default.
3. **Rule for what stays:** exported/documented building blocks P2 would
   reuse, anything with two or more callers, anything a contract needs.
4. Work in batches of about 40 functions; after each batch run
   `devtools::document()`, the affected tests, `tar_validate()`, and the parity
   oracle. Re-run the count script and log the running total in the commit
   message.
5. Stop condition: count at most 350 by the script. If the honest floor is
   above 350, record the reason in decision 0085 and ask the maintainer
   before declaring the criterion unmet (do not delete live code to hit a
   number).

## Step 2. `_targets.R`: 223 to at most 141 target calls

Runs after step 1 because deleting functions deletes their targets.

1. Extend the source-spec factory (decision 0080) to every remaining
   `*_file`/`raw_*`/`cleaned` triple.
2. Replace the 75 `ok_*` contract targets with one `tar_map()` over a contract
   spec table (name, function, inputs); keep the single `contract_gate`.
   Keep per-contract names visible in `tar_meta()` (via `names=`) so audit
   rows and the gate message still say which contract failed.
3. Collapse explorer asset targets and one-consumer intermediates into their
   consumer (the function call moves inside the downstream target) when the
   intermediate is not read by a card or contract.
4. Keep the per-fold exit-model branching from slice 5 (#297; dynamic
   branching counts as one call in the file and is the reason the build is
   fast). Step 5 renames these branches and adds only `forecast_candidates`
   and `forecast_fold_fits`.
5. Gate: `tar_validate()` clean; a cold run, then `tar_outdated()` empty;
   target names read by cards (`tar_read()`) unchanged or the cards updated
   in the same commit. Target count from the script and `tar_manifest()`.
6. `_targets.R` should read as a table of contents: split into
   `targets/*.R` lists only if it helps; the criterion is count and
   readability, not file count.

## Step 3. Design check: gated, 0 violations, 0 exemptions

1. Move the 25 legacy cases out of `inst/design-exemptions.csv` one by one:
   the function takes the path, parsed YAML or connection as an **argument**,
   and a thin `read_*()` at the pipeline/card boundary does the I/O. Groups
   by fix: card checks (`check_card_style`, `check_cards_style`, `card_*`,
   `card_vocabulary`, `card_freshness`): a `read_card_sources()` boundary;
   contracts and derived (`contract_foreign_keys`, `compute_derived`,
   `conform_to_dict`, `source_specs`, `stat_taxonomy`, `tar_source_table`):
   pass the connection/spec in; erd and explorer, `ontology_file`,
   `querychat_setup`, `feature_ids`, `update_schema_history`,
   `parity_snapshot`: boundary readers. Many disappear in step 1.
   Delete the CSV when empty; the gate fails on any violation with no
   exemption mechanism.
2. **Promote the reported rules to gates** in `data-raw/check-function-design.R`
   (`--strict` already gates `validates` for exported functions since #298,
   and the script already accepts `--strict=validates,zero_rows`):
   - input validated at the boundary: extend the `validates` gate from
     exported to all compute functions. The mechanical definition already
     exists (a `cli_abort`/`stopifnot`/`arg_match`/`check_*`/`contract_*`
     call); the remaining non-exported functions get the existing
     `check_columns()` or `check_connection()` from #298. Many leave in
     step 1.
   - zero-rows-in/zero-rows-out: a generated test, not 390 hand-written ones.
     `tests/testthat/test-zero-rows.R` iterates over a registry
     (`inst/design-contract.csv`: function, fixture, data argument) and asserts
     same columns and 0 rows. Gate: every compute function that takes a data
     frame appears in the registry or is exempt for a stated type reason
     (non-tabular input), also checked mechanically.
3. Judgement rules (one job, data first for `|>`, columns and thresholds as
   arguments, new sources/contracts by spec row) are ticked per function in a
   review table `plans/f30-function-review.md` listing every surviving
   function once (about 350 rows); fill it with a script that pre-checks
   data-first and defaults, and a human pass for "one job".
4. `lint.yaml` already runs the check with `--strict`; change it to
   `--strict=validates,zero_rows` once both backlogs are 0 (and widen
   `validates` to non-exported functions), and confirm a violation fails
   the build.

## Step 4. Examples and tests on real data, `test-examples.R` under 30 s

Current: 602 pages in about 72 s on 2026-12-27, before #298 added examples
for the new validation helpers (re-time in Step 0); the toy world
`R/examples.R` is already gone.

1. Profile `test-examples.R` per page (`system.time` each) and list the slowest
   40. The count falls about 40% from step 1, which alone gets to about 45 s.
2. Remaining time: avoid re-building fixtures per page (cache
   `fixture_duckdb()` per session, load each `load_fixture()` once), run
   `\dontrun{}` guard checks (existence of a man page, example, `@family`,
   `@return`, params, line length) as one static pass over the Rd files, and
   evaluate only examples that touch the fixtures, in one process.
3. Replace the load-sensitive 120 s cap with a 30 s assertion on the executed
   pass once it measures reliably (run 3 times; require headroom).
4. Confirm no example or test uses synthetic data: grep for
   `data.frame(`/`tibble(` literals in `man`-example roxygen and in tests that
   call a pipeline function; replace with `load_fixture()` slices or list in
   `helper-raw-rows.R` with the stated exception (raw-shaped inputs).
   `data-raw/make-fixtures.R` stays the one regeneration script; republish
   with `publish-fixtures.R` if fixtures change.

## Step 5. One model interface: tasks and candidates

Since #298, `fit_exit_workflow()` takes the formula (`exit_formula()`,
`exit_interaction()`) and validates it (`check_exit_formula()`), so the
formula half of the F30 criterion is done for the exit model. What is left:
the generic code still carries the exit task's name (`fit_exit_workflow()`,
`predict_exit_workflow()`, `exit_model_spec()`, `exit_recipe()`,
`exit_forecast_rset()`, `exit_metrics()`, `exit_metrics_interval()`,
`exit_calibration()`, `exit_logit_fit()`, `build_exit_fold_grid()`,
`build_exit_fold_probs()`, `exit_fold_probs_for()`,
`build_exit_fold_scores()`, `score_exit_fold()`, `summarise_exit_scores()`);
variants are still a grid of names (`variants = c("full", "additive")` in
`build_exit_fold_grid()`) mapped to formulas in code; fits are discarded
after prediction; and `exit_model_frame()`/`exit_workflow_frame()` remain.
A new model still means editing function bodies. This step separates **what is predicted**
(a task) from **how** (a candidate), so the F30 formula criterion holds for
every model and F31's leaderboard costs only registry rows.

1. **Decision 0083** (`decisions/0083-forecast-tasks-and-candidates.md`,
   amends 0079): the task/candidate interface below; `fit_draft_model()` is
   deleted because the stub is the future `draft_round` task (stage 2, #234),
   which will be a second task through the same functions. The F30 criterion
   text is reworded with the maintainer's approval: "every model is fit
   through `fit_candidate()`, which takes the formula and spec as arguments;
   the exit candidates reproduce the pre-refactor out-of-time metrics". No
   other result changes.
2. **Task** (`forecast_task()`, one constructor, plain list with a class):
   `id`, the response column and its levels, the risk-set builder output
   (rows), the out-of-time folds as an `rsample` `manual_rset`, the metric
   set, and the group rules (`min_group`, `min_fit_rows`, training-share
   fallback). The exit task is `exit_task(rows)`; only task-specific code
   keeps the `exit_` prefix (`exit_states()`, `build_exit_state_rows()`,
   `exit_formula()`, `exit_interaction()`, `contract_exit_*()`).
3. **Candidate registry** `inst/models/candidates.yml`, one row per model:
   `id`, `task`, `formula` (or a named recipe builder), optional
   `interaction`, `engine` and its arguments (parsnip spec), `grouping`
   (`position_group` or `pooled`), `description`. Rows `exit_full` and
   `exit_additive` reproduce today's two variants. `read_candidates(path)` is
   the boundary reader (design rule: no file I/O in compute functions);
   `check_candidates()` validates ids unique, the task known, the engine
   installed and the formula's variables present in the task rows.
4. **Generic functions** (replace the exit-named ones, no shims):
   - `candidate_spec(candidate)`: parsnip spec from the row.
   - `fit_candidate(train, candidate, task)`: recipe from the formula, one
     workflow per group or pooled, group rules applied; validates the
     formula's variables and the out-of-time guard (no training row at or
     after the assessed class). Same return class for any data frame that
     carries the formula's columns.
   - `predict_candidate(fit, new, task)`: one probability column per
     response level, identical columns for fitted and share-fallback groups.
   - `score_candidate(probs, test, train, task, draws = 200L)`: the fixed
     scores tibble `task, candidate, draft_class, metric, estimate, lower,
     upper` (log loss, calibration, expected vs observed, top-N precision,
     person-clustered bootstrap intervals; existing metric code moves here).
   - `summarise_candidate_scores(per_fold)`: replaces
     `summarise_exit_scores()`.
5. **Targets:** `forecast_candidates` (read and checked registry),
   `forecast_fold_grid` (candidates x folds for that task), then
   `forecast_fold_fits`, one branch per grid row: the `fit_candidate()`
   result, slimmed with `butcher::butcher()` and stored with
   `format = "qs"` (`qs2`), outside the DuckDB (decision 0079). Each fit
   records its task, candidate id, draft class, the registry row's hash and
   the training row ids, so a stored fit names exactly what it was trained
   on. `forecast_fold_probs` and `forecast_fold_scores` (the existing
   dynamic branches, renamed) read from `forecast_fold_fits` instead of
   refitting, so a fit happens once per candidate and fold. Add
   `read_candidate_fit(store, candidate, draft_class)` as the boundary reader
   for interactive use (SHAP explanations, F32), and `fold_rows(task,
   draft_class, role)` to return a fold's training or assessed rows with
   their predictor columns. Check the fits' store size (`du -sh`) and
   record it in `plans/refactor-baseline.md`; if it is large, butcher harder
   or keep only the fits of registry rows marked `keep_fit: true`. `exit_model_scores` and `exit_model_predictions` keep their
   published names and schemas (contracts unchanged), filtered to the exit
   task, so no card or page changes in this PR.
6. **Tests:** (i) same function, same data, two candidates with different
   formulas: two comparable fits, same scores columns; (ii) same candidate,
   two fixture slices: same class; (iii) a formula naming a missing column
   errors early with the name; (iv) the out-of-time guard; (v) a pooled and a
   grouped candidate both score; (vi) `exit_full` and `exit_additive`
   reproduce the frozen probabilities (1e-4) and joint log loss (1e-3) of
   step 0; (vii) a registry row with an unknown task or engine fails
   `check_candidates()`; (viii) zero-row input gives zero-row output with
   the same columns (design check); (ix) a butchered fit predicts identically
   to the unbutchered one, and `forecast_fold_probs` from stored fits equals
   probabilities from a fresh fit; (x) `read_candidate_fit()` round-trips a
   fit and errors clearly on an unknown candidate or class.
7. **Out of scope here (F31, F32):** new candidates, the leaderboard table and
   figure, SHAP explanations, and stage 2. The interface must make each of those a registry row
   plus a builder, which test (i) shows.

## Step 6. Reader-facing outputs survive

Runs **last before the site step** so it checks the final code.

1. **URLs:** build the pre-refactor URL set (every rendered `docs/**/*.html`
   plus every `aliases:`) in step 0; after the full render assert each
   resolves (script `data-raw/check-urls.R`, run in `site.yaml`). Card ids
   never change in this PR.
2. **Card numbers and figures:** for each of the 78 cards, render in a clean
   copy at the step 0 oracle and at the tip; compare (a) the computed objects
   cards print or plot (`ggplot_build()$data` hashed, `kable` tables), and
   (b) thumbnail PNGs by pixel difference. Differences are listed in
   `plans/f30-card-diff.md` with a reviewed verdict (expected: none, or
   differences from the deleted/retargeted code only). Where a card builder
   moved into the card (step 1), this check is what proves equivalence.
3. **Man pages:** after step 1, assert every surviving documented function has
   an `@examples` block (the existing test, extended to run on the final set);
   deleted functions' pages vanish.
4. **Models:** the `exit_full` and `exit_additive` candidates reproduce the
   oracle metrics through `fit_candidate()` (step 5 test).
5. Run `check_card_style()` and the `vignette-reviewer` agent on the changed
   cards (required by the card rules).

## Step 7. Site render under 8 min cold, under 3 min warm; one folder per card

Current CI: 6.1 min warm (freeze cache), cold about 27.9 min.

1. **Measure first** on CI: a cold (`fresh_store` plus cold freeze) and warm
   (`no card changed`) dispatch. The concurrency group cancelled the earlier
   cold dispatch; add a separate concurrency key for manual runs.
2. **Man pages (about 371 files, about 10 min cold).** They run no R code:
   render them without knitr (strip the `eval=FALSE` `{r}` chunk from the
   altdoc/man template, or generate plain Markdown), isolate the cause of the
   4.7 min per-page cost noted in the progress log, and drop man pages for
   deleted functions (step 1 cuts the count about 40%).
3. **Cards (about 19 min cold).** The card architecture (amends 0054/0040,
   decision 0084): each card becomes a folder
   `cards/<id>/{card.qmd, data.R?, thumb.png, thumb.json}` and the card is
   rendered as a **fast job**, not one R session per card:
   - one `quarto render` project with `execute: daemon` (a persistent Jupyter
     or knitr process is not available for knitr, so instead...) or, simpler
     and the recommended path: **precompute each card's figure and table in
     the pipeline** (a `tar_map()` over card ids producing the ggplot object
     and tables, stored via `qs2`), so the `.qmd` only loads the stored object
     and renders; `load_all()` and the DuckDB queries leave the render.
     The setup chunk shrinks to `card_load("<id>")`.
   - Thumbnails and `card_thumbnail()` hashing keep working: the sidecar
     hash covers the card's code and its `R/` builders (update
     `card_code()`/`card_freshness()` for the new location).
   - The registry stays front matter; adding a card touches only
     `cards/<new-id>/` and `inst/cards/*.yml` (tags, terms, questions); a test
     asserts this by creating a throwaway card in a temp copy.
   - Start with the four slowest cards (76 to 94 s) to prove the speed-up
     before migrating all 78; migration is mechanical (script, reviewed by
     the step 6 diff).
4. **Freeze cache:** keep `freeze: auto` keyed on the data release date;
   with cards as stored objects a data change invalidates only the targets
   that moved.
5. Gate: three CI timings recorded in `plans/refactor-baseline.md` (cold, warm,
   one card edited). If cold stays above 8 min after steps 2 and 3, record
   the breakdown and report the gap instead of ticking.

## Step 8. Verification and close-out

1. Cold local build in a scratch copy (slice 5 method): wall time at most
   19 m 14 s (expected well under 11 m 49 s), parquet vs oracle, gate passes,
   0 CFBD calls, `tar_validate()` clean, `tar_outdated()` empty.
2. `devtools::test()` and `devtools::check()` (0 errors/warnings/notes);
   `air format . --check`; design check 0 violations; `check_cards_style()`.
3. CI: `check.yaml`, `lint.yaml`, `format-check.yaml`, `post-style.yaml`,
   then a manual `site.yaml` cold and warm run.
4. Update `product/features.md`: tick each criterion with the measured
   number beside it, set status to done, replace the Progress paragraph;
   refresh task checklist (`sync_feature_tasks()`); NEWS.md; decisions 0083
   (forecast tasks and candidates, `fit_draft_model()` deleted, the reworded
   criterion), 0084 (card architecture) and 0085 if the function count's
   honest floor is above 350; run the `feature-reviewer` and `task-reviewer` agents.
5. Squash-merge; close #274.

## Order and dependencies

0 (measure) then 1 (functions) then 2 (targets) then 3 (design) in that order,
since each is cheaper on the previous one's output. 5 (models) can run in
parallel with 2 and 3, but lands before 6. 4 (examples) after 1. 6 verifies
after 1 to 5. 7 (site) can start in parallel after 1 and finishes after 6.
8 last.

## Risks

- **Size.** Mitigation above; a hard budget per step with an explicit cut to
  a follow-up, never a silently lowered criterion.
- **350 functions may be below the honest floor.** The criterion says "about
  half (at most ~350)"; step 1 stops and asks before deleting live code.
- **Card precompute changes the card contract** (decision 0040 says cards
  show visible setup code). Decision 0084 must reconcile: the visible code
  stays the figure-building call, only the data load moves.
- **Cold site under 8 min may depend on CI hardware**; the measured CI
  breakdown, not local time, decides.
- **Renaming the model targets** churns `tar_meta()` and the store cache
  once; the published `exit_model_*` names stay, so cards are untouched.
- **The interface could be over-built for two candidates.** Keep it to the
  functions in step 5; anything only the leaderboard needs waits for F31.
- **Parity oracle churn**: each step regenerates the oracle; reviewers diff
  hashes, not parquet.
