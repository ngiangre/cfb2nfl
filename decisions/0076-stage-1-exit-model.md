# 0076 — Stage 1: one exit model instead of one model per rung (F17)

- **Status:** Accepted
- **Date:** 2026-12-18

## Context

Decision 0074 set the evaluation bar and scored it with one binomial glm per
rung (`fit_naive_baseline()`): `drafted`, `national_football_league_entry`,
`signed_undrafted_free_agent` and the round strata one-vs-rest. The same
player-season feeds several of those models, so the probabilities are neither
mutually exclusive nor summing to one, although the states a season can end in
are mutually exclusive: a first-round pick is a positive in three separate
fits. Seasons whose next draft has not happened are handled by an NA
convention (`outcome_observed_next_draft`) rather than as censored.

Decisions 0058 and 0059 split the same question into six ladder rungs, and
0059's career-end rung is already a multi-state outcome (`status_end_of_season`)
scored as a binary. So the ladder asks "drafted", "entered", "signed undrafted"
and "career ends" as four questions about one event.

This record covers **stage 1** of a two-stage design: what happens at the end of
a draft-eligible season. Stage 2 (draft round and pick, given drafted) is
deferred to #234 and changes nothing here.

## Decision

**1. Two stages.** Stage 1 predicts the exit state of a draft-eligible season;
stage 2 predicts the round and pick for the seasons stage 1 calls drafted. Until
stage 2 exists, a forecast that needs both multiplies the two pieces
(P(drafted) × P(round | drafted)), as decision 0059 already does for UDFA.

**2. The unit and the response are unchanged; only the model is.** One
draft-eligible college player-season (person, season), as in 0058. The response
is the existing `status_end_of_season` label on `outcomes` (already declared in
`inst/ontology/features.yml`); **no new outcome labels are added**.

