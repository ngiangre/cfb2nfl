# Game, team-game and play facts (F26 slice 4, decision 0066). Built from the
# cleaned CFBD games and plays; organization keys come straight from source
# team ids, and a play's offense resolves to a side of its own game, never by
# name lookup in a dimension.

fact_game_columns <- c(
  "game_identifier",
  "league",
  "season",
  "season_type",
  "week",
  "start_date",
  "start_time_to_be_determined",
  "completed",
  "neutral_site",
  "conference_game",
  "attendance",
  "venue_number",
  "venue_name",
  "excitement_index",
  "notes"
)

fact_team_game_columns <- c(
  "game_identifier",
  "side",
  "organization_key",
  "recorded_team_name",
  "recorded_conference",
  "recorded_classification",
  "points",
  "pregame_elo",
  "postgame_elo",
  "postgame_win_probability"
)

fact_play_columns <- c(
  "play_identifier",
  "game_identifier",
  "season",
  "drive_source_value",
  "drive_number",
  "play_number",
  "offense_side",
  "defense_side",
  "recorded_offense_team_name",
  "recorded_defense_team_name",
  "offense_score",
  "defense_score",
  "period",
  "clock_minutes",
  "clock_seconds",
  "offense_timeouts",
  "defense_timeouts",
  "yardline",
  "yards_to_goal",
  "down",
  "distance",
  "yards_gained",
  "scoring",
  "play_type_text",
  "play_type_number",
  "play_text",
  "predicted_points_added",
  "wall_clock"
)

#' A college program's organization key from its CFBD team id
#'
#' The `college_program|<id>` convention of [build_dimension_organization()],
#' applied straight to a source id (decision 0066), so a game's team has a key
#' whether or not `teams` lists it. A missing id stays `NA`, never
#' `"college_program|NA"`.
#'
#' @param team_id CFBD team ids (integer or character).
#' @return A character vector of organization keys, `NA` where `team_id` is.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' college_program_key(c(333L, NA))
#' }
college_program_key <- function(team_id) {
  ifelse(
    is.na(team_id),
    NA_character_,
    paste0("college_program|", team_id)
  )
}

#' Build the game fact
#'
#' One row per CFBD game (decision 0066): the game id, its calendar slot
#' `(league, season, season_type, week)` (a foreign key into
#' `dimension_season`, `league` always `college`) and the game-level source
#' attributes, renamed but otherwise unchanged. Team-side fields live in
#' [build_fact_team_game()]. Rows keep the input's order.
#'
#' @param games Cleaned `games` ([clean_games()]); a data frame or lazy
#'   Arrow table.
#'
#' @return A tibble with the columns of `inst/dict/fact_game.yml`, one row per
#'   input row.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_fact_game(load_fixture("games"))
#' }
build_fact_game <- function(games) {
  games <- collect_cols(games)
  tibble::tibble(
    game_identifier = as.integer(games$id),
    league = rep("college", nrow(games)),
    season = as.integer(games$season),
    season_type = as.character(games$seasonType),
    week = as.integer(games$week),
    start_date = as.character(games$startDate),
    start_time_to_be_determined = as.logical(games$startTimeTBD),
    completed = as.logical(games$completed),
    neutral_site = as.logical(games$neutralSite),
    conference_game = as.logical(games$conferenceGame),
    attendance = as.double(games$attendance),
    venue_number = as.integer(games$venueId),
    venue_name = as.character(games$venue_name),
    excitement_index = as.double(games$excitementIndex),
    notes = as.character(games$notes)
  )
}

#' Build the team-game fact
#'
#' Two rows per CFBD game, `home` then `away` (decision 0066), keyed by
#' `(game_identifier, side)`. `side` is the source's home/away even at a
#' neutral site. `organization_key` is `college_program|<homeId or awayId>`,
#' built from the source id rather than a name, so a team missing from `teams`
#' still gets a key (a game-only organization); a missing id stays `NA` for
#' the contract to catch. The recorded name, conference and classification
#' are the game's own evidence. Rows follow the games' order.
#'
#' @param games Cleaned `games` ([clean_games()]); a data frame or lazy
#'   Arrow table.
#'
#' @return A tibble with the columns of `inst/dict/fact_team_game.yml`, two
#'   rows per input row.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_fact_team_game(load_fixture("games"))
#' }
build_fact_team_game <- function(games) {
  games <- collect_cols(games)
  side_rows <- function(side, prefix) {
    col <- \(name) games[[paste0(prefix, name)]]
    tibble::tibble(
      game_identifier = as.integer(games$id),
      side = rep(side, nrow(games)),
      organization_key = college_program_key(as.integer(col("Id"))),
      recorded_team_name = as.character(col("Team")),
      recorded_conference = as.character(col("Conference")),
      recorded_classification = as.character(col("Classification")),
      points = as.integer(col("Points")),
      pregame_elo = as.double(col("PregameElo")),
      postgame_elo = as.double(col("PostgameElo")),
      postgame_win_probability = as.double(col("PostgameWinProbability"))
    )
  }
  both <- dplyr::bind_rows(side_rows("home", "home"), side_rows("away", "away"))
  # Interleave: each game's home row, then its away row.
  n <- nrow(games)
  both[order(rep(seq_len(n), 2L), rep(1:2, each = n)), ]
}

