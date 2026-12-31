# Player x game derived table (decision 0035): the shared grain for per-game
# usage (#50), opponent-adjusted game performance (#47), and games-appeared
# counts. A derived table like career_summary (decision 0021): built from the
# cleaned game tables, bundled into DuckDB, not published as parquet.

# Stat columns kept on the player-game grain: one wide column per (category,
# statType) pair, named for what it counts. Passing completions and attempts
# come from CFBD's "C/ATT" string and are split in `build_player_game()`.
player_game_stat_map <- tibble::tribble(
  ~category   , ~statType , ~column        ,
  "passing"   , "YDS"     , "pass_yds"     ,
  "passing"   , "TD"      , "pass_td"      ,
  "passing"   , "INT"     , "pass_int"     ,
  "rushing"   , "CAR"     , "rush_car"     ,
  "rushing"   , "YDS"     , "rush_yds"     ,
  "rushing"   , "TD"      , "rush_td"      ,
  "receiving" , "REC"     , "rec"          ,
  "receiving" , "YDS"     , "rec_yds"      ,
  "receiving" , "TD"      , "rec_td"       ,
  "defensive" , "TOT"     , "tackles"      ,
  "defensive" , "SOLO"    , "solo_tackles" ,
  "defensive" , "TFL"     , "tfl"          ,
  "defensive" , "SACKS"   , "sacks"
)

