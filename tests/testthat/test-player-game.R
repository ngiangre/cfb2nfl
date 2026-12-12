games_fixture <- function() {
  tibble::tibble(
    id = c(1L, 2L, 3L),
    season = 2024L,
    week = c(1L, 2L, 3L),
    seasonType = "regular",
    homeTeam = c("Alpha", "Gamma", "Alpha"),
    awayTeam = c("Beta", "Alpha", "Delta"),
    homeClassification = c("fbs", "fbs", "fbs"),
    awayClassification = c("fbs", "fbs", "fcs"),
    homeConference = c("SEC", "Big Ten", "SEC"),
    awayConference = c("SEC", "SEC", NA_character_),
    homePoints = c(30L, 10L, 20L),
    awayPoints = c(20L, 7L, 3L),
    homePregameElo = c(1500, 1600, 1500),
    awayPregameElo = c(1400, 1450, NA),
    neutralSite = c(FALSE, TRUE, FALSE),
    completed = TRUE
  )
}

# One row per stat line. p1 has passing + rushing lines in game 1 (must
# collapse to one row); p3 has only a kicking line (must still get a row).
game_player_stats_fixture <- function() {
  tibble::tribble(
    ~gameId , ~team   , ~homeAway , ~category   , ~statType , ~playerId , ~stat   ,
    1L      , "Alpha" , "home"    , "passing"   , "C/ATT"   , "p1"      , "20/30" ,
    1L      , "Alpha" , "home"    , "passing"   , "YDS"     , "p1"      , "250"   ,
    1L      , "Alpha" , "home"    , "passing"   , "TD"      , "p1"      , "2"     ,
    1L      , "Alpha" , "home"    , "passing"   , "INT"     , "p1"      , "1"     ,
    1L      , "Alpha" , "home"    , "rushing"   , "CAR"     , "p1"      , "4"     ,
    1L      , "Alpha" , "home"    , "rushing"   , "YDS"     , "p1"      , "10"    ,
    1L      , "Alpha" , "home"    , "receiving" , "REC"     , "p2"      , "5"     ,
    1L      , "Alpha" , "home"    , "receiving" , "YDS"     , "p2"      , "80"    ,
    1L      , "Alpha" , "home"    , "receiving" , "TD"      , "p2"      , "1"     ,
    1L      , "Alpha" , "home"    , "kicking"   , "FG"      , "p3"      , "2"     ,
    1L      , "Beta"  , "away"    , "defensive" , "TOT"     , "p4"      , "6"     ,
    1L      , "Beta"  , "away"    , "defensive" , "SOLO"    , "p4"      , "3"     ,
    1L      , "Beta"  , "away"    , "defensive" , "SACKS"   , "p4"      , "1.5"   ,
    1L      , "Beta"  , "away"    , "defensive" , "TFL"     , "p4"      , "2"     ,
    2L      , "Alpha" , "away"    , "passing"   , "C/ATT"   , "p1"      , "15/20" ,
    2L      , "Alpha" , "away"    , "passing"   , "YDS"     , "p1"      , "180"   ,
    3L      , "Alpha" , "home"    , "receiving" , "REC"     , "p2"      , "3"     ,
    3L      , "Alpha" , "home"    , "receiving" , "YDS"     , "p2"      , "40"    ,
    3L      , "Delta" , "away"    , "receiving" , "REC"     , "p5"      , "2"
  ) |>
    dplyr::mutate(
      gameId = as.integer(.data$gameId),
      season = 2024L,
      week = as.integer(match(.data$gameId, c(1L, 2L, 3L))),
      seasonType = "regular",
      conference = NA_character_,
      points = 0L,
      player = .data$playerId
    )
}