#' Build the play fact
#'
#' One row per play, in the input's (source or splice) order, never sorted by
#' play number, which is drive-local (decision 0066). Game context copied into
#' the source (week, season type, home/away names, conferences) is dropped:
#' it comes from [build_fact_game()] and [build_fact_team_game()]. `season`
#' stays as the operational splice and partition key. The recorded offense
#' name resolves to exactly one side of its game by exact match on the
#' game's two recorded team names, and the defense takes the other side; both
#' recorded names are kept.
#'
#' The build stops, rather than dropping or nulling, when a play's game is
#' not in `fact_game`, its season differs from the game's, or its offense
#' matches neither or both of the game's teams.
#'
#' @param plays Cleaned `plays` ([clean_plays()]); a data frame or lazy
#'   Arrow table (read through [collect_cols()], so file order is kept).
#' @param fact_game Output of [build_fact_game()].
#' @param fact_team_game Output of [build_fact_team_game()].
#'
#' @return A tibble with the columns of `inst/dict/fact_play.yml`, one row
#'   per input play.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' build_fact_play(
#'   plays,
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' }
build_fact_play <- function(plays, fact_game, fact_team_game) {
  plays <- collect_cols(
    plays,
    c(
      "id",
      "gameId",
      "season",
      "driveId",
      "driveNumber",
      "playNumber",
      "offense",
      "defense",
      "offenseScore",
      "defenseScore",
      "period",
      "clock_minutes",
      "clock_seconds",
      "offenseTimeouts",
      "defenseTimeouts",
      "yardline",
      "yardsToGoal",
      "down",
      "distance",
      "yardsGained",
      "scoring",
      "playType",
      "playTypeId",
      "playText",
      "ppa",
      "wallclock"
    )
  )
  fact_game <- collect_cols(fact_game, c("game_identifier", "season"))
  team <- collect_cols(
    fact_team_game,
    c("game_identifier", "side", "recorded_team_name")
  )
  game_id <- as.integer(plays$gameId)
  show <- \(x) utils::head(unique(x), 5L)

  at_game <- match(game_id, fact_game$game_identifier)
  orphan <- is.na(at_game)
  if (any(orphan)) {
    cli::cli_abort(c(
      "{sum(orphan)} play{?s} name a game that is not in {.field fact_game}.",
      "i" = "Game ids: {.val {show(game_id[orphan])}}."
    ))
  }
  season <- as.integer(plays$season)
  wrong_season <- is.na(season) | season != fact_game$season[at_game]
  if (any(wrong_season)) {
    cli::cli_abort(c(
      "{sum(wrong_season)} play{?s} carry a season other than their game's.",
      "i" = "Play ids: {.val {show(plays$id[wrong_season])}}."
    ))
  }

  side_name <- function(side) {
    rows <- team[team$side == side, ]
    rows$recorded_team_name[match(game_id, rows$game_identifier)]
  }
  home_name <- side_name("home")
  away_name <- side_name("away")
  offense <- as.character(plays$offense)
  is_home <- !is.na(offense) & !is.na(home_name) & offense == home_name
  is_away <- !is.na(offense) & !is.na(away_name) & offense == away_name
  ambiguous <- is_home & is_away
  unmatched <- !is_home & !is_away
  if (any(ambiguous | unmatched)) {
    bad <- ambiguous | unmatched
    cli::cli_abort(c(
      "{sum(bad)} play{?s} have an offense that is not exactly one team of the game.",
      "i" = "{sum(unmatched)} match neither team, {sum(ambiguous)} match both.",
      "i" = "Play ids: {.val {show(plays$id[bad])}}; offenses: {.val {show(offense[bad])}}."
    ))
  }
  offense_side <- ifelse(is_home, "home", "away")

  tibble::tibble(
    play_identifier = as.character(plays$id),
    game_identifier = game_id,
    season = season,
    drive_source_value = as.character(plays$driveId),
    drive_number = as.integer(plays$driveNumber),
    play_number = as.integer(plays$playNumber),
    offense_side = offense_side,
    defense_side = ifelse(is_home, "away", "home"),
    recorded_offense_team_name = offense,
    recorded_defense_team_name = as.character(plays$defense),
    offense_score = as.integer(plays$offenseScore),
    defense_score = as.integer(plays$defenseScore),
    period = as.integer(plays$period),
    clock_minutes = as.integer(plays$clock_minutes),
    clock_seconds = as.integer(plays$clock_seconds),
    offense_timeouts = as.integer(plays$offenseTimeouts),
    defense_timeouts = as.integer(plays$defenseTimeouts),
    yardline = as.integer(plays$yardline),
    yards_to_goal = as.integer(plays$yardsToGoal),
    down = as.integer(plays$down),
    distance = as.integer(plays$distance),
    yards_gained = as.integer(plays$yardsGained),
    scoring = as.logical(plays$scoring),
    play_type_text = as.character(plays$playType),
    play_type_number = as.integer(plays$playTypeId),
    play_text = as.character(plays$playText),
    predicted_points_added = as.double(plays$ppa),
    wall_clock = as.character(plays$wallclock)
  )
}

