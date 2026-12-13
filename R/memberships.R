#' Build the season membership fact
#'
#' Combines the three person-season source tables without discarding their
#' recorded strings. The parquet deliberately carries source identifiers and
#' names rather than `person_key`: identity links can change without changing
#' what a source recorded (F26 slice 3b).
#'
#' @param roster Cleaned `roster`.
#' @param coaches Cleaned `coaches`.
#' @param nfl_rosters Cleaned `nfl_rosters`.
#' @param organization Output of [build_dimension_organization()].
#' @return One row per `(identifier_namespace, identifier_value,
#'   organization_key, season, role)`, with null attributes for other roles.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' build_fact_membership_season(e$roster, e$coaches, example_nfl_rosters(), org)
#' }
build_fact_membership_season <- function(
  roster,
  coaches,
  nfl_rosters,
  organization
) {
  inputs <- list(
    roster = roster,
    coaches = coaches,
    nfl_rosters = nfl_rosters,
    organization = organization
  )
  missing <- names(inputs)[vapply(inputs, is.null, logical(1))]
  if (length(missing)) {
    cli::cli_abort(c(
      "All season membership sources are required.",
      "x" = "Null inputs: {.arg {missing}}."
    ))
  }
  coaches <- dplyr::collect(coaches)
  nfl_rosters <- dplyr::collect(nfl_rosters)
  organization <- dplyr::collect(organization)
  nfl_keys <- organization_key_for(
    nfl_rosters$nfl_team,
    organization,
    "national_football_league_club"
  )
  out <- dplyr::bind_rows(
    build_college_player_membership(roster, organization),
    tibble::tibble(
      identifier_namespace = "college_football_data_coach",
      identifier_value = as.character(coaches$coach_id),
      organization_key = organization_key_for(
        coaches$school,
        organization,
        "college_program"
      ),
      season = as.integer(coaches$season),
      role = "college_head_coach",
      school_name = coaches$school,
      coach_name = coaches$coach_name,
      coach_conference = coaches$conference,
      head_coach_games = as.integer(coaches$games),
      head_coach_wins = as.integer(coaches$wins),
      head_coach_losses = as.integer(coaches$losses),
      simple_rating_system = coaches$srs,
      sp_plus_overall = coaches$sp_overall,
      sp_plus_offense = coaches$sp_offense,
      sp_plus_defense = coaches$sp_defense
    ),
    tibble::tibble(
      identifier_namespace = "national_football_league_game_stats_and_info_service",
      identifier_value = nfl_rosters$gsis_id,
      organization_key = nfl_keys,
      season = as.integer(nfl_rosters$season),
      role = "national_football_league_player",
      player_name = nfl_rosters$player_name,
      team_code = nfl_rosters$nfl_team,
      position = nfl_rosters$position,
      status_code = nfl_rosters$status,
      years_experience = as.integer(nfl_rosters$years_exp),
      height = as.double(nfl_rosters$height),
      weight = as.integer(nfl_rosters$weight),
      college_text = nfl_rosters$college,
      jersey_number = as.integer(nfl_rosters$jersey_number),
      rookie_year = as.integer(nfl_rosters$rookie_year)
    )
  )
  out |>
    dplyr::select(
      "identifier_namespace",
      "identifier_value",
      "organization_key",
      "season",
      "role",
      dplyr::everything()
    )
}

#' @rdname build_fact_membership_season
#' @return The `college_player` rows of the season membership fact.
build_college_player_membership <- function(roster, organization) {
  roster <- dplyr::collect(roster)
  organization <- dplyr::collect(organization)
  tibble::tibble(
    identifier_namespace = "college_football_data_athlete",
    identifier_value = as.character(roster$playerId),
    organization_key = organization_key_for(
      roster$team,
      organization,
      "college_program"
    ),
    season = as.integer(roster$season),
    role = "college_player",
    team_name = roster$team,
    first_name = roster$first_name,
    last_name = roster$last_name,
    home_city = roster$home_city,
    home_state = roster$home_state,
    position = roster$position,
    height = as.double(roster$height),
    weight = as.integer(roster$weight),
    jersey_number = as.integer(roster$jersey),
    class_year = as.integer(roster$class_year)
  )
}

