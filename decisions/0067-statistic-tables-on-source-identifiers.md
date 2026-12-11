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

## Outcome / what we learned

_Filled in after the slice ships._
