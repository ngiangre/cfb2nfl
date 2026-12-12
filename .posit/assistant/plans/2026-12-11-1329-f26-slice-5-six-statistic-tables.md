# F26 slice 5: six statistic tables (#194)

Replace `play_stats`, `game_player_stats`, `game_team_stats`, `player_stats`,
`nfl_player_stats`, `nfl_snap_counts`, the coach-row team measures and the
`nfl_draft_picks` career block with six `statistic_*` tables (ontology plan
§4, rows 146–151). Mirrors the slice-4 recipe (decision 0066).

## Design decisions (user-approved 2026-12-11)

1. **Source ids, not `person_key`.** The tables carry `(namespace,
   identifier_value)` pairs like the slice-3/4 facts (decisions 0060/0065),
   not resolved `person_key` — the plan's literal keys are amended. Reasons:
   refresh splices (0045 per-game `play_stats`, 0034 season splices, 0049
   NFL splice) must not depend on the track-mode identity build, and
   `person_key` shifts when `transfer_links` grows. Downstream joins go
   through `dimension_identifier`. Record as decision 0067 (amends the
   ontology plan §4).
2. **Compound-string split names.** `thirdDownEff` "3-12" becomes
   `third_down_conversions` and `third_down_attempts` (same pattern for any
   other compound measure found in `game_team_stats`).
3. **League column where the grain is ambiguous.** `statistic_player_game`
   and `statistic_player_season` mix CFBD and nflverse rows; game/organization
   ids alone do not disambiguate the vocabulary, so they carry a `league`
   column (`college_football_data` / `national_football_league`), matching
   `dimension_season`'s key style.

## Table shapes (all long: one row per statistic value)

| Table | Key | Source | Notes |
|---|---|---|---|
| `statistic_player_play` (lazy) | `(play_identifier, athlete_id, statistic)` | `play_stats` | drops the 14 copied play columns (they live on `fact_play`); `statistic` from `play_stat_types`; `statTypeId` kept until slice 7 |
| `statistic_player_game` (lazy) | `(league, game_identifier, athlete_id, statistic)` | `game_player_stats` + `nfl_snap_counts` | snap counts melted wide→long; `_pct` columns dropped (derivable); `_player_id` ids stay |
| `statistic_team_game` | `(game_identifier, organization_key, statistic)` | `game_team_stats` | team/season/week/homeAway/points/conference dropped (on `fact_game`/`fact_team_game`); compound strings split |
| `statistic_player_season` | `(league, season, athlete_id, organization_key, statistic)` | `player_stats` + `nfl_player_stats` | CFBD category/statType → `statistic`; nflverse melted; team → `organization_key` via `dimension_organization` (unmatched kept with NA key + recorded name) |
| `statistic_team_season` | `(organization_key, season, statistic)` | coach rows of `fact_membership_season` | `head_coach_wins/losses`, `simple_rating_system`, `sp_plus_*` move off the membership fact; rows with >1 head coach deduped |
| `statistic_player_career` | `(gsis_id, statistic)` | career block of `nfl_draft_picks` | melted |

