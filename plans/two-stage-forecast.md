# Plan: two-stage forecast — competing exits first, draft round second

Status: complete 2026-12-18. Slices 0-7 are implemented on the
`feat/forecast-baseline` branch: the registry gate, the response, the fit, the
scoring targets, the figures, the page rewrite (with the five question tags
merged into `Exit forecast`) and the retirement of the per-rung code. The
measured numbers live in decision 0076's outcome section. Stage 2 remains #234. Tracked by F17 in
`product/features.md` and issues #232 (stage-1 model), #233 (scoring and page)
and #234 (stage 2). **This file is the handoff**: a fresh agent session can
pick up the next unchecked slice below without the chat history.

## Settled (recorded in decision 0076, user decisions 2026-12-18)

Nothing in slices 1-7 is waiting on an owner decision. Settled: `nnet::multinom`
with the team as a factor; the response is the existing five
`status_end_of_season` states with no split of the non-NFL exits; one fit per
position group; stars with the recruiting-status category (0074's feature set);
`eligible_season_index` a factor with levels 5+ pooled; the additive variant
reported as a diagnostic, not a gate; the baseline refitted in the same family;
every metric with a 200-draw person-clustered bootstrap interval and **no
refits**; row-level probabilities published for scored test-fold rows only;
`naive_baseline_curves` retired; the page shows **one exit forecast**, with the
five question tags merged into one in slice 6.

Left to measure while implementing, not to decide: the thin-position-group
count (slice 3), the real per-fold fit time and `decay` value (slice 2/3), and
which states a thin group never sees (slice 3).

## Motivation

The shipped naive baseline scores each rung with its own binomial glm
(`fit_naive_baseline()`, decision 0074). The same player-season feeds several
rungs (a round-1 pick is positive for `drafted`, positive for `round_1`, and an
implicit negative in every other rest group), so the rung probabilities are
neither mutually exclusive nor summing to one, although the outcomes are
mutually exclusive. Players whose label has not settled are handled by an NA
convention rather than as censored.

## Design

Two stages; only stage 1 is in scope now.

**Stage 1: what happens at the end of each draft-eligible season.** One
forecast per draft-eligible player-season over mutually exclusive states. The
response already exists: `status_end_of_season` on `outcomes` (a declared
label in `inst/ontology/features.yml`; no new outcome labels are needed).

| State | `status_end_of_season` value | Role in the model |
|-------|------------------------------|-------------------|
| stays in college | `continuing` | reference category (the hazard's "survive") |
| drafted | `drafted` | event |
| signed undrafted free agent | `signed_undrafted_free_agent` | event |
| eligibility ended | `final_roster_season_without_national_football_league_entry` | event (roster-based: last observed season, no NFL entry; see open question 2) |
| left the data | `left_data` | event; sensitivity: drop these rows instead |
| not yet settled | `censored` | right-censored: rows leave the training and scoring sets |

With person-season rows and a season clock, a multinomial model over these
states is the **discrete-time competing-risks hazard model**; censoring is
handled by dropping `censored` rows, and `eligible_season_index` carries the
time scale. **Model: `nnet::multinom`, team as a factor** (user decision 2026-12-18).
The season-varying baseline hazard is an interaction with
`eligible_season_index`: as a factor it gives one intercept per eligible
season (exact, no assumptions; **levels 5 and above pool**, since index 6 has
one row), and its interaction with the star level lets a five-star's advantage
decay as eligibility runs out. The recruiting measure stays **stars with the
`rated`/`unrated`/`absent` category** (0074's feature set); the additive
variant is fitted and **reported as a diagnostic, not a gate**. Set
`MaxNWts` above the weight count (130 teams x
states) and a `decay`; check convergence on the real risk set in slice 3.
Cox/Aalen-Johansen was dropped earlier: it pins each feature's effect over the
season clock, while the multinomial lets it vary by season. The `mgcv` GAM
was rejected on cost (see below).

**Naive baseline stays the fan heuristic** (decision 0074): position group,
recruiting stars with the recruiting status as a category, conference tier,
eligible-season index, and the team as a plain categorical. What changes is
the model family, not the feature set.

**Position: fully interacted, i.e. one fit per position group** (user decision
2026-12-18). Every term gets its own slope and intercept per group, so a
quarterback and a cornerback are not assumed to respond to recruiting rating
the same way. Implementation: loop over position groups (`add_position_group()`
levels) and fit each, which is the same model as one giant interacted design
but keeps each design matrix small. Consequences to carry through:

- Each group's training set is smaller (no variance sharing across groups);
  the pooled log loss is the event-weighted sum of the group fits.
- Thin groups (kickers, punters, long snappers) can miss a state entirely in
  training, so a state present in scoring is unpredictable. Guard: groups
  below a minimum eligible-season count per class merge into an `other`
  position group (user decision 2026-12-18: a measured count, not a fixed
  specialists list), the threshold measured on the real data in slice 3 and
  declared in decision 0076.
- The team factor becomes sparse inside a position group (a school may have
  three linebackers in training), so `decay` matters more than in a pooled
  fit.

**Stage 2 (deferred): draft round and pick given drafted**, from the existing
`outcome_draft_round_next_draft` / `outcome_draft_pick_next_draft` labels.

## Metrics for the stage-1 model

Per fold (draft class 2022-2026), per position group (the model's own unit)
and pooled as the event-weighted combination, plus an across-folds row:

- **Multinomial log loss** on the full state distribution.
- **Per-event calibration**: intercept and slope of each event's predicted
  probability against its 0/1 indicator (a *scoring* convention only; the fit
  is joint, not one-vs-rest).
- **Predicted vs observed exits** per event: sum of the probabilities against
  the real count; the five states sum to the class size by construction.
- **Top-N precision on the entry ranking**: rank by P(drafted) + P(signed
  undrafted); N is the observed entrant count (same definition as the current
  panel), with the confusion table at that cut.
- Sensitivity: `left_data` as a state vs dropped; the censored 2026 class.

**Stored uncertainty.** Every metric is stored with an interval: bootstrap
the fold's test rows clustered by `person_identifier` (200 draws, metrics
recomputed, no refits), storing `ci_low`/`ci_high` (2.5%/97.5%). This is
uncertainty in measured performance given the fold, which is what the page's
claims are about; it is not training-fit uncertainty. Row-level predicted
probabilities are stored too (new published `exit_model_predictions` table,
key `(playerId, season, draft_class)`), because the page derives threshold
curves and any finer-grain view from them rather than from a stored curve
table. `naive_baseline_curves` is therefore retired with the rungs.

## Why not the mgcv GAM (measured 2026-12-18)

Synthetic data of the real shape (40,000 rows, 130-level `team`, 4 states,
one machine, single-threaded: openMP is unavailable here):

| Fit | Time |
|-----|------|
| `mgcv::gam`, `s(index)` + tier + team as a factor | 535 s |
| `mgcv::gam`, team as a random effect (`bs = "re"`), 10,000 rows | 431 s |
| `mgcv::gam`, `s(index)` + tier, no team | 4.9 s |
| `nnet::multinom`, index + tier + team as a factor | 12.9 s |
| `mgcv::bam(discrete = TRUE)` | refuses: "general families not supported by bam" |

A 130-level factor in each of K linear predictors makes the general-family
GAM impractical for five folds; `bam()` refuses the family and there is no
multithreading on this machine. Chosen instead: `nnet::multinom` with team as
a plain categorical (decision 0074's feature set unchanged), about 40x
faster. Slice 3 times the real fit and tunes `decay`; if the multinomial
cannot converge on the full team factor, the fallback is bucketing teams
below a minimum event count into `other` (a declared rule) and recording it
in the decision record.

## Implementation slices

Ordered; each slice leaves `tar_make()` green and the tests passing. New
targets are added **beside** the per-rung ones; the old code is retired only in
slice 7. Mechanics for every slice follow the repo conventions: roxygen with
`@family model stage`, `\dontrun{}` examples (lines up to 100 characters), spelled-out
names (decision 0062), tests in `tests/testthat/`, `air format .`, a NEWS.md
line. A new published table also needs its `inst/dict/*.yml`, `model.yml`
entry (regenerate `inst/ontology/cfb.ttl` with `write_ontology_ttl()`; add
new words to `inst/ontology/words.txt`), the `duckdb_file` table list,
`inst/data-model.md` and a toy fixture in `R/examples.R`. The curves slice in
the git history (naive_baseline_curves) is the template for that checklist.

- [x] **0. Decision record.** `decisions/0076-stage-1-exit-model.md` (written
  2026-12-18, Accepted): the two stages, the state definitions, the model
  family and why Cox was dropped, how decision 0074's pass rule applies (the
  baseline refitted in the same family, metrics read per event), and what it
  supersedes in decisions 0058/0059/0074. The six forecast question specs in
  `inst/cards/questions.yml` were aligned to it, and `nnet` moved to Imports.
- [x] **1. Registry and contract.** Extend `inst/ontology/features.yml` with an
  optional `model_terms:` field on a feature (the terms it enters, e.g.
  `eligible_season_index` as a factor, its interaction with the recruiting
  rating); extend `contract_timing()` so every term references only
  in-career-or-earlier features (no label, no pre-draft epoch). Declare
  nothing new on `outcomes`.
  *Tests:* a term over a label fails the gate; a term over `hs_rating` passes.
- [x] **2. The response and the shared folds.** `forecast_folded_rows()`
  (`R/model.R`) already joins labels to the risk set and the fold roles; add
  `status_end_of_season` to its label join, and write
  `build_exit_state_rows()` returning the factor response (levels in the table
  above, `continuing` first) and dropping `censored` rows. Keep the existing rung columns so the old scores keep
  building. *Tests:* every non-censored row has exactly one state; fold roles
  unchanged; the toy world covers all five states (extend `R/examples.R` if it
  does not).
- [x] **3. The fit.** `fit_exit_model()` and `predict_exit_model()` in
  `R/model.R`: one `nnet::multinom` per position group (`team + tier + ... +
  index terms`, `MaxNWts`, fixed `decay`, `maxit`), with the thin-group merge
  rule and a guard that reports any state a group never sees; `predict(type = "probs")` returns one
  column per state whose rows sum to 1; unseen factor levels handled the way
  `predict_naive_baseline()` does (levels attached to the fit). Prefer a
  fixed `decay` chosen once on the first fold over a tuned one, to keep folds
  comparable. Time the real fit and record it in decision 0076. Keep the
  additive ablation (`eligible_season_index` linear, no rating interaction) so
  the season-varying terms must earn their place. *Tests:* rows sum to 1; an
  unseen team does not error; a linear toy fits.
- [x] **4. Scoring and prediction targets.** `build_exit_model_scores()`
  (fold x position group x model x event, plus the pooled row, mirroring
  `build_naive_baseline_scores()`),
  storing every metric with bootstrap `ci_low`/`ci_high` clustered by
  `person_identifier`; `build_exit_model_predictions()` for the row-level
  probabilities the page derives the curves from; `contract_exit_scores()`
  (probabilities sum to 1, fold coverage, intervals bracket the estimate,
  predicted exits sum to the class size). New `_targets.R` targets and
  `contract_gate` entries, DuckDB table list, dicts, `model.yml`,
  `data-model.md`, toy fixtures, NEWS. The `left_data` sensitivity is a second
  scoring variant, not a flag buried in the fit.
- [ ] **5. Figures** (`R/draft_cards.R`, family `card helpers`, tested on the
  toy scores): `plot_exit_breakdown()` (100%-stacked states per class,
  including censored); `plot_exit_predicted_observed()` (open = predicted,
  dark = observed, arrow annotated over/under, per event; reuse the arrow
  grammar of `plot_forecast_panels()`); `plot_exit_calibration()` (per-event
  intercept and slope, plus one joint reliability panel);
  `plot_exit_top_n()` (the existing top-N grammar on the entry ranking).
  Palette: drafted green `#1B9E77`, signed undrafted purple `#7570B3`,
  eligibility ended mid grey, left the data pale grey; censored fades. Compute
  every number in figure text.
- [x] **6. The analysis page.** `vignettes/analysis.qmd`, section "What and how
  we forecast": replace the diagram's model node (currently "a binomial
  logistic regression, one model per rung") with the multinomial exit model
  and its states, rewrite the metrics table (events instead of rungs), swap the rung
  figures for the slice 5 figures, keep the fold-arrow coverage figure
  unchanged. Same slice, same decision (0076 item 9): **one exit forecast** —
  merge the five forecast question tags in `inst/cards/questions.yml`
  (`Drafted forecast` 21 cards, `NFL entry forecast` 31, `Undrafted entry
  forecast` 8, `Career ends` 7, `Signs if career ended undrafted` 1) into one
  `Exit forecast` question, retag those cards' front matter (and their
  `followups` links), keep `Draft round` separate, and check nothing else
  resolves the old tags (dials, `card_vocabulary()` consumers, the wall's
  `#category=` links). A grep on 2026-12-18 found the old tag names outside the
  cards only in `NEWS.md` and `plans/card-review.md`, both historical records
  that stay as written. Re-knit in a fresh session (do not reuse a console
  where `example_target()` has overwritten `scores`).
- [x] **7. Retire the per-rung code.** Only after slice 6 renders:
  `forecast_rungs()`, `fit_naive_baseline()` and `predict_naive_baseline()`
  if unused, the per-rung figures, the old rung scoring target and
  `naive_baseline_curves` (the page derives curves from
  `exit_model_predictions`; user decision 2026-12-18), their
  dict/`model.yml`/DuckDB entries, and the examples. Update
  `inst/data-model.md`, NEWS, the contract list.

What the analysis page can do **now** (before slice 6): prose and figures that
do not name the model family (the unit of forecast, the fold-arrow coverage
figure, the metrics' definitions). Anything that names the logistic-per-rung
model is accurate only until slice 6 lands and is rewritten there.

## Open questions

1. ~~Team handling~~ **Resolved:** `nnet::multinom`, team a plain factor.
2. ~~Splitting the non-NFL exits~~ **Resolved: no split.** The response stays
   the per-season `status_end_of_season`, five states, no career-level
   reclassification (user decision 2026-12-18). The exits are labels, never
   features (`contract_timing()` keeps labels off `model_table`), so this is
   not a leakage question; `status_end_of_season` simply describes the row,
   while `career_end_status()` reasons about the whole career to decide why
   it ended. Accepted limit, to state in the decision record: a player who
   leaves early and a fifth-year senior who uses up eligibility share the
   `final_roster_season_without_national_football_league_entry` state. No row
   is dropped for this: every row keeps its own state, and the `left_data`
   state stays in the model (with the drop-it sensitivity reported).
3. ~~Curves~~ **Resolved:** derived on the page from
   `exit_model_predictions`; `naive_baseline_curves` retired.
4. **Thin position groups**: the rule is settled (merge below a measured
   count). The number itself and which groups it catches are measured in
   slice 3 on the real data; kickers, punters and long snappers are the
   likely members.
5. **Inference**: person-season rows of one player are correlated; fine for
   descriptive scoring, but cluster by `person_identifier` if standard errors
   are ever shown.
