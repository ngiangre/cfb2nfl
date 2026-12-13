# An ontology-aligned star-schema data model

Feature: F26 (all criteria, in slices). Issue #162.

**Status (2026-12-03):** design, reviewed (feature-reviewer: aligned after
changes; task-reviewer: gaps (11), applied). Decisions D1-D4 settled (§8).
Nothing is implemented. This doc turns
the #162 brainstorm into the audit and the target schema, and needs review
before any code is written. The sourced vocabulary (each abbreviation's
spelled-out name and its source) stays in
[the first brainstorm comment](https://github.com/ngiangre/cfb2nfl/issues/162#issuecomment-7380231677)
until slice 1 moves it into `inst/ontology/model.yml` (decision D5), which
then replaces the comment as the source of truth; `cfb.ttl` is generated
from it in slice 2. The derived layer comes from
[the second comment](https://github.com/ngiangre/cfb2nfl/issues/162#issuecomment-7380532540).

## 1. Decisions so far

| Decision | Choice | Why |
|---|---|---|
| Upper ontology | BFO 2020 (ISO/IEC 21838-2), with RO, IAO, CCO, SKOS, OWL-Time, PROV-O | Brainstorm step 1; IRIs checked in slice 2 |
| Physical shape | Star schema: `dimension_`, `fact_`, `statistic_` tables | User goal added 2026-12-03 |
| Statistic tables | Option A: one per bearer (player or team) and grain, with no mixed grains and no either/or bearer column | Brainstorm step 3 |
| Names | Spelled out, with no acronym exceptions. An abbreviation lives only as `skos:notation` with a sourced definition. `sp_plus` and `elo` keep their familiar names | User, 2026-12-03 |
| Recycled ids (0022) | A `reused_identifier` flag, not split into two people | Keeps the before/after parity criterion |
| Feature values | Wide, keyed by person-season; definitions are data | No long feature store yet |
| Delivery | Slices, each its own issue, old tables kept until a slice's compatibility window ends | F26 Cost |
| Query path | DuckDB tables and views; no triple store, no SPARQL | F26 Out of scope |

## 2. Baseline (2026-12-03 DuckDB)

**32 tables** (29 data tables + `_meta`, `_schema_manifest`, `audit_log`),
**874 columns**, **577 MB**. Excluding `nfl_pbp` (372 columns) and
`nfl_participation` (27), there are 27 data tables and 459 columns. This is
the baseline criterion 6 counts against. The card used 2026-11-27 (546 MB)
until this snapshot replaced it.

## 3. Per-table audit

Readers are counts of files that mention the table:
- **vign.** = `vignettes/*.qmd` reading it through `tbl()`, `dbReadTable()`
  or SQL
- **R/** = files in `R/` other than `contracts.R` and `examples.R`
- **expl.** = `R/explorer*.R`
- **contr.** = mentions in `R/contracts.R`

Kind: **raw** = a cleaned source table, **derived** = built in the pipeline,
**meta** = bookkeeping.

| Table | Rows | Cols | Grain | Kind | BFO reading | vign. | R/ | expl. | contr. | Redundancy | Target (slice) |
|---|---:|---:|---|---|---|---:|---:|---:|---:|---|---|
| `roster` | 336,666 | 12 | player-season on a roster | raw | role (college player) at organization during season | 35 | 35 | 4 | 56 | name, physicals, hometown repeated each season | `fact_membership_season` + person/place (3) |
| `coaches` | 12,564 | 12 | head-coach-season | raw | role (head coach) + team-season measures | 6 | 10 | 0 | 21 | wins/SRS/SP+ are team-season facts on a coach row; `conference` copied | `fact_membership_season` + `statistic_team_season` (3, 5) |
| `nfl_rosters` | 46,323 | 12 | NFL player-season | raw | role (NFL player) | 1 | 9 | 2 | 4 | name, college, physicals repeated | `fact_membership_season` (3) |
| `nfl_rosters_weekly` | 214,439 | 17 | NFL player-team-week | raw | role in a week, with status | 0 | 2 | 0 | 12 | draft slot and rookie year copied from the draft | `fact_membership_week` (3) |
| `teams` | 1,868 | 15 | program | raw | organization + site | 21 | 28 | 4 | 29 | `conference` is the current one only | `dimension_organization` + `dimension_place` (3) |
| `conference_tiers` | 458 | 4 | season × conference | derived | program member of conference, with tier | 2 | 7 | 1 | 6 | `tier_label` repeats the code | `fact_organization_membership` (3) |
| `picks` | 13,080 | 26 | CFBD draft pick, 1967-2026 | raw | draft selection (process) + assessments + person/place | 11 | 20 | 4 | 53 | `playerId` duplicates `collegeAthleteId`; `drafted` is always TRUE; pre-draft grades are assessments | `fact_draft_selection` (1), `fact_assessment` (6), place (3) |
| `nfl_draft_picks` | 4,350 | 34 | nflverse draft pick, 2010-2026 | raw | draft selection + NFL career statistics | 1 | 10 | 1 | 8 | the same selections as `picks` (4,350 of 4,350 slots match) | `fact_draft_selection` (1), `statistic_player_career` (5) |
| `combine` | 5,710 | 21 | combine invitee | raw | assessment (measurement process) | 7 | 14 | 3 | 25 | draft slot and team copied from the draft | `fact_assessment` (6) |
| `recruiting` | 37,163 | 8 | high-school recruit | raw | assessment by an evaluator | 3 | 13 | 0 | 18 | untrusted id namespace (0013) | `fact_assessment` + identifier (1, 6) |
| `games` | 37,187 | 30 | game | raw | process (game) at a site | 11 | 20 | 2 | 55 | 16 `home*`/`away*` columns are two team-in-game rows | `fact_game` + `fact_team_game` (4) |
| `plays` | 3,173,407 | 32 | play (lazy) | raw | process part of a game | 6 | 11 | 2 | 54 | season/week/teams/conferences copied from the game; slice 4 retains only season as splice metadata | `fact_play` (4) |
| `play_types` | 49 | 3 | play type | raw | controlled vocabulary | 0 | 3 | 0 | 5 | one of three type dimensions | `dimension_concept` (7) |
| `play_stat_types` | 31 | 2 | play-stat type | raw | controlled vocabulary | 0 | 4 | 0 | 1 | as above | `dimension_concept` (7) |
| `stat_taxonomy` | 54 | 6 | season stat type | derived (CSV) | controlled vocabulary | 0 | 6 | 0 | 6 | as above; two labels abbreviate | `dimension_concept` (7) |
| `player_stats` | 1,526,467 | 9 | player-season-stat (long) | raw | measurement datum about a role in a season | 5 | 15 | 2 | 27 | name, position, team, conference copied | `statistic_player_season` (5) |
| `game_player_stats` | 6,689,641 | 13 | player-game-stat (lazy) | raw | measurement datum about a player in a game | 5 | 7 | 0 | 13 | game context (points, home/away, conference) copied | `statistic_player_game` (5) |
| `game_team_stats` | 1,062,223 | 11 | team-game-stat | raw | measurement datum about a team in a game | 0 | 4 | 0 | 5 | two numbers in one string (`thirdDownEff` "3-12"); game context copied | `statistic_team_game` (5) |
| `play_stats` | 765,798 | 21 | athlete-play-stat (lazy) | raw | measurement datum about a player in a play | 0 | 8 | 2 | 15 | 14 play-context columns copied from `plays` | `statistic_player_play` (5) |
| `nfl_player_stats` | 32,311 | 19 | NFL player-season | raw | measurement datum, wide | 0 | 7 | 0 | 5 | wide box score, vocabulary not shared with CFBD | `statistic_player_season` (5) |
| `nfl_snap_counts` | 121,831 | 16 | NFL player-game | raw | measurement datum, wide | 0 | 2 | 0 | 12 | `_pct` derivable from counts and team totals | `statistic_player_game` (5) |
| `nfl_pbp` | 226,695 | 372 | NFL play | raw | process + data (F23) | 0 | 3 | 0 | 9 | out of scope (F23) | renamed only (8) |
| `nfl_participation` | 187,421 | 27 | NFL play | raw | participation (F23) | 0 | 2 | 0 | 8 | out of scope (F23) | renamed only (8) |
| `outcomes` | 336,230 | 33 | roster or stat-line player-season | derived | person-season + labels | 24 | 19 | 2 | 26 | backbone + labels in one table | `person_season` + `outcomes` (labels) (9) |
| `ps_change` | 169,546 | 29 | stat-line player-season | derived | features, plus 4 label columns (0021) | 4 | 5 | 1 | 10 | coach/team-season columns copied; labels beside features | `player_season_changes` (9) |
| `career_summary` | 134,934 | 7 | player | derived | summary of the whole career (looks forward) | 2 | 3 | 0 | 2 | derivable from roster | view (10) |
| `player_game` | 920,003 | 31 | player-game, wide | derived | statistics wide at player-game grain | 5 | 6 | 0 | 16 | pivot of `game_player_stats` + game context | materialized view (10) |
| `team_season` | 7,211 | 17 | team-season | derived | team context | 12 | 8 | 2 | 17 | rolls up roster, coaches, games | view (10) |
| `team_draft` | 26,859 | 11 | team × season × position group | derived | team totals of labels | 13 | 1 | 0 | 5 | rolls up outcomes | view (10) |
| `_meta`, `_schema_manifest`, `audit_log` | 1 / 30 / 45 | 4 / 4 / 16 | bookkeeping | meta | information about the dataset | 2 | - | - | - | none | keep; `_meta` season flags feed `dimension_season` (3) |

Findings from the audit that are not in the brainstorm:

- **Seven person-identifier namespaces, but not the brainstorm's seven.**
  No published table carries an ESPN id: `espn_id` was only used to show
  that CFBD `nflAthleteId` is a different namespace (decision 0014), so the
  ontology drops it. CFBD's head-coach id (`coaches.coach_id`) takes its
  place, because coaches are people too.
- **One gsis id can sit on several CFBD ids.** In `outcomes`, 259 gsis ids
  are attached to more than one CFBD `playerId`, all through the undrafted
  name match in `resolve_nfl_outcome()`. Some pairs are one person (Michael
  and Mike Morgan at USC, ids -1039085 and 183235); some are two (Chris
  Williams at Troy and at Cincinnati, both 00-0026691).
- **One person can carry two CFBD athlete ids.** #187 (decision 0057,
  `link_transfer_ids()`, the `transfer_links` target) folds a transfer's
  earlier id into his later one (Bo Nix, 4567218 at Auburn and 4426338 at
  Oregon). `outcomes.person_id` carries the result.
- **Recycled ids show up in picks too** (decision 0022): Roquan Smith
  (2018) and Royce Smith (1972) share 3915189, and two Derrick Johnsons
  share one id in the 2005 draft. `reused_ids()` only looks at roster
  spans, so it misses picks-only ids.
- **7,160 picks have no CFBD athlete id** (mostly before 2004), and 23
  `nfl_draft_picks` rows have no gsis id.
- **`nfl_players` is unpublished.** The pfr→gsis crosswalk is a live
  `nflreadr::load_players()` download on every build, so an identifier
  table built from it would change between builds of one release. See open
  decision D2.
- **CFBD picks skip the 1988 and 1996 drafts** (no rows from the single
  `/draft/picks` call). This is outside the 2010-on window, so slice 1
  leaves it alone. Record it in the dictionary.
- **115 of the 4,350 slot matches fail the name guard** in
  `link_nfl_draft()`. They are the same selection described by two
  sources whose names disagree, which slice 1 must represent (§6).
  *(Update, #243: 103 of the 115 were benign name variants; `name_agrees()`
  now accepts them, leaving 12 real disagreements.)*

Distinct identifiers per namespace across the published tables:

| Namespace (spelled out) | Notation | Distinct values | Carried by |
|---|---|---:|---|
| `college_football_data_athlete` | CFBD athlete id | 137,934 | roster, player_stats, picks.collegeAthleteId, game_player_stats, play_stats, combine.athlete_id |
| `college_football_data_recruit` | CFBD recruit athleteId | 37,163 | recruiting.playerId (untrusted, 0013) |
| `college_football_data_national_football_league_athlete` | picks.nflAthleteId | 13,080 | picks |
| `national_football_league_game_stats_and_info_service` | gsis_id | 12,319 | nfl_rosters, nfl_rosters_weekly, nfl_draft_picks, nfl_player_stats, outcomes |
| `pro_football_reference` | pfr id | 6,900 | nfl_draft_picks, combine, nfl_snap_counts, nfl_rosters_weekly |
| `sports_reference_college_football` | cfb id | 5,676 | nfl_draft_picks.cfb_player_id, combine.cfb_id |
| `college_football_data_coach` | coach_id | (slice 1 measures) | coaches |

## 4. Target schema

From brainstorm step 3, with the audit's corrections:

| Table | Key | Replaces | Slice |
|---|---|---|---|
| `dimension_person` | `person_key` | person columns everywhere | 1 |
| `dimension_identifier` | `(namespace, identifier_value)` | the "Join keys" prose; `combine.link_method` | 1 |
| `fact_draft_selection` | `(draft_year, overall_pick)` | the selection columns of `picks` and `nfl_draft_picks` | 1 |
| `dimension_season` | `(league, season, season_type, week)` from slice 4 | `_meta` season flags | 3, amended in 4 |
| `dimension_organization` | `organization_key` | `teams`, team names everywhere | 3 |
| `dimension_place` | `place_key` | venue and hometown columns | 3 |
| `fact_membership_season` | `(person_key, organization_key, season, role)` | `roster`, `coaches`, `nfl_rosters` | 3 |
| `fact_membership_week` | `(person_key, organization_key, season, week)` | `nfl_rosters_weekly` | 3 |
| `fact_organization_membership` | `(organization_key, season)` | `conference_tiers`, copied conference columns | 3 |
| `fact_game` | `game_identifier` | `games` (game-level) | 4 |
| `fact_team_game` | `(game_identifier, side)` | the 16 home/away columns | 4 |
| `fact_play` (lazy) | `play_identifier`; retains operational `season` | `plays` | 4 |
| `statistic_player_play` (lazy) | `(play_identifier, person_key, statistic)` | `play_stats` | 5 |
| `statistic_player_game` (lazy) | `(game_identifier, person_key, statistic)` | `game_player_stats`, `nfl_snap_counts` | 5 |
| `statistic_team_game` | `(game_identifier, organization_key, statistic)` | `game_team_stats` | 5 |
| `statistic_player_season` | `(person_key, organization_key, season, statistic)` | `player_stats`, `nfl_player_stats` | 5 |
| `statistic_team_season` | `(organization_key, season, statistic)` | coach-row wins/SRS/SP+ | 5 |
| `statistic_player_career` | `(person_key, statistic)` | career block of `nfl_draft_picks` | 5 |
| `fact_assessment` | `(person_key, evaluator, year, measure)` | `recruiting`, `combine`, `picks.preDraft*` | 6 |
| `dimension_concept` | `(scheme, code)` | `play_types`, `play_stat_types`, `stat_taxonomy`, tier labels, status codes | 7 |
| `national_football_league_play_by_play`, `national_football_league_participation` | unchanged | `nfl_pbp`, `nfl_participation` | 8 |
| `person_season`, `outcomes` (labels), `player_season_changes`, `model_table` (view) | `(person_key, season)` | `outcomes` backbone, `ps_change` | 9 |
| views: `career_summary`, `player_game` (materialized), `team_season`, `team_draft` | as today | the derived tables | 10 |

**Expected count**, base tables only, excluding the two F23 tables and the
three meta tables, once the compatibility views are gone: 6 dimensions +
8 facts + 6 statistic tables + `person_season`, `outcomes` and
`player_season_changes` = **23**, against 27 today. The column count is
measured per slice. The largest cuts are copied context (`plays`,
`play_stats`, `game_player_stats`) and the home/away pairs.

## 5. Derived layer and timing rules

`person_season` is `outcomes_backbone()` under a new name: same grain and
row count (336,230 on 2026-12-03). The three rules from the second
brainstorm comment become one contract, `contract_timing()`:

1. **Features look back.** A feature about season s reads only data dated
   s or earlier, from statistic types whose epoch is `pre_enrollment` or
   `in_career`. Reading any NFL or combine table fails the contract.
2. **Labels look forward.** A label about season s reads only data dated
   after s. When the outcome window is still open, the label stays flagged
   right-censored (the existing `outcome_observed_d` bookkeeping).
3. **Out-of-time fitting.** A model for class Y trains only on
   person-seasons whose labels were settled before Y. This belongs to F17's
   fit; F26 provides the dates the rule needs.

Definitions live in `inst/ontology/features.yml` (code, inputs, window,
builder function, epoch), checked against `cfb.ttl`. The contract compares
each definition's inputs with `tar_network()` edges and each input's date
column. The four label columns in `ps_change`/`model_table` (`draft_year`,
`draft_round`, `draft_overall`, `drafted`) move to `outcomes` in slice 9.
Before that, a small standalone issue confirms that no model reads them.

## 6. Slice 1 in detail: people, identifiers and draft selections

**Depends on #187.** Slice 1 starts after #187 merges, and its parity
baseline is the first release after that. It reuses `transfer_links` and
`outcomes.person_id` rather than building a second resolver.

Slice 1 meets criteria 2, 3, 4, 5, 9 and 10 for its three tables, plus the
semantic map for those tables (criterion 11, without its completeness test
or `cfb.ttl` diff, which start in slice 2). It
changes no refresh splice: the tables are derived in track mode from
cleaned tables, like `ps_change`. It also builds the shared machinery that
every later slice reuses:

- the parity diff
- the old-query test
- the old-name to new-name table
- the foreign-key contract

### `dimension_identifier`

One row per `(namespace, identifier_value)`, covering every id column in
every published table except `nfl_pbp` and `nfl_participation`. The
`game_player_stats` and `play_stats` ids are read with
`distinct_values()`, because those tables are lazy (decision 0053).

| Column | Meaning |
|---|---|
| `person_key` | the person this id identifies |
| `namespace` | concept code from §3 |
| `identifier_value` | the id as text |
| `link_method` | how the id joined its person: `native`, `same_source_row`, `draft_slot`, `name_guard`, `name_and_school`, `undrafted_name_match`, `transfer_link` or `unlinked` |
| `link_function` | the `R/` function that made the link (`link_nfl_draft`, `link_combine`, `link_recruiting`, `resolve_nfl_outcome`, `link_transfer_ids`) |
| `reused_identifier` | `reused_ids()`, extended to picks: one id on picks more than 7 draft years apart, or on two picks in one draft |
| `conflicting_link` | the id was linked to a person that another id in the same namespace also claims (§6 rule 3) |
| `first_source_table` | the first table the id was seen in |

### Person resolution

Ids are nodes and links are edges. Each connected component is one
person, under four rules:

1. **Edges.** An edge comes from one of four sources: two ids on one
   source row; a pick bridged on draft slot behind the name guard
   (`link_nfl_draft()`); a link made by `link_combine()`,
   `link_recruiting()` or `resolve_nfl_outcome()`; or a row in
   `transfer_links`. An id that a `link_*()` function nulls adds no edge,
   which matches what the pipeline concludes today.
2. **Transfers.** Two CFBD athlete ids joined by `transfer_links` are one
   person. This is the only case where one person holds two ids in one
   namespace.
3. **Conflicts.** When a gsis id is matched by name to several CFBD ids
   that `transfer_links` does not join (the 259 above), none of those
   edges is added. The gsis id stays its own person, and each of its ids
   gets `conflicting_link = TRUE`. The pipeline today does attach the gsis
   id to every one of those CFBD ids, so this is a deliberate difference.
   The slice 1 issue records the count, and the contract allows flagged
   rows only. `outcomes` is not changed.
4. **Recycled ids.** `reused_identifier = TRUE` ids knowingly merge two or
   more real people into one person (decision 0022: flag, don't split).
   The uniqueness contract exempts them and reports their count.

The contract fails if a component holds two ids from one namespace that
rules 2-4 do not explain.

### `person_key`

`person_key` is `"<namespace>:<value>"` of the component's anchor id.
Precedence, in this order:

1. CFBD athlete
2. gsis
3. pfr
4. Sports Reference
5. CFBD NFL athlete
6. CFBD recruit
7. CFBD coach

Within a namespace the lowest value wins. A key changes only when a new
link merges two people. `inst/data-model.md` says so and tells P2 readers
to join through `dimension_identifier` on a source id, which is stable,
rather than saving `person_key` values. Each release's NEWS entry lists
the keys that changed.

### `dimension_person`

One row per person:

| Column | Meaning |
|---|---|
| `person_key` | the person |
| `full_name` | display name |
| `name_source` | the source of `full_name`, in the order roster, picks, nflverse, recruiting, combine, coaches |
| `identifier_count` | how many ids the person holds |
| `merged_reused_identifier` | TRUE when the person was merged through a recycled id |

Height, weight and hometown stay out. In BFO they are qualities measured at
a time, so they belong to the membership facts (slice 3) and the
assessment facts (slice 6). Until those slices land, the old tables still
hold them.

### `fact_draft_selection`

One row per draft slot, 13,080 rows: CFBD picks 1967-2026, with nflverse
joined on slot for 2010-2026. CFBD has no rows for the 1988 and 1996 drafts,
so this table, `inst/dict/picks.yml` and its own dictionary record the gap.

| Column | Meaning |
|---|---|
| `draft_year`, `round`, `pick_in_round`, `overall_pick` | the slot |
| `selectee_person_key` | the person picked, from the first id present: CFBD athlete, gsis, CFBD NFL athlete (`nflAthleteId`, one per pick), pfr, Sports Reference. Every one of the 13,080 rows resolves |
| `nflverse_selectee_person_key` | set only when `sources_agree` is FALSE |
| `sources_agree` | FALSE on the 12 slots where the name guard still fails (see below; 115 before #243 relaxed the guard to accept benign name variants) |
| `national_football_league_club` | text until slice 3 |
| `college_team` | text until slice 3 |
| `position` | code until slice 7 |
| `side_of_ball` | `offense`, `defense`, `special_teams` (nflverse `O`/`D`/`S` become notations in slice 2) |
| `age_at_draft` | from nflverse |

On the 115 failed slots, the nflverse person is kept as a separate
`dimension_person` row. The slice 1 issue measures how many of the 115 pass
`name_variant()` or `nickname_of()`. Any that do are a candidate fix to
`link_nfl_draft()`, filed as its own F22 issue, not changed in F26.
*(Update, #243: 103 pass `name_variant()`. The F22 fix relaxed the guard to
`name_agrees()` in `R/link.R`, used by `link_nfl_draft()` and
`build_fact_draft_selection()`; 12 slots keep the separate nflverse person.)*
*(Update, #244: `link_transfer_ids()` now folds the same-person split ids
the strict name guard rejected — candidate join on surname + hometown/school,
`name_agrees()` filter, exact matches outranking variants. The identifier
contract's `source_split` exception narrowed to the persons the fold cannot
reach: those holding a CFBD non-positive placeholder id.)*

These columns stay in `picks` and `nfl_draft_picks` until their slices:
pre-draft grades (slice 6), hometown (slice 3) and the NFL career block
(slice 5). `picks.playerId` (a copy of `collegeAthleteId`) and
`picks.drafted` (always TRUE) are left out of the new table but stay in
`picks`.

### Shared machinery built in slice 1

- **Parity diff:** `data-raw/parity-snapshot.R` records each card's
  computed figure text and tables, every `ok_*` contract result, the audit
  rows, the explorer files' hashes and the `outcomes` row count, then diffs
  two snapshots. "Identical" means existing rows are unchanged; new rows
  (the slice's own audit, contract and `_schema_manifest` rows) are listed
  separately.
- **Old-query test:** `tests/testthat/test-data-model-queries.R` runs every
  example query in the 2026-12-03 `data-model.md` against the DuckDB.
- **Rename table:** `inst/ontology/renames.csv` (old table, old column,
  new table, new column, slice), rendered on the Data page.
- **Foreign-key contract:** `contract_foreign_keys()`, one rule per
  foreign key, covering both selectee keys and
  `dimension_identifier.person_key`, and wired into `contract_gate`.
- **Name-token test:** every new name split on `_` is checked against
  `inst/ontology/words.txt` (a sourced concept passes from slice 2 on).
- **Join keys:** the "Join keys & namespaces" section of
  `inst/data-model.md` is rewritten. Person-identifier namespaces go in a
  table that the test parses and compares with `dimension_identifier`;
  team, conference, draft-slot and game keys move under their own heading.

### Repo gates for slice 1

- A new file `R/identity.R` in the link stage (decision 0056 table and the
  AGENTS.md list), holding `build_dimension_identifier()`,
  `build_dimension_person()` and `build_fact_draft_selection()`
- testthat tests on the `example_*()` world, extended with a transfer, a
  recycled id, a conflicting gsis match and a pre-2004 pick, plus a
  lazy-input test
- runnable examples with `@family`
- `inst/dict/` entries for the three tables
- `data-model.md` table entries
- `audit_step()` rows
- the `duckdb_file` list in `_targets.R`
- the AGENTS.md Data table
- a NEWS entry
- `CFB2NFL_CALL_LOG` set on the build, showing 0 CFBD calls

**Decision record 0060** covers (numbered 0058 when planned; 0058 and 0059 went to the forecast framing):
- the person-resolution rules above
- the 0041 amendment: in F26, a table becomes a base table because the
  model needs it, not because a second card asks for it
- D1-D3 as decided

**Publishing:** after merge, `pb_upload` the rebuilt `cfb2nfl.duckdb` and
re-dispatch `site.yaml`, so P2 can download the tables the same day rather
than after the next Sunday run.

## 7. Slice order

Every slice claims criteria 9 (parity) and 10 (call count) and extends the
criterion 1 mapping for the tables it adds. From slice 2 on, criterion 3's
notation route also applies. Each slice that renames something also moves
its consumers (cards, explorer, `R/`) to the new names before its
compatibility views can be removed.

| Slice | Content | Criteria besides 9 and 10 | Refresh risk |
|---|---|---|---|
| 1 | person, identifier, draft selection, plus the shared machinery, `model.yml` and the semantic map for those tables | 2, 3, 4, 5, 11 (map only) | none (derived; 0 calls logged) |
| 2 | `cfb.ttl` (BFO alignment, ROBOT + ELK, the vocabulary moved from the issue) and the table/column mapping in `model.yml` for every published table (`nfl_pbp` as column groups), `write_ontology_ttl()`, the completeness and `cfb.ttl`-diff tests, the Data page link, the semantic map replacing the ERD widget | 1, 3, 11 | none |
| 3 | season, organization, place, memberships | 1-6 | `roster`/`coaches` splice by season (0034) |
| 4 | game, team-in-game, play | 1-6 | `/games` and `plays` splices; `plays` stays lazy |
| 5 | the six statistic tables, with game team statistics split into single measures | 1-6 | `play_stats` per-game replace (0045); NFL splice (0049) |
| 6 | assessments | 1-6 | recruiting splice + re-dedupe |
| 7 | `dimension_concept`, including the `stat_taxonomy` label fixes ("Quarterback hurries", "(yards)"), with their card figure text re-rendered as a listed parity exception | 1-3, 6 | none |
| 8 | the F23 table renames | 1, 5 | NFL splice (0049) |
| 9 | `person_season`, labels out of `ps_change`, `contract_timing()`. First step: confirm no model reads the four label columns | 1, 7 | `refresh-outcomes.R` |
| 10 | semantic-layer views, the last consumer moves, removal of the compatibility views, the closing decision record with before/after counts | 6, 8 | none |

**Merge order:** slice 1, then slice 2, then 3-10 in order. Slice 2 maps
slice 1's tables. Slices 3-6 and 8 each state their expected CFBD call
count against the logged baseline and do a `data-current.yaml` (or
`refresh-nfl.R`) dry run before merge.

**Tracking:** one issue per slice (#190-#199, slice n = #189+n). Each carries `Feature: F26` with its
criteria and the `constraint:trust` and `goal:G2` labels. #162 stays the
parent, with the slice checklist, and gains `goal:G2`.

## 8. Decisions (user, 2026-12-03)

- **D1. Physical form:** slice 1's derived base tables are DuckDB-only,
  like `ps_change`, built in track mode from published tables, with no new
  parquet upload. Later slices that replace a *raw* published table keep a
  parquet (decision 0018).
- **D2. `nfl_players` crosswalk:** only edges inside published tables. The
  live `load_players()` download stays out of person resolution. Slice 1
  measures how many pfr ids it would resolve, and if that gain matters,
  publishing `nfl_players` becomes its own issue.
- **D3. People outside the college data:** included. Every published id
  resolves, and analyses filter on a CFBD identifier.
- **D4. Compatibility window:** one release after each rename, then
  removal. This is criterion 5's minimum and the default; it can be
  changed per slice.

- **D5. Definition source (user, 2026-12-07):** `inst/ontology/model.yml`
  is the hand-edited source of classes, definitions, relationships and
  table/column mappings. `cfb.ttl`, the semantic map's data file and the
  foreign-key contract are generated from it (`write_ontology_ttl()`,
  slice 2 for the Turtle). Nobody hand-edits Turtle; ROBOT + ELK checks the
  generated file. This replaces earlier wording that `cfb.ttl` is the source
  of truth. The semantic map (a new F26 criterion) starts in slice 1.

## 9. Issues outside F26

- `exhausted_undrafted` (`R/outcomes.R`) vs `eligibility_exhausted`
  (`R/career_end.R`): document the difference in `inst/dict/outcomes.yml`.
  This is F22's (`Feature: F22`), not F26's.
- If any of the 115 failed slots pass `name_variant()`, a `link_nfl_draft()`
  fix (F22), measured in slice 1. *(Done: issue #243, `name_agrees()`.)*

Folded into slices: the `stat_taxonomy` labels (slice 7), the label-column
check (slice 9) and the 1988/1996 gap (slice 1).