| State | `status_end_of_season` | Role |
|-------|------------------------|------|
| stays in college | `continuing` | reference category (the hazard's "survive") |
| drafted | `drafted` | event |
| signed undrafted free agent | `signed_undrafted_free_agent` | event |
| last college season, no NFL entry | `final_roster_season_without_national_football_league_entry` | event |
| left the data | `left_data` | event, with a drop-these-rows sensitivity |
| not yet settled | `censored` | right-censored: leaves the training and scoring sets |

With person-season rows and a season clock, **a multinomial logit over these
states is the discrete-time competing-risks hazard model**: one joint
distribution, probabilities summing to one, and censoring handled by dropping
`censored` rows rather than by an NA convention.

**3. Model family: `nnet::multinom`, team as a plain categorical.** User
decision 2026-12-18, after measuring the alternatives on synthetic data of the
real shape (40,000 rows, 130-level `team`, 4 states, single-threaded; openMP is
unavailable on this machine):

| Fit | Time |
|-----|------|
| `mgcv::gam`, team a factor | 535 s |
| `mgcv::gam`, team a random effect (10,000 rows) | 431 s |
| `mgcv::gam`, no team | 4.9 s |
| `nnet::multinom`, team a factor | 12.9 s |
| `mgcv::bam(discrete = TRUE)` | refuses the family |

A 130-level factor in each of K linear predictors makes the GAM impractical for
five folds, so the flexible-basis option is out. Surface form is `team + tier +
stars (factor) + recruiting status (rated/unrated/absent) + eligible_season_index`
(recruiting measure: **stars with the status category**, user decision
2026-12-18, so the feature set is 0074's unchanged). `eligible_season_index`
enters as a **factor**: one intercept per eligible season, which is the baseline
hazard with no shape assumed, and **level 5 and above pool into one level** (the
observed eligible, observed rows: index 1 55,277, 2 33,151, 3 13,149, 4 3,047,
5 311, 6 1, so 6 alone cannot carry an intercept). Its interaction with the star
level lets a five-star's advantage decay as eligibility runs out. An **additive
variant** (linear season index, no star interaction) is fitted and **reported
as a diagnostic, not a gate** (user decision 2026-12-18): the varying hazard is
the point of the model, so a term that only partly shows in log loss still
stays. `MaxNWts` above the weight count, a fixed `decay` chosen once on the
first fold (folds stay comparable), and a convergence check on the real risk
set.

Cox / Aalen–Johansen was the other candidate and is **dropped**: it pins each
feature's effect over the season clock, while the risk-set composition changes
as underclassmen leave. The multinomial gets the varying baseline and the
interactions for free.

**4. No split of the non-NFL exits.** The response stays the five observed
states; no career-level reclassification, nothing dropped. Exits are **labels,
never features** (`contract_timing()` keeps labels off `model_table`), so this
is not a leakage question; `career_end_status()`'s career-level reasons
(`eligibility_exhausted`, `transferred_then_stopped`, `early_stop`) do not enter
the model. **Accepted limit:** a player who leaves early and a fifth-year senior
who uses up eligibility share the `final_roster_season_without_national_football_league_entry`
state, so the model predicts that a career ended without an NFL entry, not why.

**5. Position fully interacted, i.e. one fit per position group.** Every term
gets its own intercept and slopes per group (`add_position_group()` levels), so
a quarterback and a cornerback are not assumed to answer recruiting rating the
same way. This is the same model as one giant interacted design, looped so each
design matrix stays small. No variance is shared across groups; the pooled
score is the event-weighted combination of the group fits. Thin groups (kickers,
punters, long snappers are the likely ones) can miss a state in training, so a
group below a **minimum eligible-season count per class merges into `other`**.
The rule is a **measured count**, not a hand-picked specialists list (user
decision 2026-12-18): the threshold is measured on the real data and declared
in this record (and in this plan's slice 3) before any group-specific claim is
made; the fit also reports any state a group never saw.

**6. The baseline is the same fan heuristic in the same family.** Decision
0074's feature set is unchanged (position group, recruiting stars with the
recruiting status as a category, conference tier, eligible-season index, the
team as a plain categorical, position-less rows excluded). Because a multinomial
log loss cannot be compared with per-rung binomials, the naive baseline is
refitted with `nnet::multinom` on the same five states and the same terms. Only
the family changes, so "the model beats the obvious facts" keeps its meaning.

**7. The pass rule carries over, read per event.** From 0074: a model passes if,
pooled across position groups, (a) its mean fold multinomial log loss is
strictly below the baseline's and it wins at least 4 of the 5 folds, (b) its
pooled calibration slope is in [0.8, 1.2], and (c) its mean top-N precision is
at or above the baseline's. Calibration and top-N are now **per event**: each
event's predicted probability is scored against its own 0/1 indicator (a
scoring convention; the fit stays joint), and the top-N ranking is by
P(drafted) + P(signed undrafted) with N the class's real entrant count.
Multinomial log loss is the mean of minus the log probability the model gave
the state the season actually ended in: one number over the whole
distribution, scored jointly rather than per event, and **not comparable with
the page's current per-rung log losses** (different target and scale). Per
position-group scores are diagnostics, not gates.

**8. Every metric is stored with an interval, and row-level probabilities are
published.** The fold's test rows are bootstrapped clustered by
`person_identifier` (200 draws, metrics recomputed, **no refits**), storing
`ci_low`/`ci_high` at 2.5%/97.5%. This is uncertainty in measured performance
given the fold, which is what the page's claims are about; it is not
training-fit uncertainty. Row-level predicted probabilities ship as the
published table `exit_model_predictions` (key `(playerId, season,
draft_class)`) holding **only rows a score exists for** — the out-of-time test
folds, so every published probability was measured; the unsettled 2026 class is
not published (user decision 2026-12-18). The page derives threshold curves and
any finer view from that table. `naive_baseline_curves` is therefore retired along with the rungs
(slice 7).

**9. One exit forecast on the page, not five.** The reader sees a single
question (what happens to this player's college career after this season) with
the states read off one distribution, rather than "Drafted forecast",
"Undrafted entry forecast", "NFL entry forecast", "Career ends" and "Signs if
career ended undrafted" as five separately framed forecasts (user decision
2026-12-18). The five question tags in `inst/cards/questions.yml` merge into one
`Exit forecast` question and the cards carrying them are retagged; the draft
round stays its own question, since it is stage 2. Until that merge lands
(slice 6) the five entries stay as **readings** of the one forecast, worded as
such.

**10. Folds are unchanged.** One fold per draft class 2022-2026, trained on rows
whose labels settled earlier (decision 0074's timing rule); the same rows and
the same folds, only the model and the scoring change.

## What this supersedes

- **0074's scoring form only.** The folds, the feature set, the team-as-factor
  choice, the position-less exclusion and the pass rule's shape stand. The
  per-rung fits and their metrics are replaced.
- **0059's two-rung treatment of the exit.** "Career ends" and "signs if career
  ended undrafted" become read-outs of one joint distribution rather than two
  separately fitted binomial models: P(career ends) is 1 − P(continuing), and
  P(signs | ended undrafted) is P(signed undrafted) / P(career ends). The
  questions and their risk sets stay in `questions.yml`; the arithmetic stays
  coherent by construction rather than by a coherence check.
- **0058's rung ladder becomes a reading order**, not a chain of separately
  fitted models, and 0059's two conditional questions become ratios read off
  the same distribution. Stage 2 keeps its conditional form.

## Hypotheses / expectations

- The joint distribution will be better calibrated than the per-rung fits
  mostly at the top of the ranking, where the rungs disagreed about who is
  actually going to be drafted.
- The `eligible_season_index` interactions will earn their place for the
  non-NFL states (the clock dominates exhaustion) and matter less for
  `drafted`.
- Per-position fits will cost more than one pooled fit but far less than the
  GAM; the thin-group merge will bite only for specialists.
- `left_data` will be a small, noisy state; the drop-it sensitivity will move
  the non-NFL states but not the top-N ranking.

## Consequences

- `nnet` moves from Suggests to Imports; `mgcv` is not added.
- Estimates are relative to a reference state and are not comparable across
  position groups in one table; effect displays, if any, are per group.
- A per-event probability can be zero for a state a group never saw in
  training; the fit reports it and the merge rule is the remedy, so no
  smoothed or floored probabilities are invented.
- New published table `exit_model_predictions` plus its dict, `model.yml`
  entry, `cfb.ttl` regeneration, DuckDB list, `inst/data-model.md` row and toy
  fixture.
- The analysis page is rewritten in one slice (6), not incrementally: the
  diagram's model node, the metrics table and the figures all describe the
  family.
- The per-rung code (`forecast_rungs()`, `fit_naive_baseline()`,
  `predict_naive_baseline()`, the rung figures, the rung scores and
  `naive_baseline_curves`) is retired only after the new page renders
  (slice 7).
- Nine fits per fold (position groups) plus the baseline's; the real per-fold
  cost is timed in slice 3 and recorded here.

## Outcome / what we learned

Implemented on the 2013-2026 risk set (86,461 observed, draft-eligible
player-seasons; 5 folds, 2022-2026):

- **Thin groups never merge today.** The rule is a group below 1,000 training
  rows joins `Other`; the smallest group is Quarterback at 2,698 rows in the
  2022 fold (`Special teams`, the kickers, punters and long snappers, has
  3,654), so no group merges on the real data. The mechanism stays for a
  thinner fold or a new group.
- **Every group sees every state in every fold's training.** The rarest is
  `left_data` at 26 rows (Special teams, 2022 fold) and 22 (Tight end); the
  missing-state guard never fires on the real data.
- **`decay` is 1.** Measured on the 2022 fold's out-of-time log loss:
  0.001 1.03, 0.01 0.95, 0.05 0.91, 0.2 0.88, 0.5 0.87, 1 0.86, 2 0.86,
  10 0.87. The 2024 fold agrees (0.05 0.94, 2 0.89). Larger decay is also
  faster: about 17 s per fold per variant against 29 s at 0.01.
- **The model over-predicts the rare exits out of time.** The 2022 class
  predicted 354 drafted against 238 observed; per-event reliability sits below
  the diagonal at high probabilities. Part of it is a real shift: the training
  rows for that fold are 3.6% drafted and 52.9% continuing, the 2022 class
  2.6% and 59.5% (the COVID eligibility year). The entry ranking is unaffected
  in direction: top-N precision is 15-28 points above the same-size guess in
  every class. The page states the over-prediction as a known weakness rather
  than hiding it.
- **Cost.** About 17 s per fold per variant (10 fits) for the scores plus 5
  for the predictions, roughly 4.5 minutes for the two targets; the track-mode
  site build recomputes them like every other derived target.
- **Retired with the rungs** (slice 7): `forecast_rungs()`,
  `forecast_rung_labels()`, `fit_naive_baseline()`, `predict_naive_baseline()`,
  `naive_baseline_frame()`, `rung_truth()`, `fold_scores()`, `empty_score()`,
  the three `plot_forecast_*` figures, `build_naive_baseline_scores()`,
  `build_naive_baseline_curves()`, `contract_forecast_scores()`,
  `contract_forecast_curves()`, the two targets and their DuckDB tables, dicts
  and ontology entries. The dictionaries are kept under
  `inst/dict/retired/` as history. `score_log_loss()`, `fit_calibration()` and
  `top_n_precision()` went with them: the exit scorers use
  `exit_calibration()` and their own in-line log loss.
- **The heart of the ladder survives as constants:** the five-state response
  ([`exit_states()`]), the per-position-group fit ([`fit_exit_model()`]), the
  loader ([`build_exit_state_rows()`]) and the four figures.
