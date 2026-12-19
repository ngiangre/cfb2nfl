# Toy inputs for the man-page examples (decision 0055): a few rows each, shaped
# like the real CFBD responses and cleaned tables, so an example can show what
# leads up to its input without data/, a network or an API key. They describe
# one small, consistent world: LSU hosts Alabama in week 10 of 2025 (game
# 401), with Alabama running back Avery Brooks (athlete 101), Alabama
# quarterback Marcus Lee (102) and LSU linebacker Cole Dupree (201).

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
    name = c("passing", "rushing"),
    types = list(
      dplyr::bind_rows(
        stat_type("C/ATT", athletes(102L, "Marcus Lee", "18/27")),
        stat_type("YDS", athletes(102L, "Marcus Lee", "231"))
      ),
      dplyr::bind_rows(
        stat_type("CAR", athletes(101L, "Avery Brooks", "18")),
        stat_type("YDS", athletes(101L, "Avery Brooks", "112"))
      )
    )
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
    driveId = c("4011", "4011", "4011", "4012"),
    id = c("40110", "40111", "40112", "40120"),
    driveNumber = c(1L, 1L, 1L, 2L),
    playNumber = c(1L, 2L, 3L, 1L),
    offense = c("Alabama", "Alabama", "Alabama", "LSU"),
    offenseConference = "SEC",
    offenseScore = 0L,
    defense = c("LSU", "LSU", "LSU", "Alabama"),
    defenseConference = "SEC",
    defenseScore = 0L,
    home = "LSU",
    away = "Alabama",
    period = 1L,
    clock = data.frame(
      minutes = c(15L, 14L, 13L, 12L),
      seconds = c(0L, 31L, 52L, 5L)
    ),
    offenseTimeouts = 3L,
    defenseTimeouts = 3L,
    yardline = c(25L, 25L, 37L, 75L),
    yardsToGoal = c(75L, 75L, 63L, 75L),
    down = c(1L, 2L, 1L, 1L),
    distance = c(10L, 10L, 10L, 10L),
    yardsGained = c(0L, 12L, 3L, 4L),
    scoring = FALSE,
    playType = c("Pass Incompletion", "Rush", "Rush", "Rush"),
    # The third play uses CFBD's jersey style ("#9 C.Dupree") and has no
    # play-stats rows, so only its text names the players.
    playText = c(
      "pass incomplete",
      "Avery Brooks run for 12 yds to the ALA 37 (Cole Dupree)",
      "#4 A.Brooks rush for 3 yards to the ALA40 (#9 C.Dupree)",
      "LSU run for 4 yds to the LSU 29"
    ),
    ppa = c(-0.62, 1.31, 0.12, 0.05),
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

# ---- source tables ---------------------------------------------------------
# The same small world at the grain of each source table, raw (as the ingest
# returns it) and cleaned. Four players, 2022-2026:
#   101 Avery Brooks, Alabama RB 2023-2025, drafted in 2026 (round 2, pick 40);
#       CFBD also gave id 101 to a 1985 draftee (id reuse, decision 0022).
#   102 Marcus Lee, Alabama QB 2024-2026, still in college; roster weight 0.
#   201 Cole Dupree, LB at Troy 2022-2023, then LSU 2024-2025; signed
#       undrafted in 2026.
#   301 Drew Hollis, Troy WR 2022-2025, no NFL; his recruiting id belongs to
#       a different recruit (an id collision, decision 0013).

#' Toy source tables
#'
#' The cleaned source tables of the toy world described in `R/examples.R`,
#' each built by running its cleaner on the matching `*_raw()` toy (so the
#' example of every downstream step starts from a realistic input):
#'
#' * `example_roster()`: [clean_roster()], one row per player-season (14).
#' * `example_player_stats()`: [clean_player_stats()], long stats.
#' * `example_coaches()`: [clean_coaches()], one row per head-coach-season.
#' * `example_teams()`: [clean_teams()], one row per program (3).
#' * `example_recruiting()`: [clean_recruiting()], one row per recruit id.
#' * `example_picks()`: [clean_picks()], CFBD draft picks (2: Brooks in 2026,
#'   and the 1985 draftee who shares his id) plus the F26 slice 1 edge picks.
#' * `example_games()`: [clean_games()], the three toy games (two in 2025, the 2026 opener, LSU at Alabama).
#' * `example_nfl_draft_picks()`, `example_nfl_rosters()`, `example_nfl_players()`,
#'   `example_nfl_rosters_weekly()`, `example_nfl_snap_counts()`, `example_nfl_pbp()`,
#'   `example_nfl_participation()`,
#'   `example_nfl_player_stats()`, `example_combine()`: the nflverse tables.
#'
#' @return A tibble at the grain named above.
#' @seealso [example_roster_raw()] for the raw versions.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' example_roster()
#' example_picks()[c("playerId", "year", "round", "overall", "name")]
#' }
example_roster <- function() clean_roster(example_roster_raw())

#' @rdname example_roster
example_player_stats <- function() {
  clean_player_stats(example_player_stats_raw())
}

#' @rdname example_roster
example_coaches <- function() clean_coaches(example_coaches_raw())

#' @rdname example_roster
example_teams <- function() clean_teams(example_teams_raw())

#' @rdname example_roster
example_recruiting <- function() clean_recruiting(example_recruiting_raw())

#' @rdname example_roster
example_picks <- function() clean_picks(example_picks_raw())

#' @rdname example_roster
example_games <- function() clean_games(example_games_raw())

#' @rdname example_roster
example_nfl_draft_picks <- function() {
  clean_nfl_draft_picks(example_nfl_draft_picks_raw())
}

#' @rdname example_roster
example_nfl_rosters <- function() clean_nfl_rosters(example_nfl_rosters_raw())

#' @rdname example_roster
example_nfl_player_stats <- function() {
  clean_nfl_player_stats(example_nfl_player_stats_raw())
}

#' @rdname example_roster
example_combine <- function() {
  link_combine(
    clean_combine(example_combine_raw()),
    example_picks(),
    example_target("statistic_player_season"),
    example_target("fact_membership_season"),
    example_roster(),
    example_nfl_draft_picks()
  )
}

#' @rdname example_roster
example_nfl_players <- function() {
  tibble::tibble(
    pfr_id = c("BrooAv00", "DuprCo00"),
    gsis_id = c("00-0099101", "00-0099201"),
    rookie_season = 2026L,
    last_season = 2026L
  )
}

#' @rdname example_roster
example_nfl_rosters_weekly <- function() {
  clean_nfl_rosters_weekly(tibble::tibble(
    season = 2026L,
    week = c(1L, 2L, 1L, 2L),
    game_type = "REG",
    team = c("KC", "KC", "NO", "NO"),
    gsis_id = c("00-0099101", "00-0099101", "00-0099201", "00-0099201"),
    pfr_id = c("BrooAv00", "BrooAv00", "DuprCo00", "DuprCo00"),
    full_name = c("Avery Brooks", "Avery Brooks", "Cole Dupree", "Cole Dupree"),
    position = c("RB", "RB", "LB", "LB"),
    # Dupree starts on the practice squad and is promoted in week 2.
    status = c("ACT", "ACT", "DEV", "ACT")
  ))
}

#' @rdname example_roster
example_nfl_snap_counts <- function() {
  clean_nfl_snap_counts(tibble::tibble(
    game_id = c("2026_01_KC_LAC", "2026_02_KC_DEN", "2026_02_NO_ATL"),
    season = 2026L,
    week = c(1L, 2L, 2L),
    game_type = "REG",
    pfr_player_id = c("BrooAv00", "BrooAv00", "DuprCo00"),
    player = c("Avery Brooks", "Avery Brooks", "Cole Dupree"),
    position = c("RB", "RB", "LB"),
    team = c("KC", "KC", "NO"),
    offense_snaps = c(31, 38, 0),
    offense_pct = c(0.52, 0.61, 0),
    defense_snaps = c(0, 0, 14),
    defense_pct = c(0, 0, 0.21),
    st_snaps = c(4, 6, 18),
    st_pct = c(0.15, 0.22, 0.64)
  ))
}

#' @rdname example_roster
example_nfl_pbp <- function() {
  clean_nfl_pbp(tibble::tibble(
    game_id = "2026_01_KC_LAC",
    play_id = c(55, 76, 98),
    season = 2026L,
    week = 1L,
    season_type = "REG",
    posteam = "KC",
    defteam = "LAC",
    play_type = c("run", "pass", "run"),
    rusher_player_id = c("00-0099101", NA, "00-0099101"),
    yards_gained = c(6, 11, -1),
    epa = c(0.42, 0.88, -0.61),
    success = c(1, 1, 0)
  ))
}

