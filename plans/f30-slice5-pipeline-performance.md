> Status 2026-12-27: written before the measurements. Results and the final design are in `plans/refactor-baseline.md` (slice 5 result) and decision 0082; the exit model became per-fold targets and the `model_table` cost was in the feature adders.

# F30 slice 5: pipeline performance (issue #274)

Slice 5 is where the F30 criterion "a track-mode `tar_make()` from a clean
store finishes in at most half the slice 0 baseline" (38 m 27 s, so at most
19 m) gets met. Slices 3 and 4 changed structure and did not touch run time:
the slice 3 re-measure was 42 m 15 s cold, and slice 4 was never re-timed.

Constraints are unchanged: 0 CFBD calls (track mode only), the contract gate
passes, published parquet hashes match the oracle (`parity/slice3-oracle.rds`,
extended to slice 4's tip in step 1), target names stay stable, no shims or
compatibility wrappers. The out-of-time metrics of `fit_draft_model()` and the
exit model must reproduce on the same split.

## What the baseline says (slice 0, local cold run, 34.7 min summed)

| Group | Minutes | Share |
|---|---|---|
| Model: `exit_model_scores` 13.3, `exit_model_predictions` 4.7, `model_table` 1.9 | 19.9 | 57% |
| Contracts (76 `ok_*` targets + gate) | 7.0 | 20% |
| Derive / link / features (113 targets) | 4.4 | 13% |
| Explorer assets (15) | 2.6 | 7% |
| Audit + DuckDB build | 0.8 | 2% |

The target is about 19 min wall. The model group alone must fall by roughly
two thirds, or the model plus contracts must both shrink. Nothing else is big
enough to get there.

## Steps

1. **Cold-build baseline at the current tip (do first, nothing else changes).**
   - Branch `perf/f30-slice5` from `main` at `f97d5b68` (slice 4 merged).
   - Copy the repo to a scratch directory without `_targets/`, `.git`,
     `docs/`, `_quarto/`; keep the published `data/`. Unset `CFBD_API_KEY` and
     every `CFB2NFL_REFRESH*` variable, set `CFB2NFL_CALL_LOG` to prove 0 calls.
     Same method as slice 0, so numbers compare.
   - Run `system.time(targets::tar_make(reporter = "timestamp"))` in the
     background, nothing else heavy running (slice 3's run had load average
     about 2; record `uptime` before and after).
   - Save `targets::tar_meta(fields = c(name, seconds, bytes))` to
     `parity/slice5-baseline-meta.rds` and write a "F30 slice 5 baseline"
     section in `plans/refactor-baseline.md`: wall time, summed time, the
     slowest 15 targets, the group table above re-cut, store size
     (`du -sh _targets`), and the check that parquet hashes still match the
     slice 3 oracle.
   - Also record the contract time separately (slice 3 never re-measured it)
     by summing `seconds` over `ok_*` targets.
   - Decision point: if the cold time is already near 19 min, the remaining
     steps shrink; otherwise continue.

2. **Profile the model targets before changing them.** `exit_model_scores`
   (`build_exit_model_scores()`, `R/model.R:1025`) and
   `exit_model_predictions` (`R/model.R:1149`) both take `model_table`,
   `person_season`, `outcomes`. Run each once on a fixture or a single draft
   class with `profvis`/`Rprof` and record where the time goes: per position
   group, per out-of-time fold, bootstrap intervals, the `step_interact()`
   recipe prep, data collection. Questions to answer:
   - Do the two targets repeat the same fits (same recipe, same folds), so one
     fitted-workflow target could feed both?
   - How many bootstrap replicates, and is the interval needed at publish time
     only for a subset of rows?
   - Is the nnet multinomial fit the cost, or the recipe/prep and data copies?

3. **Cut the model cost.** Choose from the profile, in this order, stopping when
   the model group is at most about 6 min:
   - One shared fit target (per position group, `qs2` format, `butcher`ed, as
     `plans/tidymodels-exit-model.md` section D already specifies) read by both
     the scores and the predictions targets.
   - Parallel branches with `tar_target(..., pattern = map(position_group))`
     under a `crew` local controller, if fits are independent per group. Budget
     workers to the machine and CI runner core count (CI has 4 cores); confirm
     results are identical to the serial run.
   - Reduce redundant work in the bootstrap (vectorized resampling, fewer
     replicates only if the interval width is unchanged within a stated
     tolerance; that changes published numbers, so it needs a decision entry
     and is a last resort).
   - Acceptance: exit-model scores and predictions equal the baseline (same
     split, same seed, equal within 1e-8) and `contract_exit_scores()` and
     `contract_exit_predictions()` pass.

4. **Cut `model_table` (1.9 min).** Profile `build_model_table()`; look for
   repeated joins on the long stats and collecting lazy tables early. Same
   equality check on the output.

5. **Contracts (7 min, 76 targets).** Measure per-`ok_*` seconds from step 1.
   For the slowest (`ok_statistic_player_game`, `ok_game_player_stats`,
   `ok_fact_play`, `ok_outcomes`), check whether they read a lazy table
   through `collect()` when a DuckDB/Arrow aggregate would do, and whether
   several contracts re-read the same large parquet. Keep every check; only
   change how the data is read. Acceptance: each `ok_*` is the same TRUE and
   the pointblank step counts are unchanged (13 contracts already differ since
   slice 3's `contract_schema()`; do not add to that list silently).

6. **Remaining stragglers.** `outcomes_unlinked` (1.0), `explorer_plays` (0.9),
   `explorer_player_seasons` (0.8; also fixes the deprecated `.data` in
   tidyselect warning), `dimension_identifier` (0.7). Take only those where a
   fix is a few lines; leave the rest.

7. **Parallelism at the graph level.** After 3 to 6, check
   `tar_visnetwork()`/`tar_manifest()` for long serial chains. Running the
   whole `tar_make()` with `crew` (`tar_make(use_crew)` controller in
   `tar_option_set()`) may cut wall time further because the contracts are
   independent. Verify memory: several workers reading the 1 GB `data/`
   through Arrow at once. Set the worker count from an argument in
   `_targets.R`, not `Sys.getenv()` in `R/`.

8. **Re-measure and close.** Same method as step 1, on the branch tip:
   cold wall time (goal at most 19 min), `tar_validate()` clean,
   `tar_outdated()` empty, parquet vs slice 3 oracle 0 differences, contract
   gate passes with the same `ok_*`, 0 CFBD calls, `air format . --check`
   clean. Append "F30 slice 5 results" to `plans/refactor-baseline.md`, update
   the F30 progress line in `product/features.md` (do not tick the criterion
   unless the cold time passes), write the decision record (next number after
   0081) if the model target structure or the controller changes, add a
   `NEWS.md` entry, and run `devtools::test()`.

## Risks

- **Timing noise.** Cold builds take 40 minutes and a loaded machine skews
  them (slice 3 reported load of 2). Record load, run the before and after
  back to back on a quiet machine, and report both wall and summed target time.
- **Parallel results differ.** Seeds must be per-branch and fixed (`tar_option_set(seed)`
  or explicit `set.seed` per group), or the bootstrap intervals change between
  runs and the equality check is meaningless. Check this on the serial run first.
- **Store size and `qs2` format.** Storing fitted workflows can be large even
  butchered; check `tar_meta()` bytes and the CI targets cache (#277) size.
- **CI differs from local.** The 4-core runner and its memory may not support
  the local worker count. The CI "Run pipeline" step is a target of about 20 min
  only on a cold store; with the cache (#277) it is about 1 min, so the model
  group matters in CI only when the model code or its inputs change.
- **Contract speed-ups must not weaken checks.** A faster read that quietly
  drops rows or changes types defeats the gate; compare step counts.

## Out of scope

The site render (slices 6 and 7), the card architecture, the design check, the
`R/` function cut, and any change to published model numbers beyond
bit-for-bit reproduction. Reducing bootstrap replicates is allowed only with
an explicit decision, as noted in step 3.
