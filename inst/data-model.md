# cfb2nfl data model — ERD & query guide

This document describes how the cfb2nfl tables relate and how to reason over
them for the project's core question: **what shapes a college football player's
path to the NFL draft, and how well can it be forecast from information
available during their career?**

The authoritative, column-level schema for each table lives in the data
dictionaries next to this file, one YAML per table:

| Table | Grain | Dictionary |
|-------|-------|------------|
| `picks` | one drafted player | [`dict/picks.yml`](dict/picks.yml) |
| `player_stats` | **long**: player-season-category-statType-stat | [`dict/player_stats.yml`](dict/player_stats.yml) |
| `roster` | compatibility view: one player-season on a team roster | [`dict/roster.yml`](dict/roster.yml) |
| `coaches` | compatibility view: one head-coach-season | [`dict/coaches.yml`](dict/coaches.yml) |
| `teams` | compatibility view: one team (program), with home-stadium lat/long — DISPLAY only | [`dict/teams.yml`](dict/teams.yml) |
| `conference_tiers` | compatibility view: season × conference | [`dict/conference_tiers.yml`](dict/conference_tiers.yml) |
| `recruiting` | one HS recruit | [`dict/recruiting.yml`](dict/recruiting.yml) |
| `games` | compatibility view: one game (metadata + result), over `fact_game` and `fact_team_game` | [`dict/games.yml`](dict/games.yml) |
| `game_team_stats` | **long**: team-game-category-stat | [`dict/game_team_stats.yml`](dict/game_team_stats.yml) |
| `game_player_stats` | **long**: player-game-category-statType-stat | [`dict/game_player_stats.yml`](dict/game_player_stats.yml) |
| `plays` | compatibility view: one play (situation, outcome, PPA, play text), over `fact_play`, `fact_game` and `fact_team_game` | [`dict/plays.yml`](dict/plays.yml) |
| `play_stats` | **long**: athlete-play-stat (who ran, caught, tackled, ...) | [`dict/play_stats.yml`](dict/play_stats.yml) |
| `statistic_player_play` | **long**: athlete-play-statistic, no copied play context (decision 0067) | [`dict/statistic_player_play.yml`](dict/statistic_player_play.yml) |
| `statistic_player_game` | **long**: player-game-statistic, pooling CFBD box scores and NFL snap counts by league | [`dict/statistic_player_game.yml`](dict/statistic_player_game.yml) |
| `statistic_team_game` | **long**: team-game-statistic, compounds split into single measures | [`dict/statistic_team_game.yml`](dict/statistic_team_game.yml) |
| `statistic_player_season` | **long**: player-season-statistic, pooling CFBD season stats and NFL season totals by league | [`dict/statistic_player_season.yml`](dict/statistic_player_season.yml) |
| `statistic_team_season` | **long**: team-season-statistic (games, wins, losses, SRS, SP+), off the coach rows | [`dict/statistic_team_season.yml`](dict/statistic_team_season.yml) |
| `statistic_player_career` | **long**: NFL career totals melted off the draft-pick row | [`dict/statistic_player_career.yml`](dict/statistic_player_career.yml) |
| `fact_assessment` | **long**: one evaluator rating or measurement per row, epoch-tagged (decision 0068) | [`dict/fact_assessment.yml`](dict/fact_assessment.yml) |
| `dimension_concept` | one coded value (scheme, code): every vocabulary the tables key on (F26 slice 7) | [`dict/dimension_concept.yml`](dict/dimension_concept.yml) |
| `play_types` | one play type (display dimension; replaced by `dimension_concept`, retired in slice 10) | [`dict/play_types.yml`](dict/play_types.yml) |
| `play_stat_types` | one play-stat type (display dimension; replaced by `dimension_concept`, retired in slice 10) | [`dict/play_stat_types.yml`](dict/play_stat_types.yml) |
| `nfl_draft_picks` | one NFL draft pick | [`dict/nfl_draft_picks.yml`](dict/nfl_draft_picks.yml) |
| `nfl_rosters` | compatibility view: one player-season on an NFL roster | [`dict/nfl_rosters.yml`](dict/nfl_rosters.yml) |
| `nfl_player_stats` | one NFL player-season (regular season) | [`dict/nfl_player_stats.yml`](dict/nfl_player_stats.yml) |
| `national_football_league_play_by_play` | one NFL play, 2022 on (every nflverse column: EPA, WPA, credited players) | [`dict/national_football_league_play_by_play.yml`](dict/national_football_league_play_by_play.yml) |
| `national_football_league_participation` | one NFL play, 2022 on: who was on the field (linemen included) | [`dict/national_football_league_participation.yml`](dict/national_football_league_participation.yml) |
| `nfl_snap_counts` | one NFL player-game, 2022 on: offense / defense / special-teams snaps | [`dict/nfl_snap_counts.yml`](dict/nfl_snap_counts.yml) |
| `nfl_rosters_weekly` | compatibility view: one player on one team's roster in one week, 2022 on: status | [`dict/nfl_rosters_weekly.yml`](dict/nfl_rosters_weekly.yml) |
| `combine` | one NFL Scouting Combine invitee (pre-draft measurables) | [`dict/combine.yml`](dict/combine.yml) |
| `stat_taxonomy` | one (category, statType) pair (replaced by `dimension_concept`, retired in slice 10) | [`dict/stat_taxonomy.yml`](dict/stat_taxonomy.yml) |
| `player_season_changes` | one player-season (stat-line grain) + change features (renamed from `ps_change`; no labels) | [`dict/player_season_changes.yml`](dict/player_season_changes.yml) |
| `career_summary` | one player's college career | [`dict/career_summary.yml`](dict/career_summary.yml) |
| `player_game` | one player in one game (stat line + team, opponent, Elo, team games) | [`dict/player_game.yml`](dict/player_game.yml) |
| `team_season` | one team in one season (every division) | [`dict/team_season.yml`](dict/team_season.yml) |
| `team_draft` | team × final college season × position group | [`dict/team_draft.yml`](dict/team_draft.yml) |
| `outcomes` | one roster or stat-line player-season (person-period labels; decision 0050) | [`dict/outcomes.yml`](dict/outcomes.yml) |
| `person_season` | the modeling unit: `outcomes` without the labels, plus `person_key` | [`dict/person_season.yml`](dict/person_season.yml) |
| `audit_log` | one audited pipeline step | [`dict/audit_log.yml`](dict/audit_log.yml) |

