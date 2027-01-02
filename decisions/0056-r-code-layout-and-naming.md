# 0056 — `R/` code layout: one layer per file, stage-verb names, one `@family` per layer

- **Status:** Accepted
- **Date:** 2026-11-29
- **Amended by:** 0086 (the app modules layer is gone; `paths.R` joins the
  shared helpers)

## Context

`R/` held about 447 top-level functions in 56 files, and it was hard to see
how they were organised (issue #165, feature F15). A static scan of who
calls each function found 211 used only by the pipeline (`_targets.R`,
`data-raw/`), 159 only by cards, the app or CI, a few dozen by both, and
some by nothing. Several files mixed layers: the release-stamp helpers lived
in `card.R`, the season-cutoff helpers and an unused card builder in
`duckdb.R`, the position-group logic in `teams.R`, contracts in
`position.R` and `conference_tiers.R`.

Two layouts were considered and rejected:

- **A "pipeline-only" name prefix.** A prefix that says who calls a
  function goes stale: once a card uses `career_summary()` it is no longer
  pipeline-only and must be renamed everywhere.
- **One pipeline script.** It would hold about 211 functions.

## Decision

**A file belongs to exactly one layer**, and a function's layer is what it
does, not who calls it. An on-the-fly builder that only a card calls today
(decision 0041) still lives in its pipeline stage's file, so promoting it
to a target moves no code.

| Layer (`@family`) | Files |
|---|---|
| refresh mode | `refresh.R` |
| ingest stage | `ingest.R` |
| clean stage | `clean.R`, `conference_tiers.R`, `stat_taxonomy.R` |
| link stage | `link.R`, `combine.R`, `identity.R`, `organizations.R`, `memberships.R`, `game_facts.R`, `sources.R` |
| features stage | `features.R`, `teams.R`, `position_path.R`, `usage.R`, `player_game.R`, `play_involvement.R`, `absence.R`, `season_arc.R`, `game_production.R`, `combine_funnel.R` |
| outcomes stage | `outcomes.R`, `career_end.R`, `competing_outcomes.R` |
| model stage | `model.R`, `candidates.R`, `leaderboard.R`, `rates.R` |
| contracts | `contracts.R` |
| audit | `audit.R` |
| data assets | `duckdb.R`, `lazy.R` |
| explorer assets | `explorer.R`, `explorer_*.R`, `semantic_map.R` |
| card helpers | `card.R`, `card_style.R`, `cards_*.R`, `draft_cards.R`, `endings_cards.R` |
| shared helpers | `seasons.R`, `release.R`, `position.R`, `format.R`, `viz.R`, `examples.R` (toy inputs for man-page examples), `paths.R` (`app_sys()`) |
| developer tools | `feature_tasks.R`, `verify_wikipedia_ratings.R` |

`globals.R` (the `globalVariables()` call) has no layer.

- **Names keep their stage verb**: `ingest_`, `clean_`, `link_`, `build_`
  (and `add_` for columns added to an existing table), `contract_`,
  `audit_`, `splice_`/`refresh_` (refresh mode), `fit_` (model),
  `build_explorer_`/`write_explorer_`, `write_`. Card helpers and shared
  helpers are named for what they return. A helper private to one file may
  keep a plain name; a name that hides its stage, or reads as another
  stage's, is renamed.
- **One `@family` per layer**, named as in the table. roxygen writes it to
  each Rd as `\concept{}`, and the Reference page groups its table by it in
  data-flow order. The package is never installed (decision 0042), so
  `load_all()` exposes every function whatever its export status; the
  only thing `@keywords internal` changes is that altdoc renders no page
  for it, so the Reference page leaves it out.
- **Dead functions are deleted**, with their tests and Rd files: a function
  that nothing calls from `R/`, `_targets.R`, `data-raw/`, `vignettes/`,
  `.github/`, the app or the tests (other than its own test). Kept on
  purpose although no code calls them: documented interactive entry points
  (`new_card()`, `player_dossier()`, `verify_wikipedia_ratings()`,
  `build_player_season_stats()`), the contracts decision 0041 keeps for
  on-the-fly builders, and the parked querychat module (its call sites are
  commented out in `app_ui.R`/`app_server.R`).

### Applied in Batch 0 (issue #165)

Moved: `refresh_enabled()`, `parquet_asset()`, `play_stats_enabled()`,
`play_stats_games_to_pull()` from `ingest.R` to `refresh.R`; the refresh
selector and splices (`refresh_*()`, `nfl_refresh_*()`, `splice_*()`,
`parse_season_token()`, `nfl_play_row_counts()`,
`estimate_refresh_calls()`) from `seasons.R` to `refresh.R`, leaving the
calendar (`current_season()`, `draft_season()`, plus
`last_complete_cfb_season()`/`last_complete_nfl_draft()` from `duckdb.R`)
in `seasons.R`; the release stamp (`record_release_date()`,
`write_release_stamp()`, `data_release_date()`) from `card.R` to
`release.R`; `build_player_season_stats()` from `duckdb.R` to
`features.R`; `position_group()`, `position_group_levels()`,
`add_position_group()` and `combine_position_group()` to `position.R`;
`build_position_path()` and its universe counts to `position_path.R`;
`contract_position_mapping()`, `contract_position_path()` and
`contract_conference_tiers()` to `contracts.R`; `explorer_player_url()`
from `competing_outcomes.R` to `explorer.R`.

Renamed (old → new): `career_summary` → `build_career_summary`,
`exit_cohort` → `build_exit_cohort`, `player_trajectory` →
`build_player_trajectory`, `play_mention_directory` →
`build_play_mention_directory`, `play_text_players` →
`build_play_text_players`, `position_universe_counts` →
`build_position_universe_counts`, `dedupe_recruiting` →
`clean_recruiting_duplicates`, `school_key` → `link_school_key`,
`flatten_plays`/`flatten_game_team_stats`/`flatten_game_player_stats` →
`ingest_flatten_*`, `assemble_play_stats` → `splice_play_stats` (it
replaces pulled games' rows in the published parquet, like
`splice_seasons()`). Table and target names (`career_summary`, ...) are
unchanged.

Deleted (unused): `combine_measures_long`, `combine_funnel_positions`,
`nfl_rookie_routes`, `game_drive_averages`, `position_stay_by_group`,
`add_roster_weight`, `contract_roster_weight`, `ingest_games`,
`ingest_game_team_stats`, `ingest_game_player_stats` (replaced by the
`_chunk` ingests the pipeline branches over), `weeks_for_year`,
`cfbd_season_weeks`, `link_team_meta`, `viz_theme`.

## Hypotheses / expectations

- A reader can tell a function's role from its file and its name, and find
  its neighbours from the Reference page's group or its Rd's "Other ..."
  list.
- The layout survives a card adopting a pipeline function, or a function
  being promoted to a target, without renames.
- The refactor is behaviour-preserving: the tests and contracts pass with
  only the renames applied to them, and the two re-rendered card
  thumbnails are byte-identical.

## Consequences

- Each later documentation batch (issue #165) tags the functions it
  documents; 56 functions with no roxygen block yet have no family.
- New files must be added to the table above and to the AGENTS.md layer
  list.
- Families on large layers (contracts, card helpers) make long "Other ..."
  lists on each man page; the Reference page grouping is the main way in.

## Outcome / what we learned

_Filled in later._
