# The checked game-fact and play-fact splices (F26 slice 4, task 7).

splice_world <- function(dir) {
  e <- example_game_edge()
  paths <- c(
    fact_game = file.path(dir, "fact_game.parquet"),
    fact_team_game = file.path(dir, "fact_team_game.parquet")
  )
  arrow::write_parquet(build_fact_game(e$games), paths[["fact_game"]])
  arrow::write_parquet(
    build_fact_team_game(e$games),
    paths[["fact_team_game"]]
  )
  list(e = e, paths = paths)
}

fresh_games <- function(e, seasons = 2025L, keep = TRUE) {
  g <- e$games[e$games$season %in% seasons & keep, ]
  g$attendance <- 1
  g
}

pair <- function(g) list(build_fact_game(g), build_fact_team_game(g))

md5 <- function(paths) unname(tools::md5sum(paths))

test_that("splice_game_facts replaces the selected games in both facts", {
  w <- splice_world(withr::local_tempdir())
  g <- fresh_games(w$e)
  f <- pair(g)
  out <- splice_game_facts(f[[1]], f[[2]], w$paths, seasons = 2025L)
  expect_equal(nrow(out$fact_game), 4L)
  expect_equal(nrow(out$fact_team_game), 8L)
  expect_equal(
    out$fact_game$attendance[out$fact_game$season == 2025L],
    rep(1, 3)
  )
  # The unselected season is kept exactly as published.
  old <- build_fact_game(w$e$games)
  expect_equal(
    out$fact_game[out$fact_game$season == 2026L, ],
    old[old$season == 2026L, ]
  )
  old_team <- build_fact_team_game(w$e$games)
  expect_equal(
    out$fact_team_game[out$fact_team_game$game_identifier == 804L, ],
    old_team[old_team$game_identifier == 804L, ]
  )
  expect_setequal(
    out$fact_game$game_identifier,
    out$fact_team_game$game_identifier
  )
})

test_that("splice_game_facts drops a game CFBD no longer returns for a season", {
  w <- splice_world(withr::local_tempdir())
  g <- fresh_games(w$e, keep = w$e$games$id != 803L)
  f <- pair(g)
  out <- splice_game_facts(f[[1]], f[[2]], w$paths, seasons = 2025L)
  expect_false(803L %in% out$fact_game$game_identifier)
  expect_false(803L %in% out$fact_team_game$game_identifier)
})

test_that("splice_game_facts needs both published files", {
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w$e))
  unlink(w$paths[["fact_team_game"]])
  expect_error(
    splice_game_facts(f[[1]], f[[2]], w$paths, seasons = 2025L),
    "published"
  )
  w <- splice_world(withr::local_tempdir())
  unlink(w$paths[["fact_game"]])
  expect_error(
    splice_game_facts(f[[1]], f[[2]], w$paths, seasons = 2025L),
    "published"
  )
})

test_that("splice_game_facts refuses a schema change in either fact", {
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w$e))
  expect_error(
    splice_game_facts(
      dplyr::mutate(f[[1]], extra = 1L),
      f[[2]],
      w$paths,
      seasons = 2025L
    ),
    "full refresh"
  )
  expect_error(
    splice_game_facts(
      f[[1]],
      dplyr::mutate(f[[2]], extra = 1L),
      w$paths,
      seasons = 2025L
    ),
    "full refresh"
  )
  expect_error(
    splice_game_facts(
      f[[1]],
      dplyr::select(f[[2]], !points),
      w$paths,
      seasons = 2025L
    ),
    "full refresh"
  )
})

test_that("splice_game_facts refuses a truncated pull", {
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w$e, keep = w$e$games$id == 801L))
  expect_error(
    splice_game_facts(f[[1]], f[[2]], w$paths, seasons = 2025L),
    "shrank"
  )
  # An empty required season shrinks to nothing and also fails.
  f0 <- pair(fresh_games(w$e, keep = FALSE))
  expect_error(
    splice_game_facts(f0[[1]], f0[[2]], w$paths, seasons = 2025L),
    "shrank"
  )
})