#' @rdname example_roster
example_nfl_participation <- function() {
  clean_nfl_participation(tibble::tibble(
    nflverse_game_id = "2026_01_KC_LAC",
    play_id = c(55, 76, 98),
    possession_team = "KC",
    offense_players = "00-0099101;00-0091111;00-0091112",
    defense_players = "00-0092221;00-0092222",
    offense_personnel = "1 RB, 1 TE, 3 WR"
  ))
}

#' Toy raw source tables
#'
#' The toy world of `R/examples.R` as each ingest step returns it, before
#' cleaning: CFBD responses (`/roster`, `/stats/player/season`, `/coaches`,
#' `/teams`, `/recruiting/players`, `/draft/picks`, `/games`) and nflverse
#' tables (draft picks, rosters, weekly player stats, combine). Each keeps
#' only the columns its cleaner reads, plus the raw quirks the cleaner
#' handles: a roster weight of 0, a phantom duplicate Troy row in `/teams`, a
#' recruit with no athlete id, a reused id on a 1985 pick, a combine row
#' carrying a namesake's draft slot.
#'
#' @return A tibble shaped like the raw source.
#' @seealso [example_roster()] for the cleaned versions.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' example_roster_raw()[c("id", "firstName", "team", "season", "weight")]
#' example_teams_raw()[c("id", "school", "classification", "logo_light")]
#' }
example_roster_raw <- function() {
  tibble::tibble(
    id = c(101L, 101L, 101L, 102L, 102L, 102L, rep(201L, 4), rep(301L, 4)),
    firstName = c(
      rep("Avery", 3),
      rep("Marcus", 3),
      rep("Cole", 4),
      rep("Drew", 4)
    ),
    lastName = c(
      rep("Brooks", 3),
      rep("Lee", 3),
      rep("Dupree", 4),
      rep("Hollis", 4)
    ),
    team = c(
      rep("Alabama", 6),
      "Troy",
      "Troy",
      "LSU",
      "LSU",
      rep("Troy", 4)
    ),
    position = c(rep("RB", 3), rep("QB", 3), rep("LB", 4), rep("WR", 4)),
    height = c(rep(71L, 3), rep(75L, 3), rep(73L, 4), rep(72L, 4)),
    weight = c(rep(215L, 3), rep(0L, 3), rep(232L, 4), rep(188L, 4)),
    jersey = c(rep(4L, 3), rep(12L, 3), 33L, 33L, 9L, 9L, rep(81L, 4)),
    class_year = c(1:3, 1:3, 1:4, 1:4),
    homeCity = c(
      rep("Mobile", 3),
      rep("Tuscaloosa", 3),
      rep("Dothan", 4),
      rep("Troy", 4)
    ),
    homeState = "AL",
    season = c(2023:2025, 2024:2026, 2022:2025, 2022:2025)
  ) |>
    dplyr::bind_rows(example_roster_edge_raw())
}

# Roster rows for the F26 slice 1 edge cases: a transfer split across two CFBD
# ids (401 at Troy, then 402 at LSU, same name and hometown), and a second
# Jalen Smith at Oregon (603) who shares a name and school with the drafted
# Oregon player (602, the pick below).
#' @rdname example_roster_raw
example_roster_edge_raw <- function() {
  tibble::tibble(
    id = c(401L, 401L, 402L, 402L, 603L, 603L),
    firstName = c("Owen", "Owen", "Owen", "Owen", "Jalen", "Jalen"),
    lastName = c("Reyes", "Reyes", "Reyes", "Reyes", "Smith", "Smith"),
    team = c("Troy", "Troy", "LSU", "LSU", "Oregon", "Oregon"),
    position = c("WR", "WR", "WR", "WR", "CB", "CB"),
    height = 74L,
    weight = 200L,
    jersey = c(3L, 3L, 3L, 3L, 22L, 22L),
    class_year = c(1L, 2L, 3L, 4L, 1L, 2L),
    homeCity = c("Tyler", "Tyler", "Tyler", "Tyler", "Eugene", "Eugene"),
    homeState = c("TX", "TX", "TX", "TX", "OR", "OR"),
    season = c(2022L, 2023L, 2024L, 2025L, 2024L, 2025L)
  )
}

#' @rdname example_roster_raw
example_player_stats_raw <- function() {
  row <- function(
    id,
    player,
    position,
    team,
    conference,
    season,
    category,
    stat_type,
    stat
  ) {
    tibble::tibble(
      season = season,
      playerId = id,
      player = player,
      position = position,
      team = team,
      conference = conference,
      category = category,
      statType = stat_type,
      stat = stat
    )
  }
  dplyr::bind_rows(
    row(
      "101",
      "Avery Brooks",
      "RB",
      "Alabama",
      "SEC",
      2023:2025,
      "rushing",
      "YDS",
      c("402", "911", "1204")
    ),
    row(
      "101",
      "Avery Brooks",
      "RB",
      "Alabama",
      "SEC",
      2023:2025,
      "rushing",
      "CAR",
      c("71", "160", "201")
    ),
    row(
      "102",
      "Marcus Lee",
      "QB",
      "Alabama",
      "SEC",
      2025:2026,
      "passing",
      "YDS",
      c("2875", "2210")
    ),
    row(
      "201",
      "Cole Dupree",
      "LB",
      c("Troy", "Troy", "LSU", "LSU"),
      c("Sun Belt", "Sun Belt", "SEC", "SEC"),
      2022:2025,
      "defensive",
      "TOT",
      c("38", "71", "64", "88")
    ),
    row(
      "301",
      "Drew Hollis",
      "WR",
      "Troy",
      "Sun Belt",
      2022:2025,
      "receiving",
      "YDS",
      c("120", "455", "610", "702")
    )
  )
}

#' @rdname example_roster_raw
example_coaches_raw <- function() {
  tibble::tibble(
    id = c(rep(1L, 2), rep(2L, 2), rep(3L, 4), rep(4L, 2), rep(5L, 2)),
    firstName = c(
      rep("Nick", 2),
      rep("Kalen", 2),
      rep("Brian", 4),
      rep("Jon", 2),
      rep("Gerad", 2)
    ),
    lastName = c(
      rep("Saban", 2),
      rep("DeBoer", 2),
      rep("Kelly", 4),
      rep("Sumrall", 2),
      rep("Parker", 2)
    ),
    seasons_school = c(rep("Alabama", 4), rep("LSU", 4), rep("Troy", 4)),
    seasons_conference = c(rep("SEC", 8), rep("Sun Belt", 4)),
    seasons_year = c(2022:2025, 2022:2025, 2022:2025),
    seasons_games = 13L,
    seasons_wins = c(11L, 12L, 9L, 10L, 10L, 13L, 9L, 9L, 12L, 12L, 4L, 6L),
    seasons_losses = c(2L, 1L, 4L, 3L, 3L, 0L, 4L, 4L, 1L, 1L, 9L, 7L),
    seasons_srs = c(
      25.1,
      22.4,
      18.9,
      21.0,
      17.8,
      25.6,
      16.2,
      15.4,
      6.5,
      7.1,
      -2.3,
      -4.8
    ),
    seasons_spOverall = c(
      21.5,
      19.8,
      17.2,
      19.4,
      15.1,
      23.0,
      14.0,
      13.2,
      -5.1,
      -4.4,
      -9.2,
      -11.0
    ),
    seasons_spOffense = c(
      28.3,
      25.0,
      20.1,
      24.6,
      18.9,
      26.4,
      17.5,
      16.0,
      -2.2,
      -1.8,
      -8.4,
      -10.1
    ),
    seasons_spDefense = c(
      14.7,
      14.6,
      14.3,
      14.2,
      11.3,
      19.6,
      10.5,
      10.4,
      -8.0,
      -7.0,
      -10.0,
      -11.9
    )
  )
}

