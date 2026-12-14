# 0073 - Strong identity bridges and the splice-seasons guard

Date: 2026-12-14

## Context

The first season-scoped refresh after F26 slices 1-10 landed (dispatched while
publishing `declared_early`, F28) failed its contract gate on two tables.

**`statistic_team_game` doubled.** The `statistic_team_game_file` target passed
`build_statistic_team_game(game_team_stats)` - the full history, because
`game_team_stats` is the spliced published file - to `splice_seasons()` with
`seasons = 2026`. `splice_seasons()` binds the kept old rows (every season but
2026) to ALL of `fresh`, so every other season was appended a second time
(1,208,445 -> 2,309,069 rows; each non-2026 season exactly doubled). The other
statistic splice sites pre-filter `fresh` to the refreshed seasons; this one
(dating to F26 slice 5) did not. The last successful refresh (2026-12-06)
predates slice 5, so no refresh-mode run had exercised the path.

**`dimension_identifier` failed `unexplained_multi`.** Four persons hold two
CFBD athlete ids each with no `transfer_links` fold to explain the merge:

| person | ids | reality |
|---|---|---|
| D.J. James | `4429891` (Oregon 2019-21, the 2024 pick's `collegeAthleteId`) + `4915204` (Auburn 2022-23) | one player; CFBD attached the draft pick to the pre-transfer id |
| Justin Brown | `2477972` (draft-only pick id, 2013) + `488945` (Penn State/Oklahoma 2010-12) | one player; the pick records his pre-transfer school, so the draft branch's school join misses |
| Anthony Walker Jr. | `3045251` (draft-only pick id, 2017) + `546837` (roster) | one player; merged via the shared PFR id (draft slot + combine) |
| Maurice Hurst | `3045220` (draft-only pick id, 2018) + `546726` (roster) | one player; merged via the shared PFR id (combine name + school) |
| Bobby/Quientrail Jamison-Travis | `5159928` + `5306166` (both Auburn 2025; the 2026 pick's name is "Bobby") | one player per Sports Reference's own draft row (`quientrail-jamison-travis-1`); appeared with the 2026 draft data |

Every one of these merges is made by the identity build itself through edges
that carry source evidence - draft slot, combine name + school, same-source
rows (nflverse draft picks map gsis <-> PFR <-> Sports Reference) - never
through the risky undrafted name match alone. The fold rules of decision 0057
cannot express these shapes without re-deriving the identity graph inside
`link_transfer_ids()`.

## Decision

1. **`splice_seasons()` guards its own inputs.** Only rows of `fresh` whose
   (season, within) group is refreshed may reach the output. A caller that
   hands it a full-history rebuild can no longer double the published table.
   Call-site pre-filters stay (defense in depth), but the function no longer
   depends on them.
2. **Outcome edges carry their resolution quality.** In
   `identifier_edges()`, an outcome edge's label is `draft_slot` when the
   gsis came from a drafted player's pick lookup (guarded by draft slot and
   the outcome builder's id/name/team rules) and `undrafted_name_match` only
   when the name guard alone resolved it.
3. **A strong bridge explains a multi-id person.** `build_dimension_identifier()`
   recomputes the components without the name-only outcome edges; when a
   person's athlete ids still share one strong component root, the row is
   flagged `strong_bridge` and the identifier contract counts it as an
   explanation alongside the transfer fold and the recycled/placeholder
   exceptions. The undrafted name match never bridges.

## Outcome

The identifier contract keeps its teeth: a namesake wrongly merged through the
undrafted guard still fails (no strong path, no fold), while source-grounded
merges - D.J. James, Justin Brown, Anthony Walker Jr., Maurice Hurst,
Jamison-Travis - pass without weakening the fold rules. The splice guard makes
the season-scoped refresh safe for any builder that recomputes history.

## Links

Feature F28 (issue #263) surfaced this while publishing `declared_early`;
identity machinery is F22/F26 (decisions 0057, 0060, #244).
