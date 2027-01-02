# 0087 — Model leaderboard: primary metric, multiplicity rule and switch rule (F31, #299)

- **Status:** Accepted
- **Date:** 2026-12-31
- **Builds on:** 0076 (stage-1 exit model), 0079 (tidymodels exit model), 0083
  (candidates as registry rows)

## Context

F17 publishes one exit forecast (`exit_full`, decision 0076) next to an
additive diagnostic. No other engine, design or pooling choice has been scored
against it on the same rows. F31 adds a leaderboard. With many candidates, one
of them can beat the baseline by luck, so the rules for judging and for
switching the published model are fixed here, before any new candidate is
scored. This record is committed ahead of the code that scores them.

## Decision

**1. Primary metric: joint multinomial log loss**, the `joint` row of
`exit_metrics()`: the mean negative log of the probability given to the
season's observed exit state. It scores all five states at once, and it is the
quantity the published forecast is built to get right.

**2. Secondary metrics, reported but never ranked on:** the calibration slope
of the `drafted` state, and the top-N precision of the NFL-entry ranking (the
`national_football_league_entry` row, N the real entrant count). Both come
from `exit_metrics()`, so the definitions are not copied.

**3. Windows.** Every candidate is scored out of time on the draft-class folds
2022 to 2026 of the exit task (each class's test rows, trained only on labels
settled before it).
- `selection`: the classes 2022 to 2025. Its statistic is the **mean of the
  four per-class values** (each class counts once, the convention of the
  across-classes rows of `exit_model_scores`).
- `holdout`: the class 2026.
- Each class on its own, for the by-class figure.

**4. Paired bootstrap.** B = 1000 draws. Each draw resamples persons
(`person_identifier`) with replacement from the union of the test rows of all
five classes, so a person whose seasons fall in two classes moves as one
cluster. A draw's class value is the metric on that class's rows of the drawn
persons (each repeated as often as drawn). The draws are regenerated from one
seed (`20261231`) and the sorted person list, so every candidate is scored on
exactly the same draws. Intervals are the 2.5% and 97.5% percentiles over the
draws, of each metric and of each candidate's **paired difference**
(candidate minus baseline, on the same draw). The point estimate is the
metric on the observed rows. These intervals are separate from the
per-position intervals of the published `exit_model_scores`, which stay as
they are (not paired across candidates).

**5. Multiplicity rule.** The candidates are ranked by the `selection`
estimate of joint log loss, lower is better. Only **the single best
non-baseline candidate** (the runner-up to the published model) is then tested
on the `holdout` class. It replaces the baseline only if **both** hold:
- its `selection` estimate is below the baseline's, and
- its paired `holdout` difference in joint log loss has a 95% interval
  wholly below zero.

Every other candidate is reported but never tested on 2026, so the holdout is
spent on one comparison. The 2026 class is the holdout **for this round
only**: once it has been looked at, a later round of candidates before the
freeze needs a new rule in a new decision record (for example a later class
as holdout).

