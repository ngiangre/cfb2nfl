# 0058 — Vision revision: a reference site, a forecast ladder and its framing

- **Status:** Accepted; item 2 and the rung specs amended by 0059 (career-end step)
- **Date:** 2026-12-05

## Context

VISION.md had drifted from the project. It led with forecasting, which was
ranked last (G2) and had no model; it still described a blog (replaced by
cards, decision 0054), a stat-line population (replaced by roster players,
decision 0050) and a `weight_delta` (dropped, decision 0009); and half of it
repeated AGENTS.md. An interview with the owner on 2026-12-05 settled what
the project is now:

- The site is a fan's reference for how college careers turn into NFL
  careers, and the owner's lab notebook while learning the domain. Today the
  owner is its only reader; fans are the audience it grows toward, and P1
  stays the primary persona.
- The big initiative is a forecast of NFL entry, as fine-grained as the data
  allows. The 2027 draft is the first milestone: a frozen forecast before
  it, scored after it.
- The current phase is understanding the data and framing the questions. It
  needed an end.

The `outcomes` table already carries every label the forecast needs
(`outcome_nfl_entry_d`, `outcome_drafted_d`, `outcome_draft_round_group_d`,
`status_end_of_season`; decision 0032).

## Decision

1. **Rewrite VISION.md** around purpose, audience, phases and milestones,
   questions, philosophy, framing rules, evaluation, data limits and scope;
   infrastructure, quality, decision-log and git sections move out (they
   live in AGENTS.md and `decisions/`).
2. **The forecast is a ladder of five questions in three rungs**, each rung
   finer than the one before: NFL entry → drafted, undrafted free agent
   (UDFA), UDFA given not drafted → round group given drafted. Three are
   unconditional (every eligible player); two are conditional (trained on
   the players with a past outcome, which picks the rows and is never an
   input). A conditional model forecasts only when combined with an
   unconditional one: P(UDFA) = (1 − P(drafted)) × P(UDFA | not drafted);
   P(round) = P(drafted) × P(round | drafted). The overlaps are a coherence
   check: direct and combined P(UDFA) should agree, and P(entry) should be
   near P(drafted) + P(UDFA). Each question is fully specified before it is
   modeled. A single multinomial over `outcome_nfl_entry_type_d` is a
   comparison model, not the primary.
3. **Six-part spec.** A modeling question is fully specified with its unit,
   origin and horizon, risk set, outcome, information set and evaluation.
   The five questions are registered in `inst/cards/questions.yml`; their
   specs are below.
4. **Framing rules** every rung inherits:
   - Per-season hazard: the outcome is entry in the next draft cycle after
     season *s*; "eventually" is a later extension.
   - Risk set: every draft-eligible roster player-season. No source lists
     early declarations (decision 0032 deferred `declared_early`), so the
     model predicts declaring and being picked together.
   - Information set: the whole career through season *s*, not just the
     last season.
   - Per position group, on that season's roster position (the NFL
     position would leak the outcome). Linemen get roster, recruiting and
     team features only.
   - A training window per feature tier (roster/recruiting/team; season
     stats; play-level stats; combine), because stat lines are missing not
     at random. With 2023–2025 play stats backfilled, the play-level tier
     trains on the 2024–2026 classes and the 2027 forecast reads 2026 play
     stats.
   - Two forecast moments: **after-season** (in-career tiers only) and
     **pre-draft** (adds combine invite status, with "no record" a
     category, and measurables). Combine data never enters the
     after-season forecast (decision 0043). The combine link depends on
     the outcome (0.5% of drafted invitees unmatched vs 26% of undrafted
     ones), so the invite feature is flattered until that gap closes.
   - Resampling keeps a team-season together (or the model has a team
     effect); each class's predicted entrants should sum near its real
     total.
   - `left_data` rows (978 of 108,436 eligible, observed player-seasons,
     0.9%; 715 of them in the first eligible season) count as no entry,
     with a censored sensitivity analysis.
   - No causal claims: "does X matter" is held-out predictive gain plus an
     adjusted association. Local explanations use Shapley values.
