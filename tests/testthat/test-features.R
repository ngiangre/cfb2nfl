test_that("add_change_features derives transfer, direction, and coach changes", {
  ps <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2020L, 2021L, 2021L),
    team = c("Boise State", "USC", "Alabama"),
    tier = c(2L, 3L, 3L),
    coach_identifier = c(10L, 20L, 30L)
  )
  out <- add_change_features(ps)

  # Player 1's second season: transferred up, coach changed, did not follow.
  row <- out[out$playerId == "1" & out$season == 2021L, ]
  expect_true(row$transferred)
  expect_equal(row$transfer_direction, "up")
  expect_true(row$head_coach_changed)
  expect_false(row$followed_coach)

  # First observed season has no prior: not a transfer.
  first <- out[out$playerId == "1" & out$season == 2020L, ]
  expect_false(first$transferred)
  expect_true(is.na(first$transfer_direction))
})

test_that("followed_coach is TRUE when a transfer keeps the same head coach", {
  ps <- tibble::tibble(
    playerId = c("3", "3"),
    season = c(2022L, 2023L),
    team = c("Washington State", "Miami"),
    tier = c(2L, 3L),
    coach_identifier = c(99L, 99L)
  )
  out <- add_change_features(ps)
  row <- out[out$season == 2023L, ]
  expect_true(row$transferred)
  expect_true(row$followed_coach)
})

test_that("build_career_summary counts seasons, gaps, and transfers per player", {
  roster <- tibble::tibble(
    playerId = c("1", "1", "1", "2", "2", "3"),
    season = c(2018L, 2019L, 2021L, 2019L, 2020L, 2022L),
    team = c("IU", "IU", "Miami", "IU", "IU", "IU")
  )
  out <- compute_derived(build_career_summary, roster = roster)
  expect_equal(nrow(out), 3L)
  p1 <- out[out$playerId == "1", ]
  expect_equal(p1$seasons, 3L)
  expect_equal(p1$first_season, 2018L)
  expect_equal(p1$last_season, 2021L)
  expect_equal(p1$gap_seasons, 1L)
  expect_equal(p1$transfers, 1L)
  expect_equal(out$transfers[out$playerId == "2"], 0L)
})

test_that("build_career_summary handles duplicate player-season rows", {
  roster <- tibble::tibble(
    playerId = rep("1", 3),
    season = rep(2020L, 3),
    team = rep("IU", 3)
  )
  out <- compute_derived(build_career_summary, roster = roster)
  expect_equal(out$seasons, 1L)
  expect_equal(out$transfers, 0L)
})

test_that("reused_ids flags spans beyond a plausible career and career_summary drops them", {
  roster <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2010L, 2020L, 2020L),
    team = c("Cal", "Cal", "IU")
  )
  expect_equal(reused_ids(roster), "1")
  out <- compute_derived(build_career_summary, roster = roster)
  expect_equal(out$playerId, "2")
})

test_that("transfer_counts aggregates by season and direction", {
  ps <- tibble::tibble(
    playerId = c("1", "1", "2", "2"),
    season = c(2021L, 2022L, 2021L, 2022L),
    team = c("IU", "Miami", "IU", "OSU"),
    tier = c(2L, 3L, 3L, 3L),
    coach_identifier = c(1L, 2L, 1L, 3L)
  )
  out <- add_change_features(ps) |> transfer_counts()
  expect_equal(nrow(out), 2L)
  up <- out[out$season == 2022L & out$transfer_direction == "up", ]
  expect_equal(up$n_transfers, 1L)
  lateral <- out[out$season == 2022L & out$transfer_direction == "lateral", ]
  expect_equal(lateral$n_transfers, 1L)
})

test_that("transfer_rate computes the share of careers with a transfer", {
  career <- tibble::tibble(
    playerId = c("1", "2", "3", "4"),
    transfers = c(1L, 0L, 2L, 0L)
  )
  out <- transfer_rate(career)
  expect_equal(out$players, 4L)
  expect_equal(out$transferred, 2L)
  expect_equal(out$share, 0.5)
})

