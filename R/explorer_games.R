# Explorer game-level assets (plans/explorer.md step 3, decision 0046): each
# team's side of each game, and slim per-season play files for the game
# timeline.

#' Elo expected win probability
#'
#' A neutral-field expectation: no home advantage is applied.
#'
#' @param elo,opp_elo Ratings of the team and its opponent.
#' @return The team's expected win probability, `1 / (1 + 10^(-(elo - opp_elo) / 400))`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_elo_expectation(1801, 1712) # Alabama at LSU
#' explorer_elo_expectation(1500, 1500)
#' }
explorer_elo_expectation <- function(elo, opp_elo) {
  1 / (1 + 10^(-(elo - opp_elo) / 400))
}

#' Explorer team-games table
#'
#' One row per FBS/FCS team per completed, scored game, from that team's side:
#' site (and whether the team is the listed home side, kept at neutral sites),
#' score, result, Elo before and after, the Elo expected win
#' probability before kickoff (`wp_pre`, a neutral-field expectation with no
#' home advantage), CFBD's postgame win probability, and whether
#' the game has play-by-play. Rows match the team-season records exactly.
#'
#' @param games Cleaned games.
#' @param team_season Output of [build_explorer_team_season()].
#' @param play_game_ids Game ids that have rows in `plays`.
#' @return A tibble keyed by `(team_id, game_id)`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' tg <- example_target("explorer_team_games")
#' tg[c(
#'   "team_id",
#'   "game_id",
#'   "week",
#'   "opp_name",
#'   "points",
#'   "opp_points",
#'   "result",
#'   "has_plays"
#' )]
#' }
build_explorer_team_games <- function(games, team_season, play_game_ids) {
  done <- dplyr::filter(
    games,
    .data$completed %in% TRUE,
    !is.na(.data$homePoints),
    !is.na(.data$awayPoints)
  )
  side <- function(us, them) {
    dplyr::transmute(
      done,
      season = .data$season,
      week = .data$week,
      season_type = .data$seasonType,
      start = .data$startDate,
      game_id = .data$id,
      team_id = .data[[paste0(us, "Id")]],
      opp_id = .data[[paste0(them, "Id")]],
      opp_name = .data[[paste0(them, "Team")]],
      site = dplyr::if_else(.data$neutralSite %in% TRUE, "neutral", us),
      home = us == "home",
      points = .data[[paste0(us, "Points")]],
      opp_points = .data[[paste0(them, "Points")]],
      elo_pre_raw = .data[[paste0(us, "PregameElo")]],
      opp_elo_pre = .data[[paste0(them, "PregameElo")]],
      elo_post_raw = .data[[paste0(us, "PostgameElo")]],
      wp_post = round(.data[[paste0(us, "PostgameWinProbability")]], 3)
    )
  }
  dplyr::bind_rows(side("home", "away"), side("away", "home")) |>
    dplyr::semi_join(team_season, by = c("team_id", "season")) |>
    dplyr::mutate(
      result = dplyr::case_when(
        .data$points > .data$opp_points ~ "W",
        .data$points < .data$opp_points ~ "L",
        .default = "T"
      ),
      elo_pre = as.integer(round(.data$elo_pre_raw)),
      elo_post = as.integer(round(.data$elo_post_raw)),
      elo_delta = as.integer(round(.data$elo_post_raw - .data$elo_pre_raw)),
      wp_pre = round(
        explorer_elo_expectation(.data$elo_pre_raw, .data$opp_elo_pre),
        3
      ),
      has_plays = .data$game_id %in% play_game_ids
    ) |>
    dplyr::arrange(.data$team_id, .data$season, .data$start) |>
    dplyr::select(
      "season",
      "week",
      "season_type",
      "start",
      "game_id",
      "team_id",
      "opp_id",
      "opp_name",
      "site",
      "home",
      "points",
      "opp_points",
      "result",
      "elo_pre",
      "elo_post",
      "elo_delta",
      "wp_pre",
      "wp_post",
      "has_plays"
    )
}