test_that("splice_game_facts refuses inconsistent or out-of-selection pairs", {
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w$e))
  one_side <- f[[2]][
    !(f[[2]]$game_identifier == 801L & f[[2]]$side == "away"),
  ]
  expect_error(
    splice_game_facts(f[[1]], one_side, w$paths, seasons = 2025L),
    "inconsistent"
  )
  orphan <- f[[2]]
  orphan$game_identifier[1] <- 999L
  expect_error(
    splice_game_facts(f[[1]], orphan, w$paths, seasons = 2025L),
    "inconsistent"
  )
  dup <- dplyr::bind_rows(f[[1]], f[[1]][1, ])
  expect_error(
    splice_game_facts(dup, f[[2]], w$paths, seasons = 2025L),
    "inconsistent"
  )
  # A 2026 game when only 2025 was selected.
  g <- fresh_games(w$e, seasons = 2025:2026)
  g2 <- pair(g)
  expect_error(
    splice_game_facts(g2[[1]], g2[[2]], w$paths, seasons = 2025L),
    "outside the selection"
  )
  # A game that moved season cannot leave its old row behind.
  moved <- fresh_games(w$e, seasons = 2025L)
  moved$season[moved$id == 801L] <- 2026L
  moved <- pair(moved)
  expect_error(
    splice_game_facts(moved[[1]], moved[[2]], w$paths, seasons = 2025L),
    "outside the selection"
  )
})

test_that("splice_game_facts returns the checked fresh pair on a full refresh", {
  e <- example_game_edge()
  f <- pair(e$games)
  out <- splice_game_facts(
    f[[1]],
    f[[2]],
    c(fact_game = "none.parquet", fact_team_game = "none2.parquet"),
    seasons = 2025:2026,
    full = TRUE
  )
  expect_equal(out$fact_game, f[[1]])
  expect_equal(out$fact_team_game, f[[2]])
  expect_error(
    splice_game_facts(
      f[[1]],
      f[[2]][-1, ],
      c(fact_game = "none.parquet", fact_team_game = "none2.parquet"),
      seasons = 2025:2026,
      full = TRUE
    ),
    "inconsistent"
  )
})

test_that("game_facts_asset splices, stages both writes and leaves no temp file", {
  w <- splice_world(withr::local_tempdir())
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  g <- fresh_games(w$e)
  expect_equal(game_facts_asset(w$paths, g, seasons = 2025L), w$paths)
  w2 <- splice_world(withr::local_tempdir())
  expected <- splice_game_facts(
    build_fact_game(g),
    build_fact_team_game(g),
    w2$paths,
    2025L
  )
  expect_equal(arrow::read_parquet(w$paths[["fact_game"]]), expected$fact_game)
  expect_equal(
    arrow::read_parquet(w$paths[["fact_team_game"]]),
    expected$fact_team_game
  )
  expect_length(list.files(dirname(w$paths[[1]]), pattern = "tmp$"), 0L)
  expect_equal(nrow(arrow::read_parquet(w$paths[["fact_team_game"]])), 8L)
})

test_that("a failed game splice leaves both published facts untouched", {
  w <- splice_world(withr::local_tempdir())
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  before <- md5(w$paths)
  truncated <- fresh_games(w$e, keep = w$e$games$id == 801L)
  expect_error(game_facts_asset(w$paths, truncated, seasons = 2025L), "shrank")
  expect_equal(md5(w$paths), before)
  expect_length(list.files(dirname(w$paths[[1]]), pattern = "tmp$"), 0L)
})

test_that("game_facts_asset keeps the published pair for an empty selector", {
  w <- splice_world(withr::local_tempdir())
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  before <- md5(w$paths)
  stop_if_called <- function() stop("fresh games must not be built")
  expect_equal(
    game_facts_asset(
      w$paths,
      stop_if_called,
      seasons = integer(),
      full = FALSE
    ),
    w$paths
  )
  expect_equal(md5(w$paths), before)
  unlink(w$paths[["fact_game"]])
  expect_error(
    game_facts_asset(
      w$paths,
      stop_if_called,
      seasons = integer(),
      full = FALSE
    ),
    "not published"
  )
})

test_that("a full game refresh rebuilds both facts without published files", {
  dir <- withr::local_tempdir()
  paths <- c(
    fact_game = file.path(dir, "fact_game.parquet"),
    fact_team_game = file.path(dir, "fact_team_game.parquet")
  )
  e <- example_game_edge()
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  game_facts_asset(paths, e$games, seasons = 2025:2026, full = TRUE)
  expect_equal(
    arrow::read_parquet(paths[["fact_game"]]),
    build_fact_game(e$games)
  )
  # A season-scoped refresh with nothing published is refused.
  unlink(paths)
  expect_error(
    game_facts_asset(paths, e$games, seasons = 2025L, full = FALSE),
    "published"
  )
  expect_false(any(file.exists(paths)))
})