# The long statistic table the legacy fixture melts into, built by the real
# builder (no NFL snap rows).
statistic_game_fixture <- function(stats = game_player_stats_fixture()) {
  snaps <- tibble::tibble(
    game_id = character(),
    pfr_player_id = character(),
    season = integer(),
    offense_snaps = double(),
    defense_snaps = double(),
    st_snaps = double()
  )
  build_statistic_player_game(stats, snaps)
}

# Where each player played that season: the stat table names Alpha's and
# Beta's players, the roster names p5 (Delta) and nobody else.
statistic_season_fixture <- function() {
  tibble::tibble(
    league = "college_football_data",
    season = 2024L,
    identifier_namespace = "college_football_data_athlete",
    identifier_value = c("p1", "p2", "p3", "p4"),
    organization_key = NA_character_,
    recorded_team_name = c("Alpha", "Alpha", "Alpha", "Beta"),
    recorded_conference = NA_character_,
    statistic_category = "rushing",
    statistic = "car",
    statistic_value = 1
  )
}

membership_fixture <- function() {
  tibble::tibble(
    role = "college_player",
    identifier_value = "p5",
    season = 2024L,
    organization_key = NA_character_,
    team_name = "Delta"
  )
}

build_pg <- function(
  stats = statistic_game_fixture(),
  games = games_fixture()
) {
  build_player_game(
    stats,
    games,
    statistic_season_fixture(),
    membership_fixture()
  )
}

test_that("build_player_game has one row per (playerId, gameId) with a stat line", {
  pg <- build_pg()

  expect_equal(nrow(pg), 7L)
  expect_false(anyDuplicated(pg[c("playerId", "gameId")]) > 0L)
  # The kicker-only line still gets a row, with usage columns NA.
  k <- pg[pg$playerId == "p3", ]
  expect_equal(nrow(k), 1L)
  expect_true(is.na(k$pass_att) && is.na(k$tackles))
})

test_that("a player's multiple categories in one game collapse to one row", {
  pg <- build_pg()
  row <- pg[pg$playerId == "p1" & pg$gameId == 1L, ]

  expect_equal(nrow(row), 1L)
  expect_equal(c(row$pass_cmp, row$pass_att), c(20, 30))
  expect_equal(c(row$pass_yds, row$pass_td, row$pass_int), c(250, 2, 1))
  expect_equal(c(row$rush_car, row$rush_yds), c(4, 10))
  # Categories the player has no line in stay NA, not 0.
  expect_true(is.na(row$rec))
})

test_that("sides, opponents and points come from games", {
  pg <- build_pg()
  beta <- pg[pg$playerId == "p4", ]

  expect_equal(beta$team, "Beta")
  expect_equal(beta$opponent, "Alpha")
  expect_equal(beta$home_away, "away")
  expect_equal(beta$team_points, 20L)
  expect_equal(beta$opponent_points, 30L)
  expect_equal(beta$team_conference, "SEC")
  expect_equal(beta$team_pregame_elo, 1400)
  expect_equal(beta$opponent_pregame_elo, 1500)
})

test_that("neutral sites are flagged and keep the listed sides", {
  pg <- build_pg()
  neutral <- pg[pg$playerId == "p1" & pg$gameId == 2L, ]

  expect_true(neutral$neutral_site)
  expect_equal(neutral$team, "Alpha")
  expect_equal(neutral$opponent, "Gamma")
  # Alpha is the away side here (Gamma is listed home): its own Elo is 1450.
  expect_equal(neutral$team_pregame_elo, 1450)
  expect_equal(neutral$opponent_pregame_elo, 1600)
  expect_equal(c(neutral$pass_cmp, neutral$pass_att), c(15, 20))
})

test_that("FCS opponents with no Elo stay NA, not dropped", {
  pg <- build_pg()
  fcs <- pg[pg$playerId == "p2" & pg$gameId == 3L, ]
  delta <- pg[pg$playerId == "p5", ]

  expect_equal(nrow(fcs), 1L)
  expect_true(is.na(fcs$opponent_pregame_elo))
  expect_equal(fcs$team_pregame_elo, 1500)
  expect_true(is.na(delta$team_pregame_elo))
  expect_equal(delta$opponent_pregame_elo, 1500)
})

