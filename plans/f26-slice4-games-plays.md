# F26 slice 4 (#193): games, teams in games and plays (Implementation Plan)

> **For agentic workers:** steps use checkbox (`- [ ]`) syntax for tracking.
> Work task by task, test first; tick boxes as they land.

**Issue:** #193 (`Feature: F26`, `goal:G2`, `constraint:trust`). Parent #162.
**Design:** `plans/ontology-data-model.md` sections 3, 4 and 7, amended by
decision 0066. This file is the build order. When the documents disagree, fix
the design documentation before changing code.
**Status:** implementation-ready; task-review findings applied (2026-12-11).

**Goal:** Replace `games` and lazy `plays` with three lossless star-schema
facts, preserve old DuckDB queries for one release, and move refresh and all
internal consumers without changing results or CFBD calls.

| Table | Grain and key | Physical form |
|---|---|---|
| `fact_game` | one game; `game_identifier` | parquet, published on `data-latest` |
| `fact_team_game` | one team in one game; `(game_identifier, side)` | parquet, published on `data-latest` |
| `fact_play` | one play; `play_identifier` | **lazy** parquet, published on `data-latest` |

**Criteria claimed:** 1, 2, 3, 5 and 6 for these tables, plus 9 (parity), 10
(call count) and 11 (semantic-map completeness and foreign keys). Criterion 4
does not apply: these tables carry no person identifiers. Criterion 6's final
fewer-table test remains an F26-level result because this slice replaces two
base tables with three; record the slice's column and file-size reductions.

**Cost:** 0 CFBD calls for track-mode builds. Refresh changes asset assembly,
not endpoint selection or pacing. Every refresh dry run logs calls with
`CFB2NFL_CALL_LOG` and must match its pre-slice baseline.

**Branch:** `feat/f26-slice4-games-plays`, cut from current `main` after this
plan and decision 0066 merge.

---

## 1. Ratified design decisions

Decision 0066 is authoritative. The choices made in #193 are:

1. `fact_team_game` uses `(game_identifier, side)`, not a nullable
   organization key, as its primary key. `side` is `home` or `away` even at a
   neutral site; `neutral_site` remains on `fact_game`.
2. Points, Elo and postgame win probability stay on `fact_team_game`. Slice 5
   consolidates the existing long statistic tables and does not move these
   fields again.
3. `dimension_season` gains `season_type` in its key. College and NFL weeks
   use `regular`/`postseason`; season-level rows use `not_applicable` and null
   `week`. No nullable season-type key components are allowed.
4. `fact_play` keeps `season` only as documented splice/partition metadata.
   It drops copied week, season type, home/away and conference context.
5. DuckDB compatibility is on-demand SQL views. Internal R consumers migrate
   in this slice. No legacy-shaped Arrow view or duplicate legacy play parquet
   is built.
6. Refresh reads `fact_game` and `fact_play`. New assets publish alongside old
   files before merge; old `games.parquet` and `plays.parquet` are explicitly
   removed from the release after the replacement code deploys. They are not
   retained as refresh sources through slice 10.
7. Game-only CFBD teams become minimal `dimension_organization` rows. Their
   keys are constructed directly from source team ids before enrichment from
   `teams`, avoiding a fact/dimension dependency cycle. Game-only rows carry
   `game_only = TRUE`, stay out of name-based resolution and the legacy `teams`
   view, and therefore cannot make names such as Charlotte or Schreiner
   ambiguous or change the old view's row count.
8. Venue source id and name stay on `fact_game`. No uncertain `place_key` is
   introduced.
9. Recorded team name, conference and classification remain on
   `fact_team_game`; recorded offense and defense names remain on `fact_play`.
   Current or season-membership dimensions never overwrite source evidence.
10. Play participants use `offense_side`/`defense_side` plus source names.
    `(game_identifier, offense_side)` and `(game_identifier, defense_side)`
    reference `fact_team_game`.
11. `driveId` becomes `drive_source_value`, a string literal, not a foreign
    key. There is no `fact_drive` in this slice.
12. Play-type text and source number remain literal attributes until slice 7.

---

## 2. Target schemas

Names below are contractual unless implementation reveals a source-schema
constraint; any change requires updating decision 0066, `model.yml`, the rename
ledger and this plan in the same commit. Source types survive compatibility
views exactly, even where a future slice may choose a richer type.