Points/Elo/win probability stay on `fact_team_game` (not moved). New parquet
files publish on `data-latest` alongside the old ones; the old tables become
one-release DuckDB compatibility views (slice 10 / #199 removes them).

## Work items

1. **Plan + decision docs (first PR):** `plans/f26-slice5-statistics.md`
   (this plan distilled), decision 0067, baseline parity snapshot
   `before-slice5.rds` on clean main.
2. **Builder file `R/statistics.R`** (decision 0056 layer entry):
   `build_statistic_player_play()`, `build_statistic_player_game()`,
   `build_statistic_team_game()`, `build_statistic_player_season()`,
   `build_statistic_team_season()`, `build_statistic_player_career()`.
   Ingest/clean unchanged; builders read the cleaned legacy tables.
3. **`_targets.R`:** six `*_file` parquet_asset targets (lazy format for the
   two `_play`/`_game` tables per decision 0053), reader targets, updated
   `dimension_identifier` inputs, `build_duckdb` table list, `season_coverage`
   list, audit steps (raw → build_statistic_* with new source names).
4. **Splice/refresh (`R/refresh.R`, `data-raw/refresh-*.R`):** keep the
   0045 per-game replace (splice `statistic_player_play` by the pulled
   games), the 0034 season splices (player/team-season tables; play/game
   tables splice by season), the 0049 NFL splice (`statistic_player_game` +
   `statistic_player_season`); update `estimate_refresh_calls()` and the
   refresh-nfl guard (refuse to publish if a college parquet changed).
5. **Contracts (`R/contracts.R`):** `contract_statistic_*` per table
   (grain uniqueness, coverage vs `fact_game`/`fact_play`/`fact_membership_season`,
   value ranges, compound-split totals reconcile with the source string
   count), wired into `contract_gate`; retire the six old `ok_*` targets.
6. **Identity (`R/identity.R`):** add the new tables' id columns to
   `identifier_columns()` and the table lists; extend `reused_ids()` inputs
   if needed.
7. **Consumers:** migrate `_targets.R` derived targets (`player_season`,
   `player_game`, `tiers`, explorer builders, `nfl_*` reads), `R/features.R`,
   `R/link.R`, `R/conference_tiers.R`, `R/organizations.R`, `R/season_arc.R`,
   `R/stat_taxonomy.R`, `R/combine.R`, `R/dossier.R`, `R/outcomes.R`,
   `R/player_game.R`, `R/usage.R`, `R/play_involvement.R`, `R/explorer*.R`,
   `R/cards_*.R`, `R/mod_querychat.R`, `R/erd.R`, `R/examples.R`. Cards that
   query old names keep working via the compat views; only code in `R/`
   must move.
8. **Ontology + dicts:** `inst/dict/statistic_*.yml` (six new), mark the six
   old dicts compatibility views; `model.yml` tables/columns/fks (game
   identifiers → `fact_game`, athlete ids → `dimension_identifier`,
   organization keys → `dimension_organization`); regenerate `cfb.ttl`;
   extend `renames.csv`/`words.txt`.
9. **Compat views (`R/duckdb.R`):** `queries$` + `requires$` entries
   rebuilding `play_stats`, `game_player_stats`, `game_team_stats`,
   `player_stats`, `nfl_player_stats`, `nfl_snap_counts`, and the coach
   measures back onto the `coaches` view, from the new tables (wide re-pivot
   where the source was wide; NFL snap-count `_pct` recomputed).
10. **Tests:** one `test-statistics.R` with `as_lazy()` variants for both
    lazy tables; compound-string split round-trip; splice tests
    (`test-` per refreshed path); `test-game-compat`-style EXCEPT ALL
    round-trips against the legacy tables; update every touched test file
    from the consumer list.
11. **Docs:** `inst/data-model.md` rows + star-schema table + join notes;
    AGENTS.md table rows/gotchas (stat tables long, source ids, `league`);
    NEWS.md entry; `vignettes/data.qmd` if it names tables; man pages with
    `\dontrun{}` examples on toy inputs from `R/examples.R` (extend the
    world for nfl_snap_counts/nfl_player_stats shapes if missing).
12. **Verification (offline, 0 CFBD calls):** track-mode `tar_make()` clean;
    `parity-snapshot.R --diff before after` with every difference
    pre-declared (audit-row swaps, table renames, deduped coach rows);
    `devtools::check()` + testthat green; `air format .`; card thumbnails of
    touched cards re-rendered with current sidecars; `CFB2NFL_CALL_LOG`
    count unchanged (0 calls). Publish (refresh + `pb_upload`) happens
    before merge so track-mode CI/site builds find the new files.

## Risks

- **Wide→long melt of `nfl_player_stats`/`nfl_snap_counts`** changes row
  counts materially; parity diffs must pre-declare only shape-driven
  changes, and every downstream consumer that assumed one-row-per-player
  must pivot back or aggregate.
- **Deduping coach rows** (two head coaches in a season) changes
  `statistic_team_season` semantics; keep the coach-role rows on
  `fact_membership_season` untouched.
- **Splice complexity:** the per-game replace now spans two tables
  (`fact_play` stays as is; only `statistic_player_play` rows change).
- Large diff (~80 `_targets.R` references, ~20 R files) — implement as one
  branch, sequential commits per work item, squash-merge after CI + parity.

## Process

Follow the slice-4 pattern: PR 1 = plan + decision + baseline snapshot;
PR 2 = implementation with the task checklist from the issue ticked as work
completes, `sync_feature_tasks()` updated, feature-reviewer/task-reviewer run
before merge.
