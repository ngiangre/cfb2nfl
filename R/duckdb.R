# Bundle the cleaned tables into a single queryable DuckDB file (decision 0016).
# Built as the `duckdb_file` pipeline target (see _targets.R) so it is part of
# the DAG and rebuilt whenever an upstream table changes; published alongside
# the parquet on the data-latest release. It carries the CLEANED,
# contract-checked tables — the schemas documented in inst/dict/*.yml — not the
# raw ingest parquet, plus the derived tables that more than one investigation
# relies on (decision 0041), a slimmed `audit_log`, a `_meta` table with
# build/season-completeness metadata, and an auto-generated `_schema_manifest`
# (grain + key read from the dictionaries at build time, so the manifest can
# never silently drift from inst/dict) (decision 0027).

#' Bundle cleaned tables into a queryable DuckDB database
#'
#' Writes each supplied data frame as a table in a single DuckDB database file,
#' so the whole cfb2nfl data model can be explored with SQL from one asset
#' (decision 0016). The database is rebuilt from scratch on each call so a
#' dropped or renamed table never lingers. Intended to run as the `duckdb_file`
#' target: it bundles the cleaned tables whose schemas are documented in
#' `inst/dict/*.yml`.
#'
#' Two generated metadata structures are added on every build (decision 0027):
#' a `_schema_manifest` table — grain, key and dictionary path per table, read
#' from `inst/dict/*.yml` at build time — and a `_meta` table with the refresh
#' timestamp and the last COMPLETE college season / NFL draft (later seasons
#' may be partial; see [last_complete_cfb_season()]).
#'
#' @param tables A named list of data frames. Each name becomes a DuckDB table
#'   (e.g. `conference_tiers = tiers`).
#' @param db_path Output DuckDB file path.
#' @param max_bytes Largest allowed file size; the default is GitHub's 2 GiB
#'   release-asset limit, so an oversized bundle fails the build instead of the
#'   upload.
#' @param views Named list from [compatibility_views()]: each element carries
#'   `table` (the new table) and `renames` (old column name = new column
#'   name). Optional `filter` restricts rows; optional `query` supplies the
#'   full SELECT for a view that joins dimensions, and `requires` lists its
#'   input tables.
#' @param allow_missing_view_inputs Whether to skip views whose required inputs
#'   are absent. Toy bundles use `TRUE`; the published bundle sets `FALSE` so a
#'   renamed or omitted input cannot silently remove a compatibility view.
#'
#' @return `db_path`, invisibly (so the target can track it with
#'   `format = "file"`). The file holds one table per element of `tables`
#'   (same rows and columns), plus `_schema_manifest` (one row per table) and
#'   `_meta` (one row).
#' @seealso [schema_manifest()] and [build_meta()] for the two generated
#'   tables; [format_arrow_lazy()] for the lazy inputs it copies from parquet.
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' # Two toy tables bundled into a throwaway database.
#' tiers <- tibble::tibble(
#'   season = 2024L,
#'   conference = c("SEC", "Sun Belt"),
#'   tier = c(3L, 2L)
#' )
#' teams <- tibble::tibble(
#'   team = c("Georgia", "Troy"),
#'   conference = c("SEC", "Sun Belt")
#' )
#' db <- build_duckdb(
#'   list(conference_tiers = tiers, teams = teams),
#'   db_path = tempfile(fileext = ".duckdb")
#' )
#' con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
#' DBI::dbListTables(con)
#' DBI::dbGetQuery(con, "SELECT table_name, documented FROM _schema_manifest")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
build_duckdb <- function(
  tables,
  db_path = "data/cfb2nfl.duckdb",
  max_bytes = 2 * 1024^3,
  views = list(),
  allow_missing_view_inputs = TRUE
) {
  rlang::check_installed(
    c("DBI", "duckdb", "yaml"),
    reason = "to build the DuckDB data asset."
  )
  if (
    !length(tables) || is.null(names(tables)) || any(!nzchar(names(tables)))
  ) {
    cli::cli_abort("{.arg tables} must be a non-empty {.emph named} list.")
  }

  dir.create(dirname(db_path), showWarnings = FALSE, recursive = TRUE)
  # Rebuild from scratch so a dropped/renamed table never lingers.
  if (file.exists(db_path)) {
    file.remove(db_path)
  }
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir = db_path)
  open <- TRUE
  on.exit(if (open) DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  for (name in names(tables)) {
    write_duckdb_table(con, name, tables[[name]])
  }
  # Compatibility views over renamed tables (decision 0062): one release.
  for (name in names(views)) {
    view <- views[[name]]
    if (is.null(view$requires)) {
      view$requires <- view$table
    }
    if (!all(view$requires %in% names(tables))) {
      if (!allow_missing_view_inputs) {
        cli::cli_abort(c(
          "Compatibility view {.val {name}} is missing required input tables.",
          "x" = "Absent: {.val {setdiff(view$requires, names(tables))}}."
        ))
      }
      next
    }
    if (!is.null(view$query)) {
      DBI::dbExecute(
        con,
        sprintf("CREATE VIEW %s AS %s", name, view$query)
      )
      next
    }
    target <- view$table
    cols <- names(DBI::dbGetQuery(
      con,
      sprintf("SELECT * FROM %s LIMIT 0", target)
    ))
    select_list <- paste(
      vapply(
        cols,
        function(col) {
          old <- names(view$renames)[view$renames == col]
          if (length(old)) {
            sprintf('\"%s\" AS \"%s\"', col, old[1])
          } else {
            sprintf('\"%s\"', col)
          }
        },
        character(1)
      ),
      collapse = ", "
    )
    filter <- if (is.null(view$filter) || !nzchar(view$filter)) {
      ""
    } else {
      sprintf(" WHERE %s", view$filter)
    }
    DBI::dbExecute(
      con,
      sprintf(
        "CREATE VIEW %s AS SELECT %s FROM %s%s",
        name,
        select_list,
        target,
        filter
      )
    )
  }

  # Materialize first: dbWriteTable takes its value argument lazily, and its
  # own `trim` handling collides with format() calls inside the builders.
  manifest <- schema_manifest(names(tables))
  meta <- build_meta()
  DBI::dbWriteTable(con, "_schema_manifest", manifest)
  DBI::dbWriteTable(con, "_meta", meta)
  DBI::dbDisconnect(con, shutdown = TRUE)
  open <- FALSE

  # GitHub release assets must be under 2 GiB; fail here, not at upload.
  size <- file.size(db_path)
  if (size >= max_bytes) {
    cli::cli_abort(c(
      "{.path {db_path}} is {round(size / 1024^3, 2)} GiB, over the {round(max_bytes / 1024^3, 2)} GiB release-asset limit.",
      "i" = "Drop or slim a table before publishing (plans/nfl-pbp.md, release capacity)."
    ))
  }

  cli::cli_alert_success(
    "Built DuckDB {.path {db_path}} with {length(tables)} table{?s}: {.val {names(tables)}}."
  )
  invisible(db_path)
}