test_that("flag_redshirt marks no-stat seasons that the player returned from", {
  roster <- tibble::tibble(
    playerId = c("1", "1", "1", "2", "2"),
    season = c(2021L, 2022L, 2023L, 2022L, 2023L),
    class_year = c(1L, 2L, 3L, 4L, 5L)
  )
  stats <- tibble::tibble(
    league = "college_football_data",
    identifier_value = c("1", "1", "2"),
    season = c(2022L, 2023L, 2022L)
  )
  out <- flag_redshirt(roster, stats)
  # Player 1: 2021 has no stats and a later season -> redshirt-shaped;
  # 2023 (final season) has no stats but is NOT flagged.
  p1 <- out[out$playerId == "1", ]
  expect_equal(p1$redshirt_season[p1$season == 2021L], TRUE)
  expect_equal(p1$redshirt_season[p1$season == 2023L], FALSE)
  expect_true(all(p1$redshirt_career))
  # Player 2: every roster season has stats.
  p2 <- out[out$playerId == "2", ]
  expect_false(any(p2$redshirt_season))
  expect_false(any(p2$redshirt_career))
  # Fifth-year signal: player 2 reached class_year 5.
  expect_true(all(p2$fifth_year_career))
  expect_false(any(p1$fifth_year_career))
})

test_that("flag_redshirt tolerates missing class_year", {
  roster <- tibble::tibble(
    playerId = c("1", "1"),
    season = c(2021L, 2022L),
    class_year = c(NA_integer_, 2L)
  )
  stats <- tibble::tibble(identifier_value = "1", season = 2022L)
  out <- flag_redshirt(roster, stats)
  expect_equal(out$redshirt_season[out$season == 2021L], TRUE)
  expect_equal(out$fifth_year_career[1], FALSE)
})

test_that("build_model_table keys on every roster player-season, one row each", {
  ps_pop <- tibble::tibble(
    playerId = c("1", "1"),
    player = "A",
    season = c(2020L, 2021L)
  )
  # Player 1 had two head coaches in 2021 (a fanned-out ps_change row).
  ps_change <- tibble::tibble(
    playerId = c("1", "1", "1"),
    season = c(2020L, 2021L, 2021L),
    team = "IU",
    position = "QB",
    tier = 2L,
    coach_identifier = c(1L, 2L, 3L),
    transferred = FALSE
  )
  roster <- tibble::tibble(
    playerId = c("1", "1", "1", "2", "2"),
    season = c(2019L, 2020L, 2021L, 2020L, 2021L),
    team = c("IU", "IU", "IU", "OSU", "OSU"),
    position = c("QB", "QB", "QB", "OT", "OT"),
    weight = c(210L, 210L, 210L, 310L, 310L)
  )
  career <- compute_derived(build_career_summary, roster = roster)
  team_season <- tibble::tibble(
    team = c("IU", "IU", "IU", "OSU", "OSU"),
    season = c(2019L, 2020L, 2021L, 2020L, 2021L),
    tier = c(2L, 2L, 2L, 3L, 3L)
  )
  ps_recruit <- tibble::tibble(
    playerId = character(),
    season = integer(),
    player = character(),
    recruit_matched = logical(),
    hs_stars = integer(),
    hs_rating = double(),
    hs_national_rank = integer()
  )
  out <- build_model_table(
    ps_change,
    ps_pop,
    roster,
    career,
    team_season,
    ps_recruit
  )
  expect_equal(nrow(out), nrow(outcomes_backbone(ps_pop, roster, career)))
  expect_false(any(duplicated(out[c("playerId", "season")])))
  lineman <- out[out$playerId == "2", ]
  expect_false(any(lineman$has_stat_line))
  expect_equal(lineman$position, c("OT", "OT"))
  expect_equal(lineman$tier, c(3L, 3L))
  expect_equal(lineman$weight, c(310L, 310L))
  # Stat-derived features stay missing on seasons without a stat line.
  expect_true(all(is.na(lineman$transferred)))
  expect_true(is.na(out$transferred[out$playerId == "1" & out$season == 2019L]))
  expect_equal(
    out$transferred[out$playerId == "1" & out$season == 2020L],
    FALSE
  )
})