**Bundle-only tables.** Six tables are **derived in-pipeline** and not
published as parquet, like `stat_taxonomy`: `player_season_changes` (the link
chain plus change features; renamed from `ps_change`, which ships as a
compatibility view for one release; it carries no labels),
`person_season` (the modeling unit: the outcome backbone plus the eligibility
clock, no labels), `career_summary` (roster
collapsed to the career grain), `player_game` (the player × game grain),
`team_season` and `team_draft` (the team grain). They are built from other
cleaned tables, so they are materialized into the DuckDB bundle and documented
with dictionaries but need no release asset before a track-mode build; all
carry contracts and audit rows like the cleaned tables. The slimmed
`audit_log` (the lineage log) is bundled too.

**What earns a place here (decision 0041).** A derived table joins the data
model once a second investigation needs it, or once another table is built
from it. Until then it is built where it is used:

- **On the fly in the post**, from an exported, tested function:
  `flag_redshirt()` (redshirt flags), `career_end_status()` (how a career
  ended), `build_season_arcs()`, `build_game_production()`, and
  `build_player_season_stats()` (wide stats).
- **As a contract-checked pipeline step**, read with `targets::tar_read()`,
  when the logic is complex enough that a data contract should guard it on
  every build: `picks_nfl` (`link_nfl_draft()`, the name-guarded draft-slot
  bridge to nflverse), `position_path`, and `player_usage`.

Every bundle also carries two generated metadata tables:

- **`_schema_manifest`** — one row per bundled table with its grain/key (read
  from `inst/dict/*.yml` at build time) and the dictionary path. A bundled
  table without a dictionary shows up as `documented = FALSE`, so schema drift
  is visible inside the asset itself.
- **`_meta`** — the refresh timestamp and the last COMPLETE college season
  (`last_complete_cfb_season`) and NFL draft class (`last_complete_nfl_draft`).
  Later seasons may be partial (in-progress season, unsigned draft class):
  out-of-time model frames and "career completed" logic must stop at these
  values.

