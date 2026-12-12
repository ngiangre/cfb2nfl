# The six statistic tables (F26 slice 5, decision 0067): one long table per
# bearer and grain, replacing play_stats, game_player_stats, game_team_stats,
# player_stats, nfl_player_stats, nfl_snap_counts, the coach-row team measures
# and the nfl_draft_picks career block. Rows carry source identifiers
# (`identifier_namespace`/`identifier_value`), never `person_key` — the
# refresh splices must not depend on the identity build — and where CFBD and
# nflverse rows share a grain a `league` column separates the vocabularies.

statistic_player_play_columns <- c(
  "play_identifier",
  "game_identifier",
  "identifier_namespace",
  "identifier_value",
  "statistic_type_number",
  "statistic",
  "statistic_value",
  "season"
)

statistic_player_game_columns <- c(
  "league",
  "game_identifier",
  "identifier_namespace",
  "identifier_value",
  "statistic_category",
  "statistic",
  "statistic_value",
  "season"
)

statistic_team_game_columns <- c(
  "game_identifier",
  "season",
  "organization_key",
  "statistic_category",
  "statistic",
  "statistic_value"
)

statistic_player_season_columns <- c(
  "league",
  "season",
  "identifier_namespace",
  "identifier_value",
  "organization_key",
  "recorded_team_name",
  "recorded_conference",
  "statistic_category",
  "statistic",
  "statistic_value"
)

statistic_team_season_columns <- c(
  "organization_key",
  "season",
  "statistic",
  "statistic_value"
)

statistic_player_career_columns <- c(
  "identifier_namespace",
  "identifier_value",
  "statistic",
  "statistic_value"
)

# The team-game categories CFBD records as compound strings, with the statistic
# name prefix and the two suffixes each splits into. Anything else hyphenated
# is a negative number, not a compound.
compound_team_statistics <- list(
  thirdDownEff = c("third_down", "conversions", "attempts"),
  fourthDownEff = c("fourth_down", "conversions", "attempts"),
  completionAttempts = c("pass", "completions", "attempts"),
  totalPenaltiesYards = c("penalty", "penalties", "penalty_yards")
)

# The player-game statTypes CFBD records as "made/attempted" strings, with the
# two statistic names each splits into.
compound_player_statistics <- list(
  "C/ATT" = c("completions", "attempts"),
  "XP" = c("extra_points_made", "extra_point_attempts"),
  "FG" = c("field_goals_made", "field_goal_attempts"),
  "TOT" = c("made", "attempts")
)

#' Parse a numeric statistic value
#'
#' CFBD records statistic values as text; blanks and placeholder dashes
#' (`"--"`) become `NA`, everything else parses as a number.
#'
#' @param x Character values.
#' @return A double vector, `NA` where the value is missing or a placeholder.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' parse_statistic_value(c("25", "7.4", "-12", "--", NA))
#' }
parse_statistic_value <- function(x) {
  out <- suppressWarnings(as.numeric(x))
  out[x %in% c("", "--", "-")] <- NA_real_
  out
}

#' Split a two-numbers-in-one-string statistic
#'
#' Team-game categories like `thirdDownEff` ("3-12") and player-game
#' statTypes like `C/ATT` ("14/29") hold two numbers in one string
#' (decision 0067). Splits on one or more hyphens or slashes between the two
#' numbers; a string that does not match yields `NA`s. The two names are the
#' two elements of `names`.
#'
#' @param x Compound strings.
#' @param names A length-2 character vector of the two statistic names.
#' @return A tibble with `statistic_one`, `statistic_two`, `value_one` and
#'   `value_two`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' split_compound_statistic(
#'   c("3-12", "1--7", "9"),
#'   c("third_down_conversions", "third_down_attempts")
#' )
#' }
split_compound_statistic <- function(x, names) {
  hit <- grepl("^-?[0-9]+[-/+]+-?[0-9]+$", x)
  first <- rep(NA_real_, length(x))
  first[hit] <- parse_statistic_value(
    sub("^(-?[0-9]+)[-/+]+(-?[0-9]+)$", "\\1", x[hit])
  )
  second <- rep(NA_real_, length(x))
  second[hit] <- parse_statistic_value(
    sub("^(-?[0-9]+)[-/+]+(-?[0-9]+)$", "\\2", x[hit])
  )
  tibble::tibble(
    statistic_one = dplyr::if_else(hit, names[1], NA_character_),
    statistic_two = dplyr::if_else(hit, names[2], NA_character_),
    value_one = dplyr::if_else(hit, first, NA_real_),
    value_two = dplyr::if_else(hit, second, NA_real_)
  )
}