#' Play types that change possession by turnover
#'
#' Plain "Fumble" is not flagged (the recovering team is unknown), nor are
#' blocked kicks or turnovers on downs.
#'
#' @return Character vector of CFBD `playType` values.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_turnover_types()
#' }
explorer_turnover_types <- function() {
  c(
    "Fumble Recovery (Opponent)",
    "Fumble Return Touchdown",
    "Interception",
    "Interception Return Touchdown",
    "Pass Interception",
    "Pass Interception Return"
  )
}

#' Elapsed game time in seconds
#'
#' Regulation runs 0 to 3600 seconds (four 900-second quarters, the clock
#' clamped into its quarter). Overtime has no clock, so each overtime period
#' gets a 300-second slot and its plays are spread evenly by order.
#'
#' @param period Period (1-4 regulation, 5+ overtime).
#' @param clock_minutes,clock_seconds Clock remaining in the period.
#' @param overtime_position Play's position within its period, in `[0, 1)`.
#' @return Integer seconds since kickoff (`NA` for a missing regulation clock).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' # 14:31 left in the first quarter is 29 s in; 0:00 left in the fourth is 3,600 s.
#' explorer_elapsed(
#'   period = c(1L, 4L),
#'   clock_minutes = c(14L, 0L),
#'   clock_seconds = c(31L, 0L),
#'   overtime_position = 0
#' )
#' # Overtime has no clock: plays are spread by their position in the period.
#' explorer_elapsed(c(5L, 5L), NA, NA, overtime_position = c(0, 0.5))
#' }
explorer_elapsed <- function(
  period,
  clock_minutes,
  clock_seconds,
  overtime_position
) {
  remaining <- pmin(pmax(clock_minutes * 60 + clock_seconds, 0), 900)
  regulation <- (period - 1) * 900 + (900 - remaining)
  overtime <- 3600 + (period - 5 + overtime_position) * 300
  as.integer(round(ifelse(period <= 4, regulation, overtime)))
}

