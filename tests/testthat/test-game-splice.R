# The checked game-fact and play-fact splices (F26 slice 4, task 7), on the
# real games and plays: `selected` is the busiest season, `other` the next.

skip_without_games <- function() {
  skip_if_not("fact_play" %in% fixture_names(), "CFBD fixtures not built")
}

splice_world <- function(dir) {
  games <- load_fixture("games")
  paths <- c(
    fact_game = file.path(dir, "fact_game.parquet"),
    fact_team_game = file.path(dir, "fact_team_game.parquet")
  )
  arrow::write_parquet(build_fact_game(games), paths[["fact_game"]])
  arrow::write_parquet(build_fact_team_game(games), paths[["fact_team_game"]])
  by_size <- sort(table(games$season), decreasing = TRUE)
  list(
    games = games,
    paths = paths,
    selected = as.integer(names(by_size))[1],
    other = as.integer(names(by_size))[2]
  )
}

fresh_games <- function(w, seasons = w$selected, keep = TRUE) {
  g <- w$games[w$games$season %in% seasons & keep, ]
  g$attendance <- 1
  g
}

pair <- function(g) list(build_fact_game(g), build_fact_team_game(g))

md5 <- function(paths) unname(tools::md5sum(paths))

test_that("splice_game_facts replaces the selected games in both facts", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w))
  out <- splice_game_facts(f[[1]], f[[2]], w$paths, seasons = w$selected)
  # Same games as published: the splice only rewrote the selected season.
  expect_equal(nrow(out$fact_game), nrow(w$games))
  expect_equal(nrow(out$fact_team_game), 2L * nrow(w$games))
  is_selected <- out$fact_game$season == w$selected
  expect_true(all(out$fact_game$attendance[is_selected] == 1))
  # The unselected seasons are kept exactly as published.
  old <- build_fact_game(w$games)
  expect_equal(out$fact_game[!is_selected, ], old[old$season != w$selected, ])
  kept <- old$game_identifier[old$season != w$selected]
  old_team <- build_fact_team_game(w$games)
  expect_equal(
    out$fact_team_game[out$fact_team_game$game_identifier %in% kept, ],
    old_team[old_team$game_identifier %in% kept, ]
  )
  expect_setequal(
    out$fact_game$game_identifier,
    out$fact_team_game$game_identifier
  )
})

test_that("splice_game_facts drops a game CFBD no longer returns for a season", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  gone <- w$games$id[w$games$season == w$selected][1]
  f <- pair(fresh_games(w, keep = w$games$id != gone))
  out <- splice_game_facts(f[[1]], f[[2]], w$paths, seasons = w$selected)
  expect_false(gone %in% out$fact_game$game_identifier)
  expect_false(gone %in% out$fact_team_game$game_identifier)
})

test_that("splice_game_facts needs both published files", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w))
  unlink(w$paths[["fact_team_game"]])
  expect_error(
    splice_game_facts(f[[1]], f[[2]], w$paths, seasons = w$selected),
    "published"
  )
  w <- splice_world(withr::local_tempdir())
  unlink(w$paths[["fact_game"]])
  expect_error(
    splice_game_facts(f[[1]], f[[2]], w$paths, seasons = w$selected),
    "published"
  )
})

test_that("splice_game_facts refuses a schema change in either fact", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w))
  splice <- \(fg, tg) splice_game_facts(fg, tg, w$paths, seasons = w$selected)
  expect_error(
    splice(dplyr::mutate(f[[1]], extra = 1L), f[[2]]),
    "full refresh"
  )
  expect_error(
    splice(f[[1]], dplyr::mutate(f[[2]], extra = 1L)),
    "full refresh"
  )
  expect_error(splice(f[[1]], dplyr::select(f[[2]], !points)), "full refresh")
})

test_that("splice_game_facts refuses a truncated pull", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  first <- w$games$id[w$games$season == w$selected][1]
  f <- pair(fresh_games(w, keep = w$games$id == first))
  expect_error(
    splice_game_facts(f[[1]], f[[2]], w$paths, seasons = w$selected),
    "shrank"
  )
  # An empty required season shrinks to nothing and also fails.
  f0 <- pair(fresh_games(w, keep = FALSE))
  expect_error(
    splice_game_facts(f0[[1]], f0[[2]], w$paths, seasons = w$selected),
    "shrank"
  )
})