#' Statistic name from a CFBD category or statType
#'
#' The long CFBD tables key statistics on `(category, statType)`; both spell
#' out to snake_case here so the vocabulary is text until `dimension_concept`
#' takes over (slice 7).
#'
#' @param x Source category or statType strings.
#' @return Snake-case character strings.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' statistic_name(c("thirdDownEff", "QB HUR"))
#' }
statistic_name <- function(x) {
  x <- tolower(x)
  x <- gsub("[^a-z0-9]+", "_", x)
  x <- gsub("_+", "_", x)
  gsub("^_|_$", "", x)
}

# Split one compound category's unique values into a lookup: one row per
# (value, measure), joined back on the source `stat` string.
#' Expand compound statistics into a two-measure lookup
#'
#' Splits the unique `stat` strings of one compound category (see
#' [split_compound_statistic()]) into a lookup with one row per
#' (source value, measure), ready to join back on the source string.
#'
#' @param values The category's `stat` strings.
#' @param names Length-3 character: category and the two measure names
#'   ("category_measure_one", "category_measure_two" shape), as
#'   [split_compound_statistic()] expects.
#' @return A tibble: `stat`, `statistic`, `statistic_value`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' compound_lookup(c("3-12", "2-8"), c("thirdDownEff", "made", "att"))
#' }
compound_lookup <- function(values, names) {
  splits <- split_compound_statistic(unique(values), names)
  dplyr::bind_rows(
    splits |>
      dplyr::filter(!is.na(.data$value_one)) |>
      dplyr::transmute(
        stat = unique(values),
        statistic = .data$statistic_one,
        statistic_value = .data$value_one
      ),
    splits |>
      dplyr::filter(!is.na(.data$value_two)) |>
      dplyr::transmute(
        stat = unique(values),
        statistic = .data$statistic_two,
        statistic_value = .data$value_two
      )
  )
}

#' Build the player-play statistic table
#'
#' One row per athlete-play-statistic from `play_stats` (decision 0067): the
#' play identifier joins [build_fact_play()], the athlete carries the CFBD
#' athlete namespace, and the copied play context stays on the play fact.
#'
#' @param play_stats Cleaned `play_stats` ([clean_play_stats()]); a data
#'   frame or lazy Arrow table.
#'
#' @return A tibble with the columns of `inst/dict/statistic_player_play.yml`,
#'   one row per input row.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_statistic_player_play(example_target("play_stats"))
#' }
build_statistic_player_play <- function(play_stats) {
  play_stats <- dplyr::collect(play_stats)
  tibble::tibble(
    play_identifier = as.character(play_stats$playId),
    identifier_namespace = "college_football_data_athlete",
    identifier_value = as.character(play_stats$athleteId),
    statistic_type_number = as.integer(play_stats$statTypeId),
    statistic = play_stats$statType,
    statistic_value = play_stats$stat,
    game_identifier = as.integer(play_stats$gameId),
    season = as.integer(play_stats$season)
  )
}