#' Explorer plays table
#'
#' One row per play, in game order, with everything the game timeline draws
#' already computed: elapsed seconds, the score and margin from the home
#' team's side, cumulative PPA from the home side (the home offense's PPA
#' minus the away offense's, NA counted as 0), scoring and turnover flags, and
#' the players credited on the play as a JSON array (`NA` when none). The page
#' flips signs for the away team.
#'
#' Elapsed time is non-decreasing within each game. CFBD's clock jitters (a
#' 0:11 play after a 0:10 play, or a stray mid-quarter 0:00), so a stray 0:00
#' (one followed by a later timed play in its period) takes the previous
#' play's elapsed, or the period start if it opens the period, and a running
#' maximum within each period removes backward steps. Plays are ordered by
#' period, then drive and play number, because CFBD sometimes mislabels a
#' drive's number against its period. The raw `clock` text is
#' kept. Missing clocks stay `NA`.
#'
#' The last play's score is not always the final score (the play-by-play is
#' truncated or stale in about 4% of games), so the final score comes from
#' [build_explorer_team_games()].
#'
#' @param plays Cleaned plays or `fact_play` (read by legacy column names,
#'   [collect_play_cols()]).
#' @param games Cleaned games, or [games_from_facts()] output (the home team).
#' @param teams Cleaned teams.
#' @param statistic_player_play Play stats (`statistic_player_play`): the
#'   log's players, read by `play_identifier`, `identifier_value` and
#'   `statistic`.
#' @param player_groups Optional position-group codes per player-season
#'   (`player_id`, `season`, `pos`, `position`, as in
#'   [build_explorer_player_seasons()]), so a player chip opens the Players
#'   tab at the right position and shows the player's position code. A player
#'   without one gets no `pos` or `position`.
#' @param text_players Optional players named only in the play text, from
#'   [build_play_text_players()]. They follow the log's players in the play's
#'   array, with their text roles as `stat` and `text = TRUE` (the log's
#'   players carry `text = FALSE`), so the page can mark them.
#' @param athlete_names Optional data frame of `identifier_value` and
#'   `full_name` (athlete ids with their `dimension_person` names), naming the
#'   log's players. Without it they carry no name.
#' @return A tibble keyed by `play_id`, one row per input play.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' plays <- example_target("explorer_plays")
#' plays[c(
#'   "play_id",
#'   "game_id",
#'   "elapsed",
#'   "offense_id",
#'   "home_cum_ppa",
#'   "play_type"
#' )]
#' # Each play carries its players: the log's, then those only the text names.
#' plays$players[[3]]
#' }
build_explorer_plays <- function(
  plays,
  games,
  teams,
  statistic_player_play,
  player_groups = NULL,
  text_players = NULL,
  athlete_names = NULL
) {
  plays <- collect_play_cols(
    plays,
    c(
      "id",
      "gameId",
      "season",
      "offense",
      "period",
      "driveNumber",
      "playNumber",
      "offenseScore",
      "defenseScore",
      "ppa",
      "clock_minutes",
      "clock_seconds",
      "down",
      "distance",
      "yardsToGoal",
      "playType",
      "playText",
      "scoring"
    )
  )
  play_stats <- collect_cols(
    statistic_player_play,
    c("play_identifier", "identifier_value", "statistic")
  ) |>
    dplyr::transmute(
      playId = as.character(.data$play_identifier),
      athleteId = as.character(.data$identifier_value),
      statType = .data$statistic
    )
  names_by_id <- if (is.null(athlete_names)) {
    tibble::tibble(athleteId = character(), athleteName = character())
  } else {
    athlete_names |>
      dplyr::transmute(
        athleteId = as.character(.data$identifier_value),
        athleteName = .data$full_name
      ) |>
      dplyr::distinct(.data$athleteId, .keep_all = TRUE)
  }
  play_stats <- dplyr::left_join(
    play_stats,
    names_by_id,
    by = "athleteId",
    relationship = "many-to-one"
  )
  homes <- dplyr::select(games, gameId = "id", home_team = "homeTeam")
  offense_ids <- dplyr::select(teams, offense = "team", offense_id = "team_id")
  # One entry per athlete per play: a punter carries several stat types.
  players <- play_stats |>
    dplyr::summarise(
      stat = paste(unique(.data$statType), collapse = ", "),
      .by = c("playId", "athleteId", "athleteName")
    ) |>
    dplyr::mutate(text = FALSE)
  if (!is.null(text_players)) {
    players <- dplyr::bind_rows(
      players,
      dplyr::transmute(
        text_players,
        playId = .data$id,
        athleteId = .data$playerId,
        athleteName = .data$player,
        # "Other" is a mention the text gives no role, e.g. "hurried by".
        stat = stringr::str_replace(
          .data$roles,
          "\\bOther\\b",
          "Named in play"
        ),
        text = TRUE
      )
    )
  }
  if (!is.null(player_groups)) {
    # A player-season with two teams has one group; keep the first.
    groups <- player_groups |>
      dplyr::distinct(.data$player_id, .data$season, .keep_all = TRUE) |>
      dplyr::select(athleteId = "player_id", "season", "pos", "position")
    players <- players |>
      dplyr::left_join(
        dplyr::select(plays, playId = "id", "season"),
        by = "playId",
        relationship = "many-to-one"
      ) |>
      dplyr::left_join(
        groups,
        by = c("athleteId", "season"),
        relationship = "many-to-one"
      )
  } else {
    players$pos <- NA_character_
    players$position <- NA_character_
  }
  # The same string toJSON() gives each play's data frame, built for all
  # plays at once: one JSON object per player row, joined per play in row
  # order. A toJSON() call per play was most of this function's time.
  rows <- json_rows(data.frame(
    id = players$athleteId,
    name = players$athleteName,
    stat = players$stat,
    pos = players$pos,
    position = players$position,
    text = players$text
  ))
  play_ids <- unique(players$playId)
  by_play <- split(rows, match(players$playId, play_ids))
  players <- tibble::tibble(
    playId = play_ids,
    players = paste0(
      "[",
      vapply(by_play, paste, character(1), collapse = ",", USE.NAMES = FALSE),
      "]"
    )
  )
  plays |>
    dplyr::left_join(homes, by = "gameId", relationship = "many-to-one") |>
    dplyr::left_join(
      offense_ids,
      by = "offense",
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      players,
      by = c("id" = "playId"),
      relationship = "one-to-one"
    ) |>
    dplyr::arrange(
      .data$gameId,
      .data$period,
      .data$driveNumber,
      .data$playNumber
    ) |>
    dplyr::mutate(
      # Only overtime periods use this; the NA-period group's value is unused.
      overtime_position = (dplyr::row_number() - 1) / dplyr::n(),
      .by = c("gameId", "period")
    ) |>
    dplyr::mutate(
      home_offense = dplyr::coalesce(.data$offense == .data$home_team, FALSE),
      home_score = dplyr::if_else(
        .data$home_offense,
        .data$offenseScore,
        .data$defenseScore
      ),
      away_score = dplyr::if_else(
        .data$home_offense,
        .data$defenseScore,
        .data$offenseScore
      ),
      home_cum_ppa = round(
        cumsum(
          dplyr::if_else(.data$home_offense, 1, -1) *
            dplyr::coalesce(.data$ppa, 0)
        ),
        2
      ),
      .by = "gameId"
    ) |>
    dplyr::mutate(
      remaining = .data$clock_minutes * 60 + .data$clock_seconds,
      elapsed = explorer_elapsed(
        .data$period,
        .data$clock_minutes,
        .data$clock_seconds,
        .data$overtime_position
      )
    ) |>
    dplyr::mutate(
      # CFBD stamps a stray 0:00 mid-quarter; it takes the previous play's
      # time (the period start if it opens the period) instead of the clock.
      later_timed = rev(cumsum(rev(
        .data$remaining > 0 & !is.na(.data$remaining)
      ))) -
        (.data$remaining > 0 & !is.na(.data$remaining)),
      stray = .data$period <= 4L &
        .data$remaining %in% 0 &
        .data$later_timed > 0,
      elapsed = dplyr::if_else(
        .data$stray,
        as.integer((.data$period - 1L) * 900L),
        .data$elapsed
      ),
      elapsed = dplyr::if_else(
        is.na(.data$elapsed),
        NA_integer_,
        as.integer(cummax(dplyr::coalesce(.data$elapsed, 0L)))
      ),
      .by = c("gameId", "period")
    ) |>
    dplyr::transmute(
      season = .data$season,
      game_id = .data$gameId,
      play_id = .data$id,
      period = .data$period,
      clock = dplyr::case_when(
        is.na(.data$period) ~ NA_character_,
        .data$period > 4L ~ paste0("OT", .data$period - 4L),
        is.na(.data$clock_minutes) | is.na(.data$clock_seconds) ~ NA_character_,
        .default = sprintf("%d:%02d", .data$clock_minutes, .data$clock_seconds)
      ),
      elapsed = .data$elapsed,
      offense_id = .data$offense_id,
      home_score = .data$home_score,
      away_score = .data$away_score,
      home_margin = .data$home_score - .data$away_score,
      home_cum_ppa = .data$home_cum_ppa,
      down = .data$down,
      distance = .data$distance,
      yards_to_goal = .data$yardsToGoal,
      play_type = .data$playType,
      play_text = .data$playText,
      scoring = .data$scoring %in% TRUE,
      turnover = .data$playType %in% explorer_turnover_types(),
      players = .data$players
    )
}