test_that("build_model_table adds the roster/recruiting/team tier columns", {
  ps_pop <- tibble::tibble(
    playerId = c("1", "2"),
    player = c("A", "B"),
    season = c(2020L, 2020L)
  )
  ps_change <- ps_pop |>
    dplyr::mutate(
      team = c("IU", "OSU"),
      position = c("QB", "OT"),
      tier = c(2L, 3L),
      transferred = FALSE
    )
  roster <- ps_pop |>
    dplyr::mutate(team = c("IU", "OSU"), position = "OT", weight = 300L)
  roster$position <- c("QB", "OT")
  career <- compute_derived(build_career_summary, roster = roster)
  team_season <- dplyr::tibble(
    team = c("IU", "OSU"),
    season = 2020L,
    tier = c(2L, 3L)
  )
  ps_recruit <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2020L,
    player = c("A", "B"),
    recruit_matched = c(TRUE, FALSE),
    hs_stars = c(NA_integer_, NA_integer_),
    hs_rating = c(0.9, NA_real_),
    hs_national_rank = c(120L, NA_integer_)
  )
  out <- build_model_table(
    ps_change,
    ps_pop,
    roster,
    career,
    team_season,
    ps_recruit
  )
  expect_equal(out$position_group, c("Quarterback", "Offensive line"))
  # Player 1 matched but carries no stars: "unrated" is a category.
  expect_equal(out$recruiting_status, c("unrated", "absent"))
  expect_equal(out$hs_rating, c(0.9, NA_real_))
  expect_true(all(is.na(out$hs_stars)))
})

test_that("add_season_stat_features builds season, career-so-far and lagged columns", {
  # Player 1: a 2020 stat season then a 2021 season off every roster stat
  # (no stat line); player 2: a single 2021 stat season.
  model_table <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2020L, 2021L, 2021L),
    has_stat_line = c(TRUE, FALSE, TRUE)
  )
  sps <- tibble::tibble(
    identifier_namespace = "college_football_data_athlete",
    identifier_value = c("1", "2"),
    season = c(2020L, 2021L),
    league = "college_football_data",
    recorded_team_name = "IU",
    recorded_conference = "Big Ten",
    statistic_category = c("rushing", "passing"),
    statistic = c("yds", "yds"),
    statistic_value = c(100, 200)
  )
  out <- add_season_stat_features(model_table, sps)
  expect_equal(out$season_rushing_yds, c(100, NA, NA))
  # The 2021 row without a stat line keeps its career-so-far total.
  expect_equal(out$career_rushing_yds, c(100, 100, 0))
  expect_equal(out$career_passing_yds, c(0, 0, 200))
  # The lag is the prior roster season's value, NA on the first.
  expect_equal(out$previous_rushing_yds, c(NA, 100, NA))
  expect_equal(out$previous_passing_yds, c(NA_real_, NA_real_, NA_real_))
  expect_equal(out$stat_seasons, c(1L, 1L, 1L))
  # Every starter statistic appears whether or not a row logged it (9 of
  # them), each as season / career / previous, plus stat_seasons, so the
  # shape does not depend on the rows.
  expect_equal(ncol(out), ncol(model_table) + 28L)
  expect_true(all(is.na(out$season_passing_tds)))
})

test_that("add_season_stat_features sums a mid-season transfer's stints", {
  # The wide stat table is at (playerId, season, team) grain, so a player who
  # moved mid-season carries two rows. The model table is one row per
  # player-season: the join must not duplicate it.
  model_table <- tibble::tibble(
    playerId = "1",
    season = 2020L,
    has_stat_line = TRUE
  )
  sps <- tibble::tibble(
    identifier_namespace = "college_football_data_athlete",
    identifier_value = "1",
    season = 2020L,
    league = "college_football_data",
    recorded_team_name = c("Southern Miss", "UTSA"),
    recorded_conference = "CUSA",
    statistic_category = "rushing",
    statistic = "yds",
    statistic_value = c(100, 50)
  )
  out <- add_season_stat_features(model_table, sps)
  expect_equal(nrow(out), 1L)
  expect_equal(out$season_rushing_yds, 150)
})

