# 0082 — A parallel pipeline and a split exit model (F30 slice 5, #274)

- **Status:** Accepted
- **Date:** 2026-12-27
- **Amends:** 0004 (targets pipeline)

## Context

The quiet serial cold build took 41 m 20 s (slice 0: 38 m 27 s; F30 asks for
at most half of slice 0). Two exit-model targets were 19 of the 37 summed
minutes: `exit_model_scores` (858 s) and `exit_model_predictions` (306 s) each
fitted the same multinomial models per draft class. The next costs were
`model_table` (129 s, grouped cumulative sums over about 100,000 players),
`outcomes_unlinked` (75 s) and `dimension_identifier` (72 s). User CPU was
2,400 s against 2,480 s of wall time, so the build was serial, not waiting.

## Decision

1. **Every target runs on a `crew` local controller** with
   `min(4, cores - 1)` workers. `CFB2NFL_WORKERS=1` runs serially in the main
   process (CI and debugging). `memory = "transient"` and
   `garbage_collection = TRUE` keep each worker's footprint to its own target.
   `crew` is in `Suggests`.
2. **One fit per draft class and design, shared.** `build_exit_fold_probs()`
   fits once and both `exit_model_scores` and `exit_model_predictions` read the
   probabilities (`fold_probs`). Fits are deterministic, so predictions are
   identical to the stored target.
3. **The exit model is dynamic branching.** `exit_fold_grid` lists the ten
   class-by-design folds, `exit_fold_probs` fits each, `exit_fold_scores`
   bootstraps each, and `exit_model_scores` only stacks them.
4. **The bootstrap is seeded per fold**, `seed + 10 * draft_class +
   (variant == "additive")`, after the fit (`nnet` consumes the global
   stream), with the caller's RNG state restored. Point estimates are
   unchanged; the 95% intervals moved by bootstrap noise only (median width
   ratio 0.985 to 1.005). Accepted by the maintainer.
5. **Closed-form calibration.** `exit_logit_fit()` solves the logistic
   calibration intercept and slope by Newton steps, with a `glm.fit`
   fallback. It matches `glm.fit` to 3e-12 and is about 2.4 times faster; the
   bootstrap was 72% of scoring time.
6. **Vectorised running totals.** `add_career_previous()` replaces the grouped
   `cumsum`/`lag` in the season and play feature builders (`model_table` from
   129 s to about 10 s, `identical()` to the stored table).
   `eligibility_clock()` does the same for `outcomes` (62 s to 25 s).
   `identifier_roots()` hooks and flattens whole edge vectors per pass, edge
   indices are matched once, and the conflict and strong-bridge counts are
   tabulated (`dimension_identifier` 67 s to 12 s). Each is identical to the
   previous output.

Rejected: a custom `tar_format()` for in-memory tables (memory was not the
bottleneck: transient memory gave no speed-up), and `mori`/shared memory.

## Consequences

- Cold build, quiet machine, 4 workers: **11 m 49 s** (user CPU 2,294 s), 0
  errors, 0 CFBD calls, every parquet file byte-identical, contract gate
  passing. That is 31% of slice 0.
- The exit chain (653 s of fit branches, 190 s of bootstrap branches) is the
  longest path; no other target passes 80 s.
- Wall time depends on cores; with `CFB2NFL_WORKERS=1` the build is serial
  (not re-timed after the vectorising; user CPU is about 38 minutes).
- Per-fold interval values differ from before the change; any card quoting an
  interval should be re-rendered.
- The names `exit_fold_grid` and `exit_fold_scores` belong to the targets; the
  builder functions are `build_exit_fold_grid()` and
  `build_exit_fold_scores()`.
