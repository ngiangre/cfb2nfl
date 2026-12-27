# Semantic-layer DuckDB views (F26 slice 10, decision 0081): `career_summary`,
# `team_season` and `team_draft` are the pipeline's dbplyr builders rendered to
# SQL, so a view and its target are one implementation.

# The college roster the views build on, as a lazy table: the six columns the
# derived tables read, from the membership fact. Not membership_roster(): that
# collects the fact to a data frame, which a view cannot.
tbl_college_roster <- function(con) {
  organization <- dplyr::tbl(con, "dimension_organization") |>
    dplyr::select("organization_key", "organization_name")
  dplyr::tbl(con, "fact_membership_season") |>
    dplyr::filter(.data$role == "college_player") |>
    dplyr::left_join(organization, by = "organization_key") |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      season = as.integer(.data$season),
      .data$first_name,
      .data$last_name,
      team = dplyr::coalesce(
        .data$team_name,
        .data$school_name,
        .data$organization_name
      ),
      .data$position
    )
}

# The enrolled roster, the base of all three views.
tbl_roster_enrolled <- function(con) {
  build_roster_enrolled(
    tbl_college_roster(con),
    dplyr::tbl(con, "recruiting"),
    college_stat_lines(dplyr::tbl(con, "statistic_player_season"))
  )
}

# The pipeline passes `player_stats`; a bundle has only the pooled table, whose
# college rows carry the same player, season and team.
college_stat_lines <- function(statistic_player_season) {
  statistic_player_season |>
    dplyr::filter(.data$league == "college_football_data") |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      season = as.integer(.data$season),
      team = .data$recorded_team_name
    )
}

tbl_team_season <- function(con) {
  build_team_season(
    tbl_roster_enrolled(con),
    dplyr::tbl(con, "fact_membership_season"),
    dplyr::tbl(con, "dimension_organization"),
    college_stat_lines(dplyr::tbl(con, "statistic_player_season")),
    dplyr::tbl(con, "fact_game"),
    dplyr::tbl(con, "fact_team_game"),
    dplyr::tbl(con, "fact_organization_membership")
  )
}

tbl_team_draft <- function(con) {
  exits <- build_exit_cohort(
    tbl_roster_enrolled(con),
    dplyr::tbl(con, "picks"),
    dplyr::tbl(con, "outcomes")
  )
  build_team_draft(exits, tbl_team_season(con))
}

#' SQL for the semantic-layer DuckDB views
#'
#' `career_summary`, `team_season` and `team_draft` as functions of the
#' connection that return lazy dbplyr queries over base tables of the bundle
#' (F26 slice 10, decision 0081). They call the same builders the pipeline
#' runs, [build_career_summary()], [build_team_season()] and
#' [build_team_draft()] (with [build_exit_cohort()]), so a view needs only its
#' `requires` tables. [create_semantic_view()] renders each with
#' [dbplyr::sql_render()] inside `CREATE VIEW`.
#'
#' @return A named list, one element per view, each a list with `name`, `sql`
#'   (a function of the connection that returns a lazy query) and `requires`
#'   (base tables it reads).
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' views <- semantic_views()
#' names(views)
#' views$career_summary$requires
#' }
semantic_views <- function() {
  list(
    career_summary = list(
      name = "career_summary",
      sql = \(con) build_career_summary(tbl_roster_enrolled(con)),
      requires = c(
        "fact_membership_season",
        "dimension_organization",
        "statistic_player_season",
        "recruiting"
      )
    ),
    team_season = list(
      name = "team_season",
      sql = tbl_team_season,
      requires = c(
        "fact_membership_season",
        "dimension_organization",
        "statistic_player_season",
        "recruiting",
        "fact_game",
        "fact_team_game",
        "fact_organization_membership"
      )
    ),
    team_draft = list(
      name = "team_draft",
      sql = tbl_team_draft,
      requires = c(
        "fact_membership_season",
        "dimension_organization",
        "statistic_player_season",
        "recruiting",
        "fact_game",
        "fact_team_game",
        "fact_organization_membership",
        "picks",
        "outcomes"
      )
    )
  )
}

#' Create one semantic view in a DuckDB connection
#'
#' A view's `sql` is either a SELECT string or a function of the connection
#' that returns a lazy dbplyr query over the tables already in `con`, which
#' is rendered with [dbplyr::sql_render()] (decision 0081).
#'
#' @param con An open DBI connection to DuckDB that holds the view's
#'   `requires` tables.
#' @param view One element of [semantic_views()].
#' @return The view's name, invisibly. The view exists in `con`.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' DBI::dbGetQuery(con, "SELECT count(*) FROM career_summary")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
create_semantic_view <- function(con, view) {
  sql <- if (is.function(view$sql)) {
    as.character(dbplyr::sql_render(view$sql(con)))
  } else {
    view$sql
  }
  DBI::dbExecute(con, sprintf("CREATE VIEW %s AS %s", view$name, sql))
  invisible(view$name)
}

#' Run a dbplyr derived-table builder on in-memory data
#'
#' Registers each data frame (or Arrow dataset) in `...` in a throwaway
#' in-memory DuckDB without copying, calls `.fn` with them as lazy tables, and
#' collects the result once. Other arguments (a `max_span`, say) pass through
#' unchanged. This is how the pipeline and the tests run the builders that the
#' DuckDB views also render (decision 0081).
#'
#' @param .fn A builder taking lazy tables and returning a lazy table, such as
#'   [build_career_summary()].
#' @param ... Named arguments for `.fn`. Data frames and Arrow datasets become
#'   lazy tables; anything else is passed as is.
#' @return A tibble, the collected result of `.fn`.
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' compute_derived(build_career_summary, roster = load_fixture("roster"))
#' }
compute_derived <- function(.fn, ...) {
  args <- rlang::list2(...)
  if (length(args) && !rlang::is_named(args)) {
    cli::cli_abort("Every argument in {.arg ...} must be named.")
  }
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  lazy <- Map(
    \(name, x) {
      if (is.data.frame(x)) {
        duckdb::duckdb_register(con, name, x)
        dplyr::tbl(con, name)
      } else if (inherits(x, "Dataset")) {
        duckdb::duckdb_register_arrow(con, name, x)
        dplyr::tbl(con, name)
      } else {
        x
      }
    },
    names(args),
    args
  )
  dplyr::collect(rlang::exec(.fn, !!!lazy))
}