#' Register membership readers on a DuckDB connection
#'
#' Cards can keep their existing lazy dplyr and SQL queries while reading the
#' membership facts instead of the legacy base tables. The registered names are
#' temporary and distinct from the published table names.
#'
#' @param con A DuckDB connection containing `fact_membership_season` and
#'   `dimension_organization`.
#' @return The registered view names, invisibly.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' if (file.exists("data/cfb2nfl.duckdb")) { # Needs the published data bundle.
#'   con <- DBI::dbConnect(
#'     duckdb::duckdb(), "data/cfb2nfl.duckdb", read_only = TRUE
#'   )
#'   register_membership_readers(con)
#'   DBI::dbReadTable(con, "membership_roster")
#'   DBI::dbDisconnect(con, shutdown = TRUE)
#' }
#' }
register_membership_readers <- function(con) {
  fact <- DBI::dbReadTable(con, "fact_membership_season")
  organization <- DBI::dbReadTable(con, "dimension_organization")
  readers <- list(
    membership_roster = membership_roster(fact, organization),
    membership_coaches = membership_coaches(fact, organization),
    membership_nfl_roster = membership_nfl_roster(fact)
  )
  for (name in names(readers)) {
    duckdb::duckdb_register(con, name, readers[[name]], overwrite = TRUE)
  }
  # Session-local TEMP aliases so card code can keep querying the retired
  # base-table names (cf. register_game_readers()); nothing lands in the
  # bundle (decision 0071).
  aliases <- c(
    roster = "membership_roster",
    coaches = "membership_coaches",
    nfl_rosters = "membership_nfl_roster"
  )
  for (legacy in names(aliases)) {
    DBI::dbExecute(
      con,
      sprintf(
        "CREATE OR REPLACE TEMP VIEW %s AS SELECT * FROM %s",
        legacy,
        aliases[[legacy]]
      )
    )
  }
  invisible(names(readers))
}

#' Read the legacy roster shape from the membership fact
#'
#' `register_membership_readers()` also creates session-local TEMP views
#' named `roster`, `coaches` and `nfl_rosters` — the retired base-table
#' names — so card code can keep querying them without the bundle carrying
#' compatibility views (decision 0071).
#' @param fact Output of [build_fact_membership_season()].
#' @param organization Output of [build_dimension_organization()].
#' @return The cleaned `roster` columns, in their original order.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' fact <- build_fact_membership_season(
#'   e$roster, e$coaches, example_nfl_rosters(), org
#' )
#' membership_roster(fact, org)
#' }
membership_roster <- function(fact, organization) {
  fact <- dplyr::collect(fact) |>
    dplyr::filter(.data$role == "college_player")
  membership_school(fact, organization) |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      season = as.integer(.data$season),
      first_name = .data$first_name,
      last_name = .data$last_name,
      team = .data$organization_name,
      position = .data$position,
      height = as.integer(.data$height),
      weight = as.integer(.data$weight),
      jersey = as.integer(.data$jersey_number),
      class_year = as.integer(.data$class_year),
      home_state = .data$home_state,
      home_city = .data$home_city
    )
}

#' @rdname membership_roster
#' @return The cleaned `coaches` columns, in their original order.
membership_coaches <- function(fact, organization) {
  fact <- dplyr::collect(fact) |>
    dplyr::filter(.data$role == "college_head_coach")
  membership_school(fact, organization) |>
    dplyr::transmute(
      coach_id = as.integer(.data$identifier_value),
      coach_name = .data$coach_name,
      school = .data$organization_name,
      conference = .data$coach_conference,
      season = as.integer(.data$season),
      games = as.integer(.data$head_coach_games),
      wins = as.integer(.data$head_coach_wins),
      losses = as.integer(.data$head_coach_losses),
      srs = .data$simple_rating_system,
      sp_overall = .data$sp_plus_overall,
      sp_offense = .data$sp_plus_offense,
      sp_defense = .data$sp_plus_defense
    )
}