#' Write one table into an open DuckDB connection
#'
#' The per-table step of [build_duckdb()]. A lazy parquet dataset
#' ([format_arrow_lazy()]) is copied by DuckDB straight from its files, never
#' through R. The table is created from a zero-row R copy first, so its
#' column types are the ones the R route gives (DuckDB would read a tz-aware
#' timestamp as TIMESTAMPTZ, R writes TIMESTAMP), and the session is held in
#' UTC so that cast keeps the instant R would store. Anything else goes
#' through a data frame.
#'
#' @param con An open DBI connection to a DuckDB database.
#' @param name Table name to create (an existing table is replaced).
#' @param x A data frame, or a lazy Arrow table ([lazy_arrow]).
#' @return `name`, invisibly. The table has the same rows and columns as `x`.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb())
#' roster <- tibble::tibble(playerId = c("101", "102"), season = 2024L)
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(roster, path)
#' write_duckdb_table(con, "roster", arrow::open_dataset(path))
#' DBI::dbGetQuery(con, "SELECT * FROM roster")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
write_duckdb_table <- function(con, name, x) {
  if (
    inherits(x, "FileSystemDataset") &&
      inherits(x$format, "ParquetFileFormat")
  ) {
    proto <- as.data.frame(dplyr::collect(utils::head(x, 0L)))
    DBI::dbWriteTable(con, name, proto, overwrite = TRUE)
    tz <- DBI::dbGetQuery(con, "SELECT current_setting('TimeZone') AS tz")$tz
    DBI::dbExecute(con, "SET TimeZone = 'UTC'")
    on.exit(DBI::dbExecute(con, paste0("SET TimeZone = '", tz, "'")))
    files <- paste0("'", gsub("'", "''", x$files), "'", collapse = ", ")
    DBI::dbExecute(
      con,
      paste0(
        "INSERT INTO ",
        DBI::dbQuoteIdentifier(con, name),
        " BY NAME SELECT * FROM read_parquet([",
        files,
        "])"
      )
    )
  } else {
    DBI::dbWriteTable(
      con,
      name,
      as.data.frame(collect_cols(x)),
      overwrite = TRUE
    )
  }
  invisible(name)
}