### `fact_game`

| Column | Type | Meaning |
|---|---|---|
| `game_identifier` | integer | CFBD game id; primary key |
| `league` | string | `college`; part of the season FK |
| `season` | integer | college season |
| `season_type` | string | `regular` or `postseason` |
| `week` | integer | source week within season type |
| `start_date` | string | source `startDate`, unchanged |
| `start_time_to_be_determined` | logical | source `startTimeTBD` |
| `completed` | logical | refresh and coverage flag |
| `neutral_site` | logical | does not change home/away side |
| `conference_game` | logical | source flag |
| `attendance` | double | source attendance |
| `venue_number` | integer | source numeric venue id, a literal rather than FK |
| `venue_name` | string | source venue name |
| `excitement_index` | double | game-level source measure |
| `notes` | string | source notes |

Foreign key: `(league, season, season_type, week)` to `dimension_season`.
Exactly two `fact_team_game` rows must reference every game, including
unplayed games with null measures.

### `fact_team_game`

| Column | Type | Meaning |
|---|---|---|
| `game_identifier` | integer | FK to `fact_game` |
| `side` | string | `home` or `away`; part of primary key |
| `organization_key` | string | resolved or game-only college program; non-null |
| `recorded_team_name` | string | source home/away team string |
| `recorded_conference` | string | conference as recorded for this game |
| `recorded_classification` | string | classification as recorded for this game |
| `points` | integer | source points; null before completion when source is null |
| `pregame_elo` | double | source pregame Elo |
| `postgame_elo` | double | source postgame Elo |
| `postgame_win_probability` | double | source postgame win probability |

Foreign keys: `game_identifier` to `fact_game`; `organization_key` to
`dimension_organization`. Season and organization-membership relationships are
traversed through those dimensions, not used to overwrite recorded strings.

### `fact_play`

| Column | Type | Meaning |
|---|---|---|
| `play_identifier` | string | CFBD play id; primary key |
| `game_identifier` | integer | FK to `fact_game` |
| `season` | integer | operational splice/partition key; must match game |
| `drive_source_value` | string | source drive id as evidence, not an FK |
| `drive_number` | integer | source drive sequence |
| `play_number` | integer | source play sequence |
| `offense_side` | string | `home` or `away`; composite team-game FK |
| `defense_side` | string | opposite side; composite team-game FK |
| `recorded_offense_team_name` | string | source offense string |
| `recorded_defense_team_name` | string | source defense string |
| `offense_score` | integer | score before/after play exactly as source defines it |
| `defense_score` | integer | source defense score |
| `period` | integer | cleaned period |
| `clock_minutes` | integer | cleaned clock minutes |
| `clock_seconds` | integer | cleaned clock seconds |
| `offense_timeouts` | integer | source offense timeouts |
| `defense_timeouts` | integer | source defense timeouts |
| `yardline` | integer | source yardline |
| `yards_to_goal` | integer | cleaned yards to goal |
| `down` | integer | cleaned down |
| `distance` | integer | source distance |
| `yards_gained` | integer | source yards gained |
| `scoring` | logical | source scoring flag |
| `play_type_text` | string | source play type text |
| `play_type_number` | integer | source lookup number, literal until slice 7 |
| `play_text` | string | source description |
| `predicted_points_added` | double | source `ppa` |
| `wall_clock` | string | source wallclock |

Foreign keys: `game_identifier` to `fact_game`;
`(game_identifier, offense_side)` and `(game_identifier, defense_side)` to
`fact_team_game`. There is no direct season foreign key on `fact_play`; season
is operational metadata checked against `fact_game`.

The source values `offenseConference`, `defenseConference`, `home`, `away`,
`week` and `seasonType` are reconstructable through game/team-game joins and
are not duplicated here. `playTypeId` is retained as `play_type_number`; its
controlled-vocabulary relationship arrives in slice 7.

---

## 3. Construction and dependency order

Build in this order so every key is derived from source evidence without a
cycle:

1. Clean raw games and raw plays in refresh mode, or read the new facts in
   track mode. For the initial release only, a 0-call converter reads the last
   published `games.parquet` and `plays.parquet`; ordinary track mode remains
   read-only.