#' @rdname example_roster_raw
example_teams_raw <- function() {
  tibble::tibble(
    id = c(333L, 99L, 2653L, 99999L),
    school = c("Alabama", "LSU", "Troy", "Troy"),
    mascot = c("Crimson Tide", "Tigers", "Trojans", NA),
    abbreviation = c("ALA", "LSU", "TROY", NA),
    conference = c("SEC", "SEC", "Sun Belt", NA),
    classification = c("fbs", "fbs", "fbs", NA),
    color = c("#9e1b32", "#461d7c", "#8a2432", NA),
    alternateColor = c("#ffffff", "#fdd023", "#c0c0c0", NA),
    logo_light = c(
      "https://a.espncdn.com/i/teamlogos/ncaa/500/333.png",
      "https://a.espncdn.com/i/teamlogos/ncaa/500/99.png",
      "https://a.espncdn.com/i/teamlogos/ncaa/500/2653.png",
      NA
    ),
    logo_dark = c(
      "https://a.espncdn.com/i/teamlogos/ncaa/500-dark/333.png",
      "https://a.espncdn.com/i/teamlogos/ncaa/500-dark/99.png",
      "https://a.espncdn.com/i/teamlogos/ncaa/500-dark/2653.png",
      NA
    ),
    venue = c(
      "Bryant-Denny Stadium",
      "Tiger Stadium",
      "Veterans Memorial Stadium",
      NA
    ),
    city = c("Tuscaloosa", "Baton Rouge", "Troy", NA),
    state = c("AL", "LA", "AL", NA),
    latitude = c(33.208, 30.412, 31.801, NA),
    longitude = c(-87.550, -91.184, -85.952, NA)
  )
}

#' @rdname example_roster_raw
example_recruiting_raw <- function() {
  tibble::tibble(
    athleteId = c("101", "102", "201", "301", NA),
    name = c(
      "Avery Brooks",
      "Marcus Lee",
      "Cole Dupree",
      "Jordan Hollins",
      "Pat Quinn"
    ),
    year = c(2023L, 2024L, 2022L, 2022L, 2022L),
    stars = c(4L, 5L, 3L, 3L, 3L),
    rating = c(0.9512, 0.9875, 0.8604, 0.8571, 0.8433),
    ranking = c(88L, 6L, 1204L, 1290L, 1622L),
    position = c("RB", "QB", "OLB", "WR", "OT"),
    committedTo = c("Alabama", "Alabama", "Troy", "Troy", "Troy")
  )
}

#' @rdname example_roster_raw
example_picks_raw <- function() {
  tibble::tibble(
    collegeAthleteId = c(101L, 101L),
    collegeId = c(333L, 2L),
    nflTeamId = c(12L, 2L),
    nflAthleteId = c(4430101L, 3101987L),
    collegeTeam = c("Alabama", "Auburn"),
    collegeConference = "SEC",
    nflTeam = c("Kansas City", "Buffalo"),
    year = c(2026L, 1985L),
    overall = c(40L, 87L),
    round = c(2L, 4L),
    pick = c(8L, 3L),
    name = c("Avery Brooks", "Lionel Watts"),
    position = c("Running Back", "Linebacker"),
    height = c(71L, 74L),
    weight = c(215L, 230L),
    preDraftRanking = c(52L, NA),
    preDraftPositionRanking = c(4L, NA),
    preDraftGrade = c(78L, NA),
    hometownInfo_city = c("Mobile", "Opelika"),
    hometownInfo_state = "AL",
    hometownInfo_country = "USA",
    hometownInfo_latitude = c(30.695, 32.645),
    hometownInfo_longitude = c(-88.040, -85.378),
    hometownInfo_countyFips = c("01097", "01081")
  ) |>
    dplyr::bind_rows(example_picks_edge_raw())
}

# Pick rows for the F26 slice 1 edge cases. 402 is the NFL id of the split
# transfer; 501 is the slot whose name guard fails (the slot is Jordan Smyth);
# 602 is a drafted Jalen Smith, slot 41; 603 is a benign name variant the
# relaxed guard accepts (#243: Josh Hines-Allen / Josh Allen); 1998 has no
# CFBD id (pre-2004).
#' @rdname example_roster_raw
example_picks_edge_raw <- function() {
  tibble::tibble(
    collegeAthleteId = c(402L, 501L, 602L, 603L, NA_integer_),
    collegeTeam = c("LSU", "Troy", "Oregon", "Kentucky", NA_character_),
    collegeConference = c("SEC", "Sun Belt", "Pac-12", "SEC", NA_character_),
    year = c(2026L, 2026L, 2026L, 2026L, 1998L),
    overall = c(150L, 80L, 41L, 81L, 1L),
    round = c(5L, 3L, 2L, 3L, 1L),
    pick = c(6L, 16L, 9L, 17L, 1L),
    name = c(
      "Owen Reyes",
      "Joe Mahoney",
      "Jalen Smith",
      "Josh Hines-Allen",
      "Pat Hadley"
    ),
    position = c(
      "Wide Receiver",
      "Tight End",
      "Cornerback",
      "Linebacker",
      "Quarterback"
    ),
    height = c(74L, 76L, 72L, 76L, 75L),
    weight = c(200L, 240L, 190L, 245L, 220L),
    hometownInfo_city = c("Tyler", "Troy", "Eugene", "Chickasha", "Hadley"),
    hometownInfo_state = c("TX", "AL", "OR", "OK", "MA"),
    hometownInfo_country = "USA"
  )
}

# Edge cases for F26 slice 3 (organizations, places, memberships), cleaned by
# the real cleaners. They sit beside the four-player world instead of inside
# it, so no existing toy count moves. Cases: a school the nflverse spells
# differently ("Texas-El Paso" / UTEP); a club that relocates (OAK in 2019, LV
# in 2020, one gsis id); NFL-side college strings that are multi-school or
# outside the FBS; hometowns with one city name in two states, with and
# without coordinates, and one town with two coordinate pairs; and a program
# that changes conference (Oregon, Pac-12 to Big Ten) in the coaches and the
# tier lookup.
#' @rdname example_roster_raw
example_membership_edge <- function() {
  teams <- clean_teams(tibble::tibble(
    id = c(2483L, 2638L, 2390L),
    school = c("Oregon", "UTEP", "Miami"),
    mascot = c("Ducks", "Miners", "Hurricanes"),
    abbreviation = c("ORE", "UTEP", "MIA"),
    conference = c("Big Ten", "Conference USA", "ACC"),
    classification = "fbs",
    color = c("#154733", "#041e42", "#f47321"),
    alternateColor = c("#fee123", "#ff8200", "#005030"),
    logo_light = NA_character_,
    logo_dark = NA_character_,
    venue = c("Autzen Stadium", "Sun Bowl", "Hard Rock Stadium"),
    city = c("Eugene", "El Paso", "Miami Gardens"),
    state = c("OR", "TX", "FL"),
    latitude = c(44.058, 31.775, 25.958),
    longitude = c(-123.068, -106.508, -80.239)
  ))
  roster <- clean_roster(tibble::tibble(
    id = c(701L, 702L, 703L),
    firstName = c("Ty", "Sam", "Jo"),
    lastName = c("Marsh", "Lowe", "Keane"),
    team = c("Oregon", "UTEP", "Miami"),
    position = c("QB", "OL", "DB"),
    height = c(75L, 77L, 71L),
    weight = c(210L, 305L, 190L),
    jersey = c(7L, 66L, 21L),
    class_year = 2L,
    homeCity = c("Springfield", "Springfield", "Eugene"),
    homeState = c("IL", "MO", "OR"),
    season = 2025L
  ))
  coaches <- clean_coaches(tibble::tibble(
    id = 11L,
    firstName = "Dan",
    lastName = "Lanning",
    seasons_school = "Oregon",
    seasons_conference = c("Pac-12", "Pac-12", "Big Ten", "Big Ten"),
    seasons_year = 2022:2025,
    seasons_games = 13L,
    seasons_wins = c(10L, 12L, 13L, 11L),
    seasons_losses = c(3L, 2L, 1L, 2L),
    seasons_srs = NA_real_,
    seasons_spOverall = NA_real_,
    seasons_spOffense = NA_real_,
    seasons_spDefense = NA_real_
  ))
  nfl_rosters <- clean_nfl_rosters(tibble::tibble(
    season = 2026L,
    team = c("LV", "LV", "LV"),
    position = "WR",
    full_name = c("Ray Kemp", "Lee Voss", "Al Brandt"),
    gsis_id = c("00-0088001", "00-0088002", "00-0088003"),
    status = "ACT",
    years_exp = 5L,
    height = 73,
    weight = 200L,
    college = c("Oregon; UTEP", "Prairie College", "Miami"),
    jersey_number = c(11L, 12L, 13L),
    rookie_year = 2021L
  ))
  nfl_rosters_weekly <- clean_nfl_rosters_weekly(tibble::tibble(
    season = c(2019L, 2020L),
    week = 1L,
    team = c("OAK", "LV"),
    gsis_id = "00-0088001",
    pfr_id = "KempRa00",
    full_name = "Ray Kemp",
    position = "WR",
    status = "ACT"
  ))
  picks <- clean_picks(tibble::tibble(
    collegeAthleteId = c(701L, 702L, 703L),
    collegeTeam = c("Oregon", "UTEP", "Miami"),
    collegeConference = c("Big Ten", "Conference USA", "ACC"),
    year = 2026L,
    overall = c(30L, 31L, 32L),
    round = 1L,
    pick = c(30L, 31L, 32L),
    name = c("Ty Marsh", "Sam Lowe", "Jo Keane"),
    position = c("Quarterback", "Offensive Tackle", "Safety"),
    height = c(75L, 77L, 71L),
    weight = c(210L, 305L, 190L),
    # Two Springfields (IL, MO); the IL town has two coordinate pairs
    # across picks in other years' rows below; Eugene has none.
    hometownInfo_city = c("Springfield", "Springfield", "Eugene"),
    hometownInfo_state = c("IL", "MO", "OR"),
    hometownInfo_country = "USA",
    hometownInfo_latitude = c(39.80, 37.21, NA),
    hometownInfo_longitude = c(-89.64, -93.29, NA)
  ))
  # The same Springfield, IL, again with a different coordinate pair.
  picks <- dplyr::bind_rows(
    picks,
    clean_picks(tibble::tibble(
      collegeAthleteId = 704L,
      collegeTeam = "Oregon",
      collegeConference = "Big Ten",
      year = 2026L,
      overall = 33L,
      round = 1L,
      pick = 33L,
      name = "Cy Dunn",
      position = "Running Back",
      height = 70L,
      weight = 200L,
      hometownInfo_city = "Springfield",
      hometownInfo_state = "IL",
      hometownInfo_country = "USA",
      hometownInfo_latitude = 39.95,
      hometownInfo_longitude = -89.50
    ))
  )
  combine <- clean_combine(tibble::tibble(
    season = 2026L,
    player_name = c("Sam Lowe", "Jo Keane"),
    pos = c("OT", "S"),
    school = c("Texas-El Paso", "Miami (FL)"),
    ht = c("6-5", "5-11"),
    wt = c(305, 190),
    forty = c(5.1, 4.5),
    bench = c(25L, 15L),
    vertical = c(28, 38),
    broad_jump = c(100, 125),
    cone = NA_real_,
    shuttle = NA_real_,
    draft_year = 2026L,
    draft_round = 1L,
    draft_ovr = c(31L, 32L),
    draft_team = c("Kansas City Chiefs", "Buffalo Bills"),
    pfr_id = c("LoweSa00", "KeanJo00"),
    cfb_id = c("sam-lowe-1", "jo-keane-1")
  ))
  conference_tiers <- tibble::tibble(
    season = c(2022L, 2023L, 2024L, 2025L, 2022L, 2023L, 2024L, 2025L),
    conference = rep(c("Pac-12", "Big Ten"), each = 4L),
    tier = c(3L, 3L, 1L, 1L, 3L, 3L, 3L, 3L),
    tier_label = c(
      "Power",
      "Power",
      "FCS and below",
      "FCS and below",
      rep("Power", 4L)
    )
  )
  list(
    teams = teams,
    roster = roster,
    coaches = coaches,
    nfl_rosters = nfl_rosters,
    nfl_rosters_weekly = nfl_rosters_weekly,
    picks = picks,
    combine = combine,
    conference_tiers = conference_tiers
  )
}

