# 0064 — Season, organization and place dimensions (F26 slice 3a)

- **Status:** Accepted (season key amended by decision 0066)
- **Date:** 2026-12-09

## Context

F26 slice 3 (issue #192) gives the star schema its shared context: when
(season), who (organization) and where (place), plus a first membership fact.
It was split in two. **3a** (this decision) adds four DuckDB-only derived
tables, costs no CFBD calls, and leaves `teams` and `conference_tiers` as they
are. **3b** will publish the person-grain membership facts as parquet.

## Decision

1. **D6, one place table.** `dimension_place` holds each place once; the role
   lives on the row that points at it (`venue_place_key`, `has_home_place`).
   A stadium and its town are two places joined by `located_in_place_key`.
   *User-confirmed.*
2. **D7, place identity.** Keyed on the normalised `(place_type, country,
   state, city, name)`. Coordinates are an attribute, never part of the key.
   Spellings the normaliser cannot reconcile stay separate and are counted,
   not guessed together (decision 0013's stance); one key with more than one
   coordinate pair is flagged `ambiguous_place`.
3. **D8, organization identity.** One `organization_key` per college program,
   NFL club and conference. **A conference is an organization**
   (user-confirmed), so `fact_organization_membership` reads program-in-
   conference. NFL clubs key on the nflverse abbreviation through
   `nfl_club_crosswalk()`; a school name that holds several schools is
   split on `;` by `split_school_names()`.
4. **D9, D10.** The `role` vocabulary and the membership-season key are
   settled for 3b: `college_player`, `college_head_coach`,
   `national_football_league_player`; key `(identifier namespace, identifier
   value, organization_key, season, role)`.
5. **D11, season dimension from existing logic.** `dimension_season` is
   `(league, season, week)`; `is_current` and `is_completed` come from
   `current_season()` and `last_complete_cfb_season()`. No new rules. The NFL
   rows use the college calendar, an approximation (an NFL season ends in
   February).
6. **Membership fact trimmed to 2010 on**, the `conference_tiers` window.
   `fact_organization_membership` gives a program's conference and tier per
   season. `player_stats` wins when it disagrees with `coaches` and `coaches`
   fills gaps; `source_disagreement` records the conflict.
7. **Amends decision 0041** for dimensions: a dimension that more than one
   later table must join to is promoted to the data model when it is first
   built, rather than waiting for a second card.
8. **Source-id columns are not `*_identifier`.** `contract_foreign_keys()`
   treats every column ending `_identifier` as a person identifier that must be
   a declared foreign key, so the CFBD team id is
   `college_football_data_team_number`.
9. New code is `R/organizations.R`, layer **link stage** (`@family link`).

## Hypotheses / expectations

- Every school in `teams` and every conference in `conference_tiers` resolves
  to one organization (held: 0 unresolved schools; every tier conference is an
  organization).
- `player_stats` and `coaches` agree on conference wherever both report one
  (held: 0 disagreements in 2010 on).

## Consequences

- Real-data counts: `dimension_place` 12,455 rows, `dimension_organization`
  1,982, `dimension_season` 397 (2010 to 2026), `fact_organization_membership`
  3,897 (no null tiers).
- After the 2010 trim, one conference name from `coaches` still resolves to no
  organization (reported on `attr(, "unresolved")`); no school is unresolved,
  and the membership contract now fails if one is. Before the trim it was 575
  program-seasons across 34 historical names (Big 8, Southwest, Skyline).
- Coverage of source team strings (`organization_coverage_report` target):
  `roster.team` 391 strings, 0 unresolved; `coaches.school` 220, 0;
  `picks.collegeTeam` 423, 0; nflverse `nfl_rosters.college` (split on `;`)
  653, 213 unresolved, mostly schools outside CFBD's `teams`. That last gap is
  reported, not gated; slice 3b decides whether to add non-FBS programs.
- `dimension_season` carries NFL seasons 2010 to 2026 from the union of
  `nfl_rosters_weekly`, `nfl_rosters`, `nfl_player_stats` and
  `nfl_draft_picks`, and its contract requires them.
- The parity diff against `main` (03fd659) shows no change to any existing
  contract, audit row, explorer file, frozen card or outcomes count; only four
  contracts and four audit rows are added. (The snapshot also listed three
  contracts, `ok_player_season_stats`, `ok_roster_flags` and `ok_drafted`, that
  `main` no longer defines; they are stale entries in the local `_targets`
  store, not a change in this slice.)
- 3b must teach `splice_seasons()` to replace `(season, role)` rows and give
  `compatibility_views()` a `filter` column.

## Outcome / what we learned

_Filled in later._