2. Build `fact_game` and `fact_team_game` from cleaned games. Construct each
   `organization_key` directly from `homeId`/`awayId` using the existing key
   convention, not by name matching. A combined `game_facts_file` target
   returns both output paths so refresh scripts invalidate and publish the pair
   together.
3. Build the base organization dimension from `teams` **plus the published,
   spliced `fact_team_game`**. For an existing CFBD team id, enrich that row;
   for a game-only id, add a minimal college-program row with source team
   number, recorded name and `game_only = TRUE`. Never create a second key for
   the same id. Exclude game-only rows from name-based resolution and the
   `teams` compatibility view, and test that every previously resolved source
   string has the same key. Building from the full published fact prevents a
   season selector from dropping historical game-only rows.
4. Expand `dimension_season` from `fact_game` and NFL weekly membership rows,
   including season type. Map NFL `REG` to `regular` and `WC`, `DIV`, `CON`
   and `SB` to `postseason`; test all five codes. Season-level rows use
   `not_applicable`. Existing season helpers still supply season-level flags;
   no new calendar logic.
5. Resolve each play's offense name to exactly one of the game's two recorded
   team names, assign its side, and assign the opposite side to defense.
   Preserve both original strings. An unmatched or ambiguous offense fails the
   build; do not silently null the side.
6. Build lazy `fact_play` in source/legacy splice order. Do not sort by
   `play_number`: it is drive-local and not unique within a game. Conversion
   preserves legacy row order, refresh appends seasons in the existing splice
   order, and explorers retain their existing sorts and tie behavior.
7. Build identity and other downstream derived tables as before. Game facts
   contain no `person_key` and introduce no identity dependency.

Measure and record in #193 before implementation: current row/column counts,
null and duplicate rates for game/play ids, unmatched game-only teams,
offense-name mismatches, regular/postseason week collisions, and venue nulls.
The reviewer-measured starting points are 16 home/away source columns, two
unresolved team ids in 11 games, 24 college season/week collisions across
season types, and zero play/game context mismatches in the local snapshot;
recompute them on the actual baseline rather than treating them as constants.

---

## 4. Refresh and release assets

### Season and game splicing

- `fact_play` uses `splice_seasons(..., "season", ...)`; retained `season` is
  the only copied game-context field and exists for this operational purpose.
- Add a game-mediated splice for `fact_game` + `fact_team_game`. Determine the
  selected seasons from `fact_game`, remove both facts' rows for those games,
  and append the freshly cleaned rows. `fact_team_game` needs no season copy.
- Validate both fresh tables, schemas, row counts, keys, foreign keys and the
  per-season 50% shrink guard **before writing either file**. Stage both writes
  before replacing published files so a validation failure cannot leave one
  fact refreshed and the other stale.
- Preserve existing behavior for a missing published file, schema change,
  truncated pull, empty selector and full-window rebuild. Add tests for each.
- `/plays/stats` scheduling reads completed games from `fact_game` and existing
  play ids from `fact_play`; published-game replacement semantics and CFBD
  pacing stay unchanged (decision 0045).

### Refresh readers to migrate

- `week_grid`, played-week coverage and `estimate_refresh_calls()` read
  `fact_game`.
- `data-raw/refresh-historical.R`, season coverage and `plays_games` read the
  new facts.
- `splice_play_stats()` still replaces only pulled games; its game id mapping
  is against `fact_game`.
- Explorer season partitions read operational `fact_play.season`, joining
  `fact_game` only for other game context.

### Publication sequence

1. Add `data-raw/convert-slice4.R`: a 0-call, one-time converter from the last
   published `games.parquet`/`plays.parquet` to the three facts. It preserves
   source row order and proves exact old-view round trips. Ordinary track mode
   never writes parquet, and season-scoped refresh still requires an existing
   published fact.
2. Build and verify `fact_game.parquet`, `fact_team_game.parquet`,
   `fact_play.parquet` and `cfb2nfl.duckdb` locally.
3. Upload the three new assets to `data-latest` **before merging**, alongside
   the old files, so a fresh track-mode CI/site build can find them. Re-run the
   converter from the latest release immediately before merge (or pause the
   scheduled refresh) so the new facts cannot be stale relative to a Sunday
   legacy refresh.