#' @rdname example_roster_raw
example_games_raw <- function() {
  tibble::tibble(
    id = c(401L, 402L, 403L),
    season = c(2025L, 2025L, 2026L),
    week = c(10L, 11L, 1L),
    seasonType = "regular",
    startDate = c(
      "2025-11-08T19:30:00.000Z",
      "2025-11-15T17:00:00.000Z",
      "2026-09-05T23:00:00.000Z"
    ),
    startTimeTBD = FALSE,
    completed = TRUE,
    neutralSite = FALSE,
    conferenceGame = c(TRUE, FALSE, TRUE),
    attendance = c(102321, 21004, 100077),
    venueId = c(3958L, 3929L, 3657L),
    venue_name = c(
      "Tiger Stadium",
      "Veterans Memorial Stadium",
      "Bryant-Denny Stadium"
    ),
    homeId = c(99L, 2653L, 333L),
    homeTeam = c("LSU", "Troy", "Alabama"),
    homeClassification = "fbs",
    homeConference = c("SEC", "Sun Belt", "SEC"),
    homePoints = c(24L, 17L, 31L),
    homePregameElo = c(1712, 1468, 1790),
    homePostgameElo = c(1698, 1450, 1796),
    homePostgameWinProbability = c(0.41, 0.22, 0.71),
    awayId = c(333L, 333L, 99L),
    awayTeam = c("Alabama", "Alabama", "LSU"),
    awayClassification = "fbs",
    awayConference = "SEC",
    awayPoints = c(27L, 38L, 20L),
    awayPregameElo = c(1801, 1815, 1702),
    awayPostgameElo = c(1815, 1833, 1694),
    awayPostgameWinProbability = c(0.59, 0.78, 0.29),
    excitementIndex = c(6.1, 2.4, 4.9),
    notes = NA_character_
  )
}