#' Rebuild the legacy games and plays tables from the game facts
#'
#' The inverse of [build_fact_game()], [build_fact_team_game()] and
#' [build_fact_play()]: the old `games` (30 columns) and `plays` (32 columns)
#' with their names, order and R types, rows in the facts' order. The
#' one-time converter (`data-raw/convert-slice4.R`) uses them to prove the
#' facts are lossless before it writes, and they are the R counterpart of the
#' DuckDB compatibility views.
#'
#' * `games_from_facts()`: one row per game, home and away columns side by
#'   side.
#' * `plays_from_facts()`: one row per play, with week, season type, home and
#'   away names and each side's recorded conference joined back from the
#'   game facts.
#'
#' @param fact_game Output of [build_fact_game()].
#' @param fact_team_game Output of [build_fact_team_game()].
#' @param fact_play Output of [build_fact_play()]; a data frame or lazy Arrow
#'   table.
#'
#' @return A tibble shaped like cleaned `games` ([clean_games()]) or cleaned
#'   `plays` ([clean_plays()]).
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' games_from_facts(load_fixture("fact_game"), load_fixture("fact_team_game"))
#' plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' }
games_from_facts <- function(fact_game, fact_team_game) {
  fact_game <- collect_cols(fact_game)
  team <- collect_cols(fact_team_game)
  side <- function(name) {
    rows <- team[team$side == name, ]
    rows[match(fact_game$game_identifier, rows$game_identifier), ]
  }
  home <- side("home")
  away <- side("away")
  team_id <- \(key) as.integer(sub("^college_program\\|", "", key))
  tibble::tibble(
    id = fact_game$game_identifier,
    season = fact_game$season,
    week = fact_game$week,
    seasonType = fact_game$season_type,
    startDate = fact_game$start_date,
    startTimeTBD = fact_game$start_time_to_be_determined,
    completed = fact_game$completed,
    neutralSite = fact_game$neutral_site,
    conferenceGame = fact_game$conference_game,
    attendance = fact_game$attendance,
    venueId = fact_game$venue_number,
    venue_name = fact_game$venue_name,
    homeId = team_id(home$organization_key),
    homeTeam = home$recorded_team_name,
    homeClassification = home$recorded_classification,
    homeConference = home$recorded_conference,
    homePoints = home$points,
    homePregameElo = home$pregame_elo,
    homePostgameElo = home$postgame_elo,
    homePostgameWinProbability = home$postgame_win_probability,
    awayId = team_id(away$organization_key),
    awayTeam = away$recorded_team_name,
    awayClassification = away$recorded_classification,
    awayConference = away$recorded_conference,
    awayPoints = away$points,
    awayPregameElo = away$pregame_elo,
    awayPostgameElo = away$postgame_elo,
    awayPostgameWinProbability = away$postgame_win_probability,
    excitementIndex = fact_game$excitement_index,
    notes = fact_game$notes
  )
}