#' Build the player x game table
#'
#' One row per `(playerId, gameId)` that has at least one stat line in
#' `statistic_player_game` (college rows), whatever the category. The
#' player's team, opponent, side, neutral-site flag, points and pregame Elo
#' come from `games`; the wide columns are the per-game box-score counts from
#' `player_game_stat_map`. `team_games` is the team's games played in that
#' season from [team_record()], so `games appeared / team_games` is a
#' per-team-season participation rate.
#'
#' The long game statistics carry no team, so the player's side of the game is
#' resolved from the teams he is recorded with that season: the college rows
#' of `statistic_player_season` first, then the college roster in
#' `fact_membership_season`. A team matches a game side on the CFBD team id
#' (`games$homeId`/`awayId`, when present) or the recorded team name. A
#' player-game that matches neither side keeps its row with `NA` team, side
#' and everything derived from them.
#'
#' A stat column is `NA` when the player had no line in that category in that
#' game (CFBD lists a category only when the player recorded something in it).
#' A recorded zero stays `0`. Rows are never dropped for lacking a usage stat:
#' a kicker or punter who only logged special-teams lines still gets a row.
#'
#' @param statistic_player_game Long player-game statistics
#'   (`statistic_player_game`); a data frame or lazy Arrow table. Only college
#'   rows are read.
#' @param games Cleaned games ([clean_games()]); every game must be in
#'   `games$id`.
#' @param statistic_player_season Long player-season statistics
#'   (`statistic_player_season`), the first evidence for a player's team.
#' @param fact_membership_season Season membership fact; its
#'   `college_player` rows are the fallback evidence for a player's team.
#'
#' @return One row per `(playerId, gameId)`: identifiers and period
#'   (`season`, `week`, `seasonType`), `team`, `team_conference`, `opponent`,
#'   `opponent_conference`, `home_away`, `neutral_site`, `team_points`,
#'   `opponent_points`, `team_pregame_elo`, `opponent_pregame_elo` (NA for
#'   games without a CFBD Elo, mostly FCS and lower-division opponents),
#'   `team_games`, then the stat columns in `player_game_stat_map` plus
#'   `pass_cmp` and `pass_att`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' pg <- build_player_game(
#'   load_fixture("statistic_player_game"),
#'   load_fixture("games"),
#'   load_fixture("statistic_player_season"),
#'   load_fixture("fact_membership_season")
#' )
#' pg[c(
#'   "playerId",
#'   "gameId",
#'   "team",
#'   "opponent",
#'   "home_away",
#'   "rush_car",
#'   "rush_yds",
#'   "tackles"
#' )]
#' }
build_player_game <- function(
  statistic_player_game,
  games,
  statistic_player_season,
  fact_membership_season
) {
  long <- collect_cols(
    statistic_player_game,
    c(
      "league",
      "game_identifier",
      "identifier_value",
      "season",
      "statistic_category",
      "statistic",
      "statistic_value"
    )
  )
  long <- long[long$league == "college_football_data", ] |>
    dplyr::mutate(
      playerId = as.character(.data$identifier_value),
      gameId = as.integer(.data$game_identifier)
    )
  meta <- long |>
    dplyr::distinct(.data$playerId, .data$gameId, .data$season) |>
    dplyr::left_join(
      dplyr::transmute(
        games,
        gameId = as.integer(.data$id),
        .data$week,
        .data$seasonType
      ),
      by = "gameId"
    )

  # Teams a player is recorded with each season; the stat table outranks the
  # roster. Both identify a team by key and by recorded name.
  evidence <- dplyr::bind_rows(
    college_player_season(statistic_player_season) |>
      dplyr::transmute(
        playerId = as.character(.data$identifier_value),
        .data$season,
        key = .data$organization_key,
        name = .data$recorded_team_name,
        rank = 1L
      ),
    collect_cols(
      fact_membership_season,
      c("role", "identifier_value", "season", "organization_key", "team_name")
    ) |>
      dplyr::filter(.data$role == "college_player") |>
      dplyr::transmute(
        playerId = as.character(.data$identifier_value),
        .data$season,
        key = .data$organization_key,
        name = .data$team_name,
        rank = 2L
      )
  )
  game_keys <- function(id) {
    if (id %in% names(games)) {
      paste0("college_program|", games[[id]])
    } else {
      rep(NA_character_, nrow(games))
    }
  }
  sides <- dplyr::bind_rows(
    tibble::tibble(
      gameId = as.integer(games$id),
      home_away = "home",
      key = game_keys("homeId"),
      name = games$homeTeam
    ),
    tibble::tibble(
      gameId = as.integer(games$id),
      home_away = "away",
      key = game_keys("awayId"),
      name = games$awayTeam
    )
  )
  by_key <- meta |>
    dplyr::inner_join(
      dplyr::filter(sides, !is.na(.data$key)),
      by = "gameId",
      relationship = "many-to-many"
    ) |>
    dplyr::inner_join(
      dplyr::filter(evidence, !is.na(.data$key)),
      by = c("playerId", "season", "key"),
      relationship = "many-to-many",
      suffix = c("", ".ev")
    )
  by_name <- meta |>
    dplyr::inner_join(
      dplyr::filter(sides, !is.na(.data$name)),
      by = "gameId",
      relationship = "many-to-many"
    ) |>
    dplyr::inner_join(
      dplyr::filter(evidence, !is.na(.data$name)),
      by = c("playerId", "season", "name"),
      relationship = "many-to-many",
      suffix = c("", ".ev")
    )
  # A player on both sides of one game is vanishingly rare; the better
  # evidence (then the home side) decides so the grain stays one row.
  resolved <- dplyr::bind_rows(by_key, by_name) |>
    dplyr::arrange(
      .data$playerId,
      .data$gameId,
      .data$rank,
      .data$home_away != "home"
    ) |>
    dplyr::distinct(.data$playerId, .data$gameId, .keep_all = TRUE) |>
    dplyr::select("playerId", "gameId", "home_away")
  meta <- meta |>
    dplyr::left_join(resolved, by = c("playerId", "gameId"))
  stopifnot(!anyDuplicated(meta[c("playerId", "gameId")]))
  meta <- dplyr::mutate(meta, homeAway = .data$home_away) |>
    dplyr::select(-"home_away")

  side <- games |>
    dplyr::transmute(
      gameId = .data$id,
      homeTeam = .data$homeTeam,
      awayTeam = .data$awayTeam,
      homeConference = .data$homeConference,
      awayConference = .data$awayConference,
      homePoints = as.integer(.data$homePoints),
      awayPoints = as.integer(.data$awayPoints),
      homePregameElo = .data$homePregameElo,
      awayPregameElo = .data$awayPregameElo,
      neutral_site = .data$neutralSite
    )

  out <- meta |>
    dplyr::left_join(side, by = "gameId") |>
    dplyr::mutate(
      home_away = .data$homeAway,
      is_home = .data$home_away == "home",
      team = dplyr::if_else(.data$is_home, .data$homeTeam, .data$awayTeam),
      team_conference = dplyr::if_else(
        .data$is_home,
        .data$homeConference,
        .data$awayConference
      ),
      opponent = dplyr::if_else(
        .data$is_home,
        .data$awayTeam,
        .data$homeTeam
      ),
      opponent_conference = dplyr::if_else(
        .data$is_home,
        .data$awayConference,
        .data$homeConference
      ),
      team_points = dplyr::if_else(
        .data$is_home,
        .data$homePoints,
        .data$awayPoints
      ),
      opponent_points = dplyr::if_else(
        .data$is_home,
        .data$awayPoints,
        .data$homePoints
      ),
      team_pregame_elo = dplyr::if_else(
        .data$is_home,
        .data$homePregameElo,
        .data$awayPregameElo
      ),
      opponent_pregame_elo = dplyr::if_else(
        .data$is_home,
        .data$awayPregameElo,
        .data$homePregameElo
      )
    ) |>
    dplyr::select(
      -dplyr::all_of(c(
        "homeAway",
        "is_home",
        "homeTeam",
        "awayTeam",
        "homeConference",
        "awayConference",
        "homePoints",
        "awayPoints",
        "homePregameElo",
        "awayPregameElo"
      ))
    )

  # Team games played per team-season (all divisions, postseason included),
  # the denominator for games appeared.
  team_games <- team_record(games) |>
    dplyr::select(
      "season",
      "team",
      team_games = "games_played"
    )
  out <- out |>
    dplyr::left_join(team_games, by = c("season", "team"))

  # Wide per-game usage stats: one column per (category, statistic) pair. The
  # map names the pairs as CFBD spells them; the table spells them in snake
  # case, and completions/attempts arrive already split from "C/ATT".
  stat_map <- player_game_stat_map |>
    dplyr::transmute(
      statistic_category = statistic_name(.data$category),
      statistic = statistic_name(.data$statType),
      .data$column
    ) |>
    dplyr::bind_rows(tibble::tibble(
      statistic_category = "passing",
      statistic = c("completions", "attempts"),
      column = c("pass_cmp", "pass_att")
    ))
  stat_long <- long |>
    dplyr::inner_join(stat_map, by = c("statistic_category", "statistic")) |>
    dplyr::transmute(
      .data$playerId,
      .data$gameId,
      .data$column,
      value = .data$statistic_value
    ) |>
    dplyr::distinct(
      .data$playerId,
      .data$gameId,
      .data$column,
      .keep_all = TRUE
    ) |>
    tidyr::pivot_wider(
      id_cols = c("playerId", "gameId"),
      names_from = "column",
      values_from = "value"
    )

  out <- out |>
    dplyr::left_join(stat_long, by = c("playerId", "gameId"))

  # A category absent from the input entirely still gets its column (all NA)
  # so the schema is stable across refreshes and fixtures.
  stat_cols <- c(
    "pass_cmp",
    "pass_att",
    player_game_stat_map$column
  )
  for (col in setdiff(stat_cols, names(out))) {
    out[[col]] <- NA_real_
  }

  out |>
    dplyr::mutate(
      playerId = as.character(.data$playerId),
      gameId = as.integer(.data$gameId),
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      team_games = as.integer(.data$team_games),
      dplyr::across(dplyr::all_of(stat_cols), as.numeric)
    ) |>
    dplyr::select(
      "playerId",
      "gameId",
      "season",
      "week",
      "seasonType",
      "team",
      "team_conference",
      "opponent",
      "opponent_conference",
      "home_away",
      "neutral_site",
      "team_points",
      "opponent_points",
      "team_pregame_elo",
      "opponent_pregame_elo",
      "team_games",
      dplyr::all_of(stat_cols)
    ) |>
    dplyr::arrange(.data$season, .data$gameId, .data$playerId)
}