#' Toy edge cases for the game, team-game and play facts
#'
#' F26 slice 4 edge cases (decision 0066), cleaned by the real cleaners and
#' kept beside the four-player world so no existing toy count moves:
#'
#' * `teams`: three programs, Harbor State (7001), Lakeview (7003) and Pine
#'   Ridge (7004). Lakeview is in the Mountain Coast now (fbs).
#' * `games`: four games. 801 (2025 regular week 1) has a game-only
#'   opponent, Prairie Tech (9901), absent from `teams`. 802 (2025 regular
#'   week 2) is Lakeview, recorded in its old conference and as fcs, against
#'   a *different* Harbor State (7002, game-only) that shares a name with
#'   7001, the Charlotte/Schreiner pattern. 803 (2025 postseason week 1) is a
#'   neutral-site bowl sharing season and week with 801, with null venue
#'   fields. 804 (2026 regular week 1) is unplayed: null points, Elo,
#'   attendance, excitement and venue.
#' * `plays`: five plays, in a source order that is not play-number order,
#'   with offenses on both sides, including the namesake Harbor State and
#'   the away team at the neutral site.
#' * `plays_unmatched_offense`: one play whose offense is neither team of
#'   its game, which the play fact must refuse.
#' * `nfl_rosters_weekly`: one player through the five NFL game types (REG,
#'   WC, DIV, CON, SB).
#'
#' @return A named list of tibbles: `teams`, `games`, `plays`,
#'   `plays_unmatched_offense`, `nfl_rosters_weekly`.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_game_edge()
#' e$games[c("id", "season", "seasonType", "week", "homeTeam", "awayTeam")]
#' }
example_game_edge <- function() {
  teams <- clean_teams(tibble::tibble(
    id = c(7001L, 7003L, 7004L),
    school = c("Harbor State", "Lakeview", "Pine Ridge"),
    mascot = c("Gulls", "Herons", "Owls"),
    abbreviation = c("HBST", "LKVW", "PINE"),
    conference = c("Coastal", "Mountain Coast", "Coastal"),
    classification = "fbs",
    color = c("#00507a", "#2f6b3a", "#6b2f2f"),
    alternateColor = "#ffffff",
    logo_light = NA_character_,
    logo_dark = NA_character_,
    venue = c("Harbor Field", "Lakeview Bowl", "Ridge Stadium"),
    city = c("Port Haven", "Lakeview", "Pine Ridge"),
    state = c("ME", "MN", "CO"),
    latitude = c(43.66, 45.10, 39.70),
    longitude = c(-70.26, -93.50, -105.00)
  ))
  games <- clean_games(tibble::tibble(
    id = c(801L, 802L, 803L, 804L),
    season = c(2025L, 2025L, 2025L, 2026L),
    week = c(1L, 2L, 1L, 1L),
    seasonType = c("regular", "regular", "postseason", "regular"),
    startDate = c(
      "2025-08-30T17:00:00.000Z",
      "2025-09-06T19:00:00.000Z",
      "2025-12-20T20:00:00.000Z",
      "2026-09-05T17:00:00.000Z"
    ),
    startTimeTBD = c(FALSE, FALSE, FALSE, TRUE),
    completed = c(TRUE, TRUE, TRUE, FALSE),
    neutralSite = c(FALSE, FALSE, TRUE, FALSE),
    conferenceGame = c(FALSE, FALSE, FALSE, TRUE),
    attendance = c(31002, 18044, 40211, NA),
    venueId = c(5001L, 5003L, NA, NA),
    venue_name = c("Harbor Field", "Lakeview Bowl", NA, NA),
    homeId = c(7001L, 7003L, 7004L, 7001L),
    homeTeam = c("Harbor State", "Lakeview", "Pine Ridge", "Harbor State"),
    homeClassification = c("fbs", "fcs", "fbs", "fbs"),
    homeConference = c("Coastal", "Old Valley", "Coastal", "Coastal"),
    homePoints = c(41L, 21L, 24L, NA),
    homePregameElo = c(1610, 1402, 1588, NA),
    homePostgameElo = c(1622, 1396, 1575, NA),
    homePostgameWinProbability = c(0.97, 0.45, 0.38, NA),
    awayId = c(9901L, 7002L, 7001L, 7003L),
    awayTeam = c("Prairie Tech", "Harbor State", "Harbor State", "Lakeview"),
    awayClassification = c("ii", "fcs", "fbs", "fbs"),
    awayConference = c(NA, "Old Valley", "Coastal", "Mountain Coast"),
    awayPoints = c(3L, 24L, 27L, NA),
    awayPregameElo = c(NA, 1380, 1622, NA),
    awayPostgameElo = c(NA, 1386, 1635, NA),
    awayPostgameWinProbability = c(0.03, 0.55, 0.62, NA),
    excitementIndex = c(1.2, 5.5, 7.8, NA),
    notes = c(NA, NA, "Toy Bowl", NA)
  ))
  # One row per play: id, game, drive, play number and offense; the rest of
  # the situation is constant and each side's names and conferences come
  # from the play's game, as CFBD records them.
  play_rows <- function(spec) {
    g <- games[match(spec$game, games$id), ]
    home_offense <- spec$offense == g$homeTeam
    tibble::tibble(
      id = spec$id,
      gameId = spec$game,
      driveId = paste0(spec$game, spec$drive),
      season = g$season,
      week = g$week,
      seasonType = g$seasonType,
      driveNumber = spec$drive,
      playNumber = spec$play,
      offense = spec$offense,
      offenseConference = ifelse(
        home_offense,
        g$homeConference,
        g$awayConference
      ),
      offenseScore = 0L,
      defense = ifelse(home_offense, g$awayTeam, g$homeTeam),
      defenseConference = ifelse(
        home_offense,
        g$awayConference,
        g$homeConference
      ),
      defenseScore = 0L,
      home = g$homeTeam,
      away = g$awayTeam,
      period = 1L,
      clock_minutes = 15L - spec$play,
      clock_seconds = 0L,
      offenseTimeouts = 3L,
      defenseTimeouts = 3L,
      yardline = 25L,
      yardsToGoal = 75L,
      down = 1L,
      distance = 10L,
      yardsGained = 4L,
      scoring = FALSE,
      playType = "Rush",
      playText = paste(spec$offense, "run for 4 yds"),
      ppa = 0.1,
      wallclock = NA_character_
    )
  }
  play_types <- clean_play_types(example_play_types_raw())
  # Source order is kept, not play-number order: 8011 precedes 8010.
  plays <- clean_plays(
    play_rows(tibble::tribble(
      ~id    , ~game , ~drive , ~play , ~offense       ,
      "8031" , 803L  , 1L     , 1L    , "Harbor State" ,
      "8032" , 803L  , 2L     , 1L    , "Pine Ridge"   ,
      "8011" , 801L  , 1L     , 2L    , "Harbor State" ,
      "8010" , 801L  , 1L     , 1L    , "Prairie Tech" ,
      "8021" , 802L  , 1L     , 1L    , "Harbor State"
    )),
    play_types
  )
  plays_unmatched_offense <- clean_plays(
    play_rows(tibble::tibble(
      id = "8019",
      game = 801L,
      drive = 2L,
      play = 1L,
      offense = "Nowhere U"
    )),
    play_types
  )
  nfl_rosters_weekly <- clean_nfl_rosters_weekly(tibble::tibble(
    season = 2025L,
    week = c(1L, 19L, 20L, 21L, 22L),
    game_type = c("REG", "WC", "DIV", "CON", "SB"),
    team = "KC",
    gsis_id = "00-0099101",
    pfr_id = "BrooAv00",
    full_name = "Avery Brooks",
    position = "RB",
    status = "ACT"
  ))
  list(
    teams = teams,
    games = games,
    plays = plays,
    plays_unmatched_offense = plays_unmatched_offense,
    nfl_rosters_weekly = nfl_rosters_weekly
  )
}

#' @rdname example_roster_raw
example_nfl_draft_picks_raw <- function() {
  tibble::tibble(
    season = 2026L,
    round = c(2L, 2L),
    pick = c(40L, 41L),
    team = c("KC", "BUF"),
    gsis_id = c("00-0099101", "00-0099777"),
    pfr_player_id = c("BrooAv00", "SmitJa00"),
    cfb_player_id = c("avery-brooks-1", "jalen-smith-9"),
    pfr_player_name = c("Avery Brooks", "Jalen Smith"),
    position = c("RB", "WR"),
    side = "O",
    college = c("Alabama", "Oregon"),
    age = 22L,
    to = 2026L,
    hof = FALSE,
    allpro = 0L,
    probowls = 0L,
    seasons_started = 0L,
    w_av = 2L,
    dr_av = 2L,
    games = c(11L, 10L),
    pass_completions = 0L,
    pass_attempts = 0L,
    pass_yards = 0L,
    pass_tds = 0L,
    pass_ints = 0L,
    rush_atts = c(96L, 2L),
    rush_yards = c(431L, 9L),
    rush_tds = c(3L, 0L),
    receptions = c(14L, 38L),
    rec_yards = c(102L, 512L),
    rec_tds = c(0L, 3L),
    def_solo_tackles = 0L,
    def_ints = 0L,
    def_sacks = 0
  ) |>
    dplyr::bind_rows(example_nfl_draft_picks_edge_raw())
}

# NFL slots for the F26 slice 1 edge cases: 150 is the split transfer's
# slot, 80 is the slot whose name guard fails (Jordan Smyth, not Joe
# Mahoney, drafted there), and 81 is the benign variant (Josh Allen, not
# Josh Hines-Allen) the relaxed guard accepts (#243).
#' @rdname example_roster_raw
example_nfl_draft_picks_edge_raw <- function() {
  tibble::tibble(
    season = 2026L,
    round = c(5L, 3L, 3L),
    pick = c(150L, 80L, 81L),
    team = c("LV", "NYJ", "TEN"),
    gsis_id = c("00-0099402", "00-0099501", "00-0099603"),
    pfr_player_id = c("ReyeOw00", "SmytJo00", "AlleJo00"),
    pfr_player_name = c("Owen Reyes", "Jordan Smyth", "Josh Allen"),
    position = c("WR", "TE", "LB"),
    side = c("O", "O", "O"),
    college = c("LSU", "Michigan", "Kentucky"),
    age = 22L,
    to = 2026L
  )
}

#' @rdname example_roster_raw
example_nfl_rosters_raw <- function() {
  tibble::tibble(
    season = 2026L,
    team = c("KC", "KC", "NO"),
    position = c("RB", "RB", "LB"),
    full_name = c("Avery Brooks", "Avery Brooks", "Cole Dupree"),
    gsis_id = c("00-0099101", "00-0099101", "00-0099201"),
    status = c("ACT", "ACT", "DEV"),
    years_exp = 0L,
    height = c(71, 71, 73),
    weight = c(215L, 215L, 232L),
    college = c("Alabama", "Alabama", "LSU"),
    jersey_number = c(24L, 24L, 48L),
    rookie_year = 2026L
  )
}

#' @rdname example_roster_raw
example_nfl_player_stats_raw <- function() {
  tibble::tibble(
    player_id = "00-0099101",
    player_display_name = "Avery Brooks",
    season = 2026L,
    week = c(1L, 2L, 3L),
    season_type = "REG",
    completions = 0L,
    attempts = 0L,
    passing_yards = 0,
    passing_tds = 0L,
    passing_interceptions = 0L,
    carries = c(8L, 11L, 14L),
    rushing_yards = c(31, 52, 66),
    rushing_tds = c(0L, 1L, 0L),
    targets = c(1L, 2L, 2L),
    receptions = c(1L, 2L, 1L),
    receiving_yards = c(6, 14, 9),
    receiving_tds = 0L,
    def_tackles_solo = 0L,
    def_sacks = 0,
    def_interceptions = 0L
  )
}