test_that("splice_game_facts refuses inconsistent or out-of-selection pairs", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  f <- pair(fresh_games(w))
  splice <- \(fg, tg) splice_game_facts(fg, tg, w$paths, seasons = w$selected)
  first <- f[[1]]$game_identifier[1]
  one_side <- f[[2]][
    !(f[[2]]$game_identifier == first & f[[2]]$side == "away"),
  ]
  expect_error(splice(f[[1]], one_side), "inconsistent")
  orphan <- f[[2]]
  orphan$game_identifier[1] <- 999L
  expect_error(splice(f[[1]], orphan), "inconsistent")
  dup <- dplyr::bind_rows(f[[1]], f[[1]][1, ])
  expect_error(splice(dup, f[[2]]), "inconsistent")
  # A game from another season when only one was selected.
  both <- pair(fresh_games(w, seasons = c(w$selected, w$other)))
  expect_error(splice(both[[1]], both[[2]]), "outside the selection")
  # A game that moved season cannot leave its old row behind.
  moved <- fresh_games(w)
  moved$season[1] <- w$other
  moved <- pair(moved)
  expect_error(splice(moved[[1]], moved[[2]]), "outside the selection")
})

test_that("splice_game_facts returns the checked fresh pair on a full refresh", {
  skip_without_games()
  f <- pair(load_fixture("games"))
  none <- c(fact_game = "none.parquet", fact_team_game = "none2.parquet")
  out <- splice_game_facts(
    f[[1]],
    f[[2]],
    none,
    seasons = 2014:2024,
    full = TRUE
  )
  expect_equal(out$fact_game, f[[1]])
  expect_equal(out$fact_team_game, f[[2]])
  expect_error(
    splice_game_facts(
      f[[1]],
      f[[2]][-1, ],
      none,
      seasons = 2014:2024,
      full = TRUE
    ),
    "inconsistent"
  )
})

test_that("game_facts_asset splices, stages both writes and leaves no temp file", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  g <- fresh_games(w)
  expect_equal(game_facts_asset(w$paths, g, seasons = w$selected), w$paths)
  w2 <- splice_world(withr::local_tempdir())
  expected <- splice_game_facts(
    build_fact_game(g),
    build_fact_team_game(g),
    w2$paths,
    w$selected
  )
  expect_equal(arrow::read_parquet(w$paths[["fact_game"]]), expected$fact_game)
  expect_equal(
    arrow::read_parquet(w$paths[["fact_team_game"]]),
    expected$fact_team_game
  )
  expect_length(list.files(dirname(w$paths[[1]]), pattern = "tmp$"), 0L)
  expect_equal(
    nrow(arrow::read_parquet(w$paths[["fact_team_game"]])),
    2L * nrow(w$games)
  )
})

test_that("a failed game splice leaves both published facts untouched", {
  skip_without_games()
  w <- splice_world(withr::local_tempdir())
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  before <- md5(w$paths)
  first <- w$games$id[w$games$season == w$selected][1]
  truncated <- fresh_games(w, keep = w$games$id == first)
  expect_error(
    game_facts_asset(w$paths, truncated, seasons = w$selected),
    "shrank"
  )
  expect_equal(md5(w$paths), before)
  expect_length(list.files(dirname(w$paths[[1]]), pattern = "tmp$"), 0L)
})

test_that("game_facts_asset keeps the published pair for an empty selector", {
  skip_without_games()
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
  skip_without_games()
  dir <- withr::local_tempdir()
  paths <- c(
    fact_game = file.path(dir, "fact_game.parquet"),
    fact_team_game = file.path(dir, "fact_team_game.parquet")
  )
  games <- load_fixture("games")
  seasons <- sort(unique(games$season))
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  game_facts_asset(paths, games, seasons = seasons, full = TRUE)
  expect_equal(
    arrow::read_parquet(paths[["fact_game"]]),
    build_fact_game(games)
  )
  # A season-scoped refresh with nothing published is refused.
  unlink(paths)
  expect_error(
    game_facts_asset(paths, games, seasons = seasons[1], full = FALSE),
    "published"
  )
  expect_false(any(file.exists(paths)))
})