#' Which postseason team-games have a full box score
#'
#' CFBD's defensive box score is missing or partial for some bowls, so a
#' postseason team-game counts as covered only when it lists at least
#' `min_defenders` players with a defensive line. Before `defense_from` no
#' game has defensive lines, and every postseason team-game counts.
#'
#' @inheritParams build_postseason_lines
#' @return A tibble, one row per postseason team-game: `season`, `gameId`,
#'   `team`, `defenders` (players with a defensive line) and `covered`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Game 401 replayed as a bowl: LSU lists one defender, Alabama none.
#' pg <- load_fixture("player_game")
#' bowl <- transform(pg, gameId = 499L, seasonType = "postseason")
#' covered_postseason_games(bowl, min_defenders = 1)
#' }
covered_postseason_games <- function(
  player_game,
  defense_from = 2016L,
  min_defenders = 6L
) {
  check_columns(
    player_game,
    c("season", "gameId", "seasonType", "team", "tackles")
  )
  player_game |>
    collect_cols(c("season", "gameId", "seasonType", "team", "tackles")) |>
    dplyr::filter(.data$seasonType == "postseason") |>
    dplyr::summarise(
      defenders = sum(!is.na(.data$tackles)),
      .by = c("season", "gameId", "team")
    ) |>
    dplyr::mutate(
      covered = .data$season < defense_from | .data$defenders >= min_defenders
    )
}

