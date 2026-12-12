# Fixture: two FBS teams (1, 2) and one FCS team (3) across two seasons, plus
# an unplayed game and a D-II game that the export must ignore.
explorer_games_fixture <- function() {
  tibble::tibble(
    id = 1:6,
    season = c(2025L, 2025L, 2025L, 2026L, 2026L, 2026L),
    startDate = c(
      "2025-09-01T19:00:00Z",
      "2025-09-08T19:00:00Z",
      "2025-09-15T19:00:00Z",
      "2026-09-05T19:00:00Z",
      "2026-09-12T19:00:00Z",
      "2026-09-19T19:00:00Z"
    ),
    completed = c(TRUE, TRUE, TRUE, TRUE, TRUE, FALSE),
    homeId = c(1L, 2L, 1L, 2L, 4L, 1L),
    awayId = c(2L, 3L, 3L, 1L, 5L, 2L),
    homeConference = c("SEC", "SEC", "SEC", "SEC", "GLIAC", "SEC"),
    awayConference = c("SEC", "SWAC", "SWAC", "SEC", "GLIAC", "SEC"),
    homeClassification = c("fbs", "fbs", "fbs", "fbs", "ii", "fbs"),
    awayClassification = c("fbs", "fcs", "fcs", "fbs", "ii", "fbs"),
    homePoints = c(30L, 41L, 20L, 17L, 10L, NA),
    awayPoints = c(27L, 3L, 20L, 24L, 7L, NA),
    homePostgameElo = c(1610, 1580, 1600, 1560, NA, NA),
    awayPostgameElo = c(1590, NA, NA, 1640, NA, NA),
    week = c(1L, 2L, 3L, 1L, 2L, 3L),
    seasonType = "regular",
    neutralSite = c(FALSE, FALSE, TRUE, FALSE, FALSE, FALSE),
    homeTeam = c(
      "Texas",
      "Alabama",
      "Texas",
      "Alabama",
      "Ferris State",
      "Texas"
    ),
    awayTeam = c(
      "Alabama",
      "Grambling",
      "Grambling",
      "Texas",
      "Grand Valley State",
      "Alabama"
    ),
    homePregameElo = c(1600, 1570, 1610, 1570, NA, NA),
    awayPregameElo = c(1600, NA, NA, 1630, NA, NA),
    homePostgameWinProbability = c(0.7, 0.99, 0.5, 0.3, NA, NA),
    awayPostgameWinProbability = c(0.3, 0.01, 0.5, 0.7, NA, NA)
  )
}

explorer_tiers_fixture <- function() {
  tibble::tibble(
    season = c(2025L, 2025L, 2026L, 2026L),
    conference = c("SEC", "SWAC", "SEC", "SWAC"),
    tier = c(3L, 1L, 3L, 1L),
    tier_label = c("Power", "FCS and below", "Power", "FCS and below")
  )
}

explorer_teams_fixture <- function() {
  tibble::tibble(
    team_id = c(1L, 2L, 3L, 4L, 99L),
    team = c("Texas", "Alabama", "Grambling", "Ferris State", "Unused"),
    mascot = c("Longhorns", "Crimson Tide", "Tigers", "Bulldogs", "X"),
    abbreviation = c("TEX", "ALA", "GRAM", "FSU", "X"),
    classification = c("fbs", "fbs", "fcs", "ii", NA),
    color = c("#bf5700", "#9e1b32", "#null", "#cc0000", "#000000"),
    alt_color = c("#ffffff", "#null", "#000000", "#000000", "#000000"),
    logo_light = c("t.png", "a.png", "g.png", "f.png", NA),
    logo_dark = c("td.png", "ad.png", "gd.png", "fd.png", NA),
    venue = c("Royal-Memorial Stadium", "Bryant-Denny Stadium", NA, NA, NA),
    city = c("Austin", "Tuscaloosa", NA, NA, NA),
    state = c("TX", "AL", NA, NA, NA),
    latitude = c(30.2837, 33.2083, NA, NA, NA),
    longitude = c(-97.7325, -87.5504, NA, NA, NA)
  )
}

