# 0071 — Semantic-layer views replace the derived base tables; the compatibility views are gone

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

F26 slice 10 (issue #199), the closing slice of the ontology-aligned data
model (decision 0060). Slices 1-9 replaced the raw tables with dimensions,
facts and statistic tables, but kept three kinds of legacy present in the
DuckDB bundle: the derived base tables `career_summary`, `team_season`,
`team_draft` and `player_game` (duplicating what the base tables could
answer); the compatibility views that re-created the pre-F26 tables
(`roster`, `coaches`, `games`, `plays`, `play_stats`, `game_player_stats`,
`game_team_stats`, `player_stats`, `nfl_player_stats`, `nfl_rosters`,
`nfl_rosters_weekly`, `teams`, `conference_tiers`, `ps_change`, `nfl_pbp`,
`nfl_participation`); and the pre-slice-7 vocabulary base tables
`play_types`, `play_stat_types` and `stat_taxonomy` (superseded by
`dimension_concept`, decision 0069).

## Decision

- `career_summary`, `team_season` and `team_draft` become pure DuckDB views
  defined in `semantic_views()` (`R/semantic_views.R`, tested): each is one
  SELECT over the base tables, reproducing the R builders' output exactly
  (verified row-for-row against the stored tables: 134,934 / 7,211 / 26,859
  rows). The R builders stay in the pipeline for downstream targets; the
  views are what the DuckDB publishes. The SQL encodes two facts the
  builders take as input: the career views read the **enrolled** roster
  (the `drop_pre_enrollment()` logic, including the recruiting-class match,
  is part of the SQL), and the reused-id exclusion uses the raw-roster
  span for the exit cohort and the enrolled-roster span for
  `career_summary`.
- `player_game` stays a materialized base table built by the tested
  `build_player_game()` (already on the statistic tables): recomputing its
  wide pivot per query would be expensive, so it is the one materialized
  semantic view.
- Every compatibility view is removed, together with the
  `compatibility_views()` machinery (the `renames.csv` ledger stays as
  documentation of the renames). The last view consumers moved: cards read
  `membership_roster` (via `register_membership_readers()`) and the new
  `team_display()` (R/organizations.R, the legacy `teams` display shape
  rebuilt from the organization and place dimensions); `statistic_player_game`
  and `statistic_player_season` replace the game/season stat views. The
  card helpers that still query under legacy names register session-local
  TEMP views (`register_game_readers()` in R/game_facts.R) — the bundle
  itself carries none.
- `play_types`, `play_stat_types` and `stat_taxonomy` leave the bundle;
  their parquet files stay (pipeline inputs, and `dimension_concept` is
  built from them). The `statistic_player_play → play_stat_types` foreign
  key is dropped; the statistic type resolves through the
  `college_football_data_play_statistic_type` concept scheme. The
  `player_season_changes → coaches` and `play_stats → fact_play` foreign
  keys went with their referenced tables.
- The wide cleaned parquet tables (`player_stats`, `game_player_stats`,
  `game_team_stats`, `play_stats`, `nfl_player_stats`) remain **published
  raw sources**: they are the ingest product the statistic builders
  consume in refresh mode, and `play_stats.parquet` is the accumulating
  store of the per-game pull (decision 0045). What retires is their DuckDB
  presence, not their parquet.

Bundle before/after (including `_meta`, `_schema_manifest`, `audit_log`):
40 base tables and 16 views / 1,538 columns / 568,864,768 bytes before;
34 base tables and 3 views / 894 columns / 566,505,472 bytes after. The
data tables are the 23-table target schema of the plan plus `player_game`
(materialized) — the largest cuts are the copied play context (`play_stats`,
`game_player_stats`, `plays`) and the two 372-column F23 tables losing their
duplicate old-name views.

## Consequences

- A reader of `cfb2nfl.duckdb` sees one star schema: dimensions, facts,
  statistic tables and the semantic views. No old name resolves; the
  release notes carry the mapping.
- The `roster`-shaped consumer path (`register_membership_readers()`) and
  `team_display()` are tested R functions, so future schema changes fail
  in tests rather than in a reader's session.
- The next schema change has no compatibility-view escape hatch: renames
  ship as renames, with `NEWS.md` and the Data page as the map.
