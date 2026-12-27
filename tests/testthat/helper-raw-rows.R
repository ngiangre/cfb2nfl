# Small raw-row builders for tests that need hand-made edge cases the real
# fixtures lack (F30). Keep each tiny; put the edge inline in the test.

# ---- game side ---------------------------------------------------------------

# Four cleaned `games` rows: a neutral-site bowl with null venue, two programs
# sharing the name "Harbor State" (ids 7001/7002), a game-only team (9901), a
# recorded conference that differs from today's, and an unplayed game.
raw_games <- function() {
  clean_games(tibble::tibble(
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
}

# Cleaned `plays` rows for `games` from a spec of (id, game, offense) in
# source order; side names and conferences come from the play's game.
raw_plays <- function(games, spec) {
  g <- games[match(spec$game, games$id), ]
  home <- spec$offense == g$homeTeam
  clean_plays(
    tibble::tibble(
      id = spec$id,
      gameId = spec$game,
      driveId = paste0(spec$game, 1L),
      season = g$season,
      week = g$week,
      seasonType = g$seasonType,
      driveNumber = 1L,
      playNumber = seq_along(spec$id),
      offense = spec$offense,
      offenseConference = ifelse(home, g$homeConference, g$awayConference),
      defense = ifelse(home, g$awayTeam, g$homeTeam),
      defenseConference = ifelse(home, g$awayConference, g$homeConference),
      home = g$homeTeam,
      away = g$awayTeam,
      period = 1L,
      down = 1L,
      playType = "Rush",
      ppa = 0.1
    ),
    tibble::tibble(id = 1L, text = "Rush")
  )
}

# The slice 4 edge world: four games and five plays in source order (8011
# precedes 8010) plus a play whose offense matches neither team.
raw_game_edge <- function() {
  games <- raw_games()
  spec <- tibble::tribble(
    ~id    , ~game , ~offense       ,
    "8031" , 803L  , "Harbor State" ,
    "8032" , 803L  , "Pine Ridge"   ,
    "8011" , 801L  , "Harbor State" ,
    "8010" , 801L  , "Prairie Tech" ,
    "8021" , 802L  , "Harbor State"
  )
  list(
    games = games,
    plays = raw_plays(games, spec),
    plays_unmatched_offense = raw_plays(
      games,
      tibble::tibble(id = "8019", game = 801L, offense = "Nowhere U")
    )
  )
}

# ---- fixtures ----------------------------------------------------------------

# Skip a test unless the (gitignored, locally built) CFBD fixtures it reads exist.
skip_cfbd_fixtures <- function(...) {
  skip_if_not(
    all(c(...) %in% fixture_names()),
    "CFBD fixtures not built"
  )
}

# ---- membership side ---------------------------------------------------------

# Cleaned `teams` rows; mascot, colours and logos are filler.
raw_teams <- function(id, school, conference, venue, city, state, lat, lon) {
  clean_teams(tibble::tibble(
    id = id,
    school = school,
    mascot = "Mascots",
    abbreviation = toupper(substr(school, 1, 4)),
    conference = conference,
    classification = "fbs",
    color = "#154733",
    alternateColor = "#fee123",
    logo_light = NA_character_,
    logo_dark = NA_character_,
    venue = venue,
    city = city,
    state = state,
    latitude = lat,
    longitude = lon
  ))
}

# One player through the five NFL game types (REG, WC, DIV, CON, SB).
raw_game_weekly <- function() {
  raw_weekly(2025L, c(1L, 19:22), c("REG", "WC", "DIV", "CON", "SB"), "KC")
}

raw_weekly <- function(season, week, game_type, team) {
  clean_nfl_rosters_weekly(tibble::tibble(
    season = season,
    week = week,
    game_type = game_type,
    team = team,
    gsis_id = "00-0088001",
    pfr_id = "KempRa00",
    full_name = "Ray Kemp",
    position = "WR",
    status = "ACT"
  ))
}

# The game edge world's programs; ids match `raw_games()`.
raw_game_teams <- function() {
  raw_teams(
    c(7001L, 7003L, 7004L),
    c("Harbor State", "Lakeview", "Pine Ridge"),
    c("Coastal", "Mountain Coast", "Coastal"),
    c("Harbor Field", "Lakeview Bowl", "Ridge Stadium"),
    c("Port Haven", "Lakeview", "Pine Ridge"),
    c("ME", "MN", "CO"),
    c(43.66, 45.10, 39.70),
    c(-70.26, -93.50, -105.00)
  )
}

# Edge cases for organizations, places and memberships, cleaned by the real
# cleaners: a school nflverse spells differently (Texas-El Paso / UTEP), a club
# that relocates (OAK 2019, LV 2020, one gsis id), NFL college strings that are
# multi-school or outside the FBS, one city name in two states (one town with
# two coordinate pairs, one with none) and Oregon moving Pac-12 to Big Ten.
raw_membership_edge <- function() {
  school <- c("Oregon", "UTEP", "Miami")
  city <- c("Springfield", "Springfield", "Eugene")
  state <- c("IL", "MO", "OR")
  teams <- raw_teams(
    c(2483L, 2638L, 2390L),
    school,
    c("Big Ten", "Conference USA", "ACC"),
    c("Autzen Stadium", "Sun Bowl", "Hard Rock Stadium"),
    c("Eugene", "El Paso", "Miami Gardens"),
    c("OR", "TX", "FL"),
    c(44.058, 31.775, 25.958),
    c(-123.068, -106.508, -80.239)
  )
  roster <- clean_roster(tibble::tibble(
    id = 701:703,
    firstName = c("Ty", "Sam", "Jo"),
    lastName = c("Marsh", "Lowe", "Keane"),
    team = school,
    position = c("QB", "OL", "DB"),
    height = 72L,
    weight = 200L,
    jersey = 1:3,
    class_year = 2L,
    homeCity = city,
    homeState = state,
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
    team = "LV",
    position = "WR",
    full_name = c("Ray Kemp", "Lee Voss", "Al Brandt"),
    gsis_id = c("00-0088001", "00-0088002", "00-0088003"),
    status = "ACT",
    years_exp = 5L,
    height = 73,
    weight = 200L,
    college = c("Oregon; UTEP", "Prairie College", "Miami"),
    jersey_number = 11:13,
    rookie_year = 2021L
  ))
  # Springfield, IL appears with two coordinate pairs; Eugene has none.
  picks <- tibble::tibble(
    collegeAthleteId = 701:704,
    collegeTeam = school[c(1:3, 1)],
    collegeConference = teams$conference[c(1:3, 1)],
    year = 2026L,
    overall = 30:33,
    round = 1L,
    pick = 30:33,
    name = "Player",
    position = "Running Back",
    hometownInfo_city = city[c(1:3, 1)],
    hometownInfo_state = state[c(1:3, 1)],
    hometownInfo_country = "USA",
    hometownInfo_latitude = c(39.80, 37.21, NA, 39.95),
    hometownInfo_longitude = c(-89.64, -93.29, NA, -89.50)
  ) |>
    dplyr::mutate(
      playerId = as.character(.data$collegeAthleteId),
      drafted = TRUE
    )
  list(
    teams = teams,
    roster = roster,
    coaches = coaches,
    nfl_rosters = nfl_rosters,
    nfl_rosters_weekly = raw_weekly(2019:2020, 1L, "REG", c("OAK", "LV")),
    picks = picks,
    conference_tiers = tibble::tibble(
      season = rep(2022:2025, 2),
      conference = rep(c("Pac-12", "Big Ten"), each = 4L),
      tier = c(3L, 3L, 1L, 1L, rep(3L, 4L)),
      tier_label = c(
        "Power",
        "Power",
        rep("FCS and below", 2L),
        rep("Power", 4L)
      )
    )
  )
}