#' One JSON object per data frame row
#'
#' Serializes each row exactly as `jsonlite::toJSON()` would inside an
#' array, without building the array, so [write_explorer_plays()] can
#' stream large shards row by row.
#'
#' @param df A data frame.
#' @return A character vector, one JSON object string per row of `df`.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' json_rows(tibble::tibble(play_id = c("40110", "40111"), epa = c(-0.62, NA)))
#' }
json_rows <- function(df) {
  if (!nrow(df)) {
    return(character())
  }
  con <- rawConnection(raw(0), "wb")
  on.exit(close(con))
  jsonlite::stream_out(df, con, pagesize = nrow(df), verbose = FALSE)
  out <- strsplit(rawToChar(rawConnectionValue(con)), "\n", fixed = TRUE)[[1]]
  Encoding(out) <- "UTF-8"
  out
}

#' Write the per-season team-games JSON files
#'
#' @param team_games Output of [build_explorer_team_games()].
#' @param dir Output directory.
#' @return The written paths, `team_games_<season>.json`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' paths <- write_explorer_team_games(
#'   example_target("explorer_team_games"),
#'   dir = tempfile()
#' )
#' basename(paths)
#' }
write_explorer_team_games <- function(
  team_games,
  dir = "vignettes/explorer-data"
) {
  by_season <- split(team_games, team_games$season)
  names(by_season) <- paste0("team_games_", names(by_season))
  write_explorer_assets(by_season, dir)
}