# ---- fact_play splice --------------------------------------------------------

# The cast's published plays, plus the legacy plays and facts they rebuild from.
play_world <- function() {
  fp <- load_fixture("fact_play")
  fg <- load_fixture("fact_game")
  ft <- load_fixture("fact_team_game")
  list(
    fp = fp,
    fg = fg,
    ft = ft,
    plays = plays_from_facts(fp, fg, ft),
    season = as.integer(names(sort(table(fp$season), decreasing = TRUE)))[1]
  )
}

test_that("splice_fact_play reads the fresh plays lazily", {
  skip_without_games()
  p <- play_world()
  path <- withr::local_tempfile(fileext = ".parquet")
  arrow::write_parquet(p$fp, path)
  expect_equal(
    splice_fact_play(as_lazy(p$plays), p$fg, p$ft, path, seasons = p$season),
    splice_fact_play(p$plays, p$fg, p$ft, path, seasons = p$season)
  )
})

test_that("splice_fact_play replaces the selected seasons only", {
  skip_without_games()
  p <- play_world()
  path <- withr::local_tempfile(fileext = ".parquet")
  # A later season's play, kept when the selected season is refreshed.
  later <- p$fp[1, ]
  later$play_identifier <- "9999"
  later$season <- max(p$fp$season) + 1L
  arrow::write_parquet(dplyr::bind_rows(p$fp, later), path)
  fresh <- p$plays[p$plays$season == p$season, ]
  out <- splice_fact_play(fresh, p$fg, p$ft, path, seasons = p$season)
  expect_equal(nrow(out), nrow(p$fp) + 1L)
  expect_equal(out$play_identifier[out$season == later$season], "9999")
  expect_equal(
    out[out$season == p$season, ],
    p$fp[p$fp$season == p$season, ]
  )
  other <- out$season != p$season & out$season != later$season
  expect_equal(out[other, ], p$fp[p$fp$season != p$season, ])
})

test_that("splice_fact_play keeps its guards", {
  skip_without_games()
  p <- play_world()
  path <- withr::local_tempfile(fileext = ".parquet")
  splice <- \(plays = p$plays, ...) {
    splice_fact_play(plays, p$fg, p$ft, path, seasons = p$season, ...)
  }
  # Missing published file.
  expect_error(splice(), "published")
  arrow::write_parquet(p$fp, path)
  # Truncated pull: one play of the selected season.
  expect_error(splice(p$plays[p$plays$season == p$season, ][1, ]), "shrank")
  # Schema change.
  arrow::write_parquet(dplyr::select(p$fp, !predicted_points_added), path)
  expect_error(splice(), "full refresh")
  # Empty selector keeps the published file; a full refresh needs none.
  expect_null(
    splice_fact_play(p$plays, p$fg, p$ft, path, seasons = integer())
  )
  expect_equal(
    splice(full = TRUE) |> dplyr::arrange(.data$play_identifier),
    dplyr::arrange(p$fp, .data$play_identifier)
  )
})

test_that("the organization dimension does not depend on the college seasons refreshed", {
  skip_without_games()
  teams <- load_fixture("teams")
  place <- load_fixture("dimension_place")
  org <- function(team_game) {
    build_dimension_organization(
      teams,
      tibble::tibble(conference = "Coastal"),
      place,
      fact_team_game = team_game
    ) |>
      dplyr::arrange(.data$organization_key)
  }
  w0 <- splice_world(withr::local_tempdir())
  full <- org(build_fact_team_game(w0$games))
  # Narrow splices of either season leave the published team-game fact, and
  # so the dimension an NFL-only or outcomes-only refresh builds from it,
  # equal to the full rebuild's.
  for (selected in list(w0$selected, w0$other, c(w0$selected, w0$other))) {
    w <- splice_world(withr::local_tempdir())
    f <- pair(fresh_games(w, seasons = selected))
    spliced <- splice_game_facts(f[[1]], f[[2]], w$paths, seasons = selected)
    expect_equal(org(spliced$fact_team_game), full)
  }
  # Reading the published file as-is (no college season selected) agrees too.
  expect_equal(org(arrow::read_parquet(w0$paths[["fact_team_game"]])), full)
  expect_true(any(full$game_only))
})