test_that("roster_transfers reads moves between consecutive roster seasons", {
  roster <- tibble::tibble(
    playerId = c("1", "1", "1", "2", "2"),
    season = c(2021L, 2022L, 2023L, 2021L, 2022L),
    team = c("Boise State", "USC", "USC", "Alabama", "Alabama")
  )
  team_season <- tidyr::expand_grid(
    team = c("Boise State", "USC", "Alabama"),
    season = 2021:2023
  ) |>
    dplyr::mutate(tier = dplyr::if_else(team == "Boise State", 2L, 3L))
  # One row per roster season, with the move between seasons flagged.
  out <- roster_transfers(roster, team_season)

  expect_equal(nrow(out), nrow(roster))
  moved <- out[out$playerId == "1" & out$season == 2022L, ]
  expect_true(moved$transferred)
  expect_equal(moved$prev_team, "Boise State")
  expect_equal(moved$transfer_direction, "up")
  expect_equal(moved$prev_tier, 2L)
  expect_equal(moved$tier, 3L)

  # The first roster season has no prior, so it is NA, not "stayed".
  expect_true(is.na(out$transferred[out$playerId == "1" & out$season == 2021L]))
  expect_true(is.na(out$transfer_direction[
    out$playerId == "1" & out$season == 2021L
  ]))
  # A season at the same school is not a transfer, and its direction is NA.
  stayed <- out[out$playerId == "1" & out$season == 2023L, ]
  expect_false(stayed$transferred)
  expect_true(is.na(stayed$transfer_direction))
  expect_false(out$transferred[out$playerId == "2" & out$season == 2022L])
})

test_that("roster_transfers counts a move across a gap season and labels tiers", {
  roster <- tibble::tibble(
    playerId = c("3", "3", "4", "4"),
    season = c(2021L, 2023L, 2021L, 2022L),
    team = c("LSU", "Troy", "Troy", "Troy")
  )
  team_season <- tidyr::expand_grid(
    team = c("LSU", "Troy"),
    season = 2021:2023
  ) |>
    dplyr::mutate(tier = dplyr::if_else(team == "LSU", 3L, 2L))
  out <- roster_transfers(roster, team_season)

  # Left LSU in 2021, skipped 2022 and returned to Troy: a move down.
  back <- out[out$playerId == "3" & out$season == 2023L, ]
  expect_true(back$transferred)
  expect_equal(back$prev_season, 2021L)
  expect_equal(back$transfer_direction, "down")
  expect_false(out$transferred[out$playerId == "4" & out$season == 2022L])
})

test_that("roster_transfers leaves direction NA when a tier is unknown", {
  roster <- tibble::tibble(
    playerId = c("5", "5"),
    season = c(2021L, 2022L),
    team = c("Nowhere State", "Troy")
  )
  team_season <- tibble::tibble(
    team = "Troy",
    season = 2021:2022,
    tier = 2L
  )
  out <- roster_transfers(roster, team_season)
  expect_true(out$transferred[out$season == 2022L])
  expect_true(is.na(out$transfer_direction[out$season == 2022L]))
})

test_that("roster_transfers reads a split transfer once, per person", {
  # One person, two athlete ids: Auburn under A1, Oregon under A2 (decision 0057).
  roster <- tibble::tibble(
    playerId = c("A1", "A1", "A2", "A2"),
    season = c(2019L, 2020L, 2021L, 2022L),
    team = c("Auburn", "Auburn", "Oregon", "Oregon")
  )
  team_season <- tidyr::expand_grid(
    team = c("Auburn", "Oregon"),
    season = 2019:2022
  ) |>
    dplyr::mutate(tier = 3L)
  person <- tibble::tibble(playerId = c("A1", "A2"), person_identifier = "P")

  out <- roster_transfers(roster, team_season, person = person)
  moved <- out[out$playerId == "A2" & out$season == 2021L, ]
  expect_true(moved$transferred)
  expect_equal(moved$prev_team, "Auburn")
  expect_equal(moved$prev_season, 2020L)
  expect_false(moved$gap)
  expect_equal(unique(out$person_identifier), "P")

  # Without the map the second id starts a career, so its move is lost.
  alone <- roster_transfers(roster, team_season)
  expect_true(is.na(alone$transferred[
    alone$playerId == "A2" & alone$season == 2021L
  ]))
})