#' The plays shard a game belongs to
#'
#' Games are grouped into 100 shards by `game_id %% 100`, so a season's plays
#' ship as at most 100 files. The page computes the same number to find a
#' game's file.
#'
#' @param game_id Integer-valued game id(s).
#' @return Integer shard number(s), 0 to 99.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_plays_shard(c(401L, 401752683L))
#' }
explorer_plays_shard <- function(game_id) {
  as.integer(game_id %% 100L)
}

#' Write the per-season plays shard parquet files
#'
#' `plays/<season>/<shard>.parquet`, where `shard` is
#' [explorer_plays_shard()] of the game id. Each file holds all of that
#' season's games in the shard, rows in game then play order, without the
#' `season` column (the folder carries it); `game_id` stays so the page can
#' pick out one game. Shards, not one file per game (17,000+ files), because
#' GitHub Pages deploys slowly when an artifact holds many files. GitHub Pages
#' also gzips `application/octet-stream` responses for browsers, which breaks
#' HTTP range requests (the byte offsets then refer to the compressed
#' stream), so the page fetches each shard whole (about 100 to 250 KB;
#' decision 0046).
#'
#' Stale output is removed first: the `plays/` tree and any old per-season
#' `plays_<season>.parquet` files, so a game that left the data does not
#' linger on the site.
#'
#' @param explorer_plays Output of [build_explorer_plays()].
#' @param dir Output directory.
#' @return The plays directory, `file.path(dir, "plays")`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' dir <- write_explorer_plays(example_target("explorer_plays"), dir = tempfile())
#' list.files(dir, recursive = TRUE)
#' }
write_explorer_plays <- function(
  explorer_plays,
  dir = "vignettes/explorer-data"
) {
  root <- file.path(dir, "plays")
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  unlink(root, recursive = TRUE)
  unlink(list.files(dir, "^plays_[0-9]+\\.parquet$", full.names = TRUE))
  explorer_plays <- collect_cols(explorer_plays)
  # split() keeps each shard's rows in input (game, play) order.
  key <- list(
    season = explorer_plays$season,
    shard = explorer_plays_shard(explorer_plays$game_id)
  )
  rows <- split(seq_len(nrow(explorer_plays)), key, drop = TRUE)
  plays <- dplyr::select(explorer_plays, -"season")
  for (i in rows) {
    season <- explorer_plays$season[[i[[1L]]]]
    shard <- explorer_plays_shard(explorer_plays$game_id[[i[[1L]]]])
    dir.create(file.path(root, season), showWarnings = FALSE, recursive = TRUE)
    arrow::write_parquet(
      plays[i, , drop = FALSE],
      file.path(root, season, paste0(shard, ".parquet"))
    )
  }
  root
}