#' Build the player-game statistic table
#'
#' One row per player-game-statistic, pooling the CFBD game box scores and
#' the NFL snap counts (decision 0067). `league` separates the two
#' vocabularies; the CFBD `C/ATT` and kicking `m/a` compounds split into
#' made/attempted pairs, and unparseable values (`"--"`) drop. The season
#' rides along operationally for the NFL rows, like [build_fact_play()] —
#' the college rows get their season from `fact_game` through the game
#' identifier.
#'
#' @param game_player_stats Cleaned `game_player_stats`
#'   ([clean_game_player_stats()]); a data frame or lazy Arrow table.
#' @param nfl_snap_counts Cleaned `nfl_snap_counts`
#'   ([clean_nfl_snap_counts()]); a data frame or lazy Arrow table.
#'
#' @return A tibble with the columns of `inst/dict/statistic_player_game.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_statistic_player_game(
#'   example_target("game_player_stats"),
#'   example_nfl_snap_counts()
#' )
#' }
build_statistic_player_game <- function(game_player_stats, nfl_snap_counts) {
  gps <- dplyr::collect(game_player_stats)
  snaps <- dplyr::collect(nfl_snap_counts)

  parts <- list()
  compound_types <- names(compound_player_statistics)
  # Route on the value, not the type: a defensive TOT row is a plain number
  # even though a kicking TOT row is a compound "m/a" string.
  compound_hit <- gps$statType %in%
    compound_types &
    grepl("^-?[0-9]+/-?[0-9]+$", gps$stat)
  gps$.compound_hit <- compound_hit
  for (stat_type in compound_types) {
    slice <- gps |>
      dplyr::filter(
        .data$statType == .env$stat_type,
        .data$.compound_hit
      ) |>
      dplyr::select("gameId", "playerId", "category", "season", "stat")
    if (!nrow(slice)) {
      next
    }
    lookup <- compound_lookup(
      slice$stat,
      compound_player_statistics[[stat_type]]
    )
    parts[[stat_type]] <- slice |>
      dplyr::inner_join(lookup, by = "stat", multiple = "all")
  }
  # bind_rows(list()) is a 0-row, 0-col tibble (not NULL), so the empty
  # fallback must fire on row count: a season with no compound statistics
  # still needs the columns the pivot below transmutes.
  compound <- dplyr::bind_rows(parts)
  if (!nrow(compound)) {
    compound <- tibble::tibble(
      gameId = integer(),
      playerId = character(),
      category = character(),
      season = integer(),
      statistic = character(),
      statistic_value = double()
    )
  }

  simple <- gps |>
    dplyr::filter(
      !.data$.compound_hit,
      !is.na(parse_statistic_value(.data$stat))
    ) |>
    dplyr::transmute(
      .data$gameId,
      .data$playerId,
      .data$season,
      statistic_category = statistic_name(.data$category),
      statistic = statistic_name(.data$statType),
      statistic_value = parse_statistic_value(.data$stat)
    )

  college <- compound |>
    dplyr::transmute(
      .data$gameId,
      .data$playerId,
      .data$season,
      statistic_category = statistic_name(.data$category),
      .data$statistic,
      .data$statistic_value
    ) |>
    dplyr::bind_rows(simple) |>
    dplyr::transmute(
      league = "college_football_data",
      game_identifier = as.character(.data$gameId),
      identifier_namespace = "college_football_data_athlete",
      identifier_value = as.character(.data$playerId),
      .data$statistic_category,
      .data$statistic,
      .data$statistic_value,
      season = as.integer(.data$season)
    )

  nfl <- snaps |>
    tidyr::pivot_longer(
      c("offense_snaps", "defense_snaps", "st_snaps"),
      names_to = "statistic",
      values_to = "statistic_value"
    ) |>
    dplyr::mutate(
      statistic = dplyr::if_else(
        .data$statistic == "st_snaps",
        "special_teams_snaps",
        .data$statistic
      )
    ) |>
    dplyr::filter(!is.na(.data$statistic_value)) |>
    dplyr::transmute(
      league = "national_football_league",
      game_identifier = .data$game_id,
      identifier_namespace = "pro_football_reference",
      identifier_value = .data$pfr_player_id,
      statistic_category = NA_character_,
      .data$statistic,
      .data$statistic_value,
      season = as.integer(.data$season)
    )

  dplyr::bind_rows(college, nfl) |>
    dplyr::select(dplyr::all_of(statistic_player_game_columns))
}