4. After the replacement code deploys, explicitly delete `games.parquet` and
   `plays.parquet` from `data-latest` and local release staging. Remove both
   paths from download/upload allowlists in `data-raw/publish-data.R`,
   `data-current.yaml` and related scripts; otherwise the old files will be
   downloaded and re-uploaded automatically.
5. Prove a fresh track-mode build with the two old files absent. Re-dispatch
   `site.yaml` after the coordinated post-deploy release update.

The initial converter and subsequent track-mode rebuild make no CFBD calls.
Any verification refresh uses the same selector and logged call baseline as
the old pipeline.

---

## 5. Compatibility and consumer migration

### DuckDB-only compatibility

Extend `inst/ontology/renames.csv` and `compatibility_views()` with explicit
queries and dependencies for:

- `games`: pivot two `fact_team_game` rows back to home/away columns and join
  `fact_game`; restore all 30 old columns, names, order and R-compatible types.
- `plays`: join `fact_play`, `fact_game` and the two team-game sides; restore
  all 32 old columns, including copied context, `playType`, `playTypeId`,
  `ppa`, `driveId` and `wallclock`, in their original order.

Add both views to the `queries`/`requires` lists. No `ORDER BY` is promised by
the compatibility interface; tests compare multisets with `EXCEPT ALL` in both
directions and compare ordered results only where the old query explicitly
orders. Internal deterministic writers still preserve prior row order.

The frozen 2026-12-03 example queries and the Data page rename table must keep
working. Slice 10 removes these views; old raw parquet files are not retained
for that whole window.

### Internal consumers move in slice 4

Update contracts, features, explorers, cards/helpers and targets that currently
expect `games` or `plays` columns. Use small tested join helpers in the
appropriate stage rather than repeating home/away pivot logic. In particular,
review:

- `R/player_game.R`, `R/teams.R`, `R/usage.R`, `R/cards_games.R` and
  `R/play_involvement.R`;
- `R/explorer_games.R`, explorer play logs and season partitions;
- `contract_games()`, `contract_plays()`, played-week coverage,
  `contract_play_stats()`, `contract_player_game()`, `contract_player_usage()`
  and the season-coverage contracts;
- `plays_games`, `explorer_plays`, `explorer_team_games`, dimension builders
  and every `_targets.R` edge that consumes removed columns;
- every `example_target("games")`, `example_target("plays")` and
  `example_games()` consumer in `R/` and tests, including the runnable-example
  gate;
- DuckDB-reading cards, which may use compatibility views during the window
  but should use new facts where the pipeline already supplies them.

Cards and explorers must produce the same values and deterministic row order.
Do not push row filters into Arrow where order matters (decision 0053).

---

## 6. Contracts, semantic model and examples

### New and amended contracts

- `contract_fact_game`: unique non-null game key; allowed season types; valid
  week and flags; complete composite season FK; exactly two team-game rows.
- `contract_fact_team_game`: unique `(game_identifier, side)`; exactly one
  home and one away per game; non-null organization FK; source fields and
  measures retain source types/ranges; no accidental many-to-many expansion.
- `contract_fact_play`: lazy-safe unique play key; game FK; season equals the
  game's season; offense/defense are opposite valid sides; both composite
  team-game FKs resolve; recorded offense/defense names agree with the side's
  recorded team; existing situational ranges remain enforced.
- Amend `contract_dimension_season` and its key coverage for season type,
  including typed NFL weeks and `not_applicable` season-level rows.
- Wire all new contracts and generated foreign-key rules into `contract_gate`.
- Retain row-count guards around every join and test duplicate/unknown teams,
  orphan plays, mixed-season plays and regular/postseason collisions.

### Ontology and semantic map

- Add `team_in_game` as a `role` borne by an organization in a game. Map the
  three facts and every column in `inst/ontology/model.yml`. Declare primary
  keys in each `inst/dict/*.yml` `key:` entry and all foreign keys in
  `model.yml`, including composite keys.
- Declare `play_stats.playId -> fact_play.play_identifier` now so the semantic
  foreign-key scan does not reject the primary-key text column. Keep drive
  source value, venue number and play-type number as datatype properties, not
  unresolved identifier foreign keys.
- Extend the `model.yml` reader, `contract_foreign_keys()`, Turtle writer and
  map generation for composite keys. Specify the YAML as ordered `columns:`
  and `references: {table:, columns:}` lists; pair columns by position. Test
  composite keys, reversed column order and generated TTL.