**6. Switch and freeze.** A `switch_candidate` verdict does not switch
anything by itself: the switch is its own decision record, and the published
forecast moves only through it. Any switch lands before F17's frozen
`forecast-2027-after-season` release (#235). A switch not decided by the
freeze date the maintainer sets is dropped for 2027 and the baseline ships. A
frozen release never changes; after the freeze the leaderboard only scores
later candidates.

**7. The first candidate set, with settings fixed before scoring** (no
tuning: a tuning grid is a later candidate type, tuned inside each fold's
training seasons). All use the baseline's predictors.
- `exit_full`: the baseline (decision 0076), one nnet multinomial per
  position group.
- `exit_additive`: the published season-terms ablation.
- `exit_pooled`: one nnet multinomial over all positions with
  `position_group` as a predictor, same interaction and weight decay
  (`penalty: 1`, `maxit: 200`) as the baseline. It measures what fitting each
  position group separately buys.
- `exit_lasso`: the same pooled design on glmnet, `mixture: 1` (lasso),
  `penalty: 0.0005`. Lasso because about 250 team dummies are thin and the
  baseline handles them with weight decay; a small penalty so the fit stays
  close to the unpenalised pooled model and the comparison is about the
  shrinkage, not a different model.
- `exit_forest`: a probability random forest on ranger, pooled, same
  predictors without the interaction (the trees find interactions
  themselves): `trees: 500`, `min_n: 50`, `seed: 20261231`, `mtry` left at
  ranger's default. A leaf of at least 50 rows keeps the probabilities away
  from 0 and 1, which log loss punishes.
- `exit_null`: the training shares of the five states, one set for all
  positions: the floor any model must beat.

**8. Build budget.** Measured on the exit chain in the pipeline store, not
on a cold copy: the summed branch seconds the first candidate set adds (its
fit branches plus the leaderboard targets), divided by the four crew workers
of the default build, must stay **at most 10 minutes**. That approximates the
increase in wall time of a cold `tar_make()`. Before F31, the exit chain summed
709 s of fit branches and 181 s of score branches (10 branches each). If the
budget is exceeded, the registry rows marked `expensive: true` are fitted only
when `CFB2NFL_LEADERBOARD_FULL=true`, and the card says which candidates that
leaves out.

**9. The fit seed is pinned.** `nnet` draws its starting weights from the
global random stream. Until now that stream came from the targets branch
seed, which is derived from the branch name, which is a hash of the
candidate's registry row. A new registry column would rename every branch
and move `exit_full`'s probabilities. The fit is now seeded from the
candidate and draft class, so an unchanged candidate keeps its numbers
whatever else is added to the registry.

## Hypotheses / expectations

- The baseline is hard to beat by a margin the holdout can resolve: the
  draft-class folds have 9k to 12k scored seasons each, and the differences
  between sensible multinomials will be small. The likely verdict is
  `keep_baseline`, with `exit_null` far behind and the pooled and grouped
  nnets close.
- Pairing narrows the intervals on differences well below the width of each
  candidate's own interval.

## Consequences

- The leaderboard tables (`forecast_leaderboard`,
  `forecast_leaderboard_by_class`, `forecast_selection`) are target-only
  (decision 0041); no published table changes shape.
- The registry is append-only for a task: `seed_offset` is the row's
  position, and it seeds the published per-position intervals.
- Pinning the fit seed (point 9) was expected to perhaps move the published
  `exit_full` and `exit_additive` numbers in the last digits; measured, it
  moved nothing (`identical()` to `parity/f30-exit-oracle.rds`).
- `glmnet` and `ranger` join Suggests.
- The registry is now a tracked file target (`candidates_file`). Before this
  change, `forecast_candidates` read the YAML inside its command, so
  targets did not see a row-only edit and a new candidate would not have
  been fitted until some R code changed.

## Outcome / what we learned

First build, 2026-12-31 (`model/f31-leaderboard`), 0 CFBD calls. Joint log
loss, paired difference from `exit_full` with its 95% interval:

| Rank on 2022-2025 | Candidate | 2022-2025 | 2026 holdout |
|---|---|---|---|
| 1 | `exit_forest` | -0.0158 (-0.0188 to -0.0130) | +0.0101 (+0.0061 to +0.0141) |
| 2 | `exit_pooled` | -0.0151 (-0.0172 to -0.0130) | -0.0113 (-0.0150 to -0.0076) |
| 3 | `exit_additive` | -0.0139 (-0.0160 to -0.0117) | +0.0080 (+0.0049 to +0.0108) |
| 4 | `exit_lasso` | -0.0126 (-0.0148 to -0.0103) | -0.0077 (-0.0117 to -0.0036) |
| 5 | `exit_full` (baseline) | 0.8660 | 0.7448 |
| 6 | `exit_null` | +0.0916 (+0.0861 to +0.0973) | +0.1694 (+0.1601 to +0.1790) |

**Verdict: `keep_baseline`.** The runner-up, the forest, led on 2022 to 2025
and lost on 2026, so under point 5 the published model stays and nothing
else is tested this round.

What we learned:

- The first hypothesis held only in its verdict. Every model beat the
  baseline on 2022 to 2025 by more than its interval, so `exit_full` is not
  the best design; the rule kept it because the forest's lead did not carry
  to 2026.
- `exit_pooled` beat the baseline on both windows, but point 5 spends the
  holdout on the runner-up only, and it ranked second by 0.0007. It is the
  first candidate for the next round, which needs a new record and a new
  holdout (the 2026 class has been looked at).
- `exit_additive` beating `exit_full` on 2022 to 2025 was already visible in
  the published unpaired scores before this record was written; nothing
  else was.
- Pairing worked for the real models: their paired intervals are 0.27 to
  0.40 times as wide as their own (0.0043 against 0.0150 for `exit_additive`
  on 2022 to 2025). For the null model, whose errors share little with the
  baseline's, they are 0.81 to 0.91 times as wide.
- **The ranger thread count was fixed after the first build.** ranger used
  every core by default, which oversubscribed the four crew workers (the
  leaderboard draws of three candidates took 17 to 46 minutes instead of about
  2) and made a seeded forest's result depend on the thread count. It now
  runs on one thread. The rebuild gave the forest exactly the same scores, so
  the verdict did not depend on it.
- **Build budget: 10.4 minutes against 10.** The four new candidates' fits
  summed 31.3 minutes and the six leaderboard draw branches 10.2, about 10.4
  minutes over four workers (fit seconds are inflated by contention; the
  same forest fits summed 13.8 minutes in one build and 17.7 in the next). No
  row is marked `expensive`: leaving out the costliest one, the forest,
  would make `exit_pooled` the runner-up and flip the verdict, so a build
  flag would decide the result and break point 5. The maintainer decides
  whether to accept the overrun or to raise the budget.

## Addendum (2027-01-02): budget accepted, follow-up readers, Analysis

- **Build budget.** The maintainer accepted the first candidate set at about
  10 minutes (10.4 measured); no row is marked `expensive`.
- **Follow-up cards** compare other candidates through two boundary
  readers: `read_forecast_leaderboard(candidates, grain)` (the rows of the
  chosen candidates plus the baseline, round ranks kept) and
  `read_candidate_probs(candidates, draft_classes)`, which loads only those
  candidates' `forecast_fold_probs` branches. With `exit_forecast_task`,
  `build_exit_model_predictions(task, probs, candidate)` then gives
  row-level predictions in the published shape for the exit-model figures.
  A new candidate is still a registry row; each follow-up card that adds one
  must also respect point 5 (only a new round's rule may test it).
- **The leaderboard is on the Analysis page** (`#model-leaderboard`, the
  first section). The card graduated there. Still target-only: the page and
  the card read the store, no published table (decision 0041).
- **Pages that read the registry re-run when it changes.** A page or card
  lists the file under `depends:` in its front matter. `data-raw/build-site.R`
  re-executes such a page when the file's MD5 changes, and `card_hashes()`
  records it in the thumbnail sidecar, so a registry edit stales the thumbnail
  (`stale_inputs`). Without this, a page's freeze entry only saw its own
  source, and a new candidate would have left both pages showing the old
  leaderboard until the next data release.