#' Build the team-game statistic table
#'
#' One row per team-game-statistic from `game_team_stats` (decision 0067):
#' the organization key comes straight from the CFBD team id
#' ([college_program_key()]), the copied game context stays on
#' `fact_game`/`fact_team_game`, the compound categories split into single
#' measures, and possession time becomes seconds.
#'
#' @param game_team_stats Cleaned `game_team_stats`
#'   ([clean_game_team_stats()]); a data frame or lazy Arrow table.
#'
#' @return A tibble with the columns of `inst/dict/statistic_team_game.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_statistic_team_game(example_target("game_team_stats"))
#' }
build_statistic_team_game <- function(game_team_stats) {
  gts <- dplyr::collect(game_team_stats)

  parts <- list()
  for (category in names(compound_team_statistics)) {
    slice <- gts |>
      dplyr::filter(.data$category == .env$category) |>
      dplyr::select("gameId", "teamId", "season", "stat")
    if (!nrow(slice)) {
      next
    }
    spec <- compound_team_statistics[[category]]
    lookup <- compound_lookup(slice$stat, paste0(spec[1], "_", spec[2:3]))
    parts[[category]] <- slice |>
      dplyr::inner_join(lookup, by = "stat", multiple = "all") |>
      dplyr::mutate(statistic_category = statistic_name(.env$category))
  }
  compound <- dplyr::bind_rows(parts) %||%
    tibble::tibble(
      gameId = integer(),
      teamId = integer(),
      season = integer(),
      statistic_category = character(),
      statistic = character(),
      statistic_value = double()
    )

  possession <- gts |>
    dplyr::filter(.data$category == "possessionTime") |>
    dplyr::transmute(
      .data$gameId,
      .data$teamId,
      .data$season,
      statistic_value = {
        pieces <- strsplit(.data$stat, ":", fixed = TRUE)
        minutes <- suppressWarnings(as.numeric(
          vapply(pieces, `[`, character(1), 1L)
        ))
        seconds <- suppressWarnings(as.numeric(
          vapply(pieces, `[`, character(1), 2L)
        ))
        minutes * 60 + seconds
      },
      statistic = "possession_time_seconds",
      statistic_category = "possession_time"
    ) |>
    dplyr::filter(!is.na(.data$statistic_value))

  simple <- gts |>
    dplyr::filter(
      !.data$category %in% c(names(compound_team_statistics), "possessionTime"),
      !is.na(parse_statistic_value(.data$stat))
    ) |>
    dplyr::transmute(
      .data$gameId,
      .data$teamId,
      .data$season,
      statistic = statistic_name(.data$category),
      statistic_category = .data$statistic,
      statistic_value = parse_statistic_value(.data$stat)
    )

  compound |>
    dplyr::bind_rows(possession, simple) |>
    dplyr::transmute(
      game_identifier = as.character(.data$gameId),
      season = as.integer(.data$season),
      organization_key = college_program_key(.data$teamId),
      .data$statistic_category,
      .data$statistic,
      .data$statistic_value
    ) |>
    dplyr::select(dplyr::all_of(statistic_team_game_columns))
}

#' College rows of the player-season statistic table
#'
#' The CFBD half of `statistic_player_season` (decision 0067): one row per
#' player-season-statistic with the team resolved to an organization key
#' behind the recorded name, which the row keeps. Kept separate from the NFL
#' half so the model path never touches an NFL source in the pipeline graph
#' (decision 0014); the published table unions both halves.
#'
#' @param player_stats Cleaned `player_stats` ([clean_player_stats()]); a
#'   data frame or lazy Arrow table.
#' @param organization `dimension_organization`.
#'
#' @return A tibble with the columns of `inst/dict/statistic_player_season.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' build_statistic_player_season_college(example_player_stats(), org)
#' }
build_statistic_player_season_college <- function(player_stats, organization) {
  dplyr::collect(player_stats) |>
    dplyr::transmute(
      league = "college_football_data",
      season = as.integer(.data$season),
      identifier_namespace = "college_football_data_athlete",
      identifier_value = as.character(.data$playerId),
      organization_key = organization_key_for(
        .data$team,
        organization,
        "college_program"
      ),
      recorded_team_name = .data$team,
      recorded_conference = .data$conference,
      statistic_category = statistic_name(.data$category),
      statistic = statistic_name(.data$statType),
      statistic_value = parse_statistic_value(.data$stat)
    )
}

#' NFL rows of the player-season statistic table
#'
#' The nflverse half of `statistic_player_season` (decision 0067): season
#' totals melted long, no team recorded (a player can change clubs within a
#' season, so team membership lives on `fact_membership_season`).
#'
#' @param nfl_player_stats Cleaned `nfl_player_stats`
#'   ([clean_nfl_player_stats()]); a data frame or lazy Arrow table.
#'
#' @return A tibble with the columns of `inst/dict/statistic_player_season.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_statistic_player_season_nfl(example_nfl_player_stats())
#' }
build_statistic_player_season_nfl <- function(nfl_player_stats) {
  nfl <- dplyr::collect(nfl_player_stats)
  measures <- setdiff(
    names(nfl),
    c("gsis_id", "player_name", "season")
  )
  nfl |>
    tidyr::pivot_longer(
      dplyr::all_of(measures),
      names_to = "statistic",
      values_to = "statistic_value"
    ) |>
    dplyr::filter(!is.na(.data$statistic_value)) |>
    dplyr::transmute(
      league = "national_football_league",
      season = as.integer(.data$season),
      identifier_namespace = "national_football_league_game_stats_and_info_service",
      identifier_value = .data$gsis_id,
      organization_key = NA_character_,
      recorded_team_name = NA_character_,
      recorded_conference = NA_character_,
      statistic_category = NA_character_,
      .data$statistic,
      .data$statistic_value
    )
}