`dimension_concept` (F26 slice 7) is the one **vocabulary table**: a row per
coded value, keyed `(scheme, code)`, covering the CFBD play types and
play-stat types, the season statistics (with their phase as `broader`), the
statistic phases themselves, conference tiers, harmonized position groups
and their raw source codes, membership roles, and NFL roster statuses
(labeled from the nflverse roster-status dictionary; observed-but-undocumented
`E01` stays unlabeled rather than guessed). The three vocabulary tables it
replaces — `play_types`, `play_stat_types`, `stat_taxonomy` — keep their
published form for one release and are retired in slice 10. `stat_taxonomy`
itself is **package data**, not a published parquet: it is hand-authored
in `inst/extdata/stat_taxonomy.csv`, read via `stat_taxonomy()`, and materialized
into the DuckDB bundle (so SQL users get phase/labels). It maps each
`(category, statType)` in the long `player_stats` to a game **phase**
(offense / defense / special_teams) and a plain-language `label`, making the
stats interpretable — a bare `TD` becomes "Passing touchdowns" vs "Defensive
touchdowns". Keyed at `(category, statType)` grain because a category alone can
be phase-ambiguous (`fumbles/FUM` is offense, `fumbles/REC` is defense).
`contract_stat_taxonomy()` enforces coverage of every pair present in
`player_stats`; `contract_dimension_concept()` enforces the concept table's
key and label rules.

The dictionaries document the **cleaned** schemas (e.g. `clean_picks` adds
`playerId`/`drafted`). Published parquet and DuckDB base tables share one
identical schema per table. DuckDB compatibility views retain the legacy table
and column names for one release.

## The DuckDB asset

`data/cfb2nfl.duckdb` bundles every cleaned table into one SQL-queryable file.
It is built by the **`duckdb_file`** target in `_targets.R` (`build_duckdb()`)
from the cleaned, contract-checked tables, the same tables written to the
`data/*.parquet` assets, so parquet and DuckDB carry one identical schema per
table, matching the dictionaries above, and published alongside the parquet on
the `data-latest` GitHub release. Base table names match the rows above;
legacy names such as `conference_tiers` resolve to compatibility views.

```r
library(DBI)
con <- dbConnect(duckdb::duckdb(), "data/cfb2nfl.duckdb", read_only = TRUE)
dbListTables(con)
dbGetQuery(con, "SELECT COUNT(*) FROM player_stats")
```

### The identity dimensions (F26 slice 1)

The F26 identity dimensions (decision 0060) are derived in-pipeline from the
cleaned tables with no new parquet, and bundled alongside them:

| Table | Grain | Notes |
|---|---|---|
| `dimension_identifier` | one identifier `(namespace, identifier_value)` | every published id resolved to a `person_key`, with `link_method`/`link_function` recording how; dict [`dict/dimension_identifier.yml`](dict/dimension_identifier.yml) |
| `dimension_person` | one person | one row per resolved person; name display-only; dict [`dict/dimension_person.yml`](dict/dimension_person.yml) |
| `fact_draft_selection` | one draft slot | `selectee_person_key` resolved through the fallback chain, `sources_agree` the CFBD-vs-nflverse comparison; dict [`dict/fact_draft_selection.yml`](dict/fact_draft_selection.yml) |

F26 slice 3a adds the season, organization and place dimensions, also derived
in-pipeline with no new parquet. Slice 3b keeps `teams.parquet` as their source
and exposes `conference_tiers` as a compatibility view:

| Table | Grain | Notes |
|---|---|---|
| `dimension_season` | one league-season, or one week of one season type | key `(league, season, season_type, week)` (decision 0066): college and NFL calendars, regular and postseason weeks apart; `is_current`/`is_completed` flags (the NFL uses the college calendar, an approximation); dict [`dict/dimension_season.yml`](dict/dimension_season.yml) |
| `dimension_organization` | one organization | schools, conferences and NFL clubs; a conference is an organization; dict [`dict/dimension_organization.yml`](dict/dimension_organization.yml) |
| `dimension_place` | one place | every city, state, country and venue once, linked by `located_in_place_key`; dict [`dict/dimension_place.yml`](dict/dimension_place.yml) |
| `fact_organization_membership` | one organization-season (2010 on) | the school's conference and tier that season, `conference_source` and `source_disagreement`; dict [`dict/fact_organization_membership.yml`](dict/fact_organization_membership.yml) |

F26 slice 3b publishes two membership facts as parquet on `data-latest`:

| Table | Grain | Notes |
|---|---|---|
| `fact_membership_season` | one source person, organization, season and role | college players, college head coaches and NFL players; source identifiers and recorded strings, never `person_key`; dict [`dict/fact_membership_season.yml`](dict/fact_membership_season.yml) |
| `fact_membership_week` | one source person, organization, season and week | NFL roster status, 2022 on; dict [`dict/fact_membership_week.yml`](dict/fact_membership_week.yml) |
| `fact_game` | one college game | calendar slot and game-level source attributes; `(league, season, season_type, week)` is a composite foreign key into `dimension_season`; dict [`dict/fact_game.yml`](dict/fact_game.yml) |
| `fact_team_game` | one team in one game (`home` or `away`, even at a neutral site) | points, Elo, win probability and the game's recorded name, conference and classification; `game_identifier` joins `fact_game`, `organization_key` joins `dimension_organization`; dict [`dict/fact_team_game.yml`](dict/fact_team_game.yml) |
| `fact_play` | one play | no copied game context; `game_identifier` joins `fact_game`, and `(game_identifier, offense_side)` and `(game_identifier, defense_side)` each join `fact_team_game(game_identifier, side)`; `play_stats.playId` joins `play_identifier`; dict [`dict/fact_play.yml`](dict/fact_play.yml) |

F26 slice 5 publishes six statistic tables (decision 0067): one long table
per bearer and grain, replacing the raw statistic tables' role as the
canonical measures while the legacy files remain published for one release.
Rows carry **source identifiers** (`identifier_namespace` +
`identifier_value`), never `person_key` — resolve people through
`dimension_identifier` — and `season`/`game_identifier` stay only as the
operational splice keys:

| Table | Grain | Notes |
|---|---|---|
| `statistic_player_play` | one athlete-play-statistic (lazy) | `play_identifier` joins `fact_play`; `statistic_type_number` joins `play_stat_types` until slice 7 |
| `statistic_player_game` | one player-game-statistic (lazy) | `league` separates CFBD box scores (`game_identifier` joins `fact_game`) from NFL snap counts (`game_identifier` joins `national_football_league_play_by_play`); compounds split |
| `statistic_team_game` | one team-game-statistic | `game_identifier` joins `fact_game`, `organization_key` joins `dimension_organization`; `thirdDownEff` "3-12" style compounds split into single measures, possession time becomes seconds |
| `statistic_player_season` | one player-season-statistic | college rows resolve the season's team to an `organization_key` behind the recorded name; NFL rows record no team |
| `statistic_team_season` | one team-season-statistic | games, wins, losses, SRS and SP+ moved off the coach rows of `fact_membership_season` |
| `statistic_player_career` | one player-career-statistic | the nflverse career block melted off `nfl_draft_picks`, keyed on the gsis id |
| `fact_assessment` | one assessment (person × evaluator × year × measure) | recruiting ratings by class year, combine measurables and CFBD pre-draft grades melted into one table; `epoch` is `pre_enrollment` or `pre_draft`; the `(identifier_namespace, identifier_value)` pair joins `dimension_identifier`. The three sources stay published raw tables — unmatched combine invitees (no CFBD athlete id, 604 rows) exist only on `combine` |

Five legacy statistic tables (`play_stats`, `game_player_stats`,
`game_team_stats`, `player_stats`, `nfl_player_stats`) are one-release DuckDB
compatibility views rebuilt from the statistic tables (decision 0067): the
play log restores its context from `fact_play` and the athlete's team from the
membership fact, the game tables restore week/season-type context from
`fact_game`/`fact_team_game`, and the season sheets re-pivot the long rows
(`nfl_player_stats` back to its wide shape). The views carry the snake-cased
statistic names and the split compound measures, not the source spellings;
`nfl_snap_counts` keeps its base table because its PFR game context
(`pfr_game_id`, `game_type`, opponent) exists nowhere else. The rename ledger
maps every old column. Slice 10 retires the legacy names.

The retired `roster`, `coaches`, `nfl_rosters`, `nfl_rosters_weekly`, `teams`,
`conference_tiers`, `games` and `plays` base tables are compatibility views over these facts and
dimensions for one release (decision 0066 for `games` and `plays`: the
`games` view pivots the two `fact_team_game` rows back to home and away
columns, and `plays` reads the week, season type, home, away and conference
context from `fact_game` and `fact_team_game`; neither view promises a row
order). Their old column names and display labels are
restored; the Data page's rename ledger maps every old name to its replacement.