test_that("roster_transfers keeps the same team whatever the row order", {
  roster <- tibble::tibble(
    playerId = c("7", "7", "7"),
    season = c(2021L, 2021L, 2022L),
    team = c("Troy", "Alabama", "Alabama")
  )
  team_season <- tidyr::expand_grid(
    team = c("Troy", "Alabama"),
    season = 2021:2022
  ) |>
    dplyr::mutate(tier = 2L)
  forward <- roster_transfers(roster, team_season)
  reversed <- roster_transfers(roster[3:1, ], team_season)
  expect_equal(forward$team, reversed$team)
  expect_equal(nrow(forward), 2L)
  expect_equal(forward$team[forward$season == 2021L], "Alabama")
})

test_that("roster_transfers flags a gap season without hiding the move", {
  roster <- tibble::tibble(
    playerId = c("3", "3", "4", "4"),
    season = c(2021L, 2023L, 2021L, 2022L),
    team = c("LSU", "Troy", "Troy", "Troy")
  )
  team_season <- tidyr::expand_grid(
    team = c("LSU", "Troy"),
    season = 2021:2023
  ) |>
    dplyr::mutate(tier = 2L)
  out <- roster_transfers(roster, team_season)
  expect_true(out$gap[out$playerId == "3" & out$season == 2023L])
  expect_false(out$gap[out$playerId == "4" & out$season == 2022L])
  expect_true(is.na(out$gap[out$playerId == "3" & out$season == 2021L]))
})

test_that("reused_ids() flags a picks id drafted far apart or twice in one year", {
  picks <- tibble::tibble(
    collegeAthleteId = c(5L, 5L, 6L, 6L, 7L),
    year = c(2010L, 2020L, 2015L, 2015L, 2018L)
  )
  expect_equal(reused_ids(picks = picks), c("5", "6"))
  expect_equal(reused_ids(), character())
})

test_that("add_play_level_features builds season, career-so-far and lagged columns", {
  # One player spanning the play-coverage boundary (2023 uncovered, 2024 and
  # 2025 covered), one player only inside coverage.
  model_table <- tibble::tibble(
    playerId = c("1", "1", "1", "2"),
    season = c(2023L, 2024L, 2025L, 2025L)
  )
  spp <- tibble::tibble(
    play_identifier = c("p1", "p2", "p3", "p4"),
    identifier_namespace = "college_football_data_athlete",
    identifier_value = c("1", "1", "1", "2"),
    season = c(2024L, 2025L, 2025L, 2025L),
    statistic_type_number = 1:4,
    statistic = c("Rush", "Rush", "Target", "Rush"),
    statistic_value = c(5, 7, 1, 3)
  )
  out <- add_play_level_features(model_table, spp)
  # The uncovered 2023 season is NA, not zero.
  expect_equal(out$season_play_rush_yds, c(NA, 5, 7, 3))
  expect_equal(out$season_play_rush_attempts, c(NA, 1, 1, 1))
  expect_equal(out$season_play_targets, c(NA, 0, 1, 0))
  # Career-so-far sums only the covered seasons.
  expect_equal(out$career_play_rush_yds, c(0, 5, 12, 3))
  expect_equal(out$career_play_targets, c(0, 0, 1, 0))
  expect_equal(out$previous_play_rush_yds, c(NA, NA, 5, NA))
  expect_equal(out$play_seasons, c(0L, 1L, 2L, 1L))
  # 10 starters x season / career / previous, plus play_seasons.
  expect_equal(ncol(out), ncol(model_table) + 31L)
})