explorer_shell_fixture <- function() {
  g <- explorer_games_fixture()
  ts <- build_explorer_team_season(g, explorer_tiers_fixture())
  teams <- build_explorer_teams(explorer_teams_fixture(), ts)
  meta <- build_explorer_meta(g)
  # The real default (Texas, 251) is not in this fixture; point the page's
  # fallback at a team the fixture does have.
  meta$default_team <- min(teams$team_id)
  list(games = g, team_season = ts, teams = teams, meta = meta)
}

# Game 1: Texas (home, id 1) vs Alabama (id 2), with an OT play; game 4:
# Alabama home. Scores are each play's offense/defense score.
explorer_plays_fixture <- function() {
  tibble::tibble(
    id = c("11", "12", "13", "14", "15", "41"),
    gameId = c(1L, 1L, 1L, 1L, 1L, 4L),
    season = c(2025L, 2025L, 2025L, 2025L, 2025L, 2026L),
    driveNumber = c(1L, 1L, 2L, 3L, 4L, 1L),
    playNumber = c(1L, 2L, 1L, 1L, 1L, 1L),
    period = c(1L, 1L, 2L, 4L, 5L, 1L),
    clock_minutes = c(15L, 10L, 7L, 0L, 15L, 14L),
    clock_seconds = c(0L, 30L, 30L, 5L, 0L, 0L),
    offense = c("Texas", "Texas", "Alabama", "Texas", "Alabama", "Alabama"),
    defense = c("Alabama", "Alabama", "Texas", "Alabama", "Texas", "Texas"),
    offenseScore = c(0L, 7L, 0L, 27L, 24L, 0L),
    defenseScore = c(0L, 0L, 7L, 24L, 27L, 0L),
    down = c(1L, 2L, 1L, 3L, 1L, 1L),
    distance = c(10L, 5L, 10L, 2L, 10L, 10L),
    yardsToGoal = c(75L, 40L, 80L, 30L, 25L, 75L),
    playType = c(
      "Rush",
      "Passing Touchdown",
      "Pass Interception Return",
      "Field Goal Good",
      "Rush",
      "Rush"
    ),
    playText = c("a", "b", "c", "d", "e", "f"),
    ppa = c(0.5, 2.0, -1.5, NA, 0.25, 0.1),
    scoring = c(FALSE, TRUE, FALSE, TRUE, FALSE, FALSE)
  )
}

explorer_play_stats_fixture <- function() {
  tibble::tibble(
    play_identifier = c("12", "12"),
    identifier_value = c("p1", "p2"),
    statistic = c("Completion", "Reception")
  )
}

explorer_athlete_names_fixture <- function() {
  tibble::tibble(
    identifier_value = c("p1", "p2"),
    full_name = c("Passer One", "Receiver Two")
  )
}

# Long player stats: two QBs (one below the rate-stat volume), a receiver,
# a player with no recorded position in 2026, an offensive lineman, and a
# D-II player (no team id).
explorer_player_stats_fixture <- function() {
  row <- function(id, name, season, team, conf, pos, category, stats) {
    tibble::tibble(
      season = season,
      playerId = id,
      player = name,
      position = pos,
      team = team,
      conference = conf,
      category = category,
      statType = names(stats),
      stat = as.character(unname(stats))
    )
  }
  dplyr::bind_rows(
    row(
      "q1",
      "Starter",
      2025L,
      "Texas",
      "SEC",
      "QB",
      "passing",
      c(YDS = 3000, TD = 25, INT = 5, ATT = 400, YPA = 7.5, PCT = 0.65)
    ),
    row(
      "q2",
      "Backup",
      2025L,
      "Alabama",
      "SEC",
      "QB",
      "passing",
      c(YDS = 300, TD = 2, INT = 0, ATT = 40, YPA = 7.5, PCT = 0.6)
    ),
    row(
      "q3",
      "Other",
      2025L,
      "Alabama",
      "SEC",
      "QB",
      "passing",
      c(YDS = 2000, TD = 15, INT = 10, ATT = 300, YPA = 6.7, PCT = 0.6)
    ),
    row(
      "q1",
      "Starter",
      2026L,
      "Texas",
      "SEC",
      "QB",
      "passing",
      c(YDS = 1000, TD = 8, INT = 2, ATT = 150, YPA = 6.7, PCT = 0.6)
    ),
    row(
      "w1",
      "Wideout",
      2025L,
      "Texas",
      "SEC",
      "WR",
      "receiving",
      c(YDS = 900, REC = 60, TD = 7, YPR = 15)
    ),
    row(
      "w1",
      "Wideout",
      2026L,
      "Texas",
      "SEC",
      "?",
      "receiving",
      c(YDS = 400, REC = 30, TD = 3, YPR = 13.3)
    ),
    row("o1", "Lineman", 2025L, "Texas", "SEC", "OT", "fumbles", c(REC = 1)),
    row(
      "d2",
      "Small School",
      2025L,
      "Ferris State",
      "GLIAC",
      "WR",
      "receiving",
      c(YDS = 1200, REC = 70, TD = 12, YPR = 17.1)
    )
  )
}