Join people through `dimension_identifier` on a source id; do not store
`person_key` values (they change when a new link merges two people). The
semantic model behind these tables is `inst/ontology/model.yml`, rendered on
the Data page; `contract_foreign_keys()` holds its declared foreign keys in
the bundle.
Slice 2 maps every table below to a class and every column to a property,
and generates the OWL ontology `ontology/cfb.ttl` from the same file
(decision 0063); do not edit the Turtle by hand.

## Entity-relationship diagram

```mermaid
erDiagram
    player_stats }o--|| roster : "playerId, season"
    player_stats ||--o| picks : "playerId"
    player_stats }o--|| coaches : "team=school, season"
    player_stats }o--|| conference_tiers : "conference, season"
    player_stats }o--|| teams : "team (display)"
    recruiting |o..o| player_stats : "playerId (name-guarded)"
    games ||--o{ game_team_stats : "gameId == id"
    games ||--o{ game_player_stats : "gameId == id"
    game_player_stats }o--|| player_stats : "playerId (shared athlete id)"
    game_player_stats ||--|| player_game : "playerId, gameId (one row per stat line)"
    games ||--o{ player_game : "gameId == id"
    team_season ||--o{ player_game : "team, season (team_games)"
    games ||--o{ plays : "gameId == id"
    plays ||--o{ play_stats : "playId == id"
    play_types ||--o{ plays : "playTypeId == id"
    play_stat_types ||--o{ play_stats : "statTypeId == id"
    play_stats }o--|| roster : "athleteId == playerId (shared athlete id)"
    picks |o..o| nfl_draft_picks : "draft slot (year, round, overall), name-guarded"
    outcomes }o..o{ nfl_rosters : "gsis_id (name-guarded)"
    player_season_changes }o--o| roster : "playerId, season"
    person_season ||--|| outcomes : "playerId, season (labels live only here)"
    person_season }o--|| dimension_person : "person_key"
    nfl_draft_picks ||--o{ nfl_rosters : "gsis_id, season"
    nfl_draft_picks ||--o{ nfl_player_stats : "gsis_id, season"
    outcomes }o..o{ nfl_rosters_weekly : "gsis_id (name-guarded)"
    nfl_rosters_weekly }o--o{ nfl_snap_counts : "pfr_id = pfr_player_id, season, week"
    national_football_league_play_by_play ||--|| national_football_league_participation : "game_id = nflverse_game_id, play_id"
    national_football_league_play_by_play }o--o{ nfl_rosters_weekly : "*_player_id = gsis_id"
    combine }o..o| player_stats : "athlete_id = playerId (name-guarded)"
    combine |o..o| picks : "draft slot (draft_year, draft_round, draft_ovr), name-guarded"
    roster |o--o{ career_summary : "playerId (collapsed, pre-enrollment seasons dropped)"
    roster |o--o{ team_season : "team, season (aggregated)"
    games |o--o{ team_season : "team, season (aggregated)"
    team_season ||--o{ team_draft : "team, season"
}
```

Solid lines are trustworthy joins; dotted lines (`recruiting`, and the NFL
links) are **name-guarded** links, not plain key joins (see below).

## Join keys & namespaces

**Join people through `dimension_identifier`.** Every id column in every
published table is one row of `dimension_identifier`, with the
`person_key` of the person it identifies and the `link_method` that says how
confident the link is. Join your source table to `dimension_identifier` on
`(namespace, identifier_value)` and carry `person_key` — but do not store
`person_key` values: a key changes when a new link merges two people, while
the source id is stable.

### Person namespaces

One row per person namespace, parsed and checked against
`dimension_identifier` by a test — edit this table and
`identifier_columns()` together. Joining across two different namespaces
without going through `dimension_identifier` silently produces wrong rows.