#' @rdname games_from_facts
plays_from_facts <- function(fact_play, fact_game, fact_team_game) {
  play <- collect_cols(fact_play)
  fact_game <- collect_cols(fact_game)
  team <- collect_cols(fact_team_game)
  game <- fact_game[match(play$game_identifier, fact_game$game_identifier), ]
  side_value <- function(side, col) {
    key <- paste(team$game_identifier, team$side)
    team[[col]][match(paste(play$game_identifier, side), key)]
  }
  tibble::tibble(
    id = play$play_identifier,
    gameId = play$game_identifier,
    driveId = play$drive_source_value,
    season = play$season,
    week = game$week,
    seasonType = game$season_type,
    driveNumber = play$drive_number,
    playNumber = play$play_number,
    offense = play$recorded_offense_team_name,
    offenseConference = side_value(play$offense_side, "recorded_conference"),
    offenseScore = play$offense_score,
    defense = play$recorded_defense_team_name,
    defenseConference = side_value(play$defense_side, "recorded_conference"),
    defenseScore = play$defense_score,
    home = side_value("home", "recorded_team_name"),
    away = side_value("away", "recorded_team_name"),
    period = play$period,
    clock_minutes = play$clock_minutes,
    clock_seconds = play$clock_seconds,
    offenseTimeouts = play$offense_timeouts,
    defenseTimeouts = play$defense_timeouts,
    yardline = play$yardline,
    yardsToGoal = play$yards_to_goal,
    down = play$down,
    distance = play$distance,
    yardsGained = play$yards_gained,
    scoring = play$scoring,
    playTypeId = play$play_type_number,
    playType = play$play_type_text,
    playText = play$play_text,
    ppa = play$predicted_points_added,
    wallclock = play$wall_clock
  )
}

#' The calendar slots of a game table
#'
#' The distinct `(season, seasonType, week)` of a games table, optionally
#' limited to some seasons and to completed games, in season, type, week
#' order. Reads either [build_fact_game()] (`season_type`) or cleaned games
#' ([clean_games()], `seasonType`), so the week grid, the refresh call
#' estimate and the played-week coverage contract share one definition of "a
#' week with games" (decision 0066). The output always names the type
#' `seasonType`, as the ingest chunks expect.
#'
#' @param games A data frame or lazy Arrow table of either shape.
#' @param seasons Seasons to keep; `NULL` keeps all.
#' @param completed_only Keep only completed games?
#' @return A tibble with `season`, `seasonType` and `week`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' game_week_slots(load_fixture("fact_game"), completed_only = TRUE)
#' }
game_week_slots <- function(games, seasons = NULL, completed_only = FALSE) {
  games <- collect_cols(
    games,
    c("season", "season_type", "seasonType", "week", "completed")
  )
  type <- if ("season_type" %in% names(games)) {
    games$season_type
  } else {
    games$seasonType
  }
  slots <- tibble::tibble(
    season = as.integer(games$season),
    seasonType = as.character(type),
    week = as.integer(games$week)
  )
  keep <- rep(TRUE, nrow(slots))
  if (!is.null(seasons)) {
    keep <- keep & slots$season %in% seasons
  }
  if (completed_only) {
    keep <- keep & games$completed %in% TRUE
  }
  slots[keep, ] |>
    dplyr::distinct() |>
    dplyr::arrange(.data$season, .data$seasonType, .data$week)
}

#' The weeks a refresh pulls game statistics and plays for
#'
#' The completed `(season, seasonType, week)` slots of the selected seasons:
#' the grid the per-week CFBD ingests map over, so an in-season run skips
#' scheduled but unplayed weeks. Reads `fact_game`.
#'
#' @param fact_game Output of [build_fact_game()].
#' @param seasons The seasons to pull (see [refresh_seasons()]).
#' @return A tibble with `season`, `seasonType` and `week`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_week_grid(load_fixture("fact_game"), 2019L)
#' }
build_week_grid <- function(fact_game, seasons) {
  game_week_slots(fact_game, seasons = seasons, completed_only = TRUE)
}

#' The games that have plays
#'
#' The distinct `(season, gameId)` of the play fact, the shape
#' [play_stats_games_to_pull()] reads. Only the two columns are read, so a
#' lazy `fact_play` is never fully loaded.
#'
#' @param fact_play Output of [build_fact_play()]; a data frame or lazy Arrow
#'   table.
#' @return A tibble with `season` and `gameId`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' play_games(load_fixture("fact_play"))
#' }
play_games <- function(fact_play) {
  collect_play_cols(fact_play, c("season", "gameId")) |>
    dplyr::distinct()
}

