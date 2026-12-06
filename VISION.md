# cfb2nfl — Project Vision

Revised 2026-12-05 (decision 0058). Sections were renumbered then;
decisions before 0058 cite the earlier layout, which is in the git history.

## 1. Purpose

cfb2nfl is **a fan's reference for how college football careers turn into
NFL careers**: a place to record what we understand about those careers,
visualize it, and model it.

Its big initiative is a **forecast**: from what is known during a player's
career, predict who enters the NFL, and how (drafted or as an undrafted free
agent, and in which round). A forecast is only as good as the questions and
methods behind it, and both depend on knowing the data. So the project
works in that order: understand the data, frame the questions precisely,
then model.

We want both an **explanatory** answer (which factors carry information,
with uncertainty) and a **predictive** answer (honest out-of-time
forecasts), side by side (§5).

## 2. Who it is for

- **Now:** the project owner, who is new to the domain and uses the site as
  a lab notebook: every card records something learned about the data on
  the way to the forecast. The collaborator brings questions and domain
  ideas, not code.
- **Growing toward:** the invested fan ([personas](product/personas.md),
  P1), who can follow where the project is going, check back as it
  develops, and find answers worth keeping an eye on. Writing for P1 now
  serves the owner too: a card a fan can read is a card the owner can
  reread in six months.
- **Also:** the coder and researcher (P2), who wants the code, the database
  and the study design.

## 3. Phases and milestones

The project runs in phases, each ending on a deliverable we can check.
Exploration never ends; it keeps feeding the next phase, and existing cards
get revised or retired as understanding improves (§4).

1. **Understand the data and frame the questions** (current phase). Done so
   far: the outcome and NFL-entry definitions (decisions 0032, 0050), the
   eligibility clock, which positions get stat lines and when, and how
   defensive players are attributed to plays. **The phase ends when the
   modeling questions in §4 are fully specified** in
   [`inst/cards/questions.yml`](inst/cards/questions.yml) and decision
   0058, each with the cards that justify it. Then the forecast (feature
   F17) becomes the priority.
2. **Forecast the 2027 NFL draft.** Before the 2027 draft (late April
   2027), publish a **frozen forecast** for every draft-eligible player
   after the 2026 season; after the draft, score it against what happened
   in a card.
3. **Next milestones** are set as each one lands (later drafts, finer rungs
   of the ladder, NFL careers after entry).

## 4. The questions

Two kinds of question live on the site, and a card serves at least one of
three purposes: it **feeds a modeling question**, it **documents a data
limit** a modeling question relies on, or it **answers a fan question** on
its own.

- **Fan questions** (G1, G3): what about a player's time in football matters
  for becoming a pro; does the head coach matter; what do players who reach
  the NFL go on to do, and how long do they last (G4). Answering one does not
  need a model.
- **Modeling questions**: the forecast ladder, each rung finer than the
  one before:
  1. **NFL entry:** after a season, will this player enter the NFL in the
     next draft? The first priority.
  2. **Drafted, undrafted:** after a season, will this player be drafted?
     Will they enter as an undrafted free agent? Will their college career
     end this season? And, for a player whose career ended undrafted, how
     likely are they to sign?
  3. **Round:** for a player who is likely to be drafted, what round?

  Four of these are **unconditional**: they train on, and predict for,
  every eligible player (entry, drafted, undrafted, career ends). Two are
  **conditional**: they train only on the players with a past outcome
  (signs given the career ended undrafted, round given drafted). The
  outcome picks the training rows, never an input. To forecast, a
  conditional model is combined with unconditional ones: P(undrafted) =
  (P(career ends) − P(drafted)) × P(signs | ended undrafted), since every
  drafted player's career ends; and P(round) = P(drafted) × P(round |
  drafted). The overlaps are a **coherence check**: the direct and the
  combined P(undrafted) should agree, P(career ends) should not fall below
  P(drafted), and P(entry) should be near P(drafted) + P(undrafted).

  **A career ending is inferred, not recorded** (decision 0059): it is a
  season with no NFL outcome and no later college roster row. A stat line
  is not needed to keep playing; a roster row is. The label is noisy where
  rosters are: a transfer to an uncovered program or a missing roster
  season looks like an ending.

A modeling question is fully specified when six parts are written down
(decision 0058): **unit** (player-season), **origin and horizon** (end of
season *s*, the draft after it), **risk set** (draft-eligible roster
players), **outcome** (an `outcome_*` column of `outcomes`), **information
set** (what is known at the end of season *s*, by feature tier) and
**evaluation** (folds, metrics and the bar it must clear).

The head coach is not a headline question of its own: it is one input the
forecast tests (does it improve held-out prediction; what is its adjusted
association).

## 5. Guiding philosophy

Framed by Breiman (2001), *Statistical Modeling: The Two Cultures*. We use
**both** cultures side by side:

- **Data models** for explanation (e.g. Bayesian hierarchical / mixed models
  with partial pooling by team and position).
- **Algorithmic models** for prediction (tree ensembles and the like,
  interpreted with variable importance and Shapley values for local
  explanations), fit, resampled and evaluated with `tidymodels`.

