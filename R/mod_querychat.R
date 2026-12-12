# Self-contained QueryChat module: all querychat data processing (dictionary
# context, greeting, QueryChat construction, table registration) lives here so
# app.R stays declarative and the chat page sits in a navbar panel.

#' Build the QueryChat object for the app
#'
#' The `inst/dict` dictionaries and the join-namespace rules as the model's
#' context, a greeting with suggested questions, and every bundle table
#' registered. Parked: the app does not mount the chat (its call sites in
#' [app_ui()] and [app_server()] are commented out).
#'
#' @param con An open DBI connection to the bundle.
#' @param tables Table names to register; the first is the default.
#' @return A `querychat::QueryChat` R6 object.
#' @family app modules
#' @keywords internal
#' @examples
#' \dontrun{
#' # Needs a Posit-hosted model (ellmer::chat_posit()); interactive sessions only.
#' if (interactive()) {
#'   d <- app_data(example_duckdb())
#'   qc <- querychat_setup(d$con, d$tables)
#' }
#' }
querychat_setup <- function(con, tables) {
  dict_files <- list.files(
    app_sys("dict"),
    "\\.yml$",
    full.names = TRUE
  )
  data_description <- paste(
    c(
      "CFB stats: what shapes a college football player's path to the NFL draft.",
      "Player key: player_stats.playerId, roster.playerId, picks.playerId are one namespace (never join players on name).",
      "Team key: player_stats.team = roster.team = coaches.school = teams.team (teams is display-only metadata).",
      "Coach context: join (team, season) to coaches (school, season); a school can have >1 head coach in a season.",
      "Conference tiers are season-aware: join (conference, season) to conference_tiers.",
      "NFL side: use nfl_pick_link (name-guarded draft-slot bridge) to get gsis_id; then join (gsis_id, season) to nfl_rosters, or (identifier_value = gsis_id, season) to statistic_player_season rows with league = 'national_football_league'. NEVER join picks.nflAthleteId to nflverse.",
      "recruiting.athleteId is an untrusted namespace: never join it to playerId; recruiting links are name-guarded in the pipeline only.",
      "combine.athlete_id is the CFBD playerId namespace (NA when unmatched; see link_method). Combine measurables are pre-draft: never use them as in-career inputs.",
      "statistic_player_season is LONG (one row per identifier_value-season-statistic) and pools college and NFL seasons by `league`; NFL rows record no team and their identifier_value is the gsis_id. Pivot `statistic` wider before comparing statistics; the six statistic_* tables carry source ids, not person_key.",
      "player_stats is LONG (one row per player-season-category-statType-stat); aggregate to player-season grain before joining, or use the wide player_season_stats.",
      "player_season_changes carries no labels (the drafted/NFL labels are only in outcomes), so it is already leakage-safe.",
      "Join keys:",
      "player_stats/roster/player_season_stats/player_season_changes/roster_flags/career_summary on (playerId [, season]);",
      "picks on playerId (draft year in `year`);",
      "picks <-> nfl_pick_link on draft slot (year, round, overall) = (season, round, pick);",
      "nfl_pick_link/nfl_draft_picks on (season, round, pick);",
      "nfl_rosters on (gsis_id, season); statistic_player_season (league = 'national_football_league') on (identifier_value = gsis_id, season);",
      "combine on athlete_id = playerId; on draft slot (draft_year, draft_round, draft_ovr) = picks (year, round, overall);",
      "stat_taxonomy on (category, statType).",
      "Data dictionaries follow."
    ),
    vapply(
      dict_files,
      function(f) {
        paste0(
          "## ",
          basename(f),
          "\n\n",
          paste(readLines(f), collapse = "\n"),
          collapse = "\n\n"
        )
      },
      character(1)
    ),
    collapse = "\n\n"
  )

  greeting <- sprintf(
    "Welcome to **cfb2nfl**  --  exploring what shapes a college football player's
path to the NFL draft. This DuckDB bundle has **%d tables**: college stat lines
(`player_season_stats` is the wide, player-season base table), rosters,
coaches, recruiting, draft picks, and NFL outcomes via `nfl_pick_link`.

Tables join on shared keys  --  `playerId` across college tables, `gsis_id` on the
NFL side  --  so feel free to ask questions that span them.

##### Explore the data
<ul>
<li><span class=\"suggestion\">What tables are in the database and what does each cover?</span></li>
<li><span class=\"suggestion\">How many players, teams, and seasons does player_season_stats cover?</span></li>
</ul>

##### Analyze performance
<ul>
<li><span class=\"suggestion\">Who were the top 10 passing leaders by season yardage?</span></li>
<li><span class=\"suggestion\">What was the drafted rate of players by conference tier, joining player_season_stats to conference_tiers and picks?</span></li>
</ul>
",
    length(tables)
  )

  qc <- querychat::QueryChat$new(
    con,
    tables[1],
    data_description = data_description,
    greeting = greeting,
    client = ellmer::chat_posit(model = "zai-org/GLM-5.3-Flash")
  )
  qc$add_tables(con, tables[-1])
  qc
}

#' QueryChat module (parked)
#'
#' A chat that answers questions with SQL against the bundle
#' ([querychat_setup()]). Not mounted in the app for now.
#'
#' @param id Module id.
#' @return `mod_querychat_ui()`: a tag list holding the chat's UI output.
#'   `mod_querychat_server()`: called for its side effects.
#' @family app modules
#' @keywords internal
#' @examples
#' \dontrun{
#' mod_querychat_ui("query")
#' }
mod_querychat_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::uiOutput(ns("qc_ui"))
  )
}

#' @rdname mod_querychat_ui
#' @param con An open DBI connection to the bundle.
#' @param tables Table names to register.
mod_querychat_server <- function(id, con, tables) {
  shiny::moduleServer(id, function(input, output, session) {
    qc <- querychat_setup(con, tables)
    # querychat >= 0.4: id is keyword-only ($server's first positional arg is
    # data_source), and a NULL data_source uses the tables registered at setup.
    chat_id <- session$ns("chat")
    output$qc_ui <- shiny::renderUI(qc$ui(id = chat_id))
    qc$server(id = chat_id)
  })
}