#' Playoff teams each season
#'
#' Starts from each season's last postseason game between two FBS teams
#' (the BCS or College Football Playoff title game) and walks back through
#' the bracket: a team that met a playoff team in an earlier postseason game
#' is a playoff team too. From the College Football Playoff (2014 season) on
#' that is every playoff team; in the BCS era, the two title-game teams, the
#' title game being that era's one-game playoff. Read from the schedule, not from the
#' game notes, which some playoff games lack.
#'
#' @param games Cleaned games ([clean_games()]).
#' @return A tibble, one row per playoff team-season: `season`, `team`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Game 402 replayed as the title game: Troy and Alabama made the playoff.
#' games <- load_fixture("games")
#' games$seasonType[games$id == 402] <- "postseason"
#' playoff_teams(games)
#' }
playoff_teams <- function(games) {
  check_columns(
    games,
    c(
      "season",
      "seasonType",
      "startDate",
      "homeTeam",
      "awayTeam",
      "homeClassification",
      "awayClassification"
    )
  )
  sides <- games |>
    dplyr::filter(
      .data$seasonType == "postseason",
      .data$homeClassification %in% "fbs",
      .data$awayClassification %in% "fbs"
    ) |>
    dplyr::select("season", "startDate", "homeTeam", "awayTeam")
  sides <- dplyr::bind_rows(
    dplyr::transmute(
      sides,
      .data$season,
      .data$startDate,
      team = .data$homeTeam,
      opponent = .data$awayTeam
    ),
    dplyr::transmute(
      sides,
      .data$season,
      .data$startDate,
      team = .data$awayTeam,
      opponent = .data$homeTeam
    )
  )
  in_playoff <- sides |>
    dplyr::filter(.data$startDate == max(.data$startDate), .by = "season") |>
    dplyr::distinct(.data$season, .data$team)
  repeat {
    # Teams a playoff team met earlier in the postseason were in the playoff.
    added <- sides |>
      dplyr::semi_join(in_playoff, by = c("season", "team")) |>
      dplyr::distinct(.data$season, team = .data$opponent) |>
      dplyr::anti_join(in_playoff, by = c("season", "team"))
    if (nrow(added) == 0L) {
      break
    }
    in_playoff <- dplyr::bind_rows(in_playoff, added)
  }
  dplyr::arrange(in_playoff, .data$season, .data$team)
}