#' @rdname example_roster_raw
example_combine_raw <- function() {
  tibble::tibble(
    season = 2026L,
    player_name = c("Avery Brooks", "Cole Dupree", "Sam Ortiz"),
    pos = c("RB", "LB", "DT"),
    school = c("Alabama", "Louisiana State", "Florida St."),
    ht = c("5-11", "6-1", "6-3"),
    wt = c(214, 231, 305),
    forty = c(4.46, 4.71, 3.2),
    bench = c(19L, 22L, 31L),
    vertical = c(36.5, 33, 29),
    broad_jump = c(124, 116, 104),
    cone = c(7.01, 7.12, NA),
    shuttle = c(4.22, 4.31, NA),
    # Sam Ortiz carries a namesake's 2019 draft slot (nulled by cleaning).
    draft_year = c(2026L, NA, 2019L),
    draft_round = c(2L, NA, 6L),
    draft_ovr = c(40L, NA, 201L),
    draft_team = c("Kansas City Chiefs", NA, "Denver Broncos"),
    pfr_id = c("BrooAv00", "DuprCo00", "OrtiSa00"),
    cfb_id = c("avery-brooks-1", "cole-dupree-1", "sam-ortiz-2")
  )
}

# ---- the toy pipeline ------------------------------------------------------

example_cache <- new.env(parent = emptyenv())

# Each toy target as a function of the others, wired as in _targets.R.
example_target_defs <- list(
  roster = function() {
    membership_roster(
      example_target("fact_membership_season"),
      example_target("dimension_organization")
    )
  },
  player_stats = function() example_player_stats(),
  coaches = function() {
    membership_coaches(
      example_target("fact_membership_season"),
      example_target("dimension_organization")
    )
  },
  teams = function() example_teams(),
  recruiting = function() example_recruiting(),
  picks = function() example_picks(),
  games = function() example_games(),
  fact_game = function() build_fact_game(example_target("games")),
  fact_team_game = function() build_fact_team_game(example_target("games")),
  dimension_season = function() {
    build_dimension_season(
      college_seasons = 2022:2026,
      national_football_league_seasons = 2022:2026,
      games = example_target("fact_game"),
      nfl_rosters_weekly = example_nfl_rosters_weekly(),
      as_of = as.Date("2026-12-11")
    )
  },
  games_joined = function() {
    games_from_facts(
      example_target("fact_game"),
      example_target("fact_team_game")
    )
  },
  nfl_draft_picks = function() example_nfl_draft_picks(),
  nfl_rosters = function() {
    membership_nfl_roster(example_target("fact_membership_season"))
  },
  nfl_rosters_weekly = function() {
    membership_nfl_roster_weekly(example_target("fact_membership_week"))
  },
  nfl_player_stats = function() example_nfl_player_stats(),
  combine = function() example_combine(),
  game_player_stats = function() {
    example_game_players_raw() |>
      ingest_flatten_game_player_stats(2025L, 10L, "regular") |>
      clean_game_player_stats()
  },
  game_team_stats = function() {
    example_game_teams_raw() |>
      ingest_flatten_game_team_stats(2025L, 10L, "regular") |>
      clean_game_team_stats()
  },
  play_types = function() clean_play_types(example_play_types_raw()),
  play_stat_types = function() {
    clean_play_stat_types(example_play_stat_types_raw())
  },
  plays = function() {
    example_plays_raw() |>
      ingest_flatten_plays(2025L, 10L, "regular") |>
      clean_plays(example_target("play_types"))
  },
  fact_play = function() {
    build_fact_play(
      example_target("plays"),
      example_target("fact_game"),
      example_target("fact_team_game")
    )
  },
  play_stats = function() {
    clean_play_stats(
      unnest_clock(example_play_stats_raw()),
      example_target("play_stat_types")
    )
  },
  statistic_player_play = function() {
    build_statistic_player_play(example_target("play_stats"))
  },
  statistic_team_game = function() {
    build_statistic_team_game(example_target("game_team_stats"))
  },
  statistic_player_game = function() {
    build_statistic_player_game(
      example_target("game_player_stats"),
      example_nfl_snap_counts()
    )
  },
  statistic_player_season = function() {
    teams <- example_teams()
    place <- build_dimension_place(teams, example_roster(), example_picks())
    org <- build_dimension_organization(
      teams,
      build_conference_tiers(
        example_player_stats() |>
          dplyr::transmute(
            league = "college_football_data",
            season,
            recorded_conference = conference
          )
      ),
      place
    )
    build_statistic_player_season(
      example_player_stats(),
      example_nfl_player_stats(),
      org
    )
  },
  # The college half alone, the way the model path reads it (decision 0014).
  statistic_player_season_college = function() {
    teams <- example_teams()
    place <- build_dimension_place(teams, example_roster(), example_picks())
    org <- build_dimension_organization(
      teams,
      build_conference_tiers(
        example_player_stats() |>
          dplyr::transmute(
            league = "college_football_data",
            season,
            recorded_conference = conference
          )
      ),
      place
    )
    build_statistic_player_season_college(example_player_stats(), org)
  },
  statistic_team_season = function() {
    build_statistic_team_season(example_target("fact_membership_season"))
  },
  statistic_player_career = function() {
    build_statistic_player_career(example_nfl_draft_picks())
  },
  tiers = function() {
    build_conference_tiers(
      example_target("statistic_player_season")
    )
  },
  player_season = function() {
    build_player_season(
      example_target("statistic_player_season"),
      example_target("fact_membership_season")
    )
  },
  ps_coach = function() {
    link_coaches(
      example_target("player_season"),
      membership_coaches(
        example_target("fact_membership_season"),
        example_target("dimension_organization")
      )
    )
  },
  ps_tier = function() {
    link_tiers(example_target("ps_coach"), example_target("tiers"))
  },
  reused = function() {
    reused_ids(membership_roster(
      example_target("fact_membership_season"),
      example_target("dimension_organization")
    ))
  },
  ps_pop = function() {
    dplyr::filter(
      example_target("ps_tier"),
      !.data$playerId %in% example_target("reused")
    )
  },
  roster_enrolled = function() {
    drop_pre_enrollment(
      membership_roster(
        example_target("fact_membership_season"),
        example_target("dimension_organization")
      ),
      example_target("recruiting"),
      example_target("ps_pop"),
      example_target("reused")
    )
  },
  ps_recruit = function() {
    link_recruiting(
      example_target("player_season"),
      example_target("recruiting")
    )
  },
  picks_nfl = function() {
    link_nfl_draft(example_target("picks"), example_target("nfl_draft_picks"))
  },
  player_season_changes = function() {
    add_change_features(example_target("ps_pop"))
  },
  career = function() build_career_summary(example_target("roster_enrolled")),
  team_season = function() {
    build_team_season(
      example_target("roster_enrolled"),
      example_target("games_joined"),
      example_target("tiers"),
      example_target("player_season"),
      membership_coaches(
        example_target("fact_membership_season"),
        example_target("dimension_organization")
      )
    )
  },
  outcomes_unlinked = function() {
    build_outcomes(
      example_target("ps_pop"),
      example_target("career"),
      example_target("recruiting"),
      example_target("picks_nfl"),
      membership_nfl_roster(example_target("fact_membership_season")),
      example_target("statistic_player_season"),
      example_target("nfl_draft_picks"),
      last_complete_draft = 2026L,
      roster = example_target("roster_enrolled"),
      team_season = example_target("team_season")
    )
  },
  transfer_links = function() {
    link_transfer_ids(
      example_target("outcomes_unlinked"),
      example_target("roster_enrolled"),
      picks = example_target("picks")
    )
  },
  outcomes = function() {
    build_outcomes(
      example_target("ps_pop"),
      example_target("career"),
      example_target("recruiting"),
      example_target("picks_nfl"),
      membership_nfl_roster(example_target("fact_membership_season")),
      example_target("statistic_player_season"),
      example_target("nfl_draft_picks"),
      last_complete_draft = 2026L,
      roster = example_target("roster_enrolled"),
      team_season = example_target("team_season"),
      id_links = example_target("transfer_links")
    )
  },
  dimension_place_base = function() {
    build_dimension_place(
      example_target("teams"),
      tibble::tibble(home_city = character(), home_state = character()),
      example_target("picks")
    )
  },
  dimension_place = function() {
    build_dimension_place(
      example_target("teams"),
      example_target("roster"),
      example_target("picks")
    )
  },
  dimension_organization = function() {
    build_dimension_organization(
      example_target("teams"),
      example_target("tiers"),
      example_target("dimension_place_base"),
      fact_team_game = example_target("fact_team_game")
    )
  },
  fact_membership_season = function() {
    build_fact_membership_season(
      example_roster(),
      example_coaches(),
      example_nfl_rosters(),
      example_target("dimension_organization")
    )
  },
  fact_membership_week = function() {
    build_fact_membership_week(
      example_nfl_rosters_weekly(),
      example_target("dimension_organization")
    )
  },
  dimension_person = function() {
    build_dimension_person(
      example_target("dimension_identifier"),
      list(
        roster = membership_roster(
          example_target("fact_membership_season"),
          example_target("dimension_organization")
        ),
        picks = example_target("picks"),
        nfl_draft_picks = example_target("nfl_draft_picks")
      )
    )
  },
  dimension_identifier = function() {
    build_dimension_identifier(
      tables = list(
        roster = membership_roster(
          example_target("fact_membership_season"),
          example_target("dimension_organization")
        ),
        player_stats = example_target("player_stats"),
        statistic_player_season = example_target("statistic_player_season"),
        picks = example_target("picks"),
        nfl_draft_picks = example_target("nfl_draft_picks"),
        recruiting = example_target("recruiting"),
        coaches = membership_coaches(
          example_target("fact_membership_season"),
          example_target("dimension_organization")
        ),
        nfl_rosters = membership_nfl_roster(
          example_target("fact_membership_season")
        ),
        nfl_rosters_weekly = membership_nfl_roster_weekly(
          example_target("fact_membership_week")
        ),
        nfl_player_stats = example_target("nfl_player_stats"),
        outcomes = example_target("outcomes")
      ),
      transfer_links = example_target("transfer_links")
    )
  },
  person_season = function() {
    build_person_season(
      example_target("outcomes"),
      example_target("dimension_identifier")
    )
  },
  model_table = function() {
    build_model_table(
      example_target("player_season_changes"),
      example_target("ps_pop"),
      example_target("roster_enrolled"),
      example_target("career"),
      example_target("team_season"),
      example_target("ps_recruit")
    ) |>
      add_season_stat_features(example_target(
        "statistic_player_season_college"
      )) |>
      add_play_level_features(example_target("statistic_player_play"))
  },
  forecast_risk_set = function() {
    build_forecast_risk_set(
      example_target("model_table"),
      example_target("person_season"),
      example_target("outcomes")
    )
  },
  exit_model_scores = function() {
    build_exit_model_scores(
      example_target("model_table"),
      example_target("person_season"),
      example_target("outcomes"),
      draws = 9L
    )
  },
  exit_model_predictions = function() {
    build_exit_model_predictions(
      example_target("model_table"),
      example_target("person_season"),
      example_target("outcomes")
    )
  },
  exits = function() {
    outcomes <- example_target("outcomes")
    build_exit_cohort(
      example_target("roster_enrolled"),
      example_target("picks"),
      udfa_ids = unique(outcomes$playerId[
        outcomes$outcome_signed_undrafted_free_agent_next_draft %in% TRUE
      ]),
      reused = example_target("reused")
    )
  },
  team_draft = function() {
    build_team_draft(example_target("exits"), example_target("team_season"))
  },
  player_game = function() {
    build_player_game(
      example_target("statistic_player_game"),
      example_target("games_joined"),
      example_target("statistic_player_season"),
      example_target("fact_membership_season")
    )
  },
  player_usage = function() {
    build_player_usage(
      example_target("player_game"),
      membership_roster(
        example_target("fact_membership_season"),
        example_target("dimension_organization")
      ),
      example_target("games_joined")
    )
  }
)

