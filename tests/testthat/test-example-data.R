# The toy inputs behind the man-page examples (R/examples.R) must stay shaped
# like the real responses and tables, so each one is fed to its consumer.

test_that("the toy /games responses flatten to one row per stat", {
  players <- ingest_flatten_game_player_stats(
    example_game_players_raw(),
    2025L,
    10L,
    "regular"
  )
  expect_equal(nrow(players), 3L)
  expect_setequal(players$playerId, c("101", "201"))
  teams <- ingest_flatten_game_team_stats(
    example_game_teams_raw(),
    2025L,
    10L,
    "regular"
  )
  expect_equal(nrow(teams), 4L)
  expect_setequal(teams$team, c("LSU", "Alabama"))
})

test_that("the toy /plays responses clean into the published schemas", {
  types <- clean_play_types(example_play_types_raw())
  plays <- clean_plays(
    ingest_flatten_plays(example_plays_raw(), 2025L, 10L, "regular"),
    types
  )
  expect_equal(nrow(plays), 4L)
  expect_true(all(plays$playTypeId %in% types$id))
  stat_types <- clean_play_stat_types(example_play_stat_types_raw())
  stats <- clean_play_stats(unnest_clock(example_play_stats_raw()), stat_types)
  expect_equal(nrow(stats), 2L)
  expect_true(all(stats$playId %in% plays$id))
})

test_that("the toy source tables clean to their documented grains", {
  roster <- example_roster()
  expect_equal(nrow(roster), 14L)
  expect_equal(anyDuplicated(roster[c("playerId", "season")]), 0L)
  expect_true(is.na(roster$weight[roster$playerId == "102"][1]))
  expect_equal(nrow(example_teams()), 3L)
  expect_equal(anyDuplicated(example_recruiting()$playerId), 0L)
  expect_false("Pat Quinn" %in% example_recruiting()$recruit_name)
  expect_equal(nrow(example_nfl_rosters()), 2L)
  expect_true(is.na(example_combine()$draft_year[3]))
})

test_that("the toy world links the way the examples describe", {
  ps <- build_player_season(example_player_stats())
  drafted <- link_drafted(ps, example_picks())
  expect_equal(nrow(drafted), nrow(ps))
  expect_equal(unique(drafted$draft_year[drafted$playerId == "101"]), 2026L)
  recruits <- link_recruiting(ps, example_recruiting())
  expect_false(any(recruits$recruit_matched[recruits$playerId == "301"]))
  combine <- link_combine(
    example_combine(),
    example_picks(),
    example_player_stats(),
    example_roster(),
    example_nfl_draft_picks(),
    reused = "101"
  )
  expect_equal(combine$link_method, c("draft_slot", "name_school", "unmatched"))
})

test_that("the toy pipeline ends each career a different way", {
  latest <- dplyr::slice_max(example_target("outcomes"), season, by = playerId)
  status <- stats::setNames(latest$status_end_of_season, latest$playerId)
  expect_equal(
    status[c("101", "102", "201", "301")],
    c(
      "101" = "drafted",
      "102" = "censored",
      "201" = "signed_udfa",
      "301" = "exhausted_undrafted"
    )
  )
  expect_equal(nrow(example_target("model_table")), nrow(example_roster()))
  expect_setequal(example_target("exits")$playerId, c("101", "201", "301"))
})