**No causal claims.** "Does X matter?" means two things, reported together:
does adding X improve held-out forecasts for a position, and what is X's
association after adjusting for production. It never means "changing X
would change the outcome". The order is deliberate: describe first, make
many simple (and admittedly weak) associations, then frame, engineer
features, fit competing models and evaluate them against a bar set in
advance.

## 6. Framing rules for the forecast

Ratified in decision 0058; each modeling question inherits them.

- **A per-season hazard.** A hazard is the chance an event happens in a
  given period to someone it has not happened to yet. Here: the chance a
  player still in college enters the NFL in the draft right after this
  season. Each eligible season is a fresh chance; a player who returns
  carries into the next season's row. "Eventually" is a later extension
  once the core works.
- **The whole career so far.** The information set is every season through
  *s*, not just the last one: lagged and cumulative features, or a
  time-series view of the career.
- **Declaring is part of the prediction.** No source lists early
  declarations, so the risk set is every draft-eligible roster player, and
  the model predicts leaving and being picked together.
- **Per position, on that season's roster position.** Positions are not
  compared on performance; a team picks a position for its own needs. Each
  position group gets its own model; probabilities are still on one scale,
  so players can be set side by side. Linemen get roster, recruiting and
  team features only (they have no stat lines).
- **Missing stats are not missing at random.** Each feature tier (roster,
  recruiting and team for every position and year; season stats; play-level
  stats; combine) declares its own **training window**: defensive season
  stats start in 2016, play-level stats in the backfilled seasons only.
- **Two forecast moments.** An **after-season** forecast uses in-career
  tiers only. A **pre-draft** forecast adds the combine tier: whether the
  player was invited (no record is a category, not missing) and their
  measurables. Both are frozen and scored; comparing them shows what the
  combine adds.
- **Teammates are correlated.** A throw needs a catch: resampling keeps a
  team-season together (or the model carries a team effect), and each
  class's predicted entrants should sum near its real total.
- **Vanished players count as no entry.** A player absent the next season
  without entering the NFL or exhausting eligibility (`left_data`, under 1%
  of eligible rows) is a 0, with a censored version as a sensitivity check.

## 7. Evaluation and frozen forecasts

- **Out-of-time only.** A model predicting a draft class sees only data
  through the season before it. Test classes are scored one rolling origin
  at a time (2022–2026 for the first rung; a feature tier only on origins
  inside its training window).
- **A bar set in advance.** A rung passes when it beats a naive baseline
  (position, recruiting stars, conference tier, eligible-season index) on
  held-out log loss, calibration, and precision among each class's top-N
  predictions (N = that class's real number of entrants). A finer rung is
  only attempted once the one above it passes.
- **Frozen forecasts are immutable releases.** Each published forecast is
  its own GitHub release on its own tag (e.g. `forecast-2027-after-season`), never
  overwritten, carrying the predictions, a snapshot of the training table
  (`data-latest` changes weekly) and a manifest (git SHA, model specs, data
  cutoff, freeze time). The scoring card reads that release, not the live
  data.
- **Kept off the input path:** NFL data is an outcome, never a feature
  (decision 0014). Combine data enters only the pre-draft forecast, never
  the after-season one (decision 0043).

## 8. Data

CFBD (college rosters, stats, games, plays, recruiting, coaches, teams,
draft picks) and nflverse (draft bridge, rosters, stats, play-by-play,
combine), 2010–2026. The table list, grains, join keys and gotchas are in
[AGENTS.md](AGENTS.md) and [`inst/data-model.md`](inst/data-model.md). The
limits that shape the questions:

- **Rosters are complete; stat lines are not.** Stat lines miss linemen,
  every defender before 2016, and seasons without a stat (decision 0050).
- **Player-level play stats** exist for the current season (pulled weekly)
  and backfilled seasons (2025 so far; 2024 and 2023 next). With 2023–2025
  backfilled, the tier trains on three draft classes (2024–2026) and the
  2027 forecast uses 2026 play stats: a thin but usable tier. A senior's
  earlier seasons may predate it, so its career-so-far features are partial.
- **The combine link depends on the outcome.** Drafted invitees link to a
  player by draft slot (0.5% unmatched); undrafted invitees only by name
  and school (26% unmatched, decision 0043). Until that gap closes, an
  unmatched undrafted invitee looks "not invited", which flatters the
  invite feature.
- **No declaration list** and **no consensus big board**: early entry is
  predicted, not observed, and pick-level prediction waits for a source.
- **Recent classes are right-censored** for NFL careers.

## 9. Later, stretch and tabled

- **Pick-level prediction** (sequential, as the draft happens): tabled; at
  most a look back at past drafts, never for 2027.
- **Declarations data:** a feasibility check of public early-entrant lists.
- **Entry "eventually"**, not just in the next cycle.
- **NFL careers after entry** as forecast targets (G4).
- Assistant coaches (feasibility card first), alternative "pro"
  definitions, injuries as a covariate.

## 10. How the project is run

The goals, personas and features are in [`product/`](product/README.md);
ratified choices in [`decisions/`](decisions/README.md); multi-session work
in `plans/`; the pipeline, data, site, testing and git conventions in
[AGENTS.md](AGENTS.md).

## 11. Open questions

- Whether a reliable early-declaration source exists, and how far back.
- How to represent the career so far: lagged and cumulative features, or a
  sequence model.
- How to close the combine link gap for undrafted invitees.
