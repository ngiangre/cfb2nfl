# 0066 — Game, team-game and play facts (F26 slice 4)

- **Status:** Accepted
- **Date:** 2026-12-11

## Context

F26 slice 4 replaces `games` and `plays` with `fact_game`,
`fact_team_game` and `fact_play`. The two source tables duplicate game and
team context, but some of that context is operational: season-scoped refresh,
coverage checks and explorer partitioning currently read it directly. The
source also records historical team names, conferences and classifications
that cannot always be recovered from the shared dimensions.

`dimension_season` was keyed by `(league, season, week)` under decision 0064,
but college regular and postseason games can share a season and week. Games
also contain a small number of CFBD team ids absent from `teams`, and their
venue ids do not resolve unambiguously to `dimension_place`.

The old DuckDB tables need one-release compatibility views (decision 0060),
while the R pipeline cannot consume those views. `plays` is lazy under
decision 0053, so materializing a second old-shaped play dataset merely for
compatibility would add substantial storage and ordering risk.

## Decision

1. **Three published facts.** `fact_game` is keyed by `game_identifier`,
   `fact_team_game` by `(game_identifier, side)` where `side` is `home` or
   `away`, and `fact_play` by `play_identifier`. All three are parquet release
   assets; `fact_play` remains lazy.
2. **Season type identifies a week.** Decision 0064's season key becomes
   `(league, season, season_type, week)`. College and NFL week rows use
   `regular` or `postseason`; season-level rows, whose `week` is null, use
   `not_applicable`. `fact_game` carries the composite foreign key, including
   the constant college-league value.
3. **Source evidence is lossless.** `fact_team_game` retains recorded team,
   conference and classification strings beside `organization_key`.
   `fact_play` retains recorded offense and defense names. Venue source id
   and name stay on `fact_game`; slice 4 does not invent venue-place links.
4. **Game-only organizations are valid.** Construct college-program keys
   directly from CFBD team ids, then add minimal dimension rows for ids seen
   only in games. Construction starts from source rows, not a lookup that
   would make the fact and dimension circular. Mark these rows `game_only`:
   exclude them from name-based organization resolution and from the legacy
   `teams` view so existing name matches and row counts do not change. Build
   the dimension from the published, spliced team-game fact so a narrow season
   selector cannot remove historical game-only organizations.
5. **Operational season metadata is explicit.** `fact_play` retains `season`
   only for season splicing and partitioning. Week, season type, home/away
   names and conference copies are removed and obtained from game facts. A
   contract requires `fact_play.season` to equal its game's season.
   `fact_team_game` does not duplicate season; its refresh splice is mediated
   by `fact_game`.
6. **Team-game measurements move once.** Points, pregame/postgame Elo and
   postgame win probability live on `fact_team_game`. Slice 5 does not move
   them again. Attendance and excitement index remain game-level attributes.
7. **Plays reference participants by side.** `offense_side` and `defense_side`
   form composite foreign keys with `game_identifier` to `fact_team_game`.
   Recorded offense/defense names remain as source evidence. Contracts require
   distinct sides and agreement with the game's two recorded teams.
8. **Drives and play types do not create dangling foreign keys.** The source
   drive id becomes the literal `drive_source_value`, beside `drive_number`;
   no `fact_drive` is introduced. Play-type text and source number remain
   literals until slice 7 introduces `dimension_concept`.
9. **Compatibility differs by consumer.** DuckDB gets on-demand `games` and
   `plays` views for one release. Internal R consumers migrate to the new facts
   in slice 4; no old-shaped Arrow compatibility dataset or legacy play parquet
   is maintained. The new assets publish alongside the old files before merge;
   the old raw parquet files are explicitly deleted from the release only after
   the replacement code deploys.
10. **Refresh uses the new assets.** Week-grid construction, call estimates,
    coverage and play-stat scheduling read `fact_game`/`fact_play`. A
    game-mediated, all-checks-before-write splice replaces selected seasons in
    `fact_game` and `fact_team_game`; `fact_play` uses its operational season
    column. Refresh selectors make the same CFBD calls as before. A 0-call
    converter creates the first three assets from the last published legacy
    parquet files; track mode itself never writes parquet.
11. **Legacy play order is preserved.** Conversion and refresh retain source
    and splice order rather than imposing a play-number sort. Explorers keep
    their existing deterministic sorting and tie behavior; Arrow row order is
    never assumed when reading an unordered dataset.

## Hypotheses / expectations

- Existing outcomes, model inputs, figures and explorer values remain
  unchanged, and old DuckDB example queries return their original schemas and
  values for one release.
- Removing copied play context reduces published columns without introducing
  a second materialized play table.
- Season type removes ambiguous game-week joins without conflating college
  and NFL calendars.
- Source-evidence columns and game-only organizations prevent silent loss when
  dimensions are incomplete or describe the present rather than the game.
- A logged refresh dry run makes the same calls and applies the same seasonal
  replacements as the pre-slice pipeline.

## Consequences

- Slice 3's season dictionary, builder, semantic mapping, contracts, examples
  and downstream consumers must be amended with season type in slice 4.
- Composite team-game and season foreign keys require semantic-map and
  contract support; this is part of slice 4, not a reason to leave relationships
  undeclared.
- Internal play consumers move now rather than waiting for slice 10. Slice 10
  still removes the external DuckDB compatibility views.
- The immediate base-table count rises as `games` and `plays` become three
  facts. Criterion 6 is judged at F26 completion; slice 4 records its own
  before/after counts and DuckDB size.
- Venue resolution, a drive fact and play-type concept linkage remain outside
  this slice. Play types gain concept foreign keys in slice 7.
- `games.parquet` and `plays.parquet` cease to be release assets only after
  the replacement code deploys. Release scripts must stop downloading and
  re-uploading them. A fresh track-mode build must then succeed without them.
- Parity has a pre-declared expected-difference list for retired game/play
  audit and contract rows and changed season/organization dimension rows;
  every other existing result remains identical.

## Outcome / what we learned

Measured at Task 8 (local track-mode build, 0 CFBD calls):

- Converter: 37,238 games, 74,476 team-game rows and 3,176,798 plays;
  exact round trips to `games`/`plays` passed.
- Files: `fact_game.parquet` 649,759 B, `fact_team_game.parquet` 1,027,411 B,
  `fact_play.parquet` 139,893,117 B (together 141,570,287 B) against
  `games.parquet` 1,426,129 B + `plays.parquet` 140,494,197 B (141,920,326 B).
  DuckDB 597,438,464 B against 609,759,232 B at baseline (-2.0%), now 35
  tables with `games`/`plays` as views over the facts.
- A full track-mode build from a fresh store with `games.parquet`,
  `plays.parquet` and the old DuckDB absent completes (1,100 targets) and the
  compatibility views build from the facts alone. The legacy `games_file`,
  `plays_file`, `games`, `plays`, `ok_games` and `ok_plays` targets were
  retired to get there (a first absent-files run failed on `games_file`).
- Parity (`parity/before-slice4.rds` vs `after-slice4.rds`, 1,826 facts):
  11 differences, all declared: audit rows `clean_games`/`clean_plays`
  removed; `build_fact_game`, `build_fact_team_game`, `build_fact_play`
  audit rows and `ok_fact_*` contracts added; `build_dimension_season`
  (398 to 422 rows, season type) and `build_dimension_organization`
  (1,982 to 1,984, game-only organizations); and the semantic-map JSON hash
  (new fact nodes). Every other audit, contract, outcomes and explorer
  hash is identical.

