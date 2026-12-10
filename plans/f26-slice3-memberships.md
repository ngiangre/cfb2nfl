# F26 slice 3 (#192): seasons, organizations, places and memberships (Implementation Plan)

> **For agentic workers:** steps use checkbox (`- [ ]`) syntax for tracking.
> Work task by task, test first; tick boxes as they land.

**Issue:** #192 (`Feature: F26`, `goal:G2`, `constraint:trust`). Parent #162.
**Design:** `plans/ontology-data-model.md` sections 3, 4 and 7 are the spec;
this file is the build order. When the two disagree, fix the design doc first.
**Status:** slice 3a built on feat/f26-slice3a-organizations; 3b not started (2026-12-09).

**Goal:** Replace `teams`, `conference_tiers`, `roster`, `coaches`,
`nfl_rosters` and `nfl_rosters_weekly` with six star-schema tables, in two
PRs so the risky one (the spliced membership facts) is reviewed alone.

| Part | Tables | Physical form | Refresh risk |
|---|---|---|---|
| 3a | `dimension_season`, `dimension_organization`, `dimension_place`, `fact_organization_membership` | DuckDB-only (D1), built in track mode | none (derived; 0 calls) |
| 3b | `fact_membership_season`, `fact_membership_week` | **parquet**, published on `data-latest`; replace the raw files | `roster`/`coaches`/`nfl_rosters`/`nfl_rosters_weekly` splices (0034, 0049) |

**Criteria claimed:** 1-6 for these tables (1 = ontology mapping, 2 = table
kinds and foreign keys, 3 = spelled-out names, 4 = identifier crosswalk,
5 = compatibility window, 6 = fewer tables and columns), plus 9 (parity) and
10 (call count) in both parts.

**Cost:** 0 CFBD calls for both parts (track-mode rebuilds, logged with
`CFB2NFL_CALL_LOG`). 3b changes how refresh writes parquet but not what it
pulls; the logged call count must equal the pre-slice count.

**Branches:** `feat/f26-slice3a-organizations`, then
`feat/f26-slice3b-memberships` (cut from `main` after 3a merges).

---

## Facts the engineer needs

- Slice 1 built `dimension_identifier` / `dimension_person` **in track mode
  from the cleaned tables**, and `person_key` changes when a link merges two
  people. So a parquet fact must **not** carry `person_key`: that would make
  `roster.parquet`'s replacement depend on a table derived from it
  (circular) and bake an unstable key into a published file. 3b's parquet
  carries the source id as `(identifier_namespace, identifier_value)`, and
  the DuckDB exposes `person_key` by joining `dimension_identifier` (see
  Task 9). Decision 0060 already tells P2 to join on a source id.
- `roster` is spliced by season (`splice_seasons(..., "season", ...)` in
  `_targets.R`, decision 0034); `coaches`, `teams` and `picks` are written
  whole; `nfl_rosters` and `nfl_rosters_weekly` splice with the NFL tables
  (0049). A merged parquet has **one grain per file**, so the three
  season-grain tables stack into one file with a `role` column, and the
  splice must replace only the rows of the pulled season **and source**.
  `splice_seasons()` aborts if a season shrinks below 50%; that guard must
  be applied per role, not to the stacked file.
- `compatibility_views()` (`R/duckdb.R`) only supports one-to-one table
  renames with column renames. Merging three tables into one fact needs a
  view defined by SQL (a filter on `role` plus the old column names), so
  Task 8 extends `renames.csv` / `compatibility_views()` with an optional
  `filter` column. Old names keep running for one release (D4).
- `conference_tiers` is derived in-pipeline from `player_stats`
  (`build_conference_tiers()`, decision 0017), has a published parquet, and
  its coverage contract (`season_coverage`) must keep passing.
- `teams.conference` is the **current** conference only. Season-correct
  conference membership is `conference_tiers` plus `coaches.conference`;
  `fact_organization_membership` is where it becomes real, so 3a must not
  copy `teams.conference` into a season-keyed table.
- Hometowns appear in `roster` (`home_city`, `home_state`) and `picks`
  (`hometownInfo_*`, with latitude, longitude, county FIPS and country);
  venues and school towns appear in `teams` (`venue`, `city`, `state`,
  `latitude`, `longitude`, decision 0047) and `games` (`venueId`,
  `venue_name`, slice 4). `nfl_rosters.college` and `nfl_draft_picks.college`
  are organization names, not places.