#' Final-season players and whether their bowl box score lists them
#'
#' One row per player whose final college season (`season == last_season`
#' in `outcomes`) is draft-eligible with an observed outcome, who has a
#' regular-season box-score line that season, and whose team played at least
#' one covered postseason game, so a postseason line was possible.
#' `post_line` says whether the player has a line in one of those games.
#' Bowl opt-outs make the gap between NFL-bound players and the rest a
#' question in itself, and a leak for any model that reads postseason zeros.
#'
#' Covered postseason team-games are those of [covered_postseason_games()].
#' Before `defense_from` no defender has a line, so only passing,
#' rushing and receiving lines make the regular-season population: a
#' defender's interception or return line is too rare to be repeated in one
#' bowl. A player with lines for two teams in the season counts once, for
#' the team he played most regular-season games for.
#'
#' @param player_game The player x game table ([build_player_game()]).
#' @param outcomes The person-period outcomes table ([build_outcomes()]).
#' @param games Cleaned games ([clean_games()]) to mark playoff teams
#'   ([playoff_teams()]), or `NULL` to leave `playoff` as `NA`.
#' @param defense_from First season with defensive box-score lines.
#' @param min_defenders Defensive lines a postseason team-game needs to count
#'   as covered, from `defense_from`.
#' @return A tibble, one row per player: `playerId`, `season`, `team`,
#'   `conference` (the team's that season), `regular_games` (regular-season
#'   games with a line), `post_line`, `drafted` and `nfl_entry` (logical),
#'   and `playoff` (the team played in the playoff, or the BCS title game).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Turn game 401 into a bowl in which Avery Brooks (drafted) has no line.
#' pg <- load_fixture("player_game")
#' bowl <- transform(pg, gameId = 499L, seasonType = "postseason")
#' bowl <- bowl[bowl$playerId != "101", ]
#' build_postseason_lines(rbind(pg, bowl), load_fixture("outcomes"), min_defenders = 0)
#' }
build_postseason_lines <- function(
  player_game,
  outcomes,
  games = NULL,
  defense_from = 2016L,
  min_defenders = 6L
) {
  check_columns(
    player_game,
    c(
      "playerId",
      "gameId",
      "season",
      "seasonType",
      "team",
      "team_conference",
      "pass_att",
      "rush_car",
      "rec",
      "tackles"
    )
  )
  check_columns(
    outcomes,
    c(
      "playerId",
      "season",
      "last_season",
      "draft_eligible",
      "outcome_observed_next_draft",
      "outcome_drafted_next_draft",
      "outcome_national_football_league_entry_next_draft"
    )
  )
  pg <- collect_cols(
    player_game,
    c(
      "playerId",
      "gameId",
      "season",
      "seasonType",
      "team",
      "team_conference",
      "pass_att",
      "rush_car",
      "rec",
      "tackles"
    )
  )
  covered <- covered_postseason_games(pg, defense_from, min_defenders) |>
    dplyr::filter(.data$covered)
  post <- pg |>
    dplyr::semi_join(covered, by = c("season", "gameId", "team")) |>
    dplyr::distinct(.data$playerId, .data$season, .data$team) |>
    dplyr::mutate(post_line = TRUE)
  reg <- pg |>
    dplyr::filter(
      .data$seasonType == "regular",
      .data$season >= defense_from |
        !is.na(.data$pass_att) |
        !is.na(.data$rush_car) |
        !is.na(.data$rec)
    )
  # Each player-season-team's regular-season games, then the team he played
  # most for (the first on a tie), by position rather than a per-group
  # summarise() and slice_max() (about 15 s on the full table).
  team_key <- paste(reg$playerId, reg$season, reg$team, sep = "\r")
  first_row <- !duplicated(team_key)
  team_group <- match(team_key, team_key[first_row])
  # Subsetting `reg` keeps its class, as summarise() did.
  per_team <- reg[first_row, c("playerId", "season", "team")]
  per_team$regular_games <- tabulate(
    team_group[!duplicated(paste(team_key, reg$gameId, sep = "\r"))],
    nbins = sum(first_row)
  )
  per_team$conference <- reg$team_conference[first_row]
  season_key <- paste(per_team$playerId, per_team$season, sep = "\r")
  season_group <- match(season_key, unique(season_key))
  top <- order(season_group, -per_team$regular_games, method = "radix")
  regular <- per_team[top[!duplicated(season_group[top])], ]
  rownames(regular) <- NULL
  finals <- outcomes |>
    dplyr::filter(
      .data$season == .data$last_season,
      .data$draft_eligible,
      .data$outcome_observed_next_draft == 1
    ) |>
    dplyr::transmute(
      .data$playerId,
      .data$season,
      drafted = as.logical(.data$outcome_drafted_next_draft),
      nfl_entry = as.logical(
        .data$outcome_national_football_league_entry_next_draft
      )
    )
  out <- regular |>
    dplyr::inner_join(finals, by = c("playerId", "season")) |>
    dplyr::semi_join(
      dplyr::distinct(covered, .data$season, .data$team),
      by = c("season", "team")
    ) |>
    dplyr::left_join(post, by = c("playerId", "season", "team")) |>
    dplyr::mutate(post_line = dplyr::coalesce(.data$post_line, FALSE))
  in_playoff <- if (is.null(games)) NULL else playoff_teams(games)
  out <- dplyr::mutate(
    out,
    playoff = if (is.null(in_playoff)) {
      NA
    } else {
      paste(.data$season, .data$team) %in%
        paste(in_playoff$season, in_playoff$team)
    }
  )
  dplyr::select(
    out,
    "playerId",
    "season",
    "team",
    "conference",
    "regular_games",
    "post_line",
    "drafted",
    "nfl_entry",
    "playoff"
  )
}