#' Build the player-season statistic table
#'
#' One row per player-season-statistic, pooling the CFBD season box scores
#' and the NFL season totals (decision 0067). The college team resolves to an
#' organization key behind the recorded name, which the row keeps; the NFL
#' totals record no team, so those rows leave the organization unresolved
#' (team membership lives on `fact_membership_season`).
#'
#' @param player_stats Cleaned `player_stats` ([clean_player_stats()]); a
#'   data frame or lazy Arrow table.
#' @param nfl_player_stats Cleaned `nfl_player_stats`
#'   ([clean_nfl_player_stats()]); a data frame or lazy Arrow table.
#' @param organization `dimension_organization`.
#'
#' @return A tibble with the columns of `inst/dict/statistic_player_season.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' build_statistic_player_season(
#'   example_player_stats(),
#'   example_nfl_player_stats(),
#'   org
#' )
#' }
build_statistic_player_season <- function(
  player_stats,
  nfl_player_stats,
  organization
) {
  dplyr::bind_rows(
    build_statistic_player_season_college(player_stats, organization),
    build_statistic_player_season_nfl(nfl_player_stats)
  ) |>
    dplyr::select(dplyr::all_of(statistic_player_season_columns))
}

#' Build the team-season statistic table
#'
#' One row per team-season-statistic from the head-coach rows of
#' `fact_membership_season` (decision 0067): games, wins, losses, the Simple
#' Rating System and SP+. A season with more than one head coach contributes
#' one row per statistic — the measures describe the team, not the coach.
#'
#' @param membership_season `fact_membership_season`.
#'
#' @return A tibble with the columns of `inst/dict/statistic_team_season.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_statistic_team_season(example_target("fact_membership_season"))
#' }
build_statistic_team_season <- function(membership_season) {
  measures <- c(
    head_coach_games = "games",
    head_coach_wins = "wins",
    head_coach_losses = "losses",
    simple_rating_system = "simple_rating_system",
    sp_plus_overall = "sp_plus_overall",
    sp_plus_offense = "sp_plus_offense",
    sp_plus_defense = "sp_plus_defense"
  )
  membership_season |>
    dplyr::collect() |>
    dplyr::filter(.data$role == "college_head_coach") |>
    tidyr::pivot_longer(
      dplyr::all_of(names(measures)),
      names_to = "source_measure",
      values_to = "statistic_value"
    ) |>
    dplyr::filter(!is.na(.data$statistic_value)) |>
    dplyr::transmute(
      .data$organization_key,
      season = as.integer(.data$season),
      statistic = unname(measures[.data$source_measure]),
      .data$statistic_value
    ) |>
    dplyr::distinct(
      .data$organization_key,
      .data$season,
      .data$statistic,
      .keep_all = TRUE
    ) |>
    dplyr::select(dplyr::all_of(statistic_team_season_columns))
}

#' Build the player-career statistic table
#'
#' One row per player-career-statistic from the career block of
#' `nfl_draft_picks` (decision 0067): the nflverse career totals melt off the
#' pick row, keyed on the gsis id. Picks without a gsis id contribute no
#' rows.
#'
#' @param nfl_draft_picks Cleaned `nfl_draft_picks`
#'   ([clean_nfl_draft_picks()]).
#'
#' @return A tibble with the columns of
#'   `inst/dict/statistic_player_career.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_statistic_player_career(example_nfl_draft_picks())
#' }
build_statistic_player_career <- function(nfl_draft_picks) {
  measures <- c(
    "games",
    "w_av",
    "dr_av",
    "allpro",
    "probowls",
    "seasons_started",
    "pass_completions",
    "pass_attempts",
    "pass_yards",
    "pass_tds",
    "pass_ints",
    "rush_atts",
    "rush_yards",
    "rush_tds",
    "receptions",
    "rec_yards",
    "rec_tds",
    "def_solo_tackles",
    "def_ints",
    "def_sacks"
  )
  nfl_draft_picks <- dplyr::collect(nfl_draft_picks)
  nfl_draft_picks |>
    dplyr::filter(!is.na(.data$gsis_id)) |>
    tidyr::pivot_longer(
      dplyr::intersect(measures, names(nfl_draft_picks)),
      names_to = "statistic",
      values_to = "statistic_value"
    ) |>
    dplyr::filter(!is.na(.data$statistic_value)) |>
    dplyr::transmute(
      identifier_namespace = "national_football_league_game_stats_and_info_service",
      identifier_value = .data$gsis_id,
      .data$statistic,
      .data$statistic_value
    ) |>
    dplyr::select(dplyr::all_of(statistic_player_career_columns))
}