<!-- person-namespaces:start -->
| namespace | id columns (table.column) | notes |
|---|---|---|
| college_football_data_athlete | roster.playerId; player_stats.playerId; game_player_stats.playerId; play_stats.athleteId; picks.collegeAthleteId; combine.athlete_id; statistic_player_play.identifier_value; statistic_player_game.identifier_value; statistic_player_season.identifier_value; outcomes.playerId | the canonical player key; join players on it, never on name; ids are recycled across people over long spans (decision 0022). The `statistic_*` tables carry their own `identifier_namespace` column, so each row is labeled by its league (decision 0067) |
| national_football_league_game_stats_and_info_service | nfl_draft_picks.gsis_id; nfl_rosters.gsis_id; nfl_rosters_weekly.gsis_id; nfl_player_stats.gsis_id; statistic_player_career.identifier_value; national_football_league_play_by_play.passer_player_id; national_football_league_play_by_play.rusher_player_id; national_football_league_play_by_play.receiver_player_id; national_football_league_play_by_play.tackler1_player_id; national_football_league_play_by_play.tackler2_player_id; national_football_league_play_by_play.tackler3_player_id; national_football_league_play_by_play.tackler4_player_id; outcomes.gsis_id | the NFL player key; `outcomes.gsis_id` is attached by draft slot behind a name guard, and by name match for undrafted entrants |
| pro_football_reference | nfl_draft_picks.pfr_player_id; nfl_rosters_weekly.pfr_id; nfl_snap_counts.pfr_player_id; combine.pfr_id | the snap-count grain joins `nfl_rosters_weekly` on `pfr_id` plus `season` and `week` |
| sports_reference_college_football | nfl_draft_picks.cfb_player_id; combine.cfb_id | a Sports-Reference id, not the CFBD athlete id |
| college_football_data_national_football_league_athlete | picks.nflAthleteId | CFBD's NFL-side athlete id; shares nothing with nflverse `gsis_id` |
| college_football_data_recruit | recruiting.playerId | NOT the shared athlete namespace: it collides across different people (decision 0013); go through `link_recruiting()`, which name-guards the join |
| college_football_data_coach | coaches.coach_id | head coaches only |
<!-- person-namespaces:end -->

The `national_football_league_play_by_play.*_player_id` columns (2022 on, feature F23) are gsis ids read
directly, not collected into the identifier dimension (`national_football_league_play_by_play` and
`national_football_league_participation` are excluded from it). All NFL data is an outcome, never
a model input.

### Team, conference, draft-slot and game keys

1. **Team / school name (string).** `player_stats.team` = `roster.team` =
   `coaches.school` = `teams.team`. `teams` is DISPLAY metadata only
   (logos/colors, home-stadium location for maps); keep it off the model path.
   Its `conference` is the *current* one: color a map by season through
   `(team, season)` in `player_season`/`conference_tiers` instead.

2. **`(team, season)`** links a player-season to its head coach in `coaches`
   (a school can have >1 head coach in a season, so this is many-to-one and can
   inflate rows — intentional).

3. **`(conference, season)`** links to `conference_tiers`, which is
   **season-aware** (realignment over 2010–2026). Use the lookup; do not
   hard-code tiers.

4. **Draft slot then `gsis_id` (the NFL side).** CFBD `picks` bridges to
   `nfl_draft_picks` by draft slot — `(year, round, overall)` ==
   `(season, round, pick)` — **not** by `nflAthleteId` (a different namespace).
   The bridged fact table is `fact_draft_selection`, one row per pick with
   `selectee_person_key` resolved through `dimension_identifier` and
   `sources_agree` saying whether the two sources agree. From
   `nfl_draft_picks`, `gsis_id` is the key into `nfl_rosters` and
   `nfl_player_stats` (both keyed `(gsis_id, season)`).
   **Play-level NFL tables (2022 on, feature F23).** `outcomes.gsis_id`
   (drafted and undrafted alike) joins `nfl_rosters_weekly.gsis_id` and every
   `national_football_league_play_by_play.*_player_id` column (passer, rusher, receiver, tacklers, ...).
   `national_football_league_participation` joins `national_football_league_play_by_play` on `nflverse_game_id = game_id` and
   `play_id`; its `offense_players` / `defense_players` are `;`-separated
   gsis ids, the only per-play record of linemen. `nfl_snap_counts` is keyed
   by Pro-Football-Reference id: join it to `nfl_rosters_weekly` on
   `pfr_player_id = pfr_id` plus `season` and `week`. Coverage starts in
   2022, so a career that began earlier is truncated in these tables: use
   season-grain `nfl_rosters`, which stays the longevity source, for whole
   careers. The current season is partial until it ends, and participation
   arrives some time after a season ends. All of it is outcome data, never a
   model input.

