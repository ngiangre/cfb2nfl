# F26 slice 5: six statistic tables (#194)

Plan for issue #194 (feature F26, criteria 1, 2, 3, 4, 5, 6, 9, 10). The
design rationale lives in [decision 0067](../decisions/0067-statistic-tables-on-source-identifiers.md);
this file is the work plan.

## What ships

Six `statistic_*` tables, all long (one row per statistic value), replacing
`play_stats`, `game_player_stats`, `game_team_stats`, `player_stats`,
`nfl_player_stats`, `nfl_snap_counts`, the coach-row team measures and the
`nfl_draft_picks` career block:

| Table | Key | Source | Notes |
|---|---|---|---|
| `statistic_player_play` (lazy) | `(play_identifier, athlete_id, statistic)` | `play_stats` | drops the copied play columns (they live on `fact_play`); `statistic` from `play_stat_types`; `statTypeId` kept until slice 7 |
| `statistic_player_game` (lazy) | `(league, game_identifier, athlete_id, statistic)` | `game_player_stats` + `nfl_snap_counts` | snap counts melted wide→long; `_pct` columns dropped (derivable); `_player_id` ids kept |
| `statistic_team_game` | `(game_identifier, organization_key, statistic)` | `game_team_stats` | team/season/week/homeAway/points/conference dropped (on `fact_game`/`fact_team_game`); compound strings like `thirdDownEff` "3-12" split into `third_down_conversions` + `third_down_attempts` |
| `statistic_player_season` | `(league, season, athlete_id, organization_key, statistic)` | `player_stats` + `nfl_player_stats` | CFBD category/statType → `statistic`; nflverse melted; team → `organization_key` via `dimension_organization` (unmatched rows keep the recorded name and an NA key) |
| `statistic_team_season` | `(organization_key, season, statistic)` | coach rows of `fact_membership_season` | `head_coach_wins/losses`, `simple_rating_system`, `sp_plus_*` move off the membership fact; seasons with more than one head coach deduped |
| `statistic_player_career` | `(gsis_id, statistic)` | career block of `nfl_draft_picks` | melted |

Points, Elo and postgame win probability stay on `fact_team_game` — they are
not moved. New parquet files publish on `data-latest` alongside the old ones;
the old tables become one-release DuckDB compatibility views (slice 10,
issue #199, removes them). `league` is `college_football_data` or
`national_football_league` where CFBD and nflverse rows share a grain.

## Identity decision

The tables carry **source identifiers, not `person_key`** (decision 0067,
amending ontology plan §4): the membership and game facts already keep
source ids (decisions 0060/0065), and the refresh splices (0045 per-game
`play_stats` replace, 0034 season splices, 0049 NFL splice) must not depend
on the track-mode identity build. Downstream joins resolve through
`dimension_identifier`.

## Work items

1. Plan + decision docs (this PR): plan file, decision 0067, baseline
   parity snapshot `parity/before-slice5.rds` from clean `main`.
2. `R/statistics.R` (decision 0056 layer entry): `build_statistic_player_play()`,
   `build_statistic_player_game()`, `build_statistic_team_game()`,
   `build_statistic_player_season()`, `build_statistic_team_season()`,
   `build_statistic_player_career()`. Ingest/clean unchanged; builders read
   the cleaned legacy tables.
3. `_targets.R`: six `*_file` `parquet_asset()` targets (lazy format for the
   play and player-game tables, decision 0053), reader targets, updated
   `dimension_identifier` inputs, `build_duckdb()` table list,
   `season_coverage` list, audit steps.
4. Splice/refresh (`R/refresh.R`, `data-raw/refresh-*.R`): the 0045
   per-game replace now splices `statistic_player_play`; season splices
   cover the season-keyed tables; the 0049 NFL splice covers
   `statistic_player_game` and `statistic_player_season`;
   `estimate_refresh_calls()` updated; refresh-nfl guard unchanged in
   intent (refuse to publish if a college parquet changed).
5. Contracts (`R/contracts.R`): `contract_statistic_*` per table (grain
   uniqueness, coverage vs `fact_game`/`fact_play`/`fact_membership_season`,
   value ranges, compound-split totals reconcile with the source string),
   wired into `contract_gate`; the six old `ok_*` targets retire.
6. `R/identity.R`: the new tables' id columns into `identifier_columns()`
   and the table lists.
7. Consumers: `_targets.R` derived targets (`player_season`, `player_game`,
   `tiers`, explorer builders, `nfl_*` reads), `R/features.R`, `R/link.R`,
   `R/conference_tiers.R`, `R/organizations.R`, `R/season_arc.R`,
   `R/stat_taxonomy.R`, `R/combine.R`, `R/dossier.R`, `R/outcomes.R`,
   `R/player_game.R`, `R/usage.R`, `R/play_involvement.R`, `R/explorer*.R`,
   `R/cards_*.R`, `R/mod_querychat.R`, `R/erd.R`, `R/examples.R`. Cards
   that query old DuckDB names keep working through the compat views; only
   pipeline code must move.
8. Ontology + dicts: `inst/dict/statistic_*.yml` (six new), the six old
   dicts marked compatibility views; `model.yml` tables/columns/fks
   (game identifiers → `fact_game`, athlete ids → `dimension_identifier`,
   organization keys → `dimension_organization`); `cfb.ttl` regenerated;
   `renames.csv`/`words.txt` extended.
9. Compat views (`R/duckdb.R`): `queries$` + `requires$` entries rebuilding
   the six legacy tables (and the coach measures on the `coaches` view) from
   the new tables, wide re-pivot where the source was wide, snap-count `_pct`
   recomputed.
10. Tests: `test-statistics.R` with `as_lazy()` variants for both lazy
    tables, compound-split round-trip, splice tests, EXCEPT-ALL round-trips
    against the legacy tables (the `test-game-compat.R` pattern); every
    touched consumer test updated.
11. Docs: `inst/data-model.md`, AGENTS.md table rows and gotchas, NEWS.md,
    `vignettes/data.qmd`, man pages with `\dontrun{}` examples on toy
    inputs (extend `R/examples.R` where the world lacks a shape).
12. Verification (offline, 0 CFBD calls): clean track-mode `tar_make()`;
    parity diff with every difference pre-declared (audit-row swaps, table
    renames, deduped coach rows, wide→long shape changes); `check()` +
    testthat green; `air format .`; touched cards re-rendered with current
    thumbnail sidecars. Publish (refresh + `pb_upload`) before merge.

## Risks

- **Wide→long melts** (`nfl_player_stats`, `nfl_snap_counts`) change row
  counts materially; downstream one-row-per-player consumers must pivot
  back or aggregate.
- **Coach-row dedupe** changes team-season measure semantics; coach-role
  rows on `fact_membership_season` stay untouched.
- **Per-game splice** now rewrites `statistic_player_play` rows for the
  pulled games.
- Large diff (~80 `_targets.R` references, ~20 R files) — one branch,
  sequential commits per work item, squash-merge after CI + parity.

## Acceptance (from the issue)

- [ ] Parity snapshot diff before/after; touched cards re-rendered with
      current thumbnail sidecars
- [ ] `CFB2NFL_CALL_LOG` build shows the expected CFBD call count
- [ ] dict, `data-model.md`, audit rows, contracts in `contract_gate`,
      tests with lazy inputs, runnable examples, AGENTS.md, NEWS
