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
34 base tables and 3 views / 894 columns / 566,505,472 bytes after.
Criterion 6's counts (base tables and columns only, no views, excluding the
three meta tables and the two F23 play-level tables): 35 data tables /
1,115 columns before, **29 data tables / 471 columns after**, against the
2026-12-03 baseline of 29 data tables / 874 columns — the same table count,
461 fewer copied columns. The Data page's example queries read the base
tables and the views with the same fact-to-statistic joins the old wide
tables saved them.

## Outcome / what we learned

- The three semantic views reproduce the stored tables row for row on the
  real bundle (`career_summary` 134,934, `team_season` 7,211, `team_draft`
  26,859), verified before the base tables were dropped. The SQL
  translation could not preserve two order-dependent behaviours, neither of
  which differs on real data: duplicate same-year picks keep the lowest
  round rather than the first row's, and duplicate roster rows tie-break on
  position.
- Parity snapshot before/after the rebuild: 1 changed
  (`vignettes/explorer-data/meta.json`, the explorer's source-label
  listing, renamed with its tables — the pre-declared change), 0 added,
  0 removed. All 27 migrated cards re-rendered with byte-identical
  thumbnails; the five stalefied by the helper changes re-rendered.
- Contracts: the `contract_gate` target completed green on the rebuilt
  bundle (`ok_foreign_keys` passes after the three dropped foreign keys);
  the audit log is unchanged apart from its own rebuild. `outcomes` rows
  and the card figures are untouched.
- Call count: the track-mode build makes 0 CFBD calls by construction, and
  the `refresh-nfl.R 2026` dry run logged **0 CFBD calls** with
  "Non-NFL parquet unchanged", so the weekly refresh path still runs on the
  renamed files with the views gone.
- Full test suite 3,155 pass / 0 fail; `R CMD check` 0/0/0. The two
  membership round-trip tests, which read the retired `roster`/`coaches`/
  `nfl_rosters` views from the real bundle, now round-trip through the
  published facts themselves.

## Consequences

- A reader of `cfb2nfl.duckdb` sees one star schema: dimensions, facts,
  statistic tables and the semantic views. No old name resolves; the
  release notes carry the mapping.
- The `roster`-shaped consumer path (`register_membership_readers()`) and
  `team_display()` are tested R functions, so future schema changes fail
  in tests rather than in a reader's session.
- The next schema change has no compatibility-view escape hatch: renames
  ship as renames, with `NEWS.md` and the Data page as the map.