5. **CFBD game id (`games.id` == `game_*_stats.gameId`, integer).** The
   game-level namespace. Both game-stat tables also carry `season`/`week`/
   `seasonType` attached at ingest, so period filters need no join to `games`
   (note postseason weeks renumber from 1 — filter by `seasonType` too).
   `game_player_stats.playerId` is the **shared** college athlete id
   (person namespaces above), so game-level features join the career backbone
   directly; `game_team_stats.teamId` is CFBD's team-id namespace (distinct
   from athlete ids — join teams by name). `player_game` is the derived
   player × game grain on the same keys: `(playerId, gameId)` is unique, its
   `gameId` joins `games.id`, and `team_games` is the team's games played in
   the season (the denominator for games appeared).
   In the DuckDB `games` and `plays` are compatibility views over the game
   facts (`fact_game.game_identifier` == `games.id`; `play_stats.playId`
   joins `fact_play.play_identifier`).
   **Play-by-play** sits under the same game id: `plays.gameId` joins
   `games.id`, `play_stats.playId` joins `plays.id` (play and drive ids are
   strings), and both carry `season`/`week` (`plays` also `seasonType`).
   `play_stats.athleteId` is the shared college athlete id (100%
   of probed ids are roster `playerId`s, no name guard). `plays` itself names
   no athlete. `play_stats` covers the current season (2026 on, added game by
   game each week, decision 0045) and any past season backfilled on demand
   (2025 and 2024 so far); seasons not yet pulled have no rows. `plays` covers every season.

### Namespaces that look joinable but are not

- **`recruiting.playerId` is NOT the shared college-athlete namespace.** The
  CFBD `/recruiting/players` `athleteId` collides across different people. Never
  join `recruiting` on id alone — go through `link_recruiting()`, which
  name-guards the join. Genuinely unrated recruits are absent; model "unrated"
  as a real category rather than imputing.
- **`picks.nflAthleteId` is NOT the nflverse id.** It shares nothing with
  nflverse `gsis_id`/`espn_id`; use the draft-slot bridge above.
- **`combine.cfb_id` is a Sports-Reference id, not the CFBD athlete id.** Join
  combine invitees on `combine.athlete_id`, which the pipeline matches by draft
  slot, then by name + school + final season (`link_method` says which;
  `unmatched` rows carry `NA`). Mostly undrafted linemen go unmatched, because
  CFBD only names players who logged a stat.

## Reasoning over the tables for the project's questions

**Population / outcome.** The unit is a player-season on a college roster
in a draft-eligible season (decision 0050; the v1 population required a stat
line, now the `has_stat_line` filter); the positive label is `drafted`. The
`outcomes` table materializes this at the **person-period** grain: one row per
roster or stat-line player-season (`has_stat_line` marks the stat-line
seasons; `tier` is the season tier of the row's team from `team_season`,
whose nearest-season and tier-1 fallbacks are in `dict/outcomes.yml`), with
the
eligibility clock (`high_school_graduation_year`, `draft_eligible`, `eligible_season_index`),
the drafted / NFL-entry / NFL-success labels (`outcome_*` columns), and the
survival bookkeeping (`years_to_national_football_league_entry` + `national_football_league_entry_event`,
`status_end_of_season`, `outcome_observed_next_draft` right-censoring). Models query
the dependent variable directly from `outcomes` — no further derivation.
A transfer CFBD gave a new id at his new school (Bo Nix at Auburn and
Oregon) keeps each row's own `playerId`, which still joins `player_stats`
and `roster`; his labels are built over both ids, and `person_identifier` (his NFL
id) groups them into one career (`link_transfer_ids()`, decision 0057); the
same two ids resolve to one `person_key` in `dimension_identifier`.
Build the feature backbone from `player_stats` (which is **long** — pivot
`category`/`statType`/`stat` into position-relevant columns), attach roster
physicals, coaching and tier context; the `outcomes` table is the label
source. The label columns carry their spelled-out names (decision 0062): `d` (the
draft after the season) is `next_draft`, `UDFA` is
`undrafted_free_agent`, `NFL` is `national_football_league`; the coded
values follow the same rule (`r1` → `round_1`,
`exhausted_undrafted` →
`final_roster_season_without_national_football_league_entry`). `gsis_id`
keeps its familiar name (a sourced proper noun, like `sp_plus` and `elo`).
A `ps_change` compatibility view over `player_season_changes` exposes the
old table and column names for one release (removed by the next slice).

**Career inputs vs. outcomes — guard against leakage.** Everything on the NFL
side (`nfl_draft_picks`, `nfl_rosters`, `nfl_player_stats`) is an
**outcome/label**, never a model input. "How long they last" is defined
primarily as **distinct NFL roster seasons** (counts linemen/special-teamers who
accrue no box-score stats), complemented by career games and last active season.
These are **right-censored** for recent classes still active — treat them as "≥"
outcomes.