test_that("team_games counts each team's completed games in the season", {
  pg <- build_pg()

  # Alpha plays games 1, 2 and 3; Beta plays only game 1.
  expect_true(all(pg$team_games[pg$team == "Alpha"] == 3L))
  expect_true(all(pg$team_games[pg$team == "Beta"] == 1L))
  expect_equal(pg$team_games[pg$playerId == "p5"], 1L)
})

test_that("passing C/ATT splits into completions and attempts", {
  pg <- build_pg()
  g2 <- pg[pg$playerId == "p1" & pg$gameId == 2L, ]
  expect_equal(c(g2$pass_cmp, g2$pass_att), c(15, 20))
})

test_that("a stat category absent from the input still gets its column", {
  stats <- game_player_stats_fixture() |>
    dplyr::filter(.data$category != "defensive")
  pg <- build_pg(statistic_game_fixture(stats))

  expect_true(all(c("tackles", "sacks", "tfl") %in% names(pg)))
  expect_true(all(is.na(pg$tackles)))
})

test_that("contract_player_game passes on a clean build", {
  stats <- statistic_game_fixture()
  pg <- build_pg()
  agent <- contract_player_game(
    pg,
    stats,
    games_fixture(),
    stop_on_fail = FALSE
  )
  expect_true(pointblank::all_passed(agent))
})

test_that("contract_player_game fails on a dropped row (silent row loss)", {
  stats <- statistic_game_fixture()
  pg <- build_pg()
  agent <- contract_player_game(
    pg[-1, ],
    stats,
    games_fixture(),
    stop_on_fail = FALSE
  )
  expect_false(pointblank::all_passed(agent))
})

test_that("contract_player_game fails on a duplicated key", {
  stats <- statistic_game_fixture()
  pg <- build_pg()
  agent <- contract_player_game(
    rbind(pg, pg[1, ]),
    stats,
    games_fixture(),
    stop_on_fail = FALSE
  )
  expect_false(pointblank::all_passed(agent))
})

test_that("contract_player_game fails on a gameId missing from games", {
  stats <- statistic_game_fixture()
  pg <- build_pg()
  agent <- contract_player_game(
    pg,
    stats,
    games_fixture()[-1, ],
    stop_on_fail = FALSE
  )
  expect_false(pointblank::all_passed(agent))
})

test_that("contract_player_game aborts by default when it fails", {
  stats <- statistic_game_fixture()
  pg <- build_pg()
  expect_error(
    contract_player_game(pg[-1, ], stats, games_fixture()),
    "data contract failed"
  )
})

test_that("build_player_game and its contract take a lazy game_player_stats", {
  skip_if_not_installed("arrow")
  stats <- statistic_game_fixture()
  lazy <- as_lazy(stats)
  pg <- build_pg()
  expect_identical(build_pg(as_lazy(statistic_game_fixture())), pg)
  expect_true(pointblank::all_passed(
    contract_player_game(pg, lazy, games_fixture(), stop_on_fail = FALSE)
  ))
  expect_false(pointblank::all_passed(
    contract_player_game(pg[-1, ], lazy, games_fixture(), stop_on_fail = FALSE)
  ))
})

test_that("a player-game matching neither side keeps its row with NA team", {
  stats <- statistic_game_fixture()
  stray <- stats[stats$identifier_value == "p5", ]
  stray$identifier_value <- "p9"
  pg <- build_pg(dplyr::bind_rows(stats, stray))
  row <- pg[pg$playerId == "p9", ]
  expect_equal(nrow(row), 1L)
  expect_true(is.na(row$team) && is.na(row$home_away))
  expect_equal(nrow(pg), 8L)
})

