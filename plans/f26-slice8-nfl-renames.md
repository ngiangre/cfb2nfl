# F26 slice 8: spelled-out names for the NFL play-level tables

Issue #197. Plan distilled from `plans/ontology-data-model.md` §7 and the
slice 5-7 workflow; implemented 2026-12-12.

## Decision (decision 0070)

`nfl_pbp` → `national_football_league_play_by_play`,
`nfl_participation` → `national_football_league_participation`: published
tables and parquet files; columns unchanged. The F23 source keys stay on
the internal targets and functions; `nfl_play_published_names()` (R/refresh.R)
is the single source-key → published-name mapping, used by the parquet
paths in `_targets.R`, `nfl_play_row_counts()`, and `data-raw/refresh-nfl.R`.
Old names ship as DuckDB compatibility views for one release (`renames.csv`
marker rows).

## Changes

- `_targets.R`: `nfl_pbp_file`/`nfl_participation_file` paths and splice
  paths; `duckdb_file` list keyed by the new names (targets keep their
  internal names).
- `R/refresh.R`: `nfl_play_published_names()`; `nfl_play_row_counts()`
  reports the new table names.
- `data-raw/refresh-nfl.R`: paths through the same mapping (0 CFBD calls:
  the published new-name files start the splice).
- Dicts renamed with `dataset:` fields; `make-nfl-dicts.R` updated;
  prose mentions in `nfl_snap_counts.yml`, `statistic_player_game.yml`,
  `dimension_identifier.yml`.
- `model.yml` table entries renamed; `cfb.ttl` regenerated;
  `renames.csv` marker rows.
- `inst/data-model.md` rows/ERD/prose; `test-data-model-doc.R` exclusions.
- Tests: `test-dict.R` file map, `test-seasons.R` table names, a new
  `test-duckdb.R` case asserting the compatibility views read the old
  names unchanged.
- AGENTS.md, NEWS, decision 0070.
- Publish-before-merge: the renamed parquet files uploaded to `data-latest`
  (copies of the published tables, 0 CFBD calls) so the next weekly splice
  finds them.

## Checklist (issue #197)

- [x] Parity snapshot before/after — 0 changed, 0 added (`parity/after-slice8.rds`
      vs `after-slice7b.rds`)
- [x] `CFB2NFL_CALL_LOG`: 0 CFBD calls (track mode; `refresh-nfl.R 2026`
      dry run also 0, "Non-NFL parquet unchanged")
- [x] dict, `data-model.md`, audit rows unchanged (names internal),
      contracts in `contract_gate`, tests, runnable examples, AGENTS.md,
      NEWS
