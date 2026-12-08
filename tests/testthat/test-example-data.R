# The toy inputs behind the man-page examples (R/examples.R) must stay shaped
# like the real responses and tables, so each one is fed to its consumer.

test_that("the toy /games responses flatten to one row per stat", {
  players <- ingest_flatten_game_player_stats(
    example_game_players_raw(),
    2025L,
    10L,
    "regular"
  )
  expect_equal(nrow(players), 5L)
  expect_setequal(players$playerId, c("101", "102", "201"))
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
  expect_equal(nrow(roster), 20L)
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
  # The ps chain carries no draft labels (F26 slice 9); they live in outcomes.
  expect_false(any(grepl("draft|^drafted$", names(ps))))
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
      "201" = "signed_undrafted_free_agent",
      "301" = "final_roster_season_without_national_football_league_entry"
    )
  )
  expect_equal(nrow(example_target("model_table")), nrow(example_roster()))
  expect_setequal(
    example_target("exits")$playerId,
    c("101", "201", "301", "401", "402", "603")
  )
})

test_that("the toy DuckDB bundle holds the tables the app and cards read", {
  con <- DBI::dbConnect(duckdb::duckdb(), example_duckdb(), read_only = TRUE)
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  expect_true(all(
    c("player_season_stats", "plays", "play_stats", "games", "outcomes") %in%
      DBI::dbListTables(con)
  ))
  expect_equal(nrow(game_plays(con, 401L)), nrow(example_target("plays")))
})

test_that("the toy season fits an expected-points curve that rises to the goal", {
  fit <- game_ep_fit(example_season_plays())
  ep <- game_ep_at(fit, c(95, 50, 5), down = 1, distance = 10)
  expect_true(all(diff(ep) > 0))
})

test_that("the toy card project's card passes all but the thumbnail rule", {
  root <- example_card_project()
  card <- file.path(root, "vignettes", "card-toy-share.qmd")
  expect_equal(check_card_style(card, root = root)$rule, "thumbnail")
  expect_equal(card_functions(card, root = root), "toy_share")
})

test_that("the remaining toy tables keep their documented keys", {
  key_unique <- function(x, key) anyDuplicated(x[key]) == 0L
  expect_true(key_unique(example_coaches(), c("coach_id", "season")))
  expect_equal(nrow(example_coaches()), 12L)
  expect_true(key_unique(example_games(), "id"))
  expect_setequal(example_games()$season, c(2025L, 2026L))
  stats <- example_nfl_player_stats()
  expect_true(key_unique(stats, c("gsis_id", "season")))
  expect_equal(stats$games, 3L)
  expect_true(key_unique(
    example_nfl_rosters_weekly(),
    c("season", "week", "team", "gsis_id")
  ))
  expect_true(key_unique(
    example_nfl_snap_counts(),
    c("game_id", "pfr_player_id")
  ))
  expect_true(key_unique(example_nfl_pbp(), c("game_id", "play_id")))
  expect_true(key_unique(
    example_nfl_participation(),
    c("nflverse_game_id", "play_id")
  ))
  expect_equal(nrow(example_nfl_pbp()), 3L)
})

test_that("the toy world holds the F26 slice 1 identity edge cases", {
  # a transfer split across two CFBD ids links on name and hometown
  links <- example_target("transfer_links")
  expect_equal(links$linked_id[links$playerId == "401"], "402")
  # a slot whose name guard fails gets no NFL link
  picks <- example_target("picks_nfl")
  expect_false(picks$nfl_matched[
    picks$collegeAthleteId == 501 & !is.na(picks$collegeAthleteId)
  ])
  # a pre-2004 pick has no CFBD id and no NFL slot
  old <- picks[picks$year == 1998, ]
  expect_true(is.na(old$collegeAthleteId))
  expect_false(old$nfl_matched)
  # two CFBD ids share one drafted name and school
  expect_equal(
    sum(
      example_roster()$playerId %in%
        c("602", "603") |
        example_roster()$playerId == "603"
    ),
    2L
  )
})