test_that("teams resolve on the CFBD team id when the games carry one", {
  games <- games_fixture() |>
    dplyr::mutate(
      homeId = c(1L, 3L, 1L),
      awayId = c(2L, 1L, 4L)
    )
  season <- statistic_season_fixture()
  season$recorded_team_name <- "Renamed"
  season$organization_key <- c(
    "college_program|1",
    "college_program|1",
    "college_program|1",
    "college_program|2"
  )
  pg <- build_player_game(
    statistic_game_fixture(),
    games,
    season,
    membership_fixture()
  )
  expect_equal(pg$team[pg$playerId == "p4"], "Beta")
  expect_equal(pg$home_away[pg$playerId == "p1" & pg$gameId == 2L], "away")
})

# Two teams' 2020 seasons. Alpha plays a bowl (game 9) with six defenders on
# the box score; Beta plays one with only two, so Beta's bowl is not covered.
postseason_fixture <- function() {
  line <- function(playerId, gameId, team, seasonType, tackles = NA, rec = NA) {
    tibble::tibble(
      playerId = playerId,
      gameId = gameId,
      season = 2020L,
      seasonType = seasonType,
      team = team,
      team_conference = if (team == "Alpha") "SEC" else "MAC",
      pass_att = NA_real_,
      rush_car = NA_real_,
      rec = as.numeric(rec),
      tackles = as.numeric(tackles)
    )
  }
  dplyr::bind_rows(
    # a1 (drafted) and a2 (not) play the regular season; only a2 plays the bowl.
    line("a1", 1L, "Alpha", "regular", rec = 5),
    line("a2", 1L, "Alpha", "regular", tackles = 3),
    line("a2", 9L, "Alpha", "postseason", tackles = 2),
    purrr::map(paste0("d", 1:5), \(id) line(id, 9L, "Alpha", "postseason", 1)),
    # b1 has a line in Beta's thin bowl, which does not count.
    line("b1", 2L, "Beta", "regular", rec = 2),
    line("b1", 8L, "Beta", "postseason", rec = 1),
    line("b2", 8L, "Beta", "postseason", tackles = 4),
    line("b3", 8L, "Beta", "postseason", tackles = 4)
  )
}

postseason_outcomes_fixture <- function() {
  tibble::tibble(
    playerId = c("a1", "a2", "b1", "x1"),
    season = 2020L,
    last_season = 2020L,
    draft_eligible = TRUE,
    outcome_observed_next_draft = 1L,
    outcome_drafted_next_draft = c(TRUE, FALSE, FALSE, TRUE),
    outcome_national_football_league_entry_next_draft = c(
      TRUE,
      TRUE,
      FALSE,
      TRUE
    )
  )
}

test_that("build_postseason_lines reads final seasons of teams with a covered bowl", {
  out <- build_postseason_lines(
    postseason_fixture(),
    postseason_outcomes_fixture()
  )
  expect_setequal(out$playerId, c("a1", "a2"))
  expect_equal(out$post_line[order(out$playerId)], c(FALSE, TRUE))
  expect_equal(out$drafted[order(out$playerId)], c(TRUE, FALSE))
  expect_equal(out$nfl_entry[order(out$playerId)], c(TRUE, TRUE))
  expect_equal(unique(out$conference), "SEC")
  # Beta's bowl counts once its thin defensive box score is accepted.
  loose <- build_postseason_lines(
    postseason_fixture(),
    postseason_outcomes_fixture(),
    min_defenders = 2L
  )
  expect_true(loose$post_line[loose$playerId == "b1"])
})

test_that("build_postseason_lines keeps only draft-eligible, observed final seasons", {
  oc <- postseason_outcomes_fixture()
  oc$last_season[oc$playerId == "a1"] <- 2021L
  oc$draft_eligible[oc$playerId == "a2"] <- FALSE
  out <- build_postseason_lines(postseason_fixture(), oc)
  expect_equal(nrow(out), 0L)
  oc <- postseason_outcomes_fixture()
  oc$outcome_observed_next_draft[oc$playerId == "a1"] <- 0L
  expect_equal(
    build_postseason_lines(postseason_fixture(), oc)$playerId,
    "a2"
  )
})

