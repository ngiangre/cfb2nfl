# 0067 — Statistic tables carry source identifiers, not person keys

- **Status:** Accepted
- **Date:** 2026-12-11

## Context

F26 slice 5 (issue #194) replaces the six statistic-bearing raw tables with
six `statistic_*` tables. The ratified ontology plan
([plans/ontology-data-model.md](https://github.com/ngiangre/cfb2nfl/blob/main/plans/ontology-data-model.md),
§4) puts `person_key` in their keys. But two earlier slices deliberately
keep facts on **source identifiers**: the membership facts (decision 0065)
and the game facts (decision 0066) hold `(namespace, identifier_value)`
pairs, and readers resolve people through `dimension_identifier`
(decision 0060). Meanwhile the statistic tables are the ones the refresh
splices rewrite in season: the per-game `play_stats` replace (decision 0045),
the season-scoped refresh (0034) and the NFL splice (0049).

Resolving `person_key` at build time would couple every in-season splice to
the identity build (which runs in track mode from published tables), and
`person_key` values shift whenever `transfer_links` grows — a splice could
silently repartition rows mid-season.

## Decision

The six `statistic_*` tables carry source identifier columns — `athlete_id`
(CFBD athlete namespace), `gsis_id`, `pfr_id` — exactly like the facts, and
joins to people go through `dimension_identifier`. They do not carry
`person_key`. Where CFBD and nflverse rows share a grain
(`statistic_player_game`, `statistic_player_season`), a `league` column
(`college_football_data` / `national_football_league`) disambiguates the
vocabulary and the game/organization keys, matching `dimension_season`'s
key style. The plan's §4 keys are amended accordingly.

Two smaller choices recorded here: compound team-game measures such as
`thirdDownEff` "3-12" split into single statistics named as the natural
measures (`third_down_conversions`, `third_down_attempts`), and the
derivable snap-count `_pct` columns are dropped (they recompute in the
compatibility view).

## Hypotheses / expectations

- Every in-season splice keeps working with no identity dependency, and the
  `CFB2NFL_CALL_LOG` call counts are unchanged.
- Downstream readers lose nothing: `dimension_identifier` resolves every
  statistic row's identifier to a person, and the semantic map documents the
  foreign keys.

## Consequences

- Statistic rows keep working when `transfer_links` or other identity links
  change between releases: identifiers are stable, keys do not re-partition.
- Consumers that wanted one-row-per-player-season (`nfl_player_stats` was
  wide) now aggregate or pivot; the derived layer absorbs this.
- Slice 7's `dimension_concept` will take over the `statistic` vocabulary;
  until then statistic names are source-derived text and `statTypeId` stays.
- Slice 10 removes the six legacy tables' compatibility views.

## Compatibility views, as built

Five legacy names (`play_stats`, `game_player_stats`, `game_team_stats`,
`player_stats`, `nfl_player_stats`) are one-release DuckDB compatibility
views rebuilt from the statistic tables (`queries$`/`requires$` in
`R/duckdb.R`, mapped in `inst/ontology/renames.csv`). Declared losses in the
views, verified by `test-statistic-compat.R`:

- The statistic tables store snake-cased names (`YDS` → `yds`), so the
  `category`/`statType` spellings the legacy sheets carried are lower-cased
  in the views.
- Split compound measures appear as their own rows where the legacy sheet had
  one `m/a` row, and possession time is seconds, not `MM:SS`.
- The play log's `team`/`opponent`/scores come from the athlete's team side
  (membership fact → `fact_team_game`) and the play's score-at-the-play
  columns; a player listed on two teams in a season can duplicate a row in
  the `game_player_stats` view.
- `nfl_player_stats` re-pivots wide; display names come from
  `dimension_person`, not the nflverse row.
- `nfl_snap_counts` keeps its legacy **base table**: its PFR game context
  (`pfr_game_id`, `game_type`, week, player name, position, team, opponent)
  exists in no other table, so no faithful view can rebuild it.

## Outcome / what we learned

Shipped as F26 slice 5 (issue #194). The six published `statistic_*`
parquets carry ~11.7 million rows together; the DuckDB bundle is 567 MB
with 52 relations, 14 of them the one-release compatibility views
(`games`, `plays`, `ps_change`, `roster`, `coaches`, `nfl_rosters`,
`nfl_rosters_weekly`, `teams`, `conference_tiers`, `play_stats`,
`game_player_stats`, `game_team_stats`, `player_stats`,
`nfl_player_stats`). Table and column counts shrink at slice 10, when
the views are retired. Verified losses the views carry (declared above):
statistic names are snake case, compounds are split into extra rows and
possession time is in seconds, so legacy queries that filter CFBD codes
(`ATT`, `C/ATT`, `TOT`, ...) return nothing; the figure cards were
migrated to the snake names in the same PR, and `renames.csv` documents
each mapping. The parity snapshot diff against the pre-slice build shows
only the six new contracts, the six new audit steps, audit rows whose
builder inputs changed, and re-hashed explorer artifacts — no removed
facts, no changed published values.