**Pre-draft inputs.** `combine` measurables are taken after the final college
season and before the draft. They are fair inputs for a model scored at draft
time, but not for the in-career forecasts, which must exclude them. Only
invitees are measured, so "no combine record" is a real category (selection
signal), not a value to impute.

**Out-of-time evaluation.** A model must never see data from on/after the draft
class it predicts. When querying for a training frame, filter seasons strictly
before the target draft class.

**Watch for silent row loss.** Validate row counts before and after every join;
the `(team, season)` coach join can *inflate* rows, and id coercions or
name-guarded links can *drop* them.

### Example queries

Drafted rate by conference tier (label side). NOTE the grain: aggregate the
**long** `player_stats` to player-season grain BEFORE joining — a naive join at
stat-line grain counts every player ~15x.

```sql
SELECT t.tier_label,
       COUNT(*)                         AS player_seasons,
       SUM(CASE WHEN p.playerId IS NOT NULL THEN 1 ELSE 0 END) AS drafted
FROM (SELECT DISTINCT playerId, season, conference FROM player_stats) s
JOIN conference_tiers t
  ON s.conference = t.conference AND s.season = t.season
LEFT JOIN picks p
  ON s.playerId = p.playerId
GROUP BY t.tier_label
ORDER BY t.tier_label;
```

Per-season passing yardage from the long table (filter one stat, then sum):

```sql
SELECT season, SUM(TRY_CAST(stat AS DOUBLE)) AS passing_yards
FROM player_stats
WHERE category = 'passing' AND statType = 'YDS'
GROUP BY season
ORDER BY season;
```

Per-season games played (offensive snaps proxy) from the game-level long
table — `game_player_stats` carries `season`/`week`/`seasonType` itself, and
`playerId` is the shared athlete id, so no join is needed to count games:

```sql
SELECT playerId,
       season,
       COUNT(DISTINCT gameId) AS games_played
FROM game_player_stats
WHERE seasonType = 'regular' AND category IN ('passing', 'rushing', 'receiving')
GROUP BY playerId, season
ORDER BY games_played DESC
LIMIT 20;
```

NFL longevity (distinct roster seasons) for players who reached the NFL, via
the **name-guarded** `gsis_id` that `outcomes` carries (do NOT rebuild the raw
slot join in SQL — the name guard that nulls wrong-person matches lives in the
pipeline):

```sql
WITH linked AS (
  SELECT DISTINCT playerId, gsis_id FROM outcomes WHERE gsis_id IS NOT NULL
)
SELECT l.playerId,
       COUNT(DISTINCT r.season) AS nfl_seasons
FROM linked l
LEFT JOIN nfl_rosters r
  ON l.gsis_id = r.gsis_id
GROUP BY l.playerId
ORDER BY nfl_seasons DESC;
```

One player's rookie season week by week, through the same `gsis_id`: roster
status, and snaps from `nfl_snap_counts` through the weekly roster's `pfr_id`
(Cam Ward, the first pick of the 2025 draft):

```sql
WITH player AS (
  SELECT DISTINCT o.gsis_id
  FROM outcomes o
  WHERE o.playerId = '4688380'  -- Cameron (Cam) Ward
    AND o.gsis_id IS NOT NULL
)
SELECT w.season, w.week, w.team, w.status, w.depth_chart_position,
       s.offense_snaps, s.offense_pct
FROM nfl_rosters_weekly w
JOIN player p ON w.gsis_id = p.gsis_id
LEFT JOIN nfl_snap_counts s
  ON s.pfr_player_id = w.pfr_id AND s.season = w.season AND s.week = w.week
WHERE w.season = 2025
ORDER BY w.week;
```

Combine 40-yard dash next to each invitee's final college season, through the
linked `athlete_id` (`unmatched` invitees drop out of the
inner join):

```sql
SELECT c.season AS combine_year, c.player_name, c.pos, c.forty,
       r.team, r.season AS final_season
FROM combine c
JOIN roster r
  ON r.playerId = c.athlete_id
 AND r.season = (SELECT MAX(season) FROM roster
                 WHERE playerId = c.athlete_id AND season < c.season)
WHERE c.forty IS NOT NULL
ORDER BY c.forty
LIMIT 20;
```

Self-check the bundle before/after joins using the bundled audit log and
manifest:

```sql
SELECT table_name, grain_key FROM _schema_manifest ORDER BY table_name;
SELECT * FROM _meta;  -- refreshed_at + last complete season/draft class
```