test_that("build_postseason_lines reads only offensive lines before defense_from", {
  # Before the defensive box score, a2's tackles-only season is not a line
  # the bowl could repeat, and the bowl needs no defenders to count.
  out <- build_postseason_lines(
    postseason_fixture(),
    postseason_outcomes_fixture(),
    defense_from = 2021L
  )
  expect_setequal(out$playerId, c("a1", "b1"))
  expect_true(out$post_line[out$playerId == "b1"])
})

test_that("build_postseason_lines counts a player once, at his main team", {
  pg <- dplyr::bind_rows(
    postseason_fixture(),
    dplyr::mutate(
      dplyr::filter(postseason_fixture(), playerId == "a1"),
      team = "Gamma",
      gameId = 5L,
      team_conference = "ACC"
    ),
    dplyr::mutate(
      dplyr::filter(postseason_fixture(), playerId == "a1"),
      gameId = 6L
    )
  )
  out <- build_postseason_lines(pg, postseason_outcomes_fixture())
  expect_equal(sum(out$playerId == "a1"), 1L)
  expect_equal(out$team[out$playerId == "a1"], "Alpha")
  expect_equal(out$regular_games[out$playerId == "a1"], 2L)
})

test_that("covered_postseason_games needs enough defenders from defense_from", {
  out <- covered_postseason_games(postseason_fixture())
  expect_equal(nrow(out), 2L)
  expect_equal(out$defenders[out$team == "Alpha"], 6L)
  expect_equal(out$covered[order(out$team)], c(TRUE, FALSE))
  early <- covered_postseason_games(postseason_fixture(), defense_from = 2021L)
  expect_true(all(early$covered))
})

# A four-team playoff in 2020: semifinals A-B and C-D, final A-C; E and F
# meet in an ordinary bowl, and two FCS teams play later than everyone.
title_games_fixture <- function() {
  tibble::tibble(
    season = 2020L,
    seasonType = "postseason",
    startDate = c(
      "2021-01-01T20:00:00.000Z",
      "2021-01-01T23:00:00.000Z",
      "2020-12-30T18:00:00.000Z",
      "2021-01-11T01:00:00.000Z",
      "2021-01-20T18:00:00.000Z"
    ),
    homeTeam = c("A", "C", "E", "A", "G"),
    awayTeam = c("B", "D", "F", "C", "H"),
    homeClassification = c(rep("fbs", 4), "fcs"),
    awayClassification = c(rep("fbs", 4), "fcs")
  )
}

test_that("playoff_teams walks back from the title game through the bracket", {
  out <- playoff_teams(title_games_fixture())
  expect_setequal(out$team, c("A", "B", "C", "D"))
  expect_equal(unique(out$season), 2020L)
  # A title game alone (the BCS era) gives its two teams.
  bcs <- playoff_teams(title_games_fixture()[c(3, 4), ])
  expect_setequal(bcs$team, c("A", "C"))
})

test_that("build_postseason_lines marks players whose team made the playoff", {
  games <- tibble::tibble(
    season = 2020L,
    seasonType = "postseason",
    startDate = c("2020-12-30T18:00:00.000Z", "2021-01-11T01:00:00.000Z"),
    homeTeam = c("Beta", "Alpha"),
    awayTeam = c("Delta", "Gamma"),
    homeClassification = "fbs",
    awayClassification = "fbs"
  )
  out <- build_postseason_lines(
    postseason_fixture(),
    postseason_outcomes_fixture(),
    games = games
  )
  expect_true(all(out$playoff))
  expect_true(all(is.na(
    build_postseason_lines(
      postseason_fixture(),
      postseason_outcomes_fixture()
    )$playoff
  )))
})