# Explorer targets, wired as in _targets.R.
example_target_defs <- c(
  example_target_defs,
  list(
    nfl_players = function() example_nfl_players(),
    explorer_team_season = function() {
      build_explorer_team_season(
        example_target("games_joined"),
        example_target("tiers")
      )
    },
    explorer_teams = function() {
      build_explorer_teams(
        example_target("teams"),
        example_target("explorer_team_season")
      )
    },
    explorer_meta = function() {
      build_explorer_meta(example_target("games_joined"))
    },
    explorer_team_games = function() {
      build_explorer_team_games(
        example_target("games_joined"),
        example_target("explorer_team_season"),
        distinct_values(example_target("fact_play"), "game_identifier")
      )
    },
    explorer_text_players = function() {
      games <- example_target("games_joined")
      plays <- collect_play_cols(
        example_target("fact_play"),
        c("id", "gameId", "playText")
      )
      build_play_text_players(
        plays,
        example_target("statistic_player_play"),
        build_play_mention_directory(
          example_target("roster_enrolled"),
          games[games$id %in% plays$gameId, ]
        )
      )
    },
    athlete_names = function() {
      dplyr::inner_join(
        dplyr::filter(
          collect_cols(
            example_target("dimension_identifier"),
            c("namespace", "identifier_value", "person_key")
          ),
          .data$namespace == "college_football_data_athlete"
        ),
        collect_cols(
          example_target("dimension_person"),
          c("person_key", "full_name")
        ),
        by = "person_key"
      ) |>
        dplyr::select("identifier_value", "full_name") |>
        dplyr::distinct()
    },
    explorer_player_outcomes = function() {
      build_explorer_player_outcomes(
        career_end_status(
          example_target("career"),
          example_target("outcomes"),
          example_target("picks_nfl"),
          last_complete_draft = 2026L
        ),
        example_target("picks_nfl"),
        example_target("explorer_meta")$default_season,
        udfa_signings = explorer_udfa_signings(
          example_target("outcomes"),
          membership_nfl_roster(example_target("fact_membership_season")),
          explorer_nfl_team_cities(
            example_target("picks_nfl"),
            membership_nfl_roster(example_target("fact_membership_season"))
          )
        )
      )
    },
    explorer_player_seasons = function() {
      build_explorer_player_seasons(
        example_target("statistic_player_season"),
        example_target("tiers"),
        example_target("explorer_teams"),
        example_target("explorer_player_outcomes"),
        membership_roster(
          example_target("fact_membership_season"),
          example_target("dimension_organization")
        ),
        example_target("explorer_meta")$default_season
      )
    },
    explorer_plays = function() {
      build_explorer_plays(
        example_target("fact_play"),
        example_target("games_joined"),
        example_target("teams"),
        example_target("statistic_player_play"),
        example_target("explorer_player_seasons"),
        example_target("explorer_text_players"),
        example_target("athlete_names")
      )
    },
    explorer_combine = function() {
      build_explorer_combine(
        example_target("combine_linked"),
        example_target("explorer_player_seasons"),
        example_target("picks"),
        example_target("nfl_players")
      )
    },
    combine_linked = function() {
      link_combine(
        example_target("combine"),
        example_target("picks"),
        example_target("statistic_player_season"),
        example_target("fact_membership_season"),
        membership_roster(
          example_target("fact_membership_season"),
          example_target("dimension_organization")
        ),
        example_target("nfl_draft_picks"),
        reused = "101"
      )
    },
    explorer_draft = function() {
      build_explorer_draft(
        example_target("picks_nfl"),
        membership_nfl_roster(example_target("fact_membership_season")),
        example_target("tiers"),
        example_target("explorer_teams"),
        example_target("explorer_player_seasons")
      )
    },
    explorer_transfers = function() {
      build_explorer_transfers(
        example_target("player_season_changes"),
        example_target("explorer_teams")
      )
    },
    explorer_careers = function() {
      build_explorer_careers(
        example_target("explorer_draft"),
        example_target("explorer_transfers"),
        transfer_rate(example_target("career")),
        membership_nfl_roster(example_target("fact_membership_season"))
      )
    }
  )
)


#' A target of the toy pipeline
#'
#' Runs the toy world (see [example_roster()]) through the real pipeline
#' functions, wired as in `_targets.R`, and returns one target by its
#' `_targets.R` name: `ps_pop`, `player_season_changes`, `career`,
#'   `team_season`,
#' `outcomes`, `model_table`, `player_game`, ... Results are cached for the
#' session, so examples that share upstream targets stay fast. Outcomes are
#' built with `last_complete_draft = 2026`, so they do not move with the date.
#'
#' @param name A target name; see `names(example_target_defs)`.
#' @return The target's value, as the pipeline would build it from the toy
#'   tables.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' names(example_target_defs)
#' example_target("career")
#' example_target("outcomes")[c(
#'   "playerId",
#'   "season",
#'   "draft_year",
#'   "outcome_drafted_next_draft"
#' )]
#' }
example_target <- function(name) {
  if (!name %in% names(example_target_defs)) {
    cli::cli_abort(c(
      "No toy target {.val {name}}.",
      "i" = "Toy targets: {.val {names(example_target_defs)}}."
    ))
  }
  if (is.null(example_cache[[name]])) {
    assign(name, example_target_defs[[name]](), envir = example_cache)
  }
  example_cache[[name]]
}