# The same rows in the published statistic shape (decision 0067): snake-cased
# stat names, source ids, no player/position columns.
explorer_statistic_season_fixture <- function() {
  explorer_player_stats_fixture() |>
    dplyr::transmute(
      league = "college_football_data",
      season,
      identifier_namespace = "college_football_data_athlete",
      identifier_value = as.character(.data$playerId),
      organization_key = NA_character_,
      recorded_team_name = .data$team,
      recorded_conference = .data$conference,
      statistic_category = .data$category,
      statistic = statistic_name(.data$statType),
      statistic_value = as.numeric(.data$stat)
    )
}

explorer_player_outcomes_fixture <- function() {
  tibble::tibble(
    playerId = c("q1", "q2", "q3", "w1", "o1", "o2", "o3"),
    outcome = c(
      "active",
      "undrafted_free_agent",
      "round_1",
      "active",
      "none",
      "round_1",
      "undrafted_free_agent"
    ),
    outcome_label = c(
      "Still playing",
      "Signed UDFA",
      "Drafted R1 #3 (Chicago)",
      "Still playing",
      "No NFL",
      "Drafted R1 #9 (Seattle)",
      "Signed UDFA"
    )
  )
}

explorer_roster_fixture <- function() {
  # q3 was on the roster in 2024 without a stat line; o2 and o3 are
  # offensive linemen who reached the NFL, o1 one who did not.
  tibble::tibble(
    playerId = c("q1", "q2", "q3", "q3", "w1", "d2", "o1", "o2", "o2", "o3"),
    season = c(
      2025L,
      2025L,
      2024L,
      2025L,
      2026L,
      2025L,
      2025L,
      2024L,
      2025L,
      2025L
    ),
    team = c(
      "Texas",
      "Texas",
      "Alabama",
      "Texas",
      "Texas",
      "Ferris State",
      "Texas",
      "Alabama",
      "Alabama",
      "Texas"
    ),
    first_name = c(
      "Quinn",
      "Quentin",
      "Quade",
      "Quade",
      "Wes",
      "Dan",
      "Otis",
      "Omar",
      "Omar",
      "Ollie"
    ),
    last_name = c(
      "Starter",
      "Backup",
      "Other",
      "Other",
      "Wideout",
      "School",
      "Lineman",
      "Tackle",
      "Tackle",
      "Guard"
    ),
    position = c("QB", "QB", "QB", "QB", "WR", "WR", "OT", "OT", "OT", "G"),
    jersey = c(7L, 10L, 3L, 3L, 1L, NA, 70L, 75L, 75L, 66L),
    weight = c(220L, 210L, 215L, 215L, 190L, 185L, 300L, 315L, 315L, 305L),
    height = c(75L, 74L, 76L, 76L, 72L, 71L, 77L, 78L, 78L, 76L)
  )
}

explorer_player_seasons_fixture <- function() {
  ts <- build_explorer_team_season(
    explorer_games_fixture(),
    explorer_tiers_fixture()
  )
  build_explorer_player_seasons(
    explorer_statistic_season_fixture(),
    tibble::tibble(
      season = c(2025L, 2026L, 2025L),
      conference = c("SEC", "SEC", "GLIAC"),
      tier = c(3L, 3L, 1L),
      tier_label = c("Power", "Power", "FCS and below")
    ),
    build_explorer_teams(explorer_teams_fixture(), ts),
    explorer_player_outcomes_fixture(),
    explorer_roster_fixture(),
    current_season = 2026L
  )
}