# Legacy play column -> fact_play column, for the columns that are a plain
# rename. Week, season type, home/away and conferences are game context and
# have no entry: they come from the game facts.
play_fact_columns <- c(
  id = "play_identifier",
  gameId = "game_identifier",
  driveId = "drive_source_value",
  driveNumber = "drive_number",
  playNumber = "play_number",
  offense = "recorded_offense_team_name",
  defense = "recorded_defense_team_name",
  offenseScore = "offense_score",
  defenseScore = "defense_score",
  offenseTimeouts = "offense_timeouts",
  defenseTimeouts = "defense_timeouts",
  yardsToGoal = "yards_to_goal",
  yardsGained = "yards_gained",
  playTypeId = "play_type_number",
  playType = "play_type_text",
  playText = "play_text",
  ppa = "predicted_points_added",
  wallclock = "wall_clock"
)

#' Read play columns by their legacy names
#'
#' Pipeline consumers of plays (the explorer, the play-involvement matching,
#' the contracts) were written against cleaned `plays` names. `collect_play_cols()`
#' reads those columns from either that table or `fact_play`
#' ([build_fact_play()]), renaming the fact's columns back (`play_identifier`
#' to `id`, `recorded_offense_team_name` to `offense`, ...), so each consumer
#' works on the fact without a second copy of the play table. Only the
#' requested columns come back, in the order asked, and rows keep their file
#' order. Columns the fact does not hold (week, season type, home, away,
#' conferences) are skipped, like [collect_cols()] skips a missing column; join
#' them from the game facts. `play_column()` names the column a table uses for
#' a legacy name, for [distinct_values()].
#'
#' @param plays Cleaned plays or `fact_play`; a data frame or lazy Arrow table.
#' @param cols Legacy column names to read; `NULL` reads every column.
#' @param name One legacy column name.
#' @return `collect_play_cols()`: a tibble with the legacy names;
#'   `play_column()`: a single column name.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' fact <- load_fixture("fact_play")
#' collect_play_cols(fact, c("id", "gameId", "offense", "ppa"))
#' play_column(fact, "id")
#' }
collect_play_cols <- function(plays, cols = NULL) {
  keep <- function(out) {
    if (is.null(cols)) out else out[intersect(cols, names(out))]
  }
  if (!"play_identifier" %in% names(plays)) {
    return(keep(collect_cols(plays, cols)))
  }
  src <- if (is.null(cols)) {
    NULL
  } else {
    ifelse(cols %in% names(play_fact_columns), play_fact_columns[cols], cols)
  }
  out <- collect_cols(plays, src)
  back <- stats::setNames(names(play_fact_columns), play_fact_columns)
  found <- names(out) %in% names(back)
  names(out)[found] <- back[names(out)[found]]
  keep(out)
}

#' @rdname collect_play_cols
play_column <- function(plays, name) {
  fact <- play_fact_columns[name]
  if (!is.na(fact) && fact %in% names(plays)) unname(fact) else name
}