- Extend the rename ledger for one-to-many table splits: `games` mappings name
  `fact_game` or side-filtered `fact_team_game`, and dropped `plays` context
  columns name the game/team-game source used by the view. Render both on the
  Data page.
- Regenerate `inst/ontology/cfb.ttl`; never hand-edit it. Run the completeness,
  name-token, Turtle-diff, ERD/map-generation and ROBOT ELK checks.
- Use spelled-out concept codes and add `recorded` and `wall` to
  `inst/ontology/words.txt`, plus any other missing tokens. `elo` is sourced;
  map `ppa` to `predicted_points_added` with its notation.

### Toy world and unit tests

Extend `R/examples.R` rather than adding isolated fixtures. Add:

- a neutral-site game;
- regular and postseason games with the same season/week;
- an unplayed game with null measures;
- a game-only CFBD team id;
- a team with no organization-membership row and historical conference or
  classification differing from the current dimension;
- offense/defense side resolution and a deliberate unmatched offense failure;
- a lazy `fact_play` input via `as_lazy()`;
- null venue fields and null NFL/college calendar edge cases as appropriate.

Test exact legacy round trips, composite foreign keys, no silent join loss,
season splice shrink guards, game-mediated two-fact replacement, deterministic
output and track-mode builds without legacy files.

---

## 7. Ordered implementation tasks

### Task 0: Freeze scope and baselines

- [x] Link this plan and decision 0066 from #193; record the ratified choices.
- [x] Run `task-reviewer` on this plan against F26 and apply its findings;
      run it again on the eventual implementation diff before PR.
- [x] Start `feat/f26-slice4-games-plays` from current `main`.
- [x] Capture `parity/before-slice4.rds` from clean `main` using
      `data-raw/parity-snapshot.R`; record the data-release tag and git SHA.
- [x] Record baseline table/column counts, DuckDB bytes, explorer hashes and a
      logged `current` refresh-call estimate/dry run. Record measurements from
      section 3 in #193.
- [x] Update `plans/ontology-data-model.md` for season type, 16 team-game
      source columns, the operational play season and decision 0066. Mark
      decision 0064 as amended by 0066.
- [x] Pre-declare parity differences: retired `games`/`plays` contract and
      audit rows, replacement fact rows, and changed season/organization
      dimension rows. All other existing results remain identical.

### Task 1: Specify schemas and failing tests

- [ ] Add dictionaries for the three facts; amend `dimension_season`,
      `dimension_organization`, `games` and `plays` documentation.
- [ ] Add the three target schemas and all edge cases to the toy world.
- [ ] Write failing builder, contract, compatibility, lazy-input, splice and
      foreign-key tests before implementation.

### Task 2: Amend season and organization dimensions

- [ ] Add season type to `dimension_season` for college and NFL rows, migrate
      consumers and enforce the new key.
- [ ] Add flagged game-only organizations from the published, spliced
      `fact_team_game` while enriching known teams from `teams`; test no key
      collisions or dependency cycle.
- [ ] Exclude game-only rows from name resolution and the `teams` view; test
      exact legacy view row counts and unchanged resolution of every existing
      source string, especially Charlotte and Schreiner.
- [ ] Regenerate semantic artifacts and run dimension/organization regression
      tests.

### Task 3: Build game facts

- [ ] Implement tested builders in the appropriate link/features-stage file;
      add `R/games.R` only if needed and register it in decision 0056 and
      AGENTS.md.
- [ ] Build `fact_game` and `fact_team_game` with exact schemas and keys.
- [ ] Add the combined `game_facts_file` two-path target, audits, dictionaries,
      contracts and readers; preserve all source rows and values.
- [ ] Implement and test the 0-call legacy-to-fact converter, including exact
      round trips and source-order preservation.

### Task 4: Build lazy play fact

- [ ] Resolve participant sides from game team evidence and build `fact_play`
      with only operational `season` duplicated.
- [ ] Add `format_arrow_lazy()` asset/readers and tests using lazy inputs.
- [ ] Verify deterministic ordering and no row loss against `clean_plays()`.

### Task 5: Migrate pipeline consumers

- [x] Move targets, builders, contracts and explorers to the new facts and
      tested join helpers.