5. **Evaluation bar, set in advance.** Out-of-time rolling origin by draft
   class. A rung passes when it beats a naive baseline (position, recruiting
   stars, conference tier, eligible-season index) on log loss, calibration
   and top-N precision (N = the class's real entrants). A finer rung waits
   for the one above it to pass.
6. **Frozen forecasts are their own immutable GitHub release** per forecast
   (e.g. `forecast-2027-after-season`, `forecast-2027-pre-draft`): predictions, a training-table snapshot and a
   manifest (git SHA, model specs, data cutoff, freeze time). Chosen over a
   bare git tag because `data-latest` is overwritten weekly, so code alone
   cannot reproduce a forecast.
7. **Priority becomes G1, G2, G3, G4** (was G1, G3, G4, G2): finish framing,
   then the forecast.
8. **Cards serve at least one of three purposes:** feed a modeling question,
   document a data limit one relies on, or answer a fan question on their
   own. This is the test for the card spring cleaning that follows.
9. **Tabled:** pick-level (sequential) prediction, never for 2027; at most
   a look back at past drafts once a pre-draft board source exists.

### Rung specs

Shared by all five: unit player-season; origin the end of season *s*,
horizon draft *s* + 1; information set the career through *s*, by feature
tier, per position group, plus combine for the pre-draft moment;
evaluation by rolling origin over the 2022–2026 test classes against the
bar in item 5. The base risk set is `draft_eligible` and
`outcome_observed_d` rows.

| Rung | Question (`questions.yml` tag) | Kind | Risk set | Outcome | Forecast as |
|------|--------------------------------|------|----------|---------|-------------|
| 1 | NFL entry forecast | unconditional | base | `outcome_nfl_entry_d` | direct |
| 2 | Drafted forecast | unconditional | base | `outcome_drafted_d` | direct |
| 2 | Undrafted entry forecast | unconditional | base | `outcome_signed_udfa_d` | direct; checked against the combined value |
| 2 | Undrafted if not drafted | conditional | base, `outcome_drafted_d` = 0 | `outcome_signed_udfa_d` | × (1 − P(drafted)) |
| 3 | Draft round | conditional | base, `outcome_drafted_d` = 1 | `outcome_draft_round_group_d` (r1 / r2_3 / r4_7) | × P(drafted) |

Rung 2 is attempted once rung 1 passes, rung 3 once the drafted model
passes. Each feature tier is evaluated only on origins inside its
training window (play-level: the 2025 and 2026 classes, once 2023–2024 are
backfilled).

Still open inside the information set: how to represent the career so far
(lagged and cumulative features, or a sequence model). That is a modeling
comparison, not a framing choice.

## Hypotheses / expectations

- A named exit for the framing phase stops exploration from pushing the
  forecast back indefinitely.
- R1 has the most positive cases (7,793 entrants among the eligible,
  observed rows) and is the rung most likely to clear the bar by spring
  2027.
- The `left_data` choice moves predicted probabilities by a fraction of a
  point; if the sensitivity version disagrees, that is a finding about who
  vanishes.
- Linemen will forecast worst and recruiting will carry most of their
  signal.

## Consequences

- G2 moves up; F17 becomes the next priority once the rungs are specified.
- Follow-on work: the card spring cleaning against item 8; idea cards for a
  declarations feasibility check (F28), the frozen-forecast release (in
  F17's criteria) and closing
  the combine link gap for undrafted invitees (F27); the 2023–2024
  play-stats backfill, about 1,700 CFBD calls per season against a
  5,000-call month (about 3,300 left on 2026-12-03), so it spans months; F21 (the question status board) gains the rungs.
- VISION section references in live docs are updated; older decisions keep
  their original section numbers.

## Outcome / what we learned

_Filled in later._