#' Build the schema manifest for the DuckDB bundle
#'
#' One row per bundled table, read from the package's `inst/dict/*.yml`
#' dictionaries at build time: grain + key (`grain_key`) and the dictionary
#' file path. Tables without a dictionary get `NA` documentation fields, so the
#' manifest doubles as a drift check visible inside the asset itself: an
#' undocumented bundled table shows up as `documented = FALSE`.
#'
#' @param table_names Names of the tables bundled into the DuckDB file.
#' @param dict_dir Directory holding the `inst/dict` YAML files (defaults to
#'   the installed package's copy; override for tests).
#'
#' @return A tibble, one row per element of `table_names` (in that order),
#'   with `table_name`, `documented` (logical), `grain_key` and `dict_file`.
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' # A documented table and one with no dictionary.
#' schema_manifest(c("roster", "scratch_table"))
#' }
schema_manifest <- function(
  table_names,
  dict_dir = app_sys("dict")
) {
  docs <- vapply(
    table_names,
    \(nm) {
      path <- file.path(dict_dir, paste0(nm, ".yml"))
      if (!file.exists(path)) {
        return(NA_character_)
      }
      y <- yaml::read_yaml(path)
      paste0(y$grain, " | key: ", y$key)
    },
    character(1)
  )
  tibble::tibble(
    table_name = table_names,
    documented = !is.na(docs),
    grain_key = unname(docs),
    dict_file = unname(ifelse(
      is.na(docs),
      NA_character_,
      file.path("inst", "dict", paste0(table_names, ".yml"))
    ))
  )
}

#' Build the `_meta` table for the DuckDB bundle
#'
#' One row of build-time context for SQL users (decision 0027): when the bundle
#' was refreshed, and which college season / NFL draft class are the most recent
#' ones known to be COMPLETE. Later seasons may be partial (an in-progress
#' season, an unsigned draft class) — out-of-time model frames and
#' "career completed" logic must stop at these values.
#'
#' @param as_of Reference date (default today; override for tests).
#'
#' @return A one-row tibble: `refreshed_at` (UTC time of the call), `as_of`
#'   (the date, as text), `last_complete_cfb_season` and
#'   `last_complete_nfl_draft` (integers).
#' @seealso [last_complete_cfb_season()], [last_complete_nfl_draft()].
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' # Mid-December: the 2025 regular season is done, the 2026 draft is not.
#' build_meta(as.Date("2025-12-15"))
#' }
build_meta <- function(as_of = Sys.Date()) {
  # Compute before the tibble() data mask: inside it, `as_of` would resolve to
  # the just-created character column, not the date argument.
  refreshed <- as.POSIXct(format(Sys.time()), tz = "UTC")
  complete_cfb <- last_complete_cfb_season(as_of)
  complete_draft <- last_complete_nfl_draft(as_of)
  tibble::tibble(
    refreshed_at = refreshed,
    as_of = as.character(as_of),
    last_complete_cfb_season = complete_cfb,
    last_complete_nfl_draft = complete_draft
  )
}

