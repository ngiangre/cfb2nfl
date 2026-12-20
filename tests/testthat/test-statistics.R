# The six statistic tables (F26 slice 5, decision 0067): builders, the
# compound-string splits, and the lazy-input parity of the two lazy tables.

test_that("build_statistic_player_play keeps one row per athlete-play-stat", {
  skip_cfbd_fixtures("play_stats")
  play_stats <- load_fixture("play_stats")
  built <- build_statistic_player_play(play_stats)
  expect_setequal(
    names(built),
    statistic_player_play_columns
  )
  expect_equal(nrow(built), nrow(play_stats))
  expect_true(all(
    built$identifier_namespace == "college_football_data_athlete"
  ))
  expect_equal(built$statistic_value, play_stats$stat)
  # Lazy input gives the same table.
  expect_equal(
    as.data.frame(build_statistic_player_play(as_lazy(play_stats))),
    as.data.frame(built)
  )
})

test_that("build_statistic_team_game splits compound categories", {
  skip_cfbd_fixtures("game_team_stats")
  gts <- load_fixture("game_team_stats")
  built <- build_statistic_team_game(gts)
  expect_setequal(names(built), statistic_team_game_columns)
  # No compound category survives unsplit.
  expect_false(any(
    built$statistic %in%
      c(
        "thirdDownEff",
        "fourthDownEff",
        "completionAttempts",
        "totalPenaltiesYards",
        "possessionTime"
      )
  ))
})

test_that("split_compound_statistic parses compounds and skips singles", {
  splits <- split_compound_statistic(
    c("3-12", "1--7", "-5", "9", ""),
    c("third_down_conversions", "third_down_attempts")
  )
  expect_equal(splits$value_one, c(3, 1, NA, NA, NA))
  expect_equal(splits$value_two, c(12, 7, NA, NA, NA))
  expect_equal(splits$statistic_one[1:2], rep("third_down_conversions", 2))
  expect_true(all(is.na(splits$statistic_one[3:5])))
})

test_that("compound_rows expands each value into both measures", {
  rows <- compound_lookup(
    c("3-12", "3-12", "4-9"),
    c("third_down_conversions", "third_down_attempts")
  )
  expect_setequal(
    rows$statistic,
    c(
      "third_down_conversions",
      "third_down_attempts"
    )
  )
  expect_equal(nrow(rows), 4L)
  expect_equal(
    rows$statistic_value[rows$statistic == "third_down_conversions"],
    c(3, 4)
  )
})

test_that("statistic_name snake-cases source vocabulary", {
  expect_equal(
    statistic_name(c("thirdDownEff", "QB HUR", "C/ATT")),
    c("thirddowneff", "qb_hur", "c_att")
  )
})

test_that("parse_statistic_value maps placeholders to NA", {
  expect_equal(
    parse_statistic_value(c("25", "7.4", "-12", "--", "", NA)),
    c(25, 7.4, -12, NA, NA, NA)
  )
})

test_that("build_statistic_player_game pools college and NFL and melts snaps", {
  skip_cfbd_fixtures("game_player_stats")
  gps <- load_fixture("game_player_stats")
  snaps <- load_fixture("nfl_snap_counts")
  built <- build_statistic_player_game(gps, snaps)
  expect_setequal(names(built), statistic_player_game_columns)
  expect_setequal(
    unique(built$league),
    c("college_football_data", "national_football_league")
  )
  nfl <- built[built$league == "national_football_league", ]
  # Every snap-count row melts into three measures (no _pct columns).
  expect_equal(
    nrow(nfl),
    3L * sum(dplyr::count(snaps, game_id, pfr_player_id)$n)
  )
  expect_false(any(grepl("_pct$", nfl$statistic)))
  expect_equal(
    sort(unique(nfl$statistic)),
    c("defense_snaps", "offense_snaps", "special_teams_snaps")
  )
  # Lazy inputs give the same table.
  expect_equal(
    as.data.frame(build_statistic_player_game(as_lazy(gps), as_lazy(snaps))),
    as.data.frame(built)
  )
})