#' A toy DuckDB bundle
#'
#' [build_duckdb()] on the toy tables (the wide `player_season_stats` the
#' app opens first, the long stats, membership facts, picks, the game, team-game and play facts, play
#' stats and outcomes, plus the semantic views), written once per session to a
#' temporary file. The app and
#' Data-page examples read it in place of the published `data/cfb2nfl.duckdb`.
#'
#' @return The path to the DuckDB file.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), example_duckdb(), read_only = TRUE)
#' DBI::dbListTables(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
example_duckdb <- function() {
  if (is.null(example_cache$duckdb) || !file.exists(example_cache$duckdb)) {
    path <- tempfile("cfb2nfl-toy-", fileext = ".duckdb")
    suppressMessages(build_duckdb(
      list(
        player_season_stats = build_player_season_stats(
          example_target("statistic_player_season")
        ),
        picks = example_picks(),
        recruiting = example_target("recruiting"),
        fact_game = example_target("fact_game"),
        fact_team_game = example_target("fact_team_game"),
        fact_play = example_target("fact_play"),
        dimension_season = example_target("dimension_season"),
        outcomes = example_target("outcomes"),
        dimension_place = example_target("dimension_place"),
        dimension_organization = example_target("dimension_organization"),
        dimension_identifier = example_target("dimension_identifier"),
        dimension_person = example_target("dimension_person"),
        statistic_player_play = example_target("statistic_player_play"),
        statistic_player_game = example_target("statistic_player_game"),
        statistic_team_game = example_target("statistic_team_game"),
        statistic_player_season = example_target("statistic_player_season"),
        statistic_team_season = example_target("statistic_team_season"),
        statistic_player_career = example_target("statistic_player_career"),
        fact_organization_membership = build_fact_organization_membership(
          example_target("dimension_organization"),
          example_target("tiers"),
          membership_coaches(
            example_target("fact_membership_season"),
            example_target("dimension_organization")
          ),
          example_target("statistic_player_season")
        ),
        fact_membership_season = example_target("fact_membership_season"),
        fact_membership_week = example_target("fact_membership_week"),
        combine = example_combine(),
        nfl_snap_counts = example_nfl_snap_counts()
      ),
      db_path = path,
      views = semantic_views()
    ))
    assign("duckdb", path, envir = example_cache)
  }
  example_cache$duckdb
}

#' A toy season of scrimmage plays
#'
#' About 400 simulated scrimmage plays over 20 games, from a fixed seed, with
#' the columns [game_ep_fit()] reads: enough rows for its spline fit, which
#' the four plays of the toy game cannot support. The scores are set so the
#' offense's margin to the end of the half rises the nearer the goal it snaps,
#' so the fitted curve has the shape of an expected-points curve.
#'
#' @return A tibble, one row per play.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' plays <- example_season_plays()
#' nrow(plays)
#' head(plays[c("gameId", "offense", "down", "distance", "yardsToGoal")])
#' }
example_season_plays <- function() {
  withr::with_seed(165, {
    n <- 400L
    game <- rep(seq_len(20L), each = 20L)
    idx <- rep(seq_len(20L), 20L)
    period <- as.integer(ceiling(idx / 5))
    ytg <- sample(1:99, n, replace = TRUE)
    home_off <- rep(c(TRUE, FALSE), length.out = n)
    # The model's target is the offense's margin from the play to the end of
    # its half. Scores are set so that target is a smooth expected-points
    # signal (more points nearer the goal) plus noise; each half's last play
    # carries the final margin, zero.
    signal <- (60 - ytg) / 12 + stats::rnorm(n, sd = 1)
    signal[idx %in% c(10L, 20L)] <- 0
    home_diff <- round(ifelse(home_off, -signal, signal), 1)
    lead <- ifelse(home_off, home_diff, -home_diff)
    tibble::tibble(
      gameId = 500L + game,
      driveId = paste0(500L + game, "-", ceiling(idx / 4)),
      driveNumber = as.integer(ceiling(idx / 4)),
      playNumber = as.integer((idx - 1L) %% 4L + 1L),
      period = period,
      home = "Home",
      offense = ifelse(home_off, "Home", "Away"),
      offenseScore = pmax(lead, 0),
      defenseScore = pmax(-lead, 0),
      yardsToGoal = ytg,
      down = sample(1:4, n, replace = TRUE, prob = c(0.45, 0.3, 0.2, 0.05)),
      distance = pmin(sample(1:15, n, replace = TRUE), ytg),
      playType = sample(c("Rush", "Pass Reception"), n, replace = TRUE)
    )
  })
}

#' A toy project with one figure card
#'
#' The card machinery reads a project's `R/` functions, its card registries
#' (`inst/cards`), its feature list and its cards, so its examples need a
#' project. This writes a small one to a temporary directory: one `R/` file
#' (`toy_share()`), the real tag, question and glossary registries (copied
#' from `inst/cards`) with the outcomes dict the forecast specs read, a
#' one-line feature list, a card template, a data
#' release stamp, and one card, `vignettes/card-toy-share.qmd`, that passes
#' the card style check except for its missing thumbnail.
#'
#' @return The project's root directory.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' root <- example_card_project()
#' list.files(root, recursive = TRUE)
#' }
example_card_project <- function() {
  root <- tempfile("cfb2nfl-cards-")
  for (d in c("R", "inst/cards", "product", "vignettes", "data")) {
    dir.create(file.path(root, d), recursive = TRUE)
  }
  writeLines(
    "toy_share <- function(x, n) x / n",
    file.path(root, "R", "toy.R")
  )
  for (reg in c("tags.yml", "questions.yml", "terms.yml")) {
    file.copy(app_sys("cards", reg), file.path(root, "inst", "cards", reg))
  }
  # The forecast questions' specs read their outcome columns from this dict.
  dir.create(file.path(root, "inst", "dict"), recursive = TRUE)
  file.copy(
    app_sys("dict", "outcomes.yml"),
    file.path(root, "inst", "dict", "outcomes.yml")
  )
  writeLines(
    "### F25 \u00b7 Figure cards",
    file.path(root, "product", "features.md")
  )
  writeLines("2026-11-29", file.path(root, "data", ".release-date"))
  # The toy card feeds every forecast question, so the forecast spec check
  # finds coverage in the toy world however the registry grows.
  questions <- yaml::read_yaml(app_sys("cards", "questions.yml"))
  forecast_tags <- vapply(
    Filter(\(q) !is.null(q$forecast), questions),
    \(q) paste0("Question: ", q$tag),
    ""
  )
  base_tags <- c(
    "Topic: Draft outcomes",
    "Position: All positions",
    "Population: Draft-eligible seasons",
    "Figure: Bar chart"
  )
  front <- function(id, question, tags = base_tags) {
    c(
      "---",
      paste0("title: \"", question, "\""),
      paste0("image: card-thumbs/", id, ".png"),
      paste0(
        "image-alt: \"A bar chart of the share of draft-eligible players ",
        "drafted in each position group, from the toy world.\""
      ),
      paste0("categories: [", paste0('"', tags, '"', collapse = ", "), "]"),
      "status: sketch",
      "graduated_to: null",
      "terms: [eligible-season, drafted]",
      "---"
    )
  }
  writeLines(
    c(
      front("{{id}}", "{{question}}"),
      "",
      "```{r}",
      "toy_share(1, 4)",
      "```"
    ),
    file.path(root, "vignettes", "_card-template.qmd")
  )
  writeLines(
    c(
      front(
        "toy-share",
        "What share of the toy players were drafted?",
        c(base_tags, forecast_tags)
      ),
      "",
      "```{r}",
      "#| label: setup",
      "con <- DBI::dbConnect(duckdb::duckdb(), \"data/cfb2nfl.duckdb\")",
      "release <- data_release_date()",
      "```",
      "",
      "```{r}",
      "#| label: figure",
      "share <- toy_share(1, 4)",
      "p <- ggplot2::ggplot() + ggplot2::labs(caption = card_caption(release))",
      "card_thumbnail(p, \"toy-share\", release = release)",
      "card_interactive(p)",
      "```",
      "",
      "```{r}",
      "#| output: asis",
      "cat(card_footer())",
      "```"
    ),
    file.path(root, "vignettes", "card-toy-share.qmd")
  )
  root
}