- Team names are the join key between `teams`, `roster.team`,
  `coaches.school`, `picks.collegeTeam`, `nfl_draft_picks.college` and
  `combine.school` (a crosswalk exists: `link_school_key()`). NFL clubs are
  abbreviations (`nfl_team`, `team`, `draft_club`). Resolving these to one
  organization is the risky part of 3a (Task 3).
- Lazy tables (`plays`, `play_stats`, `game_player_stats`) carry team names
  too, but slice 4 and 5 move them. 3a only **adds** `organization_key`
  resolution helpers they will use; it does not touch them.
- Measure before building (record in #192): distinct team strings per
  source, how many resolve to one `teams` row, how many do not; rows in
  `roster`, `coaches`, `nfl_rosters`, `nfl_rosters_weekly`; distinct
  hometown strings and how many carry coordinates.

---

## Design decisions to ratify (user, before Task 1)

- **D6. One place table.** `dimension_place` holds every place, whatever
  its role (a stadium, a school's town, a hometown, an NFL club's city).
  *Decided 2026-12-09 (user):* a place that is the same entity appears once,
  and the role lives on the fact that points at it (`venue_place_key` on an
  organization, `hometown_place_key` on a membership). A stadium and the
  town it is in are two places (different `place_type`), joined by a
  `located_in_place_key` self-reference, not collapsed.
- **D7. Place identity.** A place is keyed by
  `(place_type, country, state, city, name)` normalised (trimmed, case
  folded for the key only). Coordinates are an attribute, never part of the
  key, because roster hometowns have none and picks' are strings. Two
  places that differ only by a spelling the normaliser cannot reconcile stay
  two rows and are counted in the contract output, not guessed together
  (decision 0013's stance). `ambiguous_place` is flagged when one key has
  more than one distinct coordinate pair.
- **D8. Organization identity.** One `organization_key` per program or club,
  of `organization_type` `college_football_program`,
  `national_football_league_club`, `conference` or `league`. Colleges key on
  CFBD `team_id` when present, else on the crosswalked name; NFL clubs on
  the nflverse abbreviation (relocations such as OAK/LV are one club with a
  `valid_from` / `valid_to` note, not two keys). **Open:** whether a
  conference is an organization (recommended: yes, so
  `fact_organization_membership` is program-in-conference; the design doc
  already reads `conference_tiers` that way) or a concept (slice 7).
- **D9. Role vocabulary.** `role` in `fact_membership_season` is spelled out:
  `college_player`, `college_head_coach`, `national_football_league_player`.
  Coded values move to `dimension_concept` in slice 7, so 3b stores the
  spelled-out text and declares it in `model.yml` with a note.
- **D10. Membership-season key.** `(identifier_namespace, identifier_value,
  organization_key, season, role)`. A transfer's two stints in one season
  are two rows (the grain today). A head coach with two jobs in a season is
  two rows. The key is unique by contract; duplicates are reported, not
  dropped.
- **D11. Season dimension.** `dimension_season` is `(league, season, week)`
  with `week` null for a season row, built from `_meta`, `games` (regular
  and postseason weeks) and `nfl_rosters_weekly`. It carries
  `is_completed`, `is_current`, `draft_class_year` and
  `first_draft_eligible_season`-style flags only if an existing builder
  already computes them (`R/seasons.R`); no new logic.

---

## Part 3a: dimensions and organization membership (DuckDB-only)

### Task 0: Scope check and baselines

- [ ] File the 3a/3b split in #192 (a checklist of the two PRs) and record
  D6-D11 in the issue once ratified.
- [ ] Take the **parity baseline**: `git worktree` of `main`,
  `data-raw/parity-snapshot.R --out before` (Task 1 of slice 1 built it),
  kept in the gitignored `parity/` directory. One baseline serves 3a and
  3b; 3b re-snapshots after 3a merges.
- [ ] Run the measurements listed under "Facts" and record them in #192.
- [ ] `feature-reviewer` is not needed (the card is unchanged); run
  `task-reviewer` on this plan against F26 before Task 1 and apply findings.

### Task 0 results (2026-12-09, DuckDB at `main` 03fd659)

Parity baseline: `parity/before-slice3.rds` (1,810 facts).

| Source (column) | Distinct strings | Rows | Strings in `teams` | Rows in `teams` |
|---|---:|---:|---:|---:|
| `roster.team` | 391 | 336,666 | 391 | 100% |
| `coaches.school` | 220 | 12,564 | 220 | 100% |
| `picks.collegeTeam` | 423 | 13,080 | 423 | 100% |
| `recruiting.committed_to` | 259 | 37,163 | 258 (1 null) | 37,159 |
| `combine.school` | 313 | 5,710 | 227 | 4,954 (87%) |
| `nfl_draft_picks.college` | 271 | 4,350 | 183 | 3,252 (75%) |
| `nfl_rosters.college` | 1,434 | 46,323 | 371 | 33,199 (72%) |

- The CFBD-fed college names all resolve. The nflverse-fed ones do not:
  `nfl_rosters.college` holds multi-school strings ("Old Dominion; Penn
  State") and non-FBS schools; `combine.school` uses Sports-Reference
  spellings ("Texas-El Paso", "West. Michigan"). `link_school_key()` covers
  the combine; `nfl_rosters.college` and `nfl_draft_picks.college` need a
  split on `;` and a decision on which school is the membership
  (recommended: the last listed, and the rest recorded only as null-key
  rows). Those are a person's college, so they feed a draft or NFL-roster
  attribute, not a `college_player` membership: the unresolved share is
  an NFL-side attribute, not lost roster rows.
- NFL clubs: 39 strings in `nfl_rosters.nfl_team`, 32 in
  `nfl_rosters_weekly.team`, 37 in `draft_club` (relocations and
  historical abbreviations explain the gap).
- `teams`: 1,868 rows, all with `team_id`; 664 coordinates, 674 venues.
- Conferences: `conference_tiers` has 54, only 44 of them a current
  `teams.conference`; 34 `coaches.conference` values are not in
  `conference_tiers`. With conferences as organizations (decided), each of
  these needs an organization row, so 3a must reconcile the two lists
  (the 34 are likely independents, historical conferences and name
  variants; list them in the first test).
- Hometowns: 11,295 distinct roster towns (319,393 of 336,666 rows have a
  city) and 1,859 distinct pick towns (3,978 of 13,080 picks). Picks carry
  coordinates for 3,900 of 3,978 (98%), FIPS for 3,897 and country for all;
  roster carries none. Of 11,455 roster city-state pairs, 1,843 occur in
  picks, and 1,781 could take coordinates from them (about 16% of roster
  towns). 1,399 roster city names occur in more than one state, so D7 must
  key on state, and a roster town cannot be geocoded from a city name alone.

Consequences for the plan: D7's `coordinate_source` is needed (most roster
towns will have none); NFL-side school strings need a split rule before
Task 3; the conference list needs reconciling before Task 5.

### Task 1: Extend the example world

- [ ] In `R/examples.R`, add, without changing existing expected counts:
  a team whose name differs between `roster.team` and `teams.team`
  (crosswalk case); an NFL club that relocated; a hometown with and without
  coordinates; a hometown whose city name exists in two states; a school
  town and a stadium in the same city; a conference realigned between two
  seasons.
- [ ] Update `test-example-data.R` for the additions only.

### Task 2: `build_dimension_place()` (test first)

New builder in a new `R/organizations.R` (**link stage**; add to the
decision 0056 table and the AGENTS.md layer list in Task 10).

- [ ] Tests: one row per D7 key; the same hometown from `roster` and
  `picks` is one row; a stadium and its town are two rows with the
  `located_in_place_key` link; a city in two states is two rows;
  `ambiguous_place` flagged on conflicting coordinates; coordinates parsed
  from picks' strings; NFL club city included; empty and `"NA"` strings are
  null, not a place.
- [ ] Columns (spelled out): `place_key`, `place_type`
  (`stadium`, `city`, `hometown`... only types the data supports),
  `place_name`, `city`, `state`, `country`, `county_fips`, `latitude`,
  `longitude`, `coordinate_source`, `located_in_place_key`,
  `ambiguous_place`.
- [ ] Contract `contract_dimension_place()`: `place_key` unique and
  non-null; every `located_in_place_key` resolves; latitude and longitude
  within range; the count of `ambiguous_place` rows reported, not failed.

### Task 3: `build_dimension_organization()` (test first)

- [ ] Tests: every `teams` row is one organization; a roster team name
  resolves through the crosswalk (`link_school_key()`); an unresolved name
  becomes an `unresolved_organization` row only when a fact needs it, with a
  count reported by the contract; NFL clubs resolve from `nfl_team`,
  `team` and `draft_club` abbreviations; a relocation is one key.
- [ ] Columns: `organization_key`, `organization_type`, `organization_name`,
  `mascot`, `abbreviation`, `classification`, `college_football_data_team_number`,
  `primary_color`, `alternate_color`, `logo_light`, `logo_dark`
  (display-only, decision 0008), `venue_place_key`, `home_place_key`,
  `current_conference_organization_key`.
- [ ] A source-name to `organization_key` crosswalk helper
  (`organization_key_for(name, source)`) that slice 4 and 5 reuse; it
  returns NA, never a guess, for an unresolved name.
- [ ] Contract `contract_dimension_organization()`: key unique; every
  foreign key resolves; **every distinct team string in `roster`, `coaches`,
  `picks`, `nfl_rosters` and `nfl_rosters_weekly` resolves or is counted**
  (the silent-row-loss guard); coverage recorded against the baseline.

### Task 4: `build_dimension_season()` (test first)

- [ ] Tests on the toy world: season rows for `college` and
  `national_football_league`; week rows only where a source has weeks;
  `is_current` and `is_completed` agree with `R/seasons.R`.
- [ ] Contract `contract_dimension_season()`: `(league, season, week)`
  unique; every season in any published season-keyed table is present
  (reuses the `season_coverage` idea, no new rule).

### Task 5: `build_fact_organization_membership()` (test first)

Replaces `conference_tiers` and the copied conference columns.

- [ ] Tests: one row per `(organization_key, season)` for a program with
  its conference organization, tier and `tier_label` spelled out
  (`power`, `group_of_five`, `football_championship_subdivision_and_below`;
  concept codes move in slice 7); a conference that drops FBS football keeps
  its earlier rows; the Pac-12 collapse and the Big East to AAC rename
  produce the same tiers as `conference_tiers` today.
- [ ] Source: `conference_tiers` (conference-season tier) joined with
  `coaches.conference` and `roster`/`player_stats` conference-by-team-season
  evidence. State in the test which source wins when they disagree and
  count disagreements in the contract output.
- [ ] Contract `contract_fact_organization_membership()`: key unique;
  every foreign key resolves; **row parity with the `conference_tiers`
  coverage contract** (each season through the last completed one).
- [ ] `conference_tiers` stays a published parquet in 3a (it is the
  pipeline's own derived input, decision 0017). 3a exposes the new table
  beside it; the `conference_tiers` compatibility view in the DuckDB is
  decided in Task 8.

### Task 6: Semantic model and names (before Task 7's foreign keys)

- [ ] `model.yml`: classes (`organization`, `college_football_program`,
  `national_football_league_club`, `conference`, `place`, `season`),
  properties, the four tables with all columns mapped, and foreign keys.
  Anchor every new class in BFO via the existing parent chain
  (organization is a BFO `object aggregate`/`organization` per slice 2's
  rules; place is a `site`; season a `temporal region`). Regenerate
  `cfb.ttl` with `write_ontology_ttl()` and run ROBOT; commit both.
- [ ] Add unlisted words to `inst/ontology/words.txt`; the name-token test
  must pass.
- [ ] `inst/dict/<table>.yml` for each new table.

### Task 7: Pipeline wiring (3a)

- [ ] Targets `dimension_place`, `dimension_organization`,
  `dimension_season`, `fact_organization_membership`, each with an
  `audit_step()` row and an `ok_*` contract wired into `contract_gate`.
- [ ] Add to the `duckdb_file` table list and `inst/data-model.md` (tables
  and the generated ERD block).
- [ ] Roxygen with `@family`, `@return`, `@param`, `\dontrun{}` examples on
  toy input; `devtools::document()`; commit `man/`.
- [ ] No parquet is added (D1). `teams` and `conference_tiers` keep their
  parquet in 3a.

### Task 8: Compatibility, consumers, parity (3a)

- [ ] `teams` and `conference_tiers` stay as published base tables in 3a
  (removing them would be a breaking rename with consumers still on them).
  **Decision:** the physical removal of `teams` happens in 3b's PR together
  with the move of its ~28 `R/` and 21 vignette consumers, so there is one
  consumer move, not two. 3a therefore adds tables only.
- [ ] Old-query test (`test-data-model-queries.R`) passes unchanged.
- [ ] Parity diff against the baseline: existing rows identical, new rows
  listed in #192. `outcomes` row count unchanged.
- [ ] `CFB2NFL_CALL_LOG` track-mode run: 0 CFBD calls; contract gate passes.

### Task 9: Verify and ship 3a

- [ ] `devtools::test()`, `devtools::check()` clean, `check_cards_style()`,
  `air format .`.
- [ ] Site render from a plain-path copy; the semantic map shows the new
  classes and tables.
- [ ] NEWS entry; decision record `0064` (D6-D11, counts, the crosswalk
  coverage numbers, the 0041 amendment applied to dimensions).
- [ ] `task-reviewer` on the branch diff; PR
  `feat(data): season, organization and place dimensions (F26 slice 3a)`;
  CI green; squash-merge.
- [ ] After merge: build the DuckDB from published tables,
  `piggyback::pb_upload("data/cfb2nfl.duckdb", tag = "data-latest",
  overwrite = TRUE)`, dispatch `site.yaml` with the `gh` R package.

---

## Part 3b: membership facts (parquet) and retiring the raw tables

### Task 10: Schema and the splice design (before code)

- [ ] Write the 3b schema into this file, then get it reviewed. Proposed
  columns for `fact_membership_season`: `identifier_namespace`,
  `identifier_value`, `organization_key`, `season`, `role`, plus
  role-specific attributes that stay null elsewhere only if few
  (`class_year`, `position`, `height`, `weight`, `jersey_number`,
  `hometown_place_key`, `years_experience`, `status`, `rookie_season`,
  `head_coach_games`, `head_coach_wins`, `head_coach_losses`).
  **Alternative to rule out explicitly:** keep wins/losses/SRS/SP+ out of
  the membership fact (they are team-season measures, slice 5's
  `statistic_team_season`). Recommended: yes, out. 3b keeps the coach row's
  identity and `games`/`wins`/`losses` only until slice 5 takes them, and
  the compatibility view reads them from the legacy source in the meantime
  (so 3b never loses a column).
- [ ] The person's name, hometown strings and `college` text are **not** on
  the fact: name is on `dimension_person`, hometown a `hometown_place_key`,
  college an organization key.
- [ ] Decide the splice rule: `splice_seasons()` gains an optional
  `within = "role"` argument so a pull replaces
  `(season, role)` rows only; the shrink guard runs per role; the schema
  check compares the stacked schema. Tests first on a toy parquet.
- [ ] `fact_membership_week`: `(identifier_namespace, identifier_value,
  organization_key, season, week)` with `status` spelled out (`active`,
  `development_practice_squad`, `inactive`, `reserve`, `cut`, `traded`...;
  the abbreviation survives as `skos:notation` in `cfb.ttl`, slice 2's
  rule). Separate parquet; spliced by NFL season (`splice_nfl_play`-style).

### Task 11: Cleaners and raw targets

- [ ] `clean_roster()`, `clean_coaches()`, `clean_nfl_rosters()` keep
  their current output (the contracts depend on it) and a new
  `build_fact_membership_season()` maps those three cleaned frames to the
  fact. **Do not change ingest**: the call count must not move.
- [ ] Targets `fact_membership_season_file` and
  `fact_membership_week_file` (`parquet_asset()`, `format = "file"`), with
  `raw_*` readers, following the pattern in `_targets.R`. In refresh mode
  they are built from the freshly cleaned frames and spliced; in track
  mode they read the published parquet (decision 0018: parquet == DuckDB ==
  dict).
- [ ] **Publish order (AGENTS.md rule):** run the refresh and upload the new
  parquet to `data-latest` **before** merging, else a fresh track-mode
  build cannot find the file. The old `roster`, `coaches`, `nfl_rosters`,
  `nfl_rosters_weekly` and `teams` files stay on the tag until the merge
  deploys, then are removed.
- [ ] The cleaned legacy frames now become **in-pipeline intermediates**
  (derived in refresh mode from the cleaned source) rather than published
  parquet. Track mode must reconstruct them from the fact for consumers not
  yet moved; Task 12 removes the need.

### Task 12: Move the consumers

The expensive step. Roster, coaches and teams are read by `outcomes`,
`career`, `model_table`, `team_season`, the explorer, 35 vignettes and the
contracts.

- [ ] Add reader helpers in `R/` (`membership_roster()`, `membership_coaches()`,
  `membership_nfl_roster()`) that return the old column shape from the fact
  and the dimensions; move consumers to them **before** changing their
  logic, so each move is a pure refactor checked by the parity diff.
- [ ] Order: contracts, then `outcomes`/`career`/`model_table`, then
  `teams.R`, then explorer, then cards (re-render each touched card;
  commit its thumbnail and sidecar, criterion 9).
- [ ] `drop_pre_enrollment()` and `reused_ids()` read the roster; they keep
  working on the helper output, with their tests unchanged.
- [ ] Update `data-raw/refresh*.R`, `data-current.yaml`,
  `data-refresh.yaml` and `refresh-outcomes.R --roster` to the new files.
- [ ] Update `R/examples.R` (`example_roster_raw()` etc. stay as the raw
  inputs; add the fact to `example_target()` paths) and
  `example_duckdb()`.

### Task 13: Compatibility and counts

- [ ] Extend `renames.csv` with a `filter` column and
  `compatibility_views()` to emit
  `CREATE VIEW roster AS SELECT ... FROM fact_membership_season WHERE role = 'college_player'`
  (joined to `dimension_organization`, `dimension_place` and
  `dimension_identifier` to restore `team`, `home_city`, `home_state`,
  `playerId`). Same for `coaches`, `nfl_rosters`, `nfl_rosters_weekly`,
  `teams` and `conference_tiers`. Tests: the views return the old columns
  and row counts exactly.
- [ ] The frozen 2026-12-03 `data-model.md` queries still run (Task 8 of
  slice 1's test).
- [ ] Old-name to new-name table rows for every renamed table and column
  appear on the Data page.
- [ ] Record base-table and column counts before and after (criterion 6),
  excluding `nfl_pbp` and `nfl_participation` and views, and the DuckDB
  size.

### Task 14: Refresh verification (criterion 10)

- [ ] Dry runs with `CFB2NFL_CALL_LOG` set, each compared to the logged
  baseline for the same selector: `data-current.yaml` equivalent
  (`CFB2NFL_REFRESH_SEASONS=current`), `refresh-historical.R <one past
  season> --yes` (no `--publish`), `refresh-nfl.R` (must still refuse to
  publish if a non-NFL parquet changes; its check lists parquet by name, so
  update the list), `refresh-outcomes.R --roster --no-pull`.
- [ ] A splice test with a pulled season: only that season's rows change,
  per role; an aborted pull (schema change, shrink below 50% in one role)
  leaves the published file untouched.
- [ ] Re-run the parity diff against the baseline: figure text, tables,
  `ok_*` results, audit rows (renamed steps listed separately), explorer
  hashes and the `outcomes` row count identical.

### Task 15: Record and ship 3b

- [ ] Decision `0065`: the fact schemas, why parquet carries source
  identifiers not `person_key`, the per-role splice rule, counts before and
  after, the removal of five published files.
- [ ] NEWS entry (user-facing: new file names, the compatibility window,
  old-to-new table); AGENTS.md Data table rows and the refresh paragraph;
  decision 0056 table for any new `R/` file; `inst/data-model.md`; dicts;
  `man/`.
- [ ] `vignette-reviewer` on touched cards; `task-reviewer` on the diff;
  `air format .`; `devtools::check()` clean.
- [ ] Order: refresh and publish the new parquet, open the PR, CI green,
  squash-merge, confirm the site deploy, then remove the old files from the
  `data-latest` tag and tick #192 with `sync_feature_tasks()`.
- [ ] The old tables' compatibility views stay for one release (D4);
  removal is slice 10 (#199).

---

## Risks

| Risk | Mitigation |
|---|---|
| A team string fails to resolve and rows silently drop | Task 3 contract counts unresolved strings per source against the baseline; facts keep rows with null `organization_key` rather than dropping them |
| Stacking three season-grain tables breaks the splice's season-shrink guard | Per-role guard and schema check (Task 10), tested on a toy parquet |
| Parquet publish before merge is forgotten | Task 11 publish-order item; `site.yaml` would fail loudly on a missing file |
| `person_key` instability leaking into a published file | Parquet carries source ids only (Facts); a test asserts no `person_key` column in either parquet |
| Place normaliser merges two real places | D7: no guessing; ambiguous keys are flagged and counted |
| 3b is too large for one PR | Task 12 is a pure refactor in steps; if the parity diff cannot be kept clean, split coaches and NFL memberships into 3b and 3c |

## Out of scope

Games, plays and team-in-game rows (slice 4); statistic tables and moving
coach wins/SRS/SP+ (slice 5); assessments, recruiting and combine places
(slice 6); concept codes (slice 7); changing what CFBD or nflverse calls
a refresh makes.