test_that("splice_fact_play reads the fresh plays lazily", {
  e <- example_game_edge()
  fg <- build_fact_game(e$games)
  ft <- build_fact_team_game(e$games)
  path <- withr::local_tempfile(fileext = ".parquet")
  arrow::write_parquet(build_fact_play(e$plays, fg, ft), path)
  expect_equal(
    splice_fact_play(as_lazy(e$plays), fg, ft, path, seasons = 2025L),
    splice_fact_play(e$plays, fg, ft, path, seasons = 2025L)
  )
})

test_that("splice_fact_play replaces the selected seasons only", {
  e <- example_game_edge()
  fg <- build_fact_game(e$games)
  ft <- build_fact_team_game(e$games)
  published <- build_fact_play(e$plays, fg, ft)
  path <- withr::local_tempfile(fileext = ".parquet")
  # A later season's play, kept when 2025 is refreshed.
  later <- published[1, ]
  later$play_identifier <- "9999"
  later$game_identifier <- 804L
  later$season <- 2026L
  arrow::write_parquet(dplyr::bind_rows(published, later), path)
  out <- splice_fact_play(e$plays, fg, ft, path, seasons = 2025L)
  expect_equal(nrow(out), 6L)
  expect_equal(out$play_identifier[out$season == 2026L], "9999")
  expect_equal(out[out$season == 2025L, ], published)
})

test_that("splice_fact_play keeps its guards", {
  e <- example_game_edge()
  fg <- build_fact_game(e$games)
  ft <- build_fact_team_game(e$games)
  path <- withr::local_tempfile(fileext = ".parquet")
  # Missing published file.
  expect_error(
    splice_fact_play(e$plays, fg, ft, path, seasons = 2025L),
    "published"
  )
  arrow::write_parquet(build_fact_play(e$plays, fg, ft), path)
  # Truncated pull: 1 of 5 plays.
  expect_error(
    splice_fact_play(e$plays[1, ], fg, ft, path, seasons = 2025L),
    "shrank"
  )
  # Schema change.
  fresh_extra <- build_fact_play(e$plays, fg, ft)
  arrow::write_parquet(
    dplyr::select(fresh_extra, !predicted_points_added),
    path
  )
  expect_error(
    splice_fact_play(e$plays, fg, ft, path, seasons = 2025L),
    "full refresh"
  )
  # Empty selector keeps the published file; a full refresh needs none.
  expect_null(splice_fact_play(e$plays, fg, ft, path, seasons = integer()))
  expect_equal(
    splice_fact_play(
      e$plays,
      fg,
      ft,
      "none.parquet",
      seasons = 2025L,
      full = TRUE
    ),
    build_fact_play(e$plays, fg, ft)
  )
})

test_that("the organization dimension does not depend on the college seasons refreshed", {
  e <- example_game_edge()
  place <- build_dimension_place(e$teams, example_roster(), example_picks())
  org <- function(team_game) {
    build_dimension_organization(
      e$teams,
      tibble::tibble(conference = "Coastal"),
      place,
      fact_team_game = team_game
    ) |>
      dplyr::arrange(.data$organization_key)
  }
  full <- org(build_fact_team_game(e$games))
  # Narrow splices of either season leave the published team-game fact, and
  # so the dimension an NFL-only or outcomes-only refresh builds from it,
  # equal to the full rebuild's.
  for (selected in list(2025L, 2026L, 2025:2026)) {
    w <- splice_world(withr::local_tempdir())
    f <- pair(fresh_games(e, seasons = selected))
    spliced <- splice_game_facts(f[[1]], f[[2]], w$paths, seasons = selected)
    expect_equal(org(spliced$fact_team_game), full)
  }
  # Reading the published file as-is (no college season selected) agrees too.
  w <- splice_world(withr::local_tempdir())
  expect_equal(org(arrow::read_parquet(w$paths[["fact_team_game"]])), full)
  expect_true(any(full$game_only))
})
