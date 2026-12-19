# 0074 — The naive baseline and the pass rule (F17)

- **Status:** Accepted
- **Date:** 2026-12-16

## Context

Issue #230 (F17 criterion 2) needs the evaluation bar written down before any
rung model is fitted (decision 0058 item 5): rolling-origin folds over the
2022-2026 draft classes, a naive baseline fitted on the same folds, and the
rule a later rung model must meet to count as better. Decision 0058 lists the
baseline's features (position, recruiting stars with `unrated` a category,
conference tier, eligible-season index) but not whether the team itself is
among them, and not how the three metrics combine into a pass.

## Decision

**Folds.** One fold per draft class Y in 2022-2026. A risk-set row's next
draft is its `draft_year` on `outcomes` (season s → draft s+1), so the split
is on `draft_year` and no row straddles: fold Y's test rows are the observed
rows with `draft_year == Y`; its train rows are the observed rows with
`draft_year < Y` (labels settled before Y, the F26 timing rule).

**The naive baseline.** A logistic regression per fold and rung on the fan
heuristic: position group, recruiting stars with the recruiting status
(`rated`/`unrated`/`absent`) as a category, the season's conference tier, the
eligible-season index, **and the team as a plain categorical** (user decision
2026-12-16). Teams have long histories and produce at very different rates, so
the school name belongs in the "obvious facts" bar. The team stays a plain
categorical — no program-strength engineering, no pooling, no shrinkage; a
level the fold's training data never saw enters prediction with coefficient 0
(it is assigned to the reference level, whose dummies are all zero). Conference
tier stays beside the team even though the team nests it: the tier is the
reader-facing form of the same fact, and dropping it would make the baseline
harder to explain to the fan it exists for. Stars are 0 when no rating exists,
so the status factor carries the unrated distinction; missing tiers become
explicit `(unknown)` levels, never silently dropped rows. **Players with no
recorded position are out** (user decision 2026-12-16): the risk set drops
them, so no `(unknown)` position-group level exists and the forecast never
predicts a player whose position was never recorded.

**Rungs scored.** `drafted`, `national_football_league_entry`,
`signed_undrafted_free_agent` (binary), and the draft-round rung scored
one-vs-rest (`round_1`, `rounds_2_to_3`, `rounds_4_to_7`) so #234's ordinal
model reuses the same machinery.

**Metrics.** Per fold and rung: log loss; calibration as the logistic
recalibration of the reliability curve (intercept and slope of
`logit(truth) ~ logit(prob)`); top-N precision with N the class's real
entrants; and the predicted-entrant sum against the class's real total. Scores
are computed pooled and per position group.

**The pass rule** (set before any rung model is fitted, user decisions
2026-12-16: "strict", pooled primary). A rung model **passes** if, pooled
across position groups:

1. its mean fold log loss is strictly below the baseline's **and** it beats the
   baseline in at least 4 of the 5 folds;
2. its pooled calibration slope is in [0.8, 1.2];
3. its mean top-N precision is at or above the baseline's.

Per position-group scores are diagnostics on the card, not gates.

## Hypotheses / expectations

- The team level will be the baseline's strongest single feature; if it is
  not, the tier and stars already carried the school's signal.
- Fold-to-fold spread will be wide for the sparse rungs (the round strata),
  which is why the rule counts folds won, not just means.
- Unseen-team handling will matter little in the middle folds (most programs
  have produced an entrant by 2024) but will show in the 2022 fold.

## Consequences

- The baseline's scores become a published derived table
  (`naive_baseline_scores`, bundled into the DuckDB) that #231-#235's rung
  models compare against; the card plots it directly.
- A model that helps only one position group cannot pass; that is deliberate
  (the forecast is a fan-facing, all-positions claim first).
- The pass rule is frozen now; loosening it later needs a new decision record.
- The risk set is not the whole observed eligible population: position-less
  player-seasons (blank or `?` positions) are excluded, so #231-#236's rung
  models and their contracts inherit the same scope.

## Outcome / what we learned

_Filled in later._