test_that("build_statistic_player_season pools CFBD and NFL totals", {
  skip_cfbd_fixtures("player_stats", "teams", "roster", "picks")
  nfl_stats <- load_fixture("nfl_player_stats")
  teams <- load_fixture("teams")
  built <- build_statistic_player_season(
    load_fixture("player_stats"),
    nfl_stats,
    build_dimension_organization(
      teams,
      build_conference_tiers(load_fixture("statistic_player_season")),
      build_dimension_place(
        teams,
        load_fixture("roster"),
        load_fixture("picks")
      )
    )
  )
  expect_setequal(names(built), statistic_player_season_columns)
  # Every college row resolves its organization and keeps the recorded name.
  college <- built[built$league == "college_football_data", ]
  expect_false(any(is.na(college$organization_key)))
  expect_false(any(is.na(college$recorded_conference)))
  # The NFL side melts every measure column.
  nfl <- built[built$league == "national_football_league", ]
  expect_setequal(
    unique(nfl$statistic),
    setdiff(
      names(nfl_stats),
      c("gsis_id", "player_name", "season")
    )
  )
})

test_that("build_statistic_team_season moves the coach-row measures", {
  skip_cfbd_fixtures("fact_membership_season")
  fact <- load_fixture("fact_membership_season")
  built <- build_statistic_team_season(fact)
  expect_setequal(names(built), statistic_team_season_columns)
  expect_setequal(
    unique(built$statistic),
    c(
      "games",
      "wins",
      "losses",
      "simple_rating_system",
      "sp_plus_overall",
      "sp_plus_offense",
      "sp_plus_defense"
    )
  )
  expect_equal(
    anyDuplicated(built[c("organization_key", "season", "statistic")]),
    0L
  )
  # The fact still carries the measures; the statistic table mirrors them.
  coach <- fact[fact$role == "college_head_coach", ]
  wins <- built[built$statistic == "wins", ]
  # A season with two head coaches keeps one of their rows.
  for (i in seq_len(nrow(wins))) {
    same <- coach$organization_key == wins$organization_key[i] &
      coach$season == wins$season[i]
    expect_true(wins$statistic_value[i] %in% coach$head_coach_wins[same])
  }
  expect_equal(
    nrow(wins),
    nrow(dplyr::distinct(
      coach[!is.na(coach$head_coach_wins), ],
      organization_key,
      season
    ))
  )
})

test_that("build_statistic_player_career melts the nfl_draft_picks block", {
  picks <- load_fixture("nfl_draft_picks")
  built <- build_statistic_player_career(picks)
  expect_setequal(names(built), statistic_player_career_columns)
  expect_true(all(
    built$identifier_namespace ==
      "national_football_league_game_stats_and_info_service"
  ))
  # One row per (player, measure); the measures are the known career block.
  expect_equal(anyDuplicated(built[c("identifier_value", "statistic")]), 0L)
  games <- built[built$statistic == "games", ]
  expected <- stats::setNames(
    as.numeric(picks$games[match(
      unique(built$identifier_value),
      picks$gsis_id
    )]),
    unique(built$identifier_value)
  )
  expect_equal(
    stats::setNames(games$statistic_value, games$identifier_value),
    expected[names(expected) %in% games$identifier_value]
  )
})

test_that("build_statistic_player_game tolerates a season with no compound stats", {
  # The empty fallback must fire on row count: bind_rows(list()) is a
  # 0-row, 0-col tibble, not NULL (slice 5 bug the slice 8 dry run found).
  empty_gps <- clean_game_player_stats(tibble::tibble(
    gameId = integer(),
    season = integer(),
    week = integer(),
    seasonType = character(),
    team = character(),
    conference = character(),
    homeAway = character(),
    points = integer(),
    category = character(),
    statType = character(),
    playerId = character(),
    player = character(),
    stat = character()
  ))
  snaps <- clean_nfl_snap_counts(tibble::tibble(
    game_id = "2025_01_GB_CHI",
    pfr_game_id = "2025_01_GB_CHI",
    season = 2025L,
    game_type = "REG",
    week = 1L,
    player = "Zadarius Smith",
    pfr_player_id = "smithza00",
    position = "DL",
    team = "GNB",
    opponent = "CHI",
    offense_snaps = 10L,
    offense_pct = "100%",
    defense_snaps = 0L,
    defense_pct = "0%",
    st_snaps = 0L,
    st_pct = "0%"
  ))
  out <- build_statistic_player_game(empty_gps, snaps)
  expect_true(all(out$league == "national_football_league"))
  expect_true("offense_snaps" %in% out$statistic)
})
