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
  expect_equal(nrow(plays), 3L)
  expect_true(all(plays$playTypeId %in% types$id))
  stat_types <- clean_play_stat_types(example_play_stat_types_raw())
  stats <- clean_play_stats(unnest_clock(example_play_stats_raw()), stat_types)
  expect_equal(nrow(stats), 2L)
  expect_true(all(stats$playId %in% plays$id))
})
