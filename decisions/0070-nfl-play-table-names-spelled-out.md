# 0070 — The NFL play-level tables get spelled-out names

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

F26 slice 8 (issue #197). Every published table carries a spelled-out name
except the two F23 play-level tables: `nfl_pbp` and `nfl_participation`.
`nfl_snap_counts` keeps its name — it is PFR data (snap counts is already
spelled out), and `nfl_rosters_weekly` was already retired into
`fact_membership_week` in slice 3b.

## Decision

Rename the two published tables and their parquet files:

- `nfl_pbp` → `national_football_league_play_by_play`
- `nfl_participation` → `national_football_league_participation`

Columns are unchanged (F23's column groups stay). The F23 source keys,
target names and function names (`ingest_nfl_pbp`, `clean_nfl_pbp`,
`splice_nfl_play(source = "nfl_pbp")`, the `raw_nfl_pbp` target) keep the
source's short names — they are internal, and renaming them would churn
every F23 consumer for no reader benefit. `nfl_play_published_names()`
(R/refresh.R) is the one mapping from source key to published name; the
parquet paths in `_targets.R`, `nfl_play_row_counts()` and
`data-raw/refresh-nfl.R` all take the published name through it. The old
names ship as DuckDB compatibility views for one release (`renames.csv`
marker rows, slice 8); slice 10 removes them.

Publishing: the renamed parquet files are copies of the published tables (0
CFBD calls), uploaded to `data-latest` before merge so the next weekly
splice — which requires the published file to exist — succeeds.

Alternatives not picked: renaming the R functions and targets too (churn
across F23 for no reader benefit), and keeping the old parquet file names
(a published table and its file with different names is the confusion the
slice exists to remove).

## Hypotheses / expectations

- Parity: 0 changed facts; the two published tables keep their rows.
- The weekly splice writes the new file names at 0 CFBD calls, starting
  from the published files.

## Consequences

- Slice 10 deletes the two compatibility views.
- `nfl_play_row_counts()` reports the new table names; the CI workflows
  print them and read no file name directly.

## Outcome / what we learned

Parity diff (2026-12-12): 0 facts changed against the post-slice-7 state —
the renames touch published names only. The `refresh-nfl.R 2026` dry run
wrote the new names at 0 CFBD calls ("Non-NFL parquet unchanged").

The dry run exposed a slice 5 bug: `build_statistic_player_game()`'s empty
fallback for the compound statistics fired on `NULL`, but
`dplyr::bind_rows(list())` returns a 0-row, 0-col tibble, so a season with
no compound statistics produced a column-less frame and the splice failed
with "`gameId` not found". Fixed in the builder with a row-count guard and
a regression test (`refresh_nfl_statistic_player_game` splicing a toy
season).