#' Register the legacy wide readers for games, plays and player stats
#'
#' The cards were written against wide `games`, `plays`, `player_stats` and
#' `conference_tiers` tables. Slice 10 retired the DuckDB compatibility views
#' behind those names, so a card that still reads them calls this first: it
#' creates session-local TEMP views of the same shape over the facts and
#' statistic tables, and registers the stat taxonomy as `stat_taxonomy`.
#'
#' @param con A DBI connection to the cfb2nfl DuckDB bundle (read-only is fine).
#' @param which Readers to register, from `games`, `plays`, `player_stats`,
#'   `conference_tiers` and `stat_taxonomy`. A name the connection already
#'   holds (a table or an earlier registration) is left as it is.
#' @return The names of the readers, invisibly.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' register_game_readers(con)
#' DBI::dbGetQuery(con, "SELECT COUNT(*) FROM games")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
register_game_readers <- function(
  con,
  which = c(
    "games",
    "plays",
    "player_stats",
    "conference_tiers",
    "stat_taxonomy"
  )
) {
  held <- DBI::dbListTables(con)
  queries <- list(
    games = "SELECT g.game_identifier AS id, g.season, g.week, g.season_type AS \"seasonType\", g.start_date AS \"startDate\", g.start_time_to_be_determined AS \"startTimeTBD\", g.completed, g.neutral_site AS \"neutralSite\", g.conference_game AS \"conferenceGame\", g.attendance, g.venue_number AS \"venueId\", g.venue_name, CAST(substr(h.organization_key, 17) AS INTEGER) AS \"homeId\", h.recorded_team_name AS \"homeTeam\", h.recorded_classification AS \"homeClassification\", h.recorded_conference AS \"homeConference\", h.points AS \"homePoints\", h.pregame_elo AS \"homePregameElo\", h.postgame_elo AS \"homePostgameElo\", h.postgame_win_probability AS \"homePostgameWinProbability\", CAST(substr(a.organization_key, 17) AS INTEGER) AS \"awayId\", a.recorded_team_name AS \"awayTeam\", a.recorded_classification AS \"awayClassification\", a.recorded_conference AS \"awayConference\", a.points AS \"awayPoints\", a.pregame_elo AS \"awayPregameElo\", a.postgame_elo AS \"awayPostgameElo\", a.postgame_win_probability AS \"awayPostgameWinProbability\", g.excitement_index AS \"excitementIndex\", g.notes FROM fact_game g LEFT JOIN fact_team_game h ON h.game_identifier = g.game_identifier AND h.side = 'home' LEFT JOIN fact_team_game a ON a.game_identifier = g.game_identifier AND a.side = 'away'",
    plays = "SELECT p.play_identifier AS id, p.game_identifier AS \"gameId\", p.drive_source_value AS \"driveId\", p.season, g.week, g.season_type AS \"seasonType\", p.drive_number AS \"driveNumber\", p.play_number AS \"playNumber\", p.recorded_offense_team_name AS offense, o.recorded_conference AS \"offenseConference\", p.offense_score AS \"offenseScore\", p.recorded_defense_team_name AS defense, d.recorded_conference AS \"defenseConference\", p.defense_score AS \"defenseScore\", h.recorded_team_name AS home, a.recorded_team_name AS away, p.period, p.clock_minutes, p.clock_seconds, p.offense_timeouts AS \"offenseTimeouts\", p.defense_timeouts AS \"defenseTimeouts\", p.yardline, p.yards_to_goal AS \"yardsToGoal\", p.down, p.distance, p.yards_gained AS \"yardsGained\", p.scoring, p.play_type_number AS \"playTypeId\", p.play_type_text AS \"playType\", p.play_text AS \"playText\", p.predicted_points_added AS ppa, p.wall_clock AS wallclock FROM fact_play p LEFT JOIN fact_game g ON g.game_identifier = p.game_identifier LEFT JOIN fact_team_game h ON h.game_identifier = p.game_identifier AND h.side = 'home' LEFT JOIN fact_team_game a ON a.game_identifier = p.game_identifier AND a.side = 'away' LEFT JOIN fact_team_game o ON o.game_identifier = p.game_identifier AND o.side = p.offense_side LEFT JOIN fact_team_game d ON d.game_identifier = p.game_identifier AND d.side = p.defense_side",
    conference_tiers = "SELECT DISTINCT CAST(f.season AS INTEGER) AS season, o.organization_name AS conference, CAST(f.tier AS INTEGER) AS tier, CASE f.tier WHEN 1 THEN 'FCS and below' WHEN 2 THEN 'Group of 5' WHEN 3 THEN 'Power' END AS tier_label FROM fact_organization_membership f JOIN dimension_organization o ON f.conference_organization_key = o.organization_key WHERE f.tier IS NOT NULL ORDER BY season, tier DESC, conference",
    player_stats = "SELECT sps.season AS \"season\", sps.identifier_value AS \"playerId\", dp.full_name AS \"player\", m.position AS \"position\", sps.recorded_team_name AS \"team\", sps.recorded_conference AS \"conference\", sps.statistic_category AS \"category\", sps.statistic AS \"statType\", sps.statistic_value AS \"stat\" FROM statistic_player_season sps LEFT JOIN (SELECT DISTINCT identifier_value, season, position FROM fact_membership_season WHERE role = 'college_player') m ON m.identifier_value = sps.identifier_value AND m.season = sps.season LEFT JOIN dimension_identifier di ON di.namespace = sps.identifier_namespace AND di.identifier_value = sps.identifier_value LEFT JOIN dimension_person dp ON dp.person_key = di.person_key WHERE sps.league = 'college_football_data'"
  )
  for (name in setdiff(intersect(names(queries), which), held)) {
    DBI::dbExecute(
      con,
      sprintf("CREATE OR REPLACE TEMP VIEW %s AS %s", name, queries[[name]])
    )
  }
  if ("stat_taxonomy" %in% which && !"stat_taxonomy" %in% held) {
    duckdb::duckdb_register(con, "stat_taxonomy", read_stat_taxonomy())
  }
  invisible(which)
}
