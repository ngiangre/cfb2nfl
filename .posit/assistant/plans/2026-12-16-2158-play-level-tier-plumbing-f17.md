# Plan — issue #230: rolling-origin evaluation, the naive baseline and the pass rule (F17)

Branch: `feat/forecast-baseline` off current `main` (`72c9857`).

## Design (settled with the user)

**Folds.** One fold per draft class 2022–2026. A row's "next draft" is
`draft_year` on `outcomes` (season `s` → draft `s+1`), so:

- **Test rows** for class Y: risk-set rows with `draft_year == Y` and
  `outcome_observed_next_draft == TRUE`.
- **Train rows** for class Y: rows with `draft_year < Y` and observed labels
  (F26 timing rule 3 — labels settled before Y). A team-season never straddles:
  the split is on `draft_year`, and each row belongs to exactly one class.

**Naive baseline** (logistic regression, one per fold × rung):
`position_group` + `hs_stars` with `recruiting_status` (`rated`/`unrated`/
`absent`) as a category + `tier` + `eligible_season_index` + **`team` as a
plain categorical** (user decision 2026-12-16; tier stays beside it, and the
decision record notes tier is nested in team). No pooling of small teams, no
program-strength engineering — a fan's plain categorical. Factor levels unseen
in a fold's training data are collapsed to an `(other)` level at predict time
(coefficient 0), recorded in the decision record.

**Rungs** (labels from `outcomes`, joined on `(playerId, season)`):
`outcome_drafted_next_draft`, `outcome_national_football_league_entry_next_draft`,
`outcome_signed_undrafted_free_agent_next_draft` (binary) and
`outcome_draft_round_group_next_draft` scored one-vs-rest (`round_1`,
`round_2_3`, `round_4_7`) so the machinery also serves #234.

**Metrics per fold × rung** (and pooled across folds): log loss,
calibration (reliability-curve bins + logistic recalibration intercept/slope),
top-N precision with N = the class's real entrants, and predicted-entrant sum
vs the class's real total. Also computed per position group for the card.

**Pass rule (decision 0074, user-set 2026-12-16):** a rung model **passes**
if, pooled across position groups —
1. mean fold log loss strictly below the baseline's, AND better in ≥ 4 of 5
   folds;
2. calibration slope in [0.8, 1.2] (pooled);
3. mean top-N precision at or above the baseline's.

Per position-group scores are card diagnostics, not gates.

## Steps

1. **Read `R/duckdb.R` / `_targets.R`** to confirm whether `model_table` is
   bundled in `cfb2nfl.duckdb` (the toy `example_duckdb()` lacks it). The card
   must be able to refit the baseline from published data, so if `model_table`
   (or the feature columns it needs) is not bundled, add it to the bundle +
   `inst/data-model.md` (+ dict entry if missing) in this PR.
2. **Decision record `decisions/0074-naive-baseline-and-pass-rule.md`** from
   `TEMPLATE.md`: fold definition, the baseline's feature list including team
   (user decision, nested-in-team note), unseen-level handling, the pass rule
   above. Status Accepted, dated 2026-12-16.
3. **`R/model.R`** (model stage, `@family model stage`), all with runnable
   `\dontrun{}` examples ≤100 chars:
   - `build_forecast_folds(outcomes, classes = 2022:2026)` → fold table
     (`draft_class`, row keys) and the train/test membership per fold.
   - `fit_naive_baseline(train, formula-ish rung spec)` → fitted glm with the
     stored train factor levels.
   - `predict_naive_baseline(fit, test)` → probabilities with `(other)`
     fallback for unseen levels.
   - `score_forecast(prob, truth)` → log loss; `calibration_fit(prob, truth)`
     → intercept/slope; `top_n_precision(prob, truth, n)`.
   - `build_naive_baseline_scores(risk_set, outcomes)` → one row per
     fold × rung × (pooled / position group): all metrics + predicted-vs-real
     entrant counts.
4. **Tests** (`tests/testthat/test-model.R` + a new `test-forecast-scores.R`
   if cleaner): hand-built synthetic tibbles for fold timing (a class-2026
   fold's train set excludes `draft_year >= 2026` rows; a team-season never
   appears in both sides), unseen-team-level handling, metric values on toy
   vectors, and `example_target()` runs for the toy world (toy risk set has
   classes 2025–2026 only — code must tolerate folds with few/empty rows).
5. **Targets:** `forecast_folds` and `naive_baseline_scores` after `ok_risk_set`
   in `_targets.R`; a `contract_forecast_scores()` (every expected fold × rung
   present for the real data window, probabilities in [0,1], entrant sums
   recorded) wired as `ok_scores` into the `contract_gate` list.
6. **Card** `vignettes/card-naive-baseline.qmd` via `new_card()` — question
   like "What do the obvious facts already forecast?" Front matter:
   `Question: NFL entry forecast` (and drafted where shown), categories from
   `tags.yml`/`questions.yml`, `terms:` from `terms.yml` (`draft-class`,
   `eligible-season`, `known-outcome` as needed). Figures: baseline log loss by
   fold per rung, and the per position-group breakdown; computed numbers only,
   `theme_card()`/`card_caption()`, one colour per meaning. Render locally,
   commit thumbnail + sidecar, run `check_card_style()` and the
   `vignette-reviewer` agent before the PR.
7. **Housekeeping:** NEWS.md entry naming F17 and linking the decision record
   URL; `air format .`; roxygen; `devtools::test()`; open PR, let CI pass,
   squash-merge with `gh` R package, tick #230's applicable boxes and comment.

## Not in scope
- Rung models themselves (#231–#234), the linemen fit-time filter (#231),
  the 2023 play-stats backfill (#95), explorer integration (#236).