test_that("add_play_level_features accepts a lazy Arrow input", {
  skip_if_not_installed("arrow")
  model_table <- tibble::tibble(playerId = "1", season = 2025L)
  spp <- as_lazy(tibble::tibble(
    play_identifier = "p1",
    identifier_namespace = "college_football_data_athlete",
    identifier_value = "1",
    season = 2025L,
    statistic_type_number = 1L,
    statistic = "Reception",
    statistic_value = 11
  ))
  out <- add_play_level_features(model_table, spp)
  expect_equal(out$season_play_receiving_yds, 11)
  expect_equal(out$season_play_receptions, 1)
  expect_equal(out$season_play_rush_yds, 0)
})

test_that("build_stat_percentiles ranks within position group and season", {
  stats <- tibble::tibble(
    playerId = c("1", "2", "3", "4", "4", "5"),
    season = c(2020L, 2020L, 2020L, 2020L, 2020L, 2021L),
    category = "passing",
    statistic = "yds",
    value = c(100, 300, 200, 150, 100, 50)
  )
  positions <- tibble::tibble(
    playerId = as.character(1:5),
    season = c(2020L, 2020L, 2020L, 2020L, 2021L),
    position = c("QB", "QB", "QB", "QB", "WR")
  )
  specs <- tibble::tibble(
    group = "Quarterback",
    category = "passing",
    statistic = "yds",
    label = "Passing yards"
  )
  out <- build_stat_percentiles(stats, positions, specs)
  # Player 4's two team rows sum to 250; the receiver is off the spec.
  expect_equal(sort(out$playerId), c("1", "2", "3", "4"))
  expect_equal(out$value[out$playerId == "4"], 250)
  expect_equal(
    out$percentile[order(out$value)],
    c(0, 1 / 3, 2 / 3, 1)
  )
  expect_true(all(out$n_reference == 4L))
})

test_that("add_career_previous equals the grouped cumsum and lag it replaced", {
  set.seed(3)
  d <- tibble::tibble(
    playerId = sample(c("a", "b", "c", NA), 60, replace = TRUE),
    season = sample(2016:2024, 60, replace = TRUE),
    season_x = ifelse(runif(60) < 0.3, NA, rpois(60, 4) + 0),
    season_n = ifelse(runif(60) < 0.3, NA, rpois(60, 4))
  )
  names_career <- \(x) paste0("career_", sub("^season_", "", x))
  names_prev <- \(x) paste0("previous_", sub("^season_", "", x))
  got <- add_career_previous(
    d,
    c("season_x", "season_n"),
    names_career,
    names_prev
  )
  want <- d |>
    dplyr::group_by(.data$playerId) |>
    dplyr::arrange(.data$season, .by_group = TRUE) |>
    dplyr::mutate(dplyr::across(
      dplyr::starts_with("season_"),
      list(
        career = \(x) cumsum(dplyr::coalesce(x, 0)),
        previous = \(x) dplyr::lag(x)
      ),
      .names = "{.fn}_{gsub('^season_', '', .col)}"
    )) |>
    dplyr::ungroup()
  expect_identical(got, want)
  # Zero rows keep the views' columns.
  expect_identical(
    add_career_previous(
      d[0, ],
      c("season_x", "season_n"),
      names_career,
      names_prev
    ),
    want[0, ]
  )
})

test_that("build_stat_percentiles keeps its columns on zero rows", {
  stats <- tibble::tibble(
    playerId = c("1", "2", "3"),
    season = 2020L,
    category = "passing",
    statistic = "yds",
    value = c(100, 300, 200)
  )
  positions <- tibble::tibble(
    playerId = as.character(1:3),
    season = 2020L,
    position = "QB"
  )
  specs <- tibble::tibble(
    group = "Quarterback",
    category = "passing",
    statistic = "yds",
    label = "Passing yards"
  )
  full <- build_stat_percentiles(stats, positions, specs)
  empty <- build_stat_percentiles(stats[0, ], positions[0, ], specs[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
