# Toy inputs for the man-page examples (decision 0055): a few rows each, shaped
# like the real CFBD responses and cleaned tables, so an example can show what
# leads up to its input without data/, a network or an API key. They describe
# one small, consistent world: LSU hosts Alabama in week 10 of 2025 (game
# 401), with Alabama running back Avery Brooks (athlete 101) and LSU
# linebacker Cole Dupree (athlete 201).

#' Toy CFBD `/games/players` response
#'
#' One game as the endpoint returns it: one row per game, nesting teams, then
#' stat categories, then stat types, then the athletes who recorded each.
#' The input to [ingest_flatten_game_player_stats()].
#'
#' @return A tibble, one row per game (game 401), with list-column `teams`.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' raw <- example_game_players_raw()
#' raw$teams[[1]]$categories[[1]]
#' }
example_game_players_raw <- function() {
  athletes <- function(id, name, stat) {
    tibble::tibble(id = id, name = name, stat = stat)
  }
  stat_type <- function(name, athletes) {
    tibble::tibble(name = name, athletes = list(athletes))
  }
  team <- function(team, home_away, points, categories) {
    tibble::tibble(
      team = team,
      conference = "SEC",
      homeAway = home_away,
      points = points,
      categories = list(categories)
    )
  }
  alabama <- tibble::tibble(
    name = "rushing",
    types = list(dplyr::bind_rows(
      stat_type("CAR", athletes(101L, "Avery Brooks", "18")),
      stat_type("YDS", athletes(101L, "Avery Brooks", "112"))
    ))
  )
  lsu <- tibble::tibble(
    name = "defensive",
    types = list(stat_type("TOT", athletes(201L, "Cole Dupree", "9")))
  )
  tibble::tibble(
    id = 401L,
    teams = list(dplyr::bind_rows(
      team("LSU", "home", 24L, lsu),
      team("Alabama", "away", 27L, alabama)
    ))
  )
}

#' Toy CFBD `/games/teams` response
#'
#' The same game as [example_game_players_raw()] at the team grain: one row
#' per game, nesting each team's category/stat frame. The input to
#' [ingest_flatten_game_team_stats()].
#'
#' @return A tibble, one row per game (game 401), with list-column `teams`.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' example_game_teams_raw()$teams[[1]]
#' }
example_game_teams_raw <- function() {
  tibble::tibble(
    id = 401L,
    teams = list(tibble::tibble(
      teamId = c(99L, 333L),
      team = c("LSU", "Alabama"),
      conference = "SEC",
      homeAway = c("home", "away"),
      points = c(24L, 27L),
      stats = list(
        tibble::tibble(
          category = c("rushingYards", "totalYards"),
          stat = c("98", "351")
        ),
        tibble::tibble(
          category = c("rushingYards", "totalYards"),
          stat = c("187", "402")
        )
      )
    ))
  )
}

#' Toy CFBD `/plays` family responses
#'
#' The play-by-play side of the same game as [example_game_players_raw()],
#' shaped like the raw responses:
#'
#' * `example_plays_raw()`: one `/plays` response, one row per play, with the
#'   nested `clock` (minutes, seconds) the API returns; the input to
#'   [ingest_flatten_plays()].
#' * `example_play_types_raw()`: the `/plays/types` dimension.
#' * `example_play_stat_types_raw()`: the `/plays/stats/types` dimension.
#' * `example_play_stats_raw()`: one `/plays/stats` response, one row per
#'   athlete credited on a play, with its own `season` and `week`.
#'
#' @return A tibble at the grain named above.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' example_plays_raw()[c("id", "offense", "playType", "clock")]
#' example_play_types_raw()
#' example_play_stat_types_raw()
#' example_play_stats_raw()[c("playId", "athleteName", "statType", "stat")]
#' }
example_plays_raw <- function() {
  tibble::tibble(
    gameId = 401L,
    driveId = c("4011", "4011", "4012"),
    id = c("40110", "40111", "40120"),
    driveNumber = c(1L, 1L, 2L),
    playNumber = c(1L, 2L, 1L),
    offense = c("Alabama", "Alabama", "LSU"),
    offenseConference = "SEC",
    offenseScore = 0L,
    defense = c("LSU", "LSU", "Alabama"),
    defenseConference = "SEC",
    defenseScore = 0L,
    home = "LSU",
    away = "Alabama",
    period = 1L,
    clock = data.frame(minutes = c(15L, 14L, 12L), seconds = c(0L, 31L, 5L)),
    offenseTimeouts = 3L,
    defenseTimeouts = 3L,
    yardline = c(25L, 25L, 75L),
    yardsToGoal = c(75L, 75L, 75L),
    down = c(1L, 2L, 1L),
    distance = c(10L, 10L, 10L),
    yardsGained = c(0L, 12L, 4L),
    scoring = FALSE,
    playType = c("Pass Incompletion", "Rush", "Rush"),
    playText = c(
      "pass incomplete",
      "Avery Brooks run for 12 yds to the ALA 37",
      "LSU run for 4 yds, tackled by Avery Brooks"
    ),
    ppa = c(-0.62, 1.31, 0.05),
    wallclock = "2025-11-08T19:31:12.000Z"
  )
}

#' @rdname example_plays_raw
example_play_types_raw <- function() {
  tibble::tibble(
    id = c(3L, 5L, 999L),
    text = c("Pass Incompletion", "Rush", "Uncategorized"),
    abbreviation = c(NA, "RUSH", NA)
  )
}

#' @rdname example_plays_raw
example_play_stat_types_raw <- function() {
  tibble::tibble(id = c(7L, 6L), name = c("Rush", "Tackle"))
}

#' @rdname example_plays_raw
example_play_stats_raw <- function() {
  tibble::tibble(
    gameId = 401L,
    season = 2025L,
    week = 10L,
    team = c("Alabama", "LSU"),
    conference = "SEC",
    opponent = c("LSU", "Alabama"),
    teamScore = 0L,
    opponentScore = 0L,
    driveId = "4011",
    playId = "40111",
    period = 1L,
    clock = data.frame(minutes = c(14L, 14L), seconds = c(31L, 31L)),
    yardsToGoal = 75L,
    down = 2L,
    distance = 10L,
    athleteId = c("101", "201"),
    athleteName = c("Avery Brooks", "Cole Dupree"),
    statType = c("Rush", "Tackle"),
    stat = c(12L, 1L)
  )
}