#' @rdname membership_roster
#' @return The cleaned `nfl_rosters` columns, in their original order.
membership_nfl_roster <- function(fact) {
  dplyr::collect(fact) |>
    dplyr::filter(.data$role == "national_football_league_player") |>
    dplyr::transmute(
      gsis_id = .data$identifier_value,
      season = as.integer(.data$season),
      player_name = .data$player_name,
      nfl_team = .data$team_code,
      position = .data$position,
      status = .data$status_code,
      years_exp = as.integer(.data$years_experience),
      height = as.double(.data$height),
      weight = as.integer(.data$weight),
      college = .data$college_text,
      jersey_number = as.integer(.data$jersey_number),
      rookie_year = as.integer(.data$rookie_year)
    )
}

#' Build the weekly membership fact
#'
#' Weekly NFL roster status stays separate from the season fact because its
#' grain and refresh cadence differ. Recorded codes and names are retained so
#' the compatibility reader is lossless.
#'
#' @param nfl_rosters_weekly Cleaned `nfl_rosters_weekly`.
#' @param organization Output of [build_dimension_organization()].
#' @return One row per `(identifier_namespace, identifier_value,
#'   organization_key, season, week)` with no `person_key`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' build_fact_membership_week(example_nfl_rosters_weekly(), org)
#' }
build_fact_membership_week <- function(nfl_rosters_weekly, organization) {
  weekly <- dplyr::collect(nfl_rosters_weekly)
  tibble::tibble(
    identifier_namespace = "national_football_league_game_stats_and_info_service",
    identifier_value = weekly$gsis_id,
    organization_key = organization_key_for(
      weekly$team,
      organization,
      "national_football_league_club"
    ),
    season = as.integer(weekly$season),
    week = as.integer(weekly$week),
    game_type = weekly$game_type,
    team_code = weekly$team,
    pro_football_reference_identifier = weekly$pfr_id,
    full_name = weekly$full_name,
    position = weekly$position,
    depth_chart_position = weekly$depth_chart_position,
    jersey_number = as.integer(weekly$jersey_number),
    status_code = weekly$status,
    status_description = weekly$status_description_abbr,
    years_experience = as.integer(weekly$years_exp),
    entry_year = as.integer(weekly$entry_year),
    rookie_year = as.integer(weekly$rookie_year),
    draft_club = weekly$draft_club,
    draft_number = as.integer(weekly$draft_number)
  )
}

#' Read the legacy weekly NFL roster shape from the membership fact
#'
#' @param fact Output of [build_fact_membership_week()].
#' @return The cleaned `nfl_rosters_weekly` columns, in their original order.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' fact <- build_fact_membership_week(example_nfl_rosters_weekly(), org)
#' membership_nfl_roster_weekly(fact)
#' }
membership_nfl_roster_weekly <- function(fact) {
  dplyr::collect(fact) |>
    dplyr::transmute(
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      game_type = .data$game_type,
      team = .data$team_code,
      gsis_id = .data$identifier_value,
      pfr_id = .data$pro_football_reference_identifier,
      full_name = .data$full_name,
      position = .data$position,
      depth_chart_position = .data$depth_chart_position,
      jersey_number = as.integer(.data$jersey_number),
      status = .data$status_code,
      status_description_abbr = .data$status_description,
      years_exp = as.integer(.data$years_experience),
      entry_year = as.integer(.data$entry_year),
      rookie_year = as.integer(.data$rookie_year),
      draft_club = .data$draft_club,
      draft_number = as.integer(.data$draft_number)
    )
}

#' @rdname membership_roster
#' @keywords internal
membership_school <- function(fact, organization) {
  fact |>
    dplyr::left_join(
      dplyr::collect(organization) |>
        dplyr::select("organization_key", "organization_name"),
      by = "organization_key",
      relationship = "many-to-one"
    ) |>
    dplyr::mutate(
      organization_name = dplyr::coalesce(
        .data$team_name,
        .data$school_name,
        .data$organization_name
      )
    )
}