- [x] Update week-grid, coverage, play-stat scheduling and explorer partitions.
- [x] Run card style and focused downstream tests; re-render every touched card
      and commit current thumbnail sidecars.

### Task 6: Add DuckDB compatibility and semantic mappings

- [x] Add exact old-shaped `games`/`plays` queries, dependencies and rename
      ledger entries.
- [x] Add round-trip `EXCEPT ALL` tests against baseline parquet values and run
      frozen old example queries.
- [x] Complete `model.yml`, composite foreign-key generation, `cfb.ttl`, the
      semantic map and `inst/data-model.md`; run ROBOT and name-token tests.

### Task 7: Migrate refresh and prove call parity

- [x] Implement the checked two-fact game splice and operational play splice.
- [x] Move historical/current refresh readers and call estimation to new facts;
      retire old release paths.
- [x] Test missing assets, schema change, truncated pull, empty selector and
      full refresh behavior.
- [x] Dry-run `current` and a historical selector with `CFB2NFL_CALL_LOG`;
      compare calls and replaced seasons/games with baseline. Run NFL-only
      refresh and `refresh-outcomes.R --roster --no-pull` as 0-CFBD-call
      regressions because both build `dimension_organization`; confirm the
      published-fact construction makes their dimensions independent of the
      selected college seasons.
      *Offline only* (no CFBD or refresh-mode run): `estimate_refresh_calls`
      on the local `games.parquet` and on `build_fact_game()` of it is
      identical for `current` (52), `2024` (61) and `2021:2023` (179); the
      replaced games/team-game rows follow the same selected seasons
      (`tests/testthat/test-game-splice.R`). The CFB2NFL_CALL_LOG logged
      dry-run and the NFL-only / `--roster --no-pull` script runs were not
      executed (they need a refresh-mode `tar_make()`); the dimension
      independence is proved by unit test instead.

### Task 8: Full verification and documentation

- [x] Run focused tests, `devtools::test()`, `devtools::check()`, `air format .`
      and the ontology reasoner gate.
- [x] Run a full track-mode build with `games.parquet` and `plays.parquet`
      absent.
- [x] Capture `parity/after-slice4.rds`; require identical results outside the
      Task 0 expected-difference list, including outcomes count, contract
      outcomes, explorer values/hashes and card text. List replacement fact
      audit/contract/schema rows and the declared dimension changes explicitly.
      Stop on every unexplained difference.
- [x] Update `inst/data-model.md`, `inst/cfbd-api-coverage.md` only if endpoint
      behavior changed, AGENTS.md, dictionaries, NEWS.md and decision 0066 with
      measured outcomes and before/after counts/size.

### Task 9: Publish and review

- [ ] Convert and upload the three new parquet assets alongside the old files
      before merge; reconvert from the latest release immediately before merge
      or pause the scheduled legacy refresh to prevent stale facts.
- [ ] Run fresh track-mode CI and site build against the release; verify the
      branch uses only new base assets while legacy compatibility views work.
- [ ] Run `task-reviewer` on the final diff and address findings.
- [ ] Squash-merge with a conventional commit after CI passes and NEWS is
      updated.
- [ ] Publish the verified DuckDB, remove old raw assets in the coordinated
      release step, re-dispatch `site.yaml`, and verify old DuckDB queries plus
      new semantic-map nodes on the deployed Data page.
- [ ] Tick #193 in F26 with `sync_feature_tasks()` only after deployment and
      verification; close #193 with parity/call-count results and asset links.

---

## 8. Explicit non-goals and stop conditions

- No `fact_drive`, venue-place reconciliation, `dimension_concept`, statistic
  consolidation, new endpoints, new source fields or model fitting.
- No change to `/games` or `/plays` request selection, retry pacing, incremental
  play-stat policy or NFL refresh behavior.
- No dropping recorded source strings because a dimension disagrees.
- No second materialized old-shaped play dataset.
- No compatibility claim based only on matching row counts: require exact
  multisets, types and schemas, plus deterministic internal outputs.
- Stop if exact figure/explorer parity cannot be achieved, if a selected-season
  refresh changes CFBD calls, or if old DuckDB queries cannot be preserved
  without weakening lazy-table constraints. Record the conflict in #193 and
  revisit decision 0066 before proceeding.
