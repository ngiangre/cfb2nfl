# cfb2nfl — agent guide

Project memory for AI assistants. Full rationale lives in [VISION.md](VISION.md)
and the [decision log](decisions/); read those before substantive changes.

`cfb2nfl` studies what shapes a college football player's path to the NFL
draft, and how well it can be **forecast** from information available during
their career — pursuing both explanatory (inference) and predictive answers
(Breiman's two cultures).

## Data

**The data release is private (decision 0077).** `data-latest` lives in a
private repository, not here: CFBD's terms bar publishing its API data as a
bulk download. Name it with the Actions variable **`CFB2NFL_DATA_REPO`**
(`owner/name`) and give CI a fine-grained token as the secret
**`CFB2NFL_DATA_TOKEN`** (Contents read; write for the refresh workflows);
`GITHUB_TOKEN` cannot reach another repository. Locally set both in
`.Renviron`. `data_repo()`/`data_token()` (`R/release.R`) read them, and every
`piggyback`/`gh` call on the release passes them: the `data-latest` mentions
below mean that private release.


CFBD API (`https://api.collegefootballdata.com`); key in `CFBD_API_KEY`
(configured in the local environment and as a GitHub Actions repo secret, so
refresh runs both locally and in CI). All CFBD calls funnel through
`cfbd_get()`/`cfbd_request()` in `R/ingest.R`, which retries transient
failures (429/5xx) with exponential backoff — 5 tries, max 2 min per call
(decision 0028). CFBD 503s are common under the refresh's ~60-call burst,
especially from shared GitHub-runner IPs; if CI refresh still fails, the
fallback is running `Rscript data-raw/refresh.R` locally (~10 min, works
because the local IP isn't throttled) and publishing with the same
`piggyback::pb_upload(..., tag="data-latest", overwrite = TRUE)` the CI job
runs, then re-dispatching `site.yaml`. **Quota:** the key is tier-limited
(5000 calls/month as of 2026-10-17; the free 1000/month tier was exhausted by
the game-stats sweep — see `plans/game-stats.md`). A full refresh costs ~1,060
calls (~280 of them `/plays`, one per played week); the routine
**season-scoped** refresh (decision 0034) costs ~40–60 in season: the `/games`
family ingests (`games`, `game_team_stats`, `game_player_stats`, and `/plays`)
pace themselves at 1 call/2 s with a 10-try/600 s retry budget (`cfbd_game_get()`);
don't re-run a failed refresh without first working out what it would re-pull.
Set `CFB2NFL_CALL_LOG=<file>` to log every CFBD call (the refresh scripts and
`data-current.yaml` report the count).
The **pipeline owns ingest → process → assets** (decision 0017): a single
`tar_make()` in **refresh mode** (`CFB2NFL_REFRESH=true`) ingests every source
(incl. `conference_tiers`, derived in-pipeline from `player_stats` by
`build_conference_tiers()`), processes it, and writes all assets (raw parquet +
`cfb2nfl.duckdb`). Default/**track mode** reads committed/downloaded parquet
with no API key (how the site build runs). **Season-scoped refresh**
(decision 0034): `CFB2NFL_REFRESH_SEASONS` (`current`, a year, `a:b`, comma
list; unset = full window) limits the season-keyed CFBD ingests (`player_stats`,
`roster`, `recruiting`, the `/games` family, `plays`) to those seasons, and
`splice_seasons()` replaces just those seasons' rows in the published parquet
(still **one file per table on one `data-latest` tag**). It aborts before
writing if the published file is missing, the schema changed (needs a full
refresh), or a season shrank below 50% (truncated pull); the `season_coverage`
contract then requires every season through the last completed one. Entry
points: `data-current.yaml` (scheduled: Sundays Aug–Jan + after signing day,
combine, draft; `current`), `data-raw/refresh-historical.R <selector> --yes
[--publish]` (local, on demand, prints a call estimate and needs
confirmation), `data-raw/refresh.R` / `data-refresh.yaml` (full rebuild, ~1,060
calls, on demand only). **The play fact demands a resolvable offense**
(decision 0066): `build_fact_play()` aborts the whole refresh when a play's
offense matches neither or both of its game's recorded team names (or its
game is missing from `fact_game`, or its season disagrees), so one odd play
in an in-season pull fails the CI refresh until CFBD fixes the record.
**Play stats grow game by game** (decision 0045):
`/plays/stats` costs one call per game (~1,700 per season). Every refresh
pulls the *current* season's games not yet published (~105-165 calls an
in-season Sunday; a measured re-pull revised 0.1% of rows, so published
games are not re-pulled), and the pulled games replace their own rows in
`play_stats.parquet`. **Past seasons are opt-in**
(decision 0031): `CFB2NFL_PLAYS_STATS=true` *and* an explicit season
selection (the full window aborts), e.g. `CFB2NFL_PLAYS_STATS=true Rscript
data-raw/refresh-historical.R 2025 --yes --publish`; backfill ad hoc, newest
first. A full refresh needs the published `play_stats.parquet` to start from
(`data-refresh.yaml` downloads it). **Play-level NFL tables** (published as
`national_football_league_play_by_play`, `national_football_league_participation`,
`nfl_snap_counts`, `fact_membership_week`; internally keyed `nfl_pbp`,
`nfl_participation`, `nfl_snap_counts`, `nfl_rosters_weekly`; feature F23,
decisions 0049 and 0070) cover
2022 on (`nfl_play_min_season`), cost no CFBD calls, and splice by season
like the CFBD tables: the weekly run replaces the current NFL season; a
selector with no season from 2022 on leaves them as published. Re-pull them
alone with `Rscript data-raw/refresh-nfl.R [selector] --yes [--publish]`
(refresh-mode build of only the NFL targets, then a track-mode build; it
refuses to publish if any CFBD call was made or a non-NFL parquet changed). The derived `outcomes` table republishes the same way with
`Rscript data-raw/refresh-outcomes.R --yes [--publish]` (0 CFBD calls;
`--roster` first re-pulls the whole `/roster` window, 17 calls, and
publishes the rebuilt season membership fact too; `--no-pull` reuses a roster
already pulled). "Current" recruiting is the **enrolled** class: the
incoming class has no CFBD athlete ids until enrollment, so the cleaner drops
all of it. Years 2010–2026.

| File | Grain | Key / notes |
|------|-------|-------------|
| `data/picks.parquet` | one NFL draft pick | key `(year, round, pick)`; `collegeAthleteId` (int) is **not** unique (id reuse, decision 0022) and is absent before ~2004; position, height, weight, pre-draft ranking, hometown |
| `data/player_stats.parquet` | **long**: player-season-stat | `playerId` (string); pivot `category`/`statType`/`stat` |
| `data/fact_membership_season.parquet` | one source person-organization-season-role | college players, head coaches and NFL season-roster players; key `(identifier_namespace, identifier_value, organization_key, season, role)`. Source ids and recorded team/school strings, never `person_key`; physicals/position/hometown. Roster weight is **static** per player (decision 0009) |
| `data/fact_membership_week.parquet` | one source person-organization-season-week | NFL weekly roster status, 2022 on; key `(identifier_namespace, identifier_value, organization_key, season, week)` |
| `data/teams.parquet` | one team (program) | source for organization/place dimensions; join by school **name** (`team`); logos/colors and home-stadium `latitude`/`longitude` (every FBS program; decision 0047), DISPLAY only (decision 0008). `conference` is the *current* one |
| `data/recruiting.parquet` | one HS recruit | CFBD `athleteId`; `stars`/`rating`/`ranking`. Id is an **untrusted** namespace — join only via the name guard (decision 0013) |
| `data/nfl_draft_picks.parquet` | one NFL draft pick | nflverse; key `(season, round, pick)`. Bridge to `gsis_id`/`pfr_player_id` + PFR career summary (decision 0014) |
| `data/nfl_player_stats.parquet` | one player-season (regular season) | nflverse; key `(gsis_id, season)`. Weekly stats aggregated to season totals |
| `data/national_football_league_play_by_play.parquet` (target `nfl_pbp`) | one NFL play, 2022 on | nflverse; key `(game_id, play_id)`. Every nflverse column (EPA, WPA, success); each `*_player_id` is a `gsis_id` (feature F23). Renamed from `nfl_pbp` in slice 8 (decision 0070); the old-name compatibility view was retired in slice 10 (decision 0071) |
| `data/national_football_league_participation.parquet` (target `nfl_participation`) | one NFL play, 2022 on | nflverse; key `(nflverse_game_id, play_id)`. `offense_players`/`defense_players` are `;`-separated gsis ids, linemen included. A season arrives some time after it ends. Renamed from `nfl_participation` in slice 8 (decision 0070); the old-name compatibility view was retired in slice 10 (decision 0071) |
| `data/nfl_snap_counts.parquet` | one NFL player-game, 2022 on | nflverse (PFR); key `(game_id, pfr_player_id)`. Join `nfl_rosters_weekly` on `pfr_id` + season + week |
| `data/fact_game.parquet` | one college game | key `game_identifier` (CFBD game id); calendar slot `(league, season, season_type, week)` is a composite foreign key into `dimension_season`; game-level source attributes (decision 0066) |
| `data/fact_team_game.parquet` | one team in one game (`home`/`away`, even at a neutral site) | key `(game_identifier, side)`; points, Elo, win probability and the game's recorded team name/conference/classification; `organization_key` joins `dimension_organization` (decision 0066) |
| `data/fact_play.parquet` | one play (lazy table) | key `play_identifier` (string); `game_identifier` joins `fact_game`; `(game_identifier, offense_side)`/`(game_identifier, defense_side)` join `fact_team_game`; only the operational `season` is duplicated, no copied game context. `play_stats.playId` joins `play_identifier`. ~280 calls for every season (one per played week) |
| `games`, `plays` (**retired**) | old wide game / old play shape | replaced by `fact_game`/`fact_team_game`/`fact_play`; no DuckDB view remains (slice 10, decision 0071); `data/games.parquet` and `data/plays.parquet` are retired as pipeline inputs (decision 0066) |
| `data/play_stats.parquet` | **long**: athlete-play-stat | key `(playId, athleteId, statTypeId)`; `athleteId` is the shared athlete namespace (no name guard); `playId` → `fact_play.play_identifier`. Pulled per game: the current season weekly (2026 on), past seasons only when backfilled (2025 and 2024 so far); the rest have no rows yet |
| `data/play_types.parquet`, `data/play_stat_types.parquet` | one play / play-stat type | key `id`; display dimensions for `fact_play.playTypeId` / `play_stats.statTypeId`. CFBD's `Uncategorized`/`placeholder` types are kept. Replaced by `dimension_concept` (slice 7); the parquet stays published (pipeline inputs) but the tables left the DuckDB in slice 10 (decision 0071) |
| `dimension_concept` (DuckDB-only) | one coded value | key `(scheme, code)`; every vocabulary the tables key on — play types, play-stat types, season statistics (with `statistic_phase` as `broader`), conference tiers, position groups and raw position codes, membership roles, NFL roster statuses (decision 0069). `dimension_concept` is the vocabulary; `play_types`/`play_stat_types` (parquet only) and `stat_taxonomy` (package data) are no longer in the DuckDB |
| `data/statistic_player_play.parquet` | **long**: athlete-play-stat (lazy) | F26 slice 5 (decision 0067): `play_identifier` joins `fact_play`; source ids (`identifier_namespace`/`identifier_value`), never `person_key`; `game_identifier`/`season` are operational splice keys only |
| `data/statistic_player_game.parquet` | **long**: player-game-stat (lazy) | pools CFBD `game_player_stats` + NFL `nfl_snap_counts` under `league`; compounds split; `_pct` dropped; season is the splice key |
| `data/statistic_team_game.parquet` | **long**: team-game-stat | compounds split (`thirdDownEff` "3-12" → `third_down_conversions`/`third_down_attempts`); possession time in seconds; `organization_key` from the CFBD team id |
| `data/statistic_player_season.parquet` | **long**: player-season-stat | pools CFBD `player_stats` + NFL `nfl_player_stats` under `league`; college team resolves to `organization_key` behind `recorded_team_name`/`recorded_conference`; NFL rows record no team |
| `data/statistic_team_season.parquet` | **long**: team-season-stat | games/wins/losses/SRS/SP+ moved off the coach rows of `fact_membership_season` |
| `data/statistic_player_career.parquet` | **long**: NFL career-stat | the `nfl_draft_picks` career block melted, keyed on `gsis_id` |
| `data/fact_assessment.parquet` | **long**: one assessed value per row | recruiting ratings by class year, combine measurables and `picks.preDraft*` grades melted into one table (decision 0068); keyed `(identifier_namespace, identifier_value, evaluator, assessment_year, measure)`; `epoch` (`pre_enrollment`/`pre_draft`) tags when the assessment is knowable. Unmatched combine invitees (no CFBD athlete id) stay off the fact. The three sources remain published raw tables |
| `data/combine.parquet` | one NFL Scouting Combine invitee | nflverse; key `(season, player_name, school, pos)`. Measurables + draft slot, linked to the CFBD athlete id as `athlete_id` with `link_method` (`draft_slot`/`name_school`/`unmatched`; decision 0043). **Pre-draft** inputs: keep off the in-career model path |
| `data/outcomes.parquet` | one roster or stat-line player-season (person-period) | **The modeling dependent variables** (decisions 0032, 0050): `person_id` (a split transfer's NFL id, decision 0057), `has_stat_line`, the row's `team` and season `tier`, `first_roster_season`; eligibility clock (`hs_grad_year`, `draft_eligible`, `eligible_season_index`), `outcome_*` labels (drafted, NFL entry, entry-year success), survival bookkeeping. Contract `contract_outcomes()` |

### Gotchas (do not ignore)

- **Spelled-out names (decision 0062):** abbreviations are gone from the
  published schema — `outcome_*_next_draft`,
  `outcome_national_football_league_entry_*`,
  `high_school_graduation_year`, `person_identifier` (the model grain key;
  `playerId` stays, it is CFBD's source name), `player_season_changes`
  (`coach_identifier`, `previous_*`, `head_coach_changed`,
  `simple_rating_system`, `sp_plus_*`), and coded values like
  `round_1`/`undrafted_free_agent`. `gsis_id` is a sourced proper noun — do
  not spell it out. The `ps_change`
  compatibility view is gone (slice 10, decision 0071);
  `inst/ontology/renames.csv` stays as the rename ledger (documentation
  only). Internal code reads `player_season_changes` directly.
- **Semantic views, no compatibility views (decision 0071, F26 slice 10):**
  `career_summary`, `team_season` and `team_draft` are DuckDB-only views from
  `semantic_views()` (`R/semantic_views.R`, no parquet; decision 0081: each is
  one dbplyr builder, `build_career_summary()`, `build_team_season()`,
  `build_team_draft()`, that the pipeline runs through `compute_derived()` and
  the bundle renders to a view with `create_semantic_view()`); `player_game` is the one
  materialized semantic view (`build_player_game()`). The bundle is the star
  schema plus those three views; no old name resolves. See
  [decisions/0071](decisions/0071-semantic-views-and-no-compatibility-views.md).
- **Game facts (decision 0066, F26 slice 4):** `games`/`plays` became
  `fact_game`, `fact_team_game` and `fact_play`. **`season_type` is part of the
  calendar key** `(league, season, season_type, week)` (`dimension_season`
  398 → 422 rows), so a college week never collides with a postseason week.
  `dimension_organization` gains **game-only organizations** (+2, 1982 → 1984):
  teams that appear only in a game, kept so no recorded name is dropped. The
  facts keep CFBD's recorded name/conference strings beside the dimension keys.
  The pipeline no longer reads `games.parquet`/`plays.parquet` (a fresh
  track-mode build works without them); `games_joined` rebuilds the wide
  game grain in-pipeline via `games_from_facts()`. One-time legacy conversion:
  `Rscript data-raw/convert-slice4.R` (0 CFBD calls). The old-shaped
  `games`/`plays` DuckDB compatibility views no longer exist (slice 10,
  decision 0071): cards read `fact_game`/`fact_team_game`/`fact_play`, and
  card helpers that still query the legacy names get session-local TEMP views
  from `register_game_readers()` (`R/game_facts.R`).
- **Statistic tables carry source ids, not `person_key`** (decision 0067):
  the six `statistic_*` tables (slice 5) key on `identifier_namespace`/
  `identifier_value` like the facts, and join people through
  `dimension_identifier`. A refresh splice (0045 per-game, 0034 seasons,
  0049 NFL) rewrites rows without touching the identity build. Compound
  source values are split into single measures (`third_down_conversions` +
  `third_down_attempts`, possession time → seconds); placeholder values
  (`"--"`) drop. The wide cleaned tables (`play_stats`, `game_player_stats`,
  `game_team_stats`, `player_stats`, `nfl_player_stats`) stay **published as
  raw sources** (parquet; the ingest product the statistic builders consume,
  and `play_stats` the per-game store) but have no DuckDB presence: their
  compatibility views were retired in slice 10 (decision 0071, which closed
  F26), so the DuckDB reads the `statistic_*` tables (snake-cased statistic
  names, split compounds; the rename ledger documents the mapping).
  `nfl_snap_counts` keeps its base table because its PFR game context
  (pfr_game_id, game_type, opponent) exists nowhere else. Pipeline code reads
  the statistic tables directly.

- **Assessments are one long fact on source ids** (decision 0068):
  `fact_assessment` (slice 6) melts `recruiting` ratings, `combine`
  measurables and `picks.preDraft*` into one row per assessed value, keyed
  `(identifier_namespace, identifier_value, evaluator, assessment_year,
  measure)` with an `epoch` column (`pre_enrollment`/`pre_draft`) so the
  in-career/pre-draft boundary is data. Combine invitees with no CFBD
  athlete id contribute no rows — no identifier, no guessed link — so their
  assessments exist only on `combine`. The three sources stay published raw
  tables (the recruit name guard and `committed_to` live nowhere else).

- **Labels live on `outcomes` only.** `link_drafted()` is deleted: no draft
  label rides the player-season chain (`model_table` is label-free). The
  `declared_early` label (feature F28, decision 0072) comes from the
  committed lists in `data-raw/declarations/*.csv` — Wikipedia CC BY-SA
  2011-2019, official-release facts 2020-2026; regenerate with
  `Rscript data-raw/scrape-declarations.R <year>` each January and commit the
  new CSV (linked by `link_declarations()`, read by `read_declarations()`).
  Every
  `model_table` column must be declared in `inst/ontology/features.yml`
  (epoch `pre_enrollment`/`in_career`, window, input tables) or
  `contract_timing()` fails the gate; labels declare only outcome-side
  inputs (`picks_nfl`, `nfl_*`), never the roster/stat backbone.
- **Model candidates are registry rows; the leaderboard is target-only**
  (decisions 0083, 0087, F31). `inst/models/candidates.yml` is
  **append-only** (a row's position is its `seed_offset`); exactly one
  `baseline: true` row per task; only `publish: true` rows feed the
  published `exit_model_scores` (its contract expects `full`/`additive`).
  Engines: `nnet`, `glmnet`, `ranger`, `null`. Fits are seeded from the row,
  so a new row never moves another candidate. `forecast_leaderboard`,
  `forecast_leaderboard_by_class` and `forecast_selection`
  (`R/leaderboard.R`) score every candidate on the same person-clustered
  draws; decision 0087's rule (rank on 2022-2025, one paired test on 2026)
  gives the verdict, and a switch of the published model is its own
  decision record. Follow-up cards pull candidates with
  `read_forecast_leaderboard()` and `read_candidate_probs()` (branch-level
  reads); the leaderboard leads the Analysis page. A page or card that reads
  the registry through the store lists it under `depends:` in its front
  matter, so `build-site.R` re-runs it and its thumbnail goes stale
  (`stale_inputs`) when the registry changes.
- **`person_season` is the model backbone at person grain**
  (`build_person_season(outcomes, dimension_identifier)`): the non-label
  columns of `outcomes` with `person_key` resolved through the identity
  dimension. It is bundle-only (in the DuckDB, no separate parquet).

- **The identity dimensions are DuckDB-only derived tables** (decision 0060,
  F26 slice 1): `dimension_identifier`, `dimension_person` and
  `fact_draft_selection` are built in track mode by `R/identity.R` from the
  cleaned tables, bundled into `cfb2nfl.duckdb` (no new parquet), and the
  semantic model behind them is the hand-edited `inst/ontology/model.yml`
  (`R/semantic_map.R`; `contract_foreign_keys()` and the name-token test gate
  new tables). Join people through `dimension_identifier` on a source id;
  `person_key` values change when a new link merges two people.
  Slice 3a (decision 0064) adds four more DuckDB-only tables from
  `R/organizations.R`: `dimension_season`, `dimension_organization` (a
  conference is an organization), `dimension_place` and
  `fact_organization_membership` (conference and tier by season, 2010 on).
  Slice 3b (decision 0065) adds the two published membership facts from
  `R/memberships.R`; `roster`, `coaches`, `nfl_rosters`,
  `nfl_rosters_weekly`, `teams` and `conference_tiers` no longer exist in the
  DuckDB (their compatibility views were retired in slice 10, decision 0071);
  cards read `membership_roster()` (`register_membership_readers()`) and
  `team_display()` (`R/organizations.R`). Their old parquet files, except
  `teams.parquet` (still a dimension source), are retired.
  `inst/ontology/cfb.ttl` is **generated** from `model.yml` by
  `write_ontology_ttl()` (target `ontology_ttl`, decision 0063): never
  hand-edit it. Every published table and column needs a `model.yml` entry
  (completeness test), every external term an `external_terms:` entry, and a
  `source_named: true` table keeps its source's names. `robot reason` runs in
  CI (`ROBOT_JAR` or `~/bin/robot` locally).

- **`data/` is gitignored — NO parquet is tracked in git.** Do **not** `git add`
  or commit `data/*.parquet` (a `git status` won't even show it). The **cleaned**
  tables (parquet == DuckDB == dict schema, decision 0018) ship as assets on the
  **`data-latest` GitHub release**: the `data-current.yaml`
  (or full `data-refresh.yaml`) job runs `tar_make()` in refresh mode (writes `data/*.{parquet,duckdb}`) then
  `piggyback::pb_upload(..., tag="data-latest")`; `site.yaml` does
  `piggyback::pb_download(tag="data-latest")` on a fresh checkout and runs
  `tar_make()` in track mode. Adding a new table means: add its `ingest_*()`, a
  `parquet_asset()` `*_file` target + `raw_*` reader in `_targets.R`, and publish
  it (run the refresh) **before** merging — otherwise a fresh track-mode CI/site
  build can't find it and the `*_file` target errors.
- **Player key = athlete id.** `player_stats.playerId`, `roster.id`, and
  `picks.collegeAthleteId` (coerce int→string) are one namespace — join on it,
  not name. ~98–100% of picks from draft year 2013 on carry an id (decision 0003).
- **Stats are long**, not wide — feature building requires pivoting.
- **Watch for silent row loss on joins.** Validate row counts before/after.
- **Coaches are head coaches only** (no coordinators/S&C). Coach *changes*
  between seasons are v1 features derived from the `college_head_coach` rows of
  `fact_membership_season`.
- **v1 change features** (decision 0003) — transfers + direction (via the
  season-aware tier lookup) and coaching changes — require linking a player's
  seasons chronologically by athlete id. **No between-season `weight_delta`:**
  CFBD `/roster` reports a *static* weight per player (0 of 64,350 multi-season
  players vary), so only the static `weight` is attached (decision 0009).
  `clean_roster` coerces any `weight` outside the plausible 100–500 lb range
  to `NA` (0 placeholder + data-entry errors like 23 lb); the roster contract
  enforces the same range (decision 0009).
- **CFBD athlete ids are recycled across individuals over long spans**
  (decision 0022): ~131 roster ids (0.1%) have a first-to-last-season span
  > 7 — one id, one name, two-plus real people. `reused_players()` flags them;
  `build_career_summary(max_span = 7L)` and the `ps_pop` target exclude them from
  the career/model populations. The id remains a stable key within a
  plausible career window.
- **CFBD sometimes splits one transfer across two ids** (issue #187,
  decision 0057): Bo Nix is `4567218` at Auburn and `4426338` at Oregon.
  `link_transfer_ids()` folds an earlier non-NFL id into an NFL entrant's id
  on the same name and hometown, at most 2 seasons apart, unique both ways
  (the `transfer_links` target, found in an `outcomes_unlinked` first pass).
  Only `outcomes` is folded: rows keep their own `playerId`, labels are built
  per `person_id`; count people with `person_id` (`career_endings()`,
  `population_leaves()` and `career_end_status()` do). `career`,
  `model_table` and `ps_pop` still treat the two ids as two players.
- **CFBD lists some players on a roster before they enrolled** (issue #114):
  a static copy of the later record, identical in every field (Burrow at
  Ohio State in 2014). It is detectable only against a name-matched
  recruiting class, so `build_roster_enrolled()` builds the `roster_enrolled`
  target (~26 seasons dropped; recycled ids and players with a stat line
  before their class are left alone), which feeds `career`, `model_table`
  and `outcomes`. Unrecruited players' early seasons stay in and start an
  estimated clock early; treat that as a known limit (decision 0052).
- **Conference tiers are season-aware** (Pac-12 collapse, Big East → AAC, WAC
  dropping FBS football); use the lookup, don't hard-code. Built in-pipeline by
  `build_conference_tiers(player_stats)` (decision 0017) — a pure function of the
  ingested stats, so a new conference defaults to tier 1 and is caught by the
  coverage contract rather than silently dropped.
- **NFL outcomes bridge on draft slot, NOT `nflAthleteId`.** CFBD
  `picks.nflAthleteId` is its own namespace (0/4,350 match nflverse `espn_id`).
  Link CFBD picks to nflverse via `link_nfl_draft()` — draft slot
  `(year, round, overall)` == `(season, round, pick)` — behind a name guard;
  `gsis_id` is then the key across `nfl_rosters`/`nfl_player_stats`. NFL data is
  an **outcome/label**, kept off the model input path (leakage). "How long they
  last" = distinct roster seasons (primary), plus career games / last season;
  **right-censored** for recent classes. `load_player_stats()` errors on a
  future season, so its ingest clamps to `<= most_recent_season()` (no 2026
  stats yet). nflverse needs **no API key** (decision 0014).
- **Combine rows have no CFBD id; join on `combine.athlete_id`.** It comes
  from `link_combine()` (decision 0043): draft slot behind a name/school guard,
  then name + school (`link_school_key()` crosswalk) + final season, ambiguous
  matches nulled. `cfb_id` is a Sports-Reference id, not CFBD. Measurables
  are taken after the final season, so they are draft-time inputs only, never
  in-career features; "no combine record" is a category, not missing data.
  Undrafted linemen mostly stay `unmatched` (CFBD names only players with a
  stat line).
- **Recruiting `athleteId` is NOT the shared namespace.** Unlike
  `collegeAthleteId`/`roster.id`, the `/recruiting/players` `athleteId` collides
  across different people (e.g. Cam Ward's id → a different recruit, Xavier
  Ward). Never join recruiting on id alone — go through `link_recruiting()`,
  which name-guards the join and nulls wrong-person ratings (decision 0013).
  Genuinely unranked players (Cam Ward) are simply absent; model "unrated" as a
  real category, don't impute.
- **CFBD API coverage is documented in `inst/cfbd-api-coverage.md`** (snapshot
  of OpenAPI 5.33.0): every endpoint's grain, key attributes, join namespaces,
  gating (Patreon tiers), and fan-out cost caveats. Consult it to answer
  "can we get X?" before planning any new ingest. The key is **Patreon
  level 1** — the gated `adjustedMetrics` endpoints (`/wepa/*`,
  `/games/{id}/preview/adjusted`) are available; verify with `GET /info`.

## How we work

- **Population/outcome:** outcome = drafted; denominator = players on a
  college roster, in **draft-eligible seasons** (decision 0050; the v1
  stat-line population is the `has_stat_line` filter). Rosters are complete
  every season; stat lines miss linemen, every defender before 2016 and
  no-stat seasons. `outcomes` and `model_table` share that grain
  (`outcomes_backbone()`); `ps_pop` stays the stat-line subset the
  stat features are built on.
- **Evaluation:** out-of-time validation — a model never sees data from on/after
  the draft class it predicts. Guard against leakage.
- **Contracts + TDD:** test logic (`testthat`) and data (`pointblank`: expected
  coverage, schema stability, value ranges, no silent join loss); run in the
  pipeline, fail fast — enforced by the `contract_gate` target (decision 0023):
  any `ok_* = FALSE` aborts `tar_make()`. Add/update a contract with any
  data-touching code.
- **Goals → features → tasks** (decision 0048): `product/personas.md` (who
  the site serves: P1 invested fan, primary; P2 coder & researcher),
  `product/goals.md` (priority G1 questions, G2 forecast, G3 fan self-serve,
  G4 NFL careers, decision 0058; constraints C1 trust, C2 API budget) and
  `product/features.md` (Fnn cards grouped by goal). **Tasks are GitHub
  issues**: each carries a `Feature: Fnn` line and its feature's
  `goal:Gn`/`constraint:*` labels; `sync_feature_tasks()`
  (`R/feature_tasks.R`) regenerates each card's task checklist. Use the
  `sdlc-alignment` skill when scoping or finishing work: the
  `feature-reviewer` agent checks a feature against the goals, the
  `task-reviewer` agent checks issues (or the branch diff, before the PR)
  against the feature. Use `site-personas` for who a surface is for.
- **Plans:** multi-session work plans live in `plans/*.md` (e.g.
  `plans/explore-questions.md` — the question-driven Explore revision).
  `decisions/` is for ratified choices only.
- **Figure cards (decision 0054; supersedes the dated-post rules of 0015
  and 0025):** Investigations are cards, one question answered by one
  figure, one folder `vignettes/cards/<id>/` holding the page `index.qmd`
  and its committed `thumb.png`/`thumb.json` (decision 0084; the old flat
  `vignettes/card-<id>.html` URL redirects through `aliases:`). Adding a
  card touches only its folder and the registries in `inst/cards/`. Every dated post has been
  migrated (`inst/cards/migration.yml` records where each section went);
  no new ones are written.
  - **Start** with `new_card("<id>", "<question>?")` from
    `vignettes/_card-template.qmd`. The id is the permanent URL: renaming a
    published card needs an `aliases:` entry on its replacement.
  - **Front matter is the registry:** `title` (a fan's question ending in
    `?`), `image`, `image-alt` (what the figure shows, in words; search reads
    it), `categories`, `status` (`sketch` / `investigation` / `graduated`),
    `graduated_to`, `terms`, `followups` (each with a `link:` to a
    `Question: <tag>` or a feature id).
  - **No narrative prose.** The page is the visible setup code (decision
    0040: it reads `cfb2nfl.duckdb`, `message`/`warning`/`output` suppressed,
    never `include: false`), the figure, any finer-grain figure, a table only
    when it adds a different summary (`kable` with `caption` and reader-facing
    `col.names`), and `cat(card_footer())`.
  - **The figure explains itself.** The title says what is shown and the
    subtitle who, when and how to read it; highlighting (not words) carries
    the takeaway. Numbers in figure text are computed, never typed (units in
    words: "per hundred"). Style with `theme_card()` and `card_caption()`;
    `card_thumbnail()` saves the tile and `card_interactive()` the page view
    (`ggiraph` tooltips carrying the full detail).
  - **One colour per meaning on every card:** drafted green `#1B9E77`,
    undrafted purple `#7570B3`, quarterbacks orange `#D95F02`, other
    highlights dark grey, endings without the NFL pale grey
    (`ending_palette()`); position groups only via `position_palette()` /
    `scale_colour_position()`. No stock palette that reuses those colours,
    no pie charts, no em dashes.
  - **Terms come from the glossary** `inst/cards/terms.yml`: list the keys in
    `terms:`, and the footer prints them. Define the term there before a
    figure relies on it; reconcile counts that differ (seasons vs players)
    with a term rather than prose.
  - **Tags only from** `inst/cards/tags.yml` and `inst/cards/questions.yml`;
    a new tag is added there in the PR that uses it. "Position: All
    positions" for pooled cards, "Position: By position group" for split
    ones; a question tag only on cards that answer it.
  - **Render locally and commit the thumbnail** (`thumb.png` and
    `thumb.json` in the card's folder; `quarto render
    vignettes/cards/<id>/index.qmd`): the sidecar hashes the card's code and the `R/` functions
    that shape the figure, and a stale one fails the check. The site build
    copies `vignettes/` before rendering, so a first render in CI would show
    no tile.
  - **Never name a card variable like a data column.** Inside `dplyr` verbs
    the column wins silently (the pilot computed 68% instead of 51.5% that
    way); use a distinct name or `.env$`.
  - **Shared logic lives in `R/`** with tests (`eligible_risk_set()`,
    `add_position_group()`, `label_endings()`, `route_incidence()`, ...);
    never redefine `fmt`, `pct`, `wilson`, `and_join` or the theme helpers in
    a card.
  - **Graduation** (the user decides, one issue each): the builder moves to
    `R/` with a test, a destination renders it and links back (Explorer for
    probing, Analysis "What we know" for a settled answer), and the card
    records `graduated_to:` and `status: graduated`.
  - **Fan framing still applies:** prefer the recurring named players keyed
    on athlete id (`running_cast()`), and do not over-interpret.
  - **Review (required):** `check_card_style()` runs in the edit hook, CI
    and the tests; then run the `vignette-reviewer` agent on the cards
    before the PR and address its findings.
  - **Authorship:** card pages carry no author line; commits and PRs carry
    the attribution.
- **Decision log:** record substantive decisions in `decisions/` (copy
  `TEMPLATE.md`, next number); distill spike-branch findings into an entry.
  Decisions 0004–0006 cover `targets`, the lineage/audit layer, and the site.

## Pipeline, lineage & site (in place)

- **`_targets.R`** is the pipeline and single source of truth for the DAG
  (decision 0004). Stages: **ingest → clean → link → features → model →
  report**. **Each file in `R/` belongs to one layer** (decision 0056),
  which is also its roxygen `@family` (the Reference page groups by it):
  refresh mode (`refresh.R`), ingest stage (`ingest.R`), clean stage
  (`clean.R`, `conference_tiers.R`, `stat_taxonomy.R`), link stage
  (`link.R`, `combine.R`, `identity.R`, `organizations.R`, `memberships.R`,
  `game_facts.R`, `concepts.R`, `sources.R`), features stage (`features.R`, `teams.R`,
  `position_path.R`, `usage.R`, `player_game.R`, `play_involvement.R`,
  `absence.R`, `season_arc.R`, `game_production.R`, `combine_funnel.R`),
  outcomes stage (`outcomes.R`, `career_end.R`, `competing_outcomes.R`),
  model stage (`model.R`, `candidates.R`, `leaderboard.R`, `rates.R`), contracts (`contracts.R`), audit
  (`audit.R`), data assets (`duckdb.R`, `lazy.R`, `semantic_views.R`), explorer assets
  (`explorer*.R`, `semantic_map.R`), card helpers (`card.R`, `card_style.R`, `cards_*.R`,
  `draft_cards.R`, `endings_cards.R`), shared helpers
  (`seasons.R`, `release.R`, `position.R`, `format.R`, `viz.R`,
  `examples.R`, `paths.R`), developer
  tools (`feature_tasks.R`, `verify_wikipedia_ratings.R`). A
  function's layer is what it does, not who calls it: an on-the-fly builder
  a card calls lives in its stage's file. Names keep their **stage verb**
  (`ingest_`, `clean_`, `link_`, `build_`/`add_`, `contract_`, `audit_`,
  `splice_`/`refresh_`, `fit_`, `build_explorer_`/`write_explorer_`), never
  a who-calls-it prefix; a new file goes in the decision 0056 table and
  this list.
  Ingest is env-gated (decisions 0017-0018): `raw_*` targets ingest **in memory**
  in refresh mode only (`if (refresh$enabled) ingest_*()`, NULL in track mode).
  Each `<table>_file` (`format="file"`, `cue="always"`) is the published
  **cleaned** parquet via `parquet_asset(path, \() clean_*(raw_*))` — refresh
  cleans+writes, track mode tracks the existing/downloaded file (no key, no
  re-clean); `<table>` then reads that cleaned parquet. So **parquet == DuckDB
  base table == dict schema** (decision 0018); the DuckDB has no compatibility
  views, only the semantic views. `roster_cleaned`, `coaches_cleaned`, `nfl_rosters_cleaned`
  and `nfl_rosters_weekly_cleaned` are refresh-only intermediates feeding the
  membership facts, not release assets. `conference_tiers` derives in either
  mode from `player_stats` via `build_conference_tiers()`
  (`R/conference_tiers.R`).
- **Lazy large tables** (decision 0053): `plays`, `play_stats`,
  `game_player_stats`, `nfl_pbp`, `nfl_participation` and `explorer_plays`
  use `format_arrow_lazy()` (`R/lazy.R`): the target is an
  `arrow::open_dataset()` handle, stored as a hashed reference to the
  published parquet (no copy in `_targets/`). **`x$col` on a dataset is
  `NULL`, not an error**: consumers read through `collect_cols(x, cols)`
  (file order kept), `distinct_values()` and `n_rows()`, and each new
  consumer needs a test with a lazy input (`as_lazy()` in
  `tests/testthat/helper-lazy.R`). Don't push row filters into Arrow where
  order matters (dataset query order is not guaranteed). Keep the lazy
  format off any target a card or post `tar_read()`s; a non-interactive `tar_read()`
  of a lazy target needs `TAR_ASK=false`.
- **Lineage/audit** (decision 0005): `audit_step()` emits a uniform per-step
  record (row/col counts, rows dropped, key coverage, NA cells, schema hash,
  contract pass/fail, git SHA) → the `audit_log` target. Data dictionaries in
  `inst/dict/*.yml`. Known audit signals: `build_player_season` collapses the
  long stats (~1.2M → ~144k rows); `link_coaches` inflates rows where a school
  had >1 head coach in a season (intentional many-to-many);
  `build_team_season` collapses roster player-seasons to team-seasons and
  `build_team_draft` collapses player exits to team × season × position group
  (decision 0033), so both report large "rows dropped".
- **Site** (decisions 0006, 0084): a plain Quarto website built by
  **`data-raw/build-site.R`** (altdoc is gone): it assembles `_quarto/` from
  `site/_quarto.yml`, `site/custom.scss`, README/NEWS/LICENSE and the
  vignette sources, executes only the pages whose freeze entry is stale
  (four at a time in CI, each in a throwaway one-page project; `reference`
  and `pipeline` always run because they read other files), renders the
  project from the freeze cache to `docs/`, and writes the man pages straight
  from the Rd files with `tools::Rd2HTML()` (`site/man.css`; no Quarto, no
  site search entry). `data-raw/check-urls.R` then asserts every URL in
  `site/urls.txt` (pages, cards, aliases, public man pages) resolves; a URL
  leaves the ledger only in the PR that removes it on purpose. Navigation lives entirely in the top **navbar**
  (no sidebar), each tab with a Bootstrap icon: Home, About, Analysis, Data,
  Explorer, Pipeline, Investigations, Reference on the left; News/License/
  Citation + GitHub on the right. Content pages
  are vignettes: `about`, `analysis`, `data`, `explorer` (the Quarto OJS
  explorer, decision 0046, which replaced the old `visualizations` page; that
  URL redirects via `aliases:`) and `pipeline` each have their own tab
  (the old `explore.qmd` tile hub is gone; its URL redirects to `about` via
  `aliases:`); `investigations.qmd` is the
  figure-card wall (see "Investigations page" below); `reference.qmd` builds a searchable, unpaginated reactable of every
  non-internal man page (the build writes no page for `@keywords internal`), grouped by
  `@family` layer in data-flow order and linking to `../man/<fn>.html`.
  **The repo is never installed as a package** (decision 0042):
  `DESCRIPTION`/`NAMESPACE` exist so `pkgload`, roxygen and
  `devtools::test()`/`check()` work, but no CI job or vignette installs
  cfb2nfl. Every vignette's setup chunk loads it the same way:
  `root <- Sys.getenv("CFB2NFL_ROOT")`, falling back to `pkgload::pkg_path()`,
  then `knitr::opts_knit$set(root.dir = root)` and
  `pkgload::load_all(root, quiet = TRUE)`. `tar_make()` sources `R/` via
  `tar_source()`, and `app_sys()` (`R/paths.R`) reads `inst/` from the
  checkout first, so a stale installed copy can never shadow the
  dictionaries. There is no Shiny app (retired, decision 0086); the name
  `app_sys` stays because card thumbnails hash its body. **Examples stay
  `\dontrun{}`-wrapped** (decision 0055) so R CMD check skips them; the man
  pages show them unexecuted. Don't use `@examplesIf`. Offline-impossible examples put an
  `if (<guard>)` with a one-line reason inside the `\dontrun{}`. Examples
  are still run, by `tests/testthat/test-examples.R`: it fails when a
  function has no man page, a page has no example or no `@family`/`@return`/
  `@param` for an argument, an example line passes 100 characters, an
  example errors (it reports the executed pass's time, about 22 s locally
  and 30 s on a 4-core runner, without failing on it; never run
  `devtools::run_examples(run_dontrun = TRUE)` in your own session: with
  `CFBD_API_KEY` set the guarded live examples spend quota). Keep each example to a
  real fixture, one call, one print, formatted with air. **Examples read
  real fixtures** (`load_fixture()`, `fixture_duckdb()`, `R/fixtures.R`; built
  by `data-raw/make-fixtures.R`, CFBD ones locally and gitignored, so
  `test-examples.R` skips an example that errors with "No fixture"). Where a
  function needs a raw-shaped input, the example carries a few inline rows;
  tests keep theirs in `tests/testthat/helper-raw-rows.R`. **Quarto finds
  no input files in a project under a hidden directory** (e.g.
  `.claude/worktrees/`): render the site from a copy at a plain path.
  Viz is hybrid: R htmlwidgets default (`plotly`/`ggiraph`/`reactable`),
  OJS later. `vignettes/` is `.Rbuildignore`d (they need the pipeline/data,
  not CRAN).
- **Figure styling standard.** Leverage **team colors consistently** across
  figures (source them from `data/teams.parquet`, which carries logos/colors —
  DISPLAY only, decision 0008 — via a shared team → color mapping, not
  hard-coded hexes). All figures use **large, accessible fonts/text**. Save a
  **reusable ggplot2 theme object** (plus the team color scale) in `R/viz.R` and
  apply it everywhere rather than re-theming per plot: `theme_cfb2nfl()`,
  `scale_fill_team()`/`scale_color_team()`, and for card thumbnails
  `theme_card()` with `card_caption()` (feature F25).
- **Investigations page** (decision 0054): a Quarto listing over
  `vignettes/cards/*/index.qmd` with the tile template `vignettes/card-wall.ejs`
  (tile styles in `site/custom.scss`), search and tag filter
  (`#category=<tag>` URLs open it filtered); it runs no R code. Pages use
  `freeze: auto`; the freeze cache lives in the CI cache keyed on the data
  release, not in git (decision 0084).
  A retired post's URL redirects with `aliases:` on its main card.
- **CI** (`.github/workflows/`): `check.yaml` (R CMD check + testthat + contract
  fixtures), `post-style.yaml` (`check_cards_style()` over the figure cards), `site.yaml` (pull data release asset → `tar_make()` → render →
  Pages), `data-current.yaml` (scheduled season-scoped refresh: download the
  release → `tar_make()` with `CFB2NFL_REFRESH_SEASONS=current` → publish
  `*.{parquet,duckdb}` via `piggyback` → dispatch `site.yaml`; decision 0034),
  `data-refresh.yaml` (full refresh, `workflow_dispatch` only). Refresh needs
  `CFBD_API_KEY`; the site build runs in track mode (no key) and needs Pages
  enabled.
- **DuckDB query asset** (decision 0016): `build_duckdb()` (`R/duckdb.R`) bundles
  the **cleaned** tables into `data/cfb2nfl.duckdb`, built by the `duckdb_file`
  target (`format = "file"`, downstream of clean) so its schema matches the
  dicts. Published on `data-latest` alongside the parquet by the single
  refresh-mode `tar_make()` (decision 0017), then uploaded as
  `*.{parquet,duckdb}`. Model map + join namespaces documented in
  `inst/data-model.md` (links each table to `inst/dict/*.yml`). New tables must
  be added to the `duckdb_file` table list and to `inst/data-model.md`. The
  three semantic views (`career_summary`, `team_season`, `team_draft`) are
  created by `semantic_views()`, not bundled as tables (decision 0071).
- **Keep the data model lean** (decision 0041). A new *derived* table starts
  in the investigation that needs it: write and test the `build_*()` function
  in `R/`, then call it in the card on the tables it already loads. Promote it
  to the data model (target + contract + audit row + `inst/dict` + DuckDB +
  `data-model.md`) only once a **second** card needs it or another table is
  built from it. Complex logic used by one card can be a contract-checked
  target read with `tar_read()` but kept out of the DuckDB. Currently on the
  fly: `flag_redshirt()`, `career_end_status()`, `build_season_arcs()`,
  `build_game_production()`, `build_player_season_stats()`, `absence_runs()`,
  `usage_decline()`, `build_combine_funnel()`,
  `stat_reporting_cells()`, `build_postseason_lines()`. Target-only:
  `picks_nfl`, `position_path`, `player_usage`, `transfer_links`.
- **Roster is a first-class target** (`raw_roster` → `roster_cleaned` in refresh
  mode; `fact_membership_season` → `membership_roster()` → `roster` in track
  mode, decisions 0009 and 0065). `build_model_table()` attaches the static
  `weight` (~81% coverage). No `weight_delta` (see above).

## Conventions & stack

- R + tidyverse; base pipe `|>` (not `%>%`); `arrow` for parquet I/O and
  lazy/`collect()` pipelines. Comments brief and about *why*. Match scope.
- **Compute functions never touch files, databases or the environment**
  (`data-raw/check-function-design.R`, gated in `lint.yaml`, no I/O
  exemptions; decision 0085 addendum). Variable data (a project's files, a
  DuckDB bundle) arrives as an argument; package assets are read by a named
  `read_*()` boundary function, which compute code may call.
- Developed as an R package (`devtools`: `load_all`/`document`/`test`/`check`);
  reusable logic in `R/` with roxygen. `check()` is a conventions gate, not CRAN
  prep — non-package material is `.Rbuildignore`d (decision 0002). `check()` is
  currently clean (0 errors/warnings/notes).

## Git

Solo repo. `main` always deployable; short-lived `feat/`/`data/`/`model/`
branches; **squash-merge** for a linear history; throwaway `spike/` branches
never merged. Conventional Commits (`type(scope): summary`). Let CI (testthat +
pointblank) pass before merging data/model changes.

**GitHub API ops use the `gh` R package, not the `gh` CLI.** The `gh` R package
authenticates with a token already saved in the environment (the CLI is not
logged in). Use it for PRs, merges, and dispatching workflows, e.g.
`gh::gh("POST /repos/{owner}/{repo}/pulls", ...)`,
`gh::gh("PUT /repos/{owner}/{repo}/pulls/{n}/merge", merge_method = "squash")`,
`gh::gh("POST /repos/{owner}/{repo}/actions/workflows/{file}/dispatches", ref = ...)`. **Before merging a feature
branch into `main`, update `NEWS.md`** with the user-facing changes (linking any
relevant decision record via full GitHub URL) — an empty changelog entry is a
smell, and R CMD check flags a NEWS with no entries (decision 0007).

**Formatting is enforced by CI** (`format-check.yaml` runs `air format . --check`)
but is **not** part of `devtools::check()`. Run `air format .` before pushing, or
enable the tracked pre-commit hook once per clone: `git config core.hooksPath
.githooks` (it mirrors the CI check; skips gracefully if `air` isn't on PATH).