#' Compatibility views from the rename ledger
#'
#' F26 renames tables and columns (decision 0062). Inside the DuckDB asset, a
#' renamed table gets a compatibility VIEW under its old name, selecting the
#' renamed columns under their old names, so a query written before the
#' release keeps running for one release (the views are removed by the next
#' slice). A rename inside a table that keeps its name (`outcomes`) cannot be
#' viewed over, so those ledger rows are documentation only; a column that
#' moved to another table (the drafted labels) likewise has no view.
#'
#' @param path The rename ledger (`inst/ontology/renames.csv`).
#' @return A named list, one element per renamed table: `table` (the new table
#'   the old name resolves to), `renames` (a named character vector, old column
#'   name = new column name), optional `filter` and `query`, and the tables the
#'   view `requires`. An empty list when the ledger has no table renames.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' compatibility_views() # ps_change: table player_season_changes, old column names
#' }
compatibility_views <- function(path = ontology_file("renames.csv")) {
  ledger <- utils::read.csv(path, colClasses = "character")
  if (!"filter" %in% names(ledger)) {
    ledger$filter <- ""
  }
  ledger <- ledger[ledger$old_table != ledger$new_table, , drop = FALSE]
  # The marker row (empty old_column) says which new table the old name
  # resolves to; rows aimed at another table (a moved column) are
  # documentation only, since no view can restore them.
  markers <- ledger[!nzchar(ledger$old_column), , drop = FALSE]
  if (!nrow(markers)) {
    return(list())
  }
  # Splits of one old table over several facts (decision 0066): `games`
  # pivots the two team-game rows back to home/away columns, `plays` re-reads
  # the game context it no longer stores. Left joins keep every fact row.
  queries <- list(
    games = "SELECT g.game_identifier AS id, g.season, g.week, g.season_type AS \"seasonType\", g.start_date AS \"startDate\", g.start_time_to_be_determined AS \"startTimeTBD\", g.completed, g.neutral_site AS \"neutralSite\", g.conference_game AS \"conferenceGame\", g.attendance, g.venue_number AS \"venueId\", g.venue_name, CAST(substr(h.organization_key, 17) AS INTEGER) AS \"homeId\", h.recorded_team_name AS \"homeTeam\", h.recorded_classification AS \"homeClassification\", h.recorded_conference AS \"homeConference\", h.points AS \"homePoints\", h.pregame_elo AS \"homePregameElo\", h.postgame_elo AS \"homePostgameElo\", h.postgame_win_probability AS \"homePostgameWinProbability\", CAST(substr(a.organization_key, 17) AS INTEGER) AS \"awayId\", a.recorded_team_name AS \"awayTeam\", a.recorded_classification AS \"awayClassification\", a.recorded_conference AS \"awayConference\", a.points AS \"awayPoints\", a.pregame_elo AS \"awayPregameElo\", a.postgame_elo AS \"awayPostgameElo\", a.postgame_win_probability AS \"awayPostgameWinProbability\", g.excitement_index AS \"excitementIndex\", g.notes FROM fact_game g LEFT JOIN fact_team_game h ON h.game_identifier = g.game_identifier AND h.side = 'home' LEFT JOIN fact_team_game a ON a.game_identifier = g.game_identifier AND a.side = 'away'",
    plays = "SELECT p.play_identifier AS id, p.game_identifier AS \"gameId\", p.drive_source_value AS \"driveId\", p.season, g.week, g.season_type AS \"seasonType\", p.drive_number AS \"driveNumber\", p.play_number AS \"playNumber\", p.recorded_offense_team_name AS offense, o.recorded_conference AS \"offenseConference\", p.offense_score AS \"offenseScore\", p.recorded_defense_team_name AS defense, d.recorded_conference AS \"defenseConference\", p.defense_score AS \"defenseScore\", h.recorded_team_name AS home, a.recorded_team_name AS away, p.period, p.clock_minutes, p.clock_seconds, p.offense_timeouts AS \"offenseTimeouts\", p.defense_timeouts AS \"defenseTimeouts\", p.yardline, p.yards_to_goal AS \"yardsToGoal\", p.down, p.distance, p.yards_gained AS \"yardsGained\", p.scoring, p.play_type_number AS \"playTypeId\", p.play_type_text AS \"playType\", p.play_text AS \"playText\", p.predicted_points_added AS ppa, p.wall_clock AS wallclock FROM fact_play p LEFT JOIN fact_game g ON g.game_identifier = p.game_identifier LEFT JOIN fact_team_game h ON h.game_identifier = p.game_identifier AND h.side = 'home' LEFT JOIN fact_team_game a ON a.game_identifier = p.game_identifier AND a.side = 'away' LEFT JOIN fact_team_game o ON o.game_identifier = p.game_identifier AND o.side = p.offense_side LEFT JOIN fact_team_game d ON d.game_identifier = p.game_identifier AND d.side = p.defense_side",
    roster = "SELECT f.identifier_value AS \"playerId\", CAST(f.season AS INTEGER) AS season, f.first_name, f.last_name, COALESCE(f.team_name, o.organization_name) AS team, f.position, CAST(f.height AS INTEGER) AS height, CAST(f.weight AS INTEGER) AS weight, CAST(f.jersey_number AS INTEGER) AS jersey, CAST(f.class_year AS INTEGER) AS class_year, f.home_state, f.home_city FROM fact_membership_season f LEFT JOIN dimension_organization o USING (organization_key) WHERE f.role = 'college_player'",
    coaches = "SELECT CAST(f.identifier_value AS INTEGER) AS coach_id, f.coach_name, COALESCE(f.school_name, o.organization_name) AS school, f.coach_conference AS conference, CAST(f.season AS INTEGER) AS season, CAST(f.head_coach_games AS INTEGER) AS games, CAST(f.head_coach_wins AS INTEGER) AS wins, CAST(f.head_coach_losses AS INTEGER) AS losses, f.simple_rating_system AS srs, f.sp_plus_overall AS sp_overall, f.sp_plus_offense AS sp_offense, f.sp_plus_defense AS sp_defense FROM fact_membership_season f LEFT JOIN dimension_organization o USING (organization_key) WHERE f.role = 'college_head_coach'",
    nfl_rosters = "SELECT identifier_value AS gsis_id, CAST(season AS INTEGER) AS season, player_name, team_code AS nfl_team, position, status_code AS status, CAST(years_experience AS INTEGER) AS years_exp, CAST(height AS DOUBLE) AS height, CAST(weight AS INTEGER) AS weight, college_text AS college, CAST(jersey_number AS INTEGER) AS jersey_number, CAST(rookie_year AS INTEGER) AS rookie_year FROM fact_membership_season WHERE role = 'national_football_league_player'",
    nfl_rosters_weekly = "SELECT CAST(season AS INTEGER) AS season, CAST(week AS INTEGER) AS week, game_type, team_code AS team, identifier_value AS gsis_id, pro_football_reference_identifier AS pfr_id, full_name, position, depth_chart_position, CAST(jersey_number AS INTEGER) AS jersey_number, status_code AS status, status_description AS status_description_abbr, CAST(years_experience AS INTEGER) AS years_exp, CAST(entry_year AS INTEGER) AS entry_year, CAST(rookie_year AS INTEGER) AS rookie_year, draft_club, CAST(draft_number AS INTEGER) AS draft_number FROM fact_membership_week",
    teams = "SELECT o.organization_name AS team, CAST(o.college_football_data_team_number AS INTEGER) AS team_id, o.mascot, o.abbreviation, c.organization_name AS conference, o.classification, o.primary_color AS color, o.alternate_color AS alt_color, o.logo_light, o.logo_dark, p.place_name AS venue, p.city, p.state, p.latitude, p.longitude FROM dimension_organization o LEFT JOIN dimension_organization c ON o.current_conference_organization_key = c.organization_key LEFT JOIN dimension_place p ON o.venue_place_key = p.place_key WHERE o.organization_type = 'college_program' AND NOT o.game_only",
    conference_tiers = "SELECT DISTINCT CAST(f.season AS INTEGER) AS season, o.organization_name AS conference, CAST(f.tier AS INTEGER) AS tier, CASE f.tier WHEN 1 THEN 'FCS and below' WHEN 2 THEN 'Group of 5' WHEN 3 THEN 'Power' END AS tier_label FROM fact_organization_membership f JOIN dimension_organization o ON f.conference_organization_key = o.organization_key WHERE f.tier IS NOT NULL ORDER BY season, tier DESC, conference",
    play_stats = "SELECT CAST(p.game_identifier AS BIGINT) AS \"gameId\", p.season AS \"season\", g.week AS \"week\", t.recorded_team_name AS \"team\", t.recorded_conference AS \"conference\", o.recorded_team_name AS \"opponent\", CASE WHEN t.side = p.offense_side THEN p.offense_score ELSE p.defense_score END AS \"teamScore\", CASE WHEN t.side = p.offense_side THEN p.defense_score ELSE p.offense_score END AS \"opponentScore\", p.drive_source_value AS \"driveId\", CAST(p.play_identifier AS BIGINT) AS \"playId\", p.period AS \"period\", p.clock_minutes AS \"clock_minutes\", p.clock_seconds AS \"clock_seconds\", p.yards_to_goal AS \"yardsToGoal\", p.down AS \"down\", p.distance AS \"distance\", CAST(sp.identifier_value AS BIGINT) AS \"athleteId\", dp.full_name AS \"athleteName\", sp.statistic_type_number AS \"statTypeId\", pst.name AS \"statType\", sp.statistic_value AS \"stat\" FROM statistic_player_play sp JOIN fact_play p ON p.play_identifier = sp.play_identifier LEFT JOIN fact_game g ON g.game_identifier = p.game_identifier LEFT JOIN fact_membership_season m ON m.identifier_value = sp.identifier_value AND m.season = sp.season AND m.role = 'college_player' LEFT JOIN fact_team_game t ON t.game_identifier = p.game_identifier AND t.organization_key = m.organization_key LEFT JOIN fact_team_game o ON o.game_identifier = p.game_identifier AND o.side = CASE WHEN t.side = 'home' THEN 'away' ELSE 'home' END LEFT JOIN play_stat_types pst ON pst.id = sp.statistic_type_number LEFT JOIN dimension_identifier di ON di.namespace = sp.identifier_namespace AND di.identifier_value = sp.identifier_value LEFT JOIN dimension_person dp ON dp.person_key = di.person_key",
    game_player_stats = "SELECT CAST(sg.game_identifier AS BIGINT) AS \"gameId\", sg.season AS \"season\", g.week AS \"week\", g.season_type AS \"seasonType\", ps.recorded_team_name AS \"team\", ps.recorded_conference AS \"conference\", tg.side AS \"homeAway\", tg.points AS \"points\", sg.statistic_category AS \"category\", sg.statistic AS \"statType\", sg.identifier_value AS \"playerId\", dp.full_name AS \"player\", sg.statistic_value AS \"stat\" FROM statistic_player_game sg JOIN fact_game g ON g.game_identifier = TRY_CAST(sg.game_identifier AS BIGINT) LEFT JOIN (SELECT DISTINCT identifier_value, season, recorded_team_name, recorded_conference FROM statistic_player_season WHERE league = 'college_football_data') ps ON ps.identifier_value = sg.identifier_value AND ps.season = sg.season LEFT JOIN fact_team_game tg ON tg.game_identifier = g.game_identifier AND tg.recorded_team_name = ps.recorded_team_name LEFT JOIN dimension_identifier di ON di.namespace = sg.identifier_namespace AND di.identifier_value = sg.identifier_value LEFT JOIN dimension_person dp ON dp.person_key = di.person_key",
    game_team_stats = "SELECT CAST(stg.game_identifier AS BIGINT) AS \"gameId\", stg.season AS \"season\", g.week AS \"week\", g.season_type AS \"seasonType\", CAST(o.college_football_data_team_number AS INTEGER) AS \"teamId\", tg.recorded_team_name AS \"team\", tg.recorded_conference AS \"conference\", tg.side AS \"homeAway\", tg.points AS \"points\", stg.statistic_category AS \"category\", stg.statistic_value AS \"stat\" FROM statistic_team_game stg JOIN fact_game g ON g.game_identifier = CAST(stg.game_identifier AS BIGINT) JOIN fact_team_game tg ON tg.game_identifier = g.game_identifier AND tg.organization_key = stg.organization_key LEFT JOIN dimension_organization o ON o.organization_key = stg.organization_key",
    player_stats = "SELECT sps.season AS \"season\", sps.identifier_value AS \"playerId\", dp.full_name AS \"player\", m.position AS \"position\", sps.recorded_team_name AS \"team\", sps.recorded_conference AS \"conference\", sps.statistic_category AS \"category\", sps.statistic AS \"statType\", sps.statistic_value AS \"stat\" FROM statistic_player_season sps LEFT JOIN (SELECT DISTINCT identifier_value, season, position FROM fact_membership_season WHERE role = 'college_player') m ON m.identifier_value = sps.identifier_value AND m.season = sps.season LEFT JOIN dimension_identifier di ON di.namespace = sps.identifier_namespace AND di.identifier_value = sps.identifier_value LEFT JOIN dimension_person dp ON dp.person_key = di.person_key WHERE sps.league = 'college_football_data'",
    nfl_player_stats = "SELECT sps.identifier_value AS \"gsis_id\", dp.full_name AS \"player_name\", sps.season AS \"season\", CAST(MAX(CASE WHEN sps.statistic = 'games' THEN sps.statistic_value END) AS INTEGER) AS \"games\", MAX(CASE WHEN sps.statistic = 'pass_completions' THEN sps.statistic_value END) AS \"pass_completions\", MAX(CASE WHEN sps.statistic = 'pass_attempts' THEN sps.statistic_value END) AS \"pass_attempts\", MAX(CASE WHEN sps.statistic = 'pass_yards' THEN sps.statistic_value END) AS \"pass_yards\", MAX(CASE WHEN sps.statistic = 'pass_tds' THEN sps.statistic_value END) AS \"pass_tds\", MAX(CASE WHEN sps.statistic = 'pass_ints' THEN sps.statistic_value END) AS \"pass_ints\", MAX(CASE WHEN sps.statistic = 'rush_atts' THEN sps.statistic_value END) AS \"rush_atts\", MAX(CASE WHEN sps.statistic = 'rush_yards' THEN sps.statistic_value END) AS \"rush_yards\", MAX(CASE WHEN sps.statistic = 'rush_tds' THEN sps.statistic_value END) AS \"rush_tds\", MAX(CASE WHEN sps.statistic = 'targets' THEN sps.statistic_value END) AS \"targets\", MAX(CASE WHEN sps.statistic = 'receptions' THEN sps.statistic_value END) AS \"receptions\", MAX(CASE WHEN sps.statistic = 'rec_yards' THEN sps.statistic_value END) AS \"rec_yards\", MAX(CASE WHEN sps.statistic = 'rec_tds' THEN sps.statistic_value END) AS \"rec_tds\", MAX(CASE WHEN sps.statistic = 'def_solo_tackles' THEN sps.statistic_value END) AS \"def_solo_tackles\", MAX(CASE WHEN sps.statistic = 'def_sacks' THEN sps.statistic_value END) AS \"def_sacks\", MAX(CASE WHEN sps.statistic = 'def_ints' THEN sps.statistic_value END) AS \"def_ints\" FROM statistic_player_season sps LEFT JOIN dimension_identifier di ON di.namespace = sps.identifier_namespace AND di.identifier_value = sps.identifier_value LEFT JOIN dimension_person dp ON dp.person_key = di.person_key WHERE sps.league = 'national_football_league' GROUP BY sps.identifier_value, sps.season, dp.full_name"
  )
  requires <- list(
    games = c("fact_game", "fact_team_game"),
    plays = c("fact_play", "fact_game", "fact_team_game"),
    roster = c("fact_membership_season", "dimension_organization"),
    coaches = c("fact_membership_season", "dimension_organization"),
    nfl_rosters = "fact_membership_season",
    nfl_rosters_weekly = "fact_membership_week",
    teams = c("dimension_organization", "dimension_place"),
    conference_tiers = c(
      "fact_organization_membership",
      "dimension_organization"
    ),
    play_stats = c(
      "statistic_player_play",
      "fact_play",
      "fact_game",
      "fact_team_game",
      "fact_membership_season",
      "play_stat_types",
      "dimension_identifier",
      "dimension_person"
    ),
    game_player_stats = c(
      "statistic_player_game",
      "statistic_player_season",
      "fact_game",
      "fact_team_game",
      "dimension_identifier",
      "dimension_person"
    ),
    game_team_stats = c(
      "statistic_team_game",
      "fact_game",
      "fact_team_game",
      "dimension_organization"
    ),
    player_stats = c(
      "statistic_player_season",
      "fact_membership_season",
      "dimension_identifier",
      "dimension_person"
    ),
    nfl_player_stats = c(
      "statistic_player_season",
      "dimension_identifier",
      "dimension_person"
    )
  )
  lapply(stats::setNames(nm = markers$old_table), function(old_table) {
    marker <- markers[markers$old_table == old_table, , drop = FALSE][1, ]
    rows <- ledger[
      nzchar(ledger$old_column) &
        ledger$old_table == old_table &
        ledger$new_table == marker$new_table,
      ,
      drop = FALSE
    ]
    list(
      table = marker$new_table,
      renames = stats::setNames(rows$new_column, rows$old_column),
      filter = marker$filter,
      query = queries[[old_table]],
      requires = requires[[old_table]]
    )
  })
}
