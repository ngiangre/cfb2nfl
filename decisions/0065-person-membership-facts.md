# 0065 — Person membership facts (F26 slice 3b)

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

F26 slice 3a established the shared season, organization and place dimensions
(decision 0064). College roster players, college head coaches and NFL players
still lived in separate cleaned tables with overlapping grain. Season-scoped
refreshes spliced college roster rows, while NFL season and weekly rosters had
different refresh cadences. Publishing one merged table without role-aware
splicing would let a college pull erase NFL rows, or an NFL pull erase college
rows.

The published facts also cannot carry `person_key`: identity links are derived
from the cleaned tables and can merge people later. Baking that key into a
source asset would make identity resolution circular and unstable.

## Decision

1. **Two published membership facts.** `fact_membership_season` has key
   `(identifier_namespace, identifier_value, organization_key, season, role)`
   and roles `college_player`, `college_head_coach` and
   `national_football_league_player`. `fact_membership_week` has key
   `(identifier_namespace, identifier_value, organization_key, season, week)`
   for NFL weekly roster status. Neither contains `person_key`.
2. **Source evidence is lossless.** The facts retain source identifiers and
   recorded strings, including `team_name`, `school_name`, NFL team codes and
   hometown text. An unresolved `organization_key` therefore never erases the
   school string. Compatibility readers restore every legacy column and type.
3. **Role-aware season splicing.** A college season pull replaces only that
   season's `college_player` rows. Coach and NFL-season-roster groups present
   in the pull are rewritten wholesale; absent roles are retained. Schema and
   per-role shrink guards run before any write. Weekly NFL rows splice by NFL
   season, with an empty selector leaving the published fact untouched.
4. **Refresh-only source intermediates.** `roster_cleaned`,
   `coaches_cleaned`, `nfl_rosters_cleaned` and
   `nfl_rosters_weekly_cleaned` feed the facts in refresh mode. Track mode
   reconstructs legacy-shaped tables from the facts, so it does not need the
   retired source parquet files.
5. **Break the place/organization dependency cycle.** A base place table built
   from teams and picks precedes `dimension_organization` and the membership
   facts. Full `dimension_place`, enriched with roster hometowns, follows the
   facts. Venue and home-place keys do not depend on roster hometowns, so the
   organization dimension is unchanged. Unambiguous coordinates retain the
   source value exactly; ambiguous coordinates remain null rather than being
   averaged.
6. **One-release compatibility.** `roster`, `coaches`, `nfl_rosters`,
   `nfl_rosters_weekly`, `teams` and `conference_tiers` are DuckDB views over
   the new facts and dimensions. `inst/ontology/renames.csv` records table,
   column and role-filter mappings; the Data page exposes the same ledger.
   Slice 10 (#199) removes the views.
7. **Five legacy parquet files retire.** `roster`, `coaches`, `nfl_rosters`,
   `nfl_rosters_weekly` and `conference_tiers` are no longer release assets.
   `teams.parquet` remains because it is the source for organization and place
   dimensions. Conference tiers still derive from `player_stats` in either
   mode.

## Hypotheses / expectations

- Existing outcomes, model inputs, identity dimensions, explorer assets and
  figures remain unchanged.
- Old DuckDB queries continue to return the legacy schemas and values.
- A fresh track-mode build needs only the two new membership parquet files,
  not the five retired files.
- Refresh selectors make the same CFBD calls as before; only asset assembly
  changes.

## Consequences

- `fact_membership_season` has 395,554 rows and 31 columns: 336,666 college
  player rows, 12,564 college head-coach rows and 46,324 NFL season-roster
  rows. `fact_membership_week` has 219,157 rows and 19 columns after the
  verification refresh of the current NFL season.
- Six legacy tables with 72 columns become two facts with 50 columns. Across
  the DuckDB bundle, base tables fall from 40 to 36 and total columns from 953
  to 931, including metadata and excluding views. Excluding `nfl_pbp` and
  `nfl_participation` as well, base tables fall from 38 to 34 and columns from
  554 to 532. The seven old-name compatibility views are additional, not
  duplicated base tables.
- The published DuckDB before this slice was 606,613,504 bytes. The verified
  replacement after the final track-mode build and verification refresh is
  609,759,232 bytes.
- `R/memberships.R` joins the link-stage files in decision 0056. Coach
  wins/losses and ratings remain on the membership fact until slice 5 moves
  team-season statistics.
- Non-FBS colleges named only by nflverse remain reported as unresolved
  organization attributes; this slice does not invent program identifiers.

## Outcome / what we learned

Verification before the refresh covers exact parity for outcomes, careers,
model tables, team tables, explorer assets, identity dimensions, position
paths, usage and all 39 touched figure cards. The six real compatibility views
are checked against the retired parquet values; unrefreshed seasons are checked
again after the pull. A full track-mode build with the five files moved away is
the release-asset guard. Refresh verification uses the `current`, `2025`,
NFL-only and no-pull roster paths without publishing during the test.
