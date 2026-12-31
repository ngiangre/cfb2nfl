# Play-by-play tables (CFBD /plays family, decision 0031): flatteners,
# cleaners, the opt-in play-stats flag, and contracts. Fixtures mirror the
# probed response shapes (nested `clock` block, string play/drive ids) without
# hitting the API.

mk_plays_raw <- function() {
  tibble::tibble(
    gameId = c(401L, 401L, 402L),
    driveId = c("4011", "4011", "4021"),
    id = c("40110", "40111", "40210"),
    driveNumber = c(1L, 1L, 1L),
    playNumber = c(1L, 2L, 1L),
    offense = c("LSU", "Alabama", "Auburn"),
    offenseConference = "SEC",
    offenseScore = 0L,
    defense = c("Alabama", "LSU", "Georgia"),
    defenseConference = "SEC",
    defenseScore = 0L,
    home = c("LSU", "LSU", "Georgia"),
    away = c("Alabama", "Alabama", "Auburn"),
    period = 1L,
    clock = data.frame(minutes = c(15L, 14L, 15L), seconds = c(0L, 59L, 0L)),
    offenseTimeouts = 3L,
    defenseTimeouts = 3L,
    yardline = c(35L, 75L, 35L),
    yardsToGoal = c(65L, 75L, 65L),
    down = c(0L, 1L, 0L),
    distance = c(0L, 10L, 0L),
    yardsGained = c(0L, 9L, 0L),
    scoring = FALSE,
    playType = c("Kickoff", "Rush", "Kickoff"),
    playText = c("kickoff", "rush left for 9", "kickoff"),
    ppa = c(NA, 1.25, NA),
    wallclock = "2026-11-07T20:48:31.000Z"
  )
}

mk_play_types <- function() {
  clean_source(
    tibble::tibble(
      id = c(53L, 5L, 999L),
      text = c("Kickoff", "Rush", "Uncategorized"),
      abbreviation = c("K", "RUSH", NA)
    ),
    read_source_specs()[["play_types"]]
  )
}

mk_play_stat_types <- function() {
  clean_source(
    tibble::tibble(
      id = c(7L, 6L),
      name = c("Rush", "Tackle")
    ),
    read_source_specs()[["play_stat_types"]]
  )
}

mk_play_stats_raw <- function() {
  tibble::tibble(
    gameId = 401L,
    season = 2026L,
    week = 10L,
    team = c("Alabama", "LSU"),
    conference = "SEC",
    opponent = c("LSU", "Alabama"),
    teamScore = 0L,
    opponentScore = 0L,
    driveId = "4011",
    playId = "40111",
    period = 1L,
    clock = data.frame(minutes = c(14L, 14L), seconds = c(59L, 59L)),
    yardsToGoal = 75L,
    down = 1L,
    distance = 10L,
    athleteId = c("5327659", "5141629"),
    athleteName = c("Rusher", "Tackler"),
    statType = c("Rush", "Tackle"),
    stat = c(9L, 1L)
  )
}

mk_plays <- function() {
  ingest_flatten_plays(mk_plays_raw(), 2026L, 10L, "regular") |>
    clean_plays(mk_play_types())
}

test_that("ingest_flatten_plays unnests the clock and stamps the pull period", {
  out <- ingest_flatten_plays(mk_plays_raw(), 2026L, 10L, "regular")
  expect_false("clock" %in% names(out))
  expect_equal(out$clock_minutes, c(15L, 14L, 15L))
  expect_equal(out$clock_seconds, c(0L, 59L, 0L))
  expect_true(all(out$season == 2026L & out$week == 10L))
  expect_true(all(out$seasonType == "regular"))
  # An empty week (no columns at all) contributes nothing.
  expect_null(ingest_flatten_plays(tibble::tibble(), 2026L, 11L, "regular"))
})

test_that("ingest_plays_chunk makes one /plays call and flattens it", {
  withr::local_envvar(CFBD_API_KEY = "test-key")
  calls <- new.env(parent = emptyenv())
  calls$seen <- list()
  testthat::local_mocked_bindings(
    cfbd_game_get = function(endpoint, query = list()) {
      calls$seen[[length(calls$seen) + 1L]] <- list(
        endpoint = endpoint,
        query = query
      )
      mk_plays_raw()
    },
    .env = asNamespace("cfb2nfl")
  )
  out <- ingest_plays_chunk(2026L, 10L, "regular")
  expect_length(calls$seen, 1L)
  expect_equal(calls$seen[[1]]$endpoint, "/plays")
  expect_equal(
    calls$seen[[1]]$query,
    list(year = 2026L, week = 10L, seasonType = "regular")
  )
  expect_equal(out$clock_minutes, c(15L, 14L, 15L))
  expect_true(all(out$week == 10L))
})

test_that("ingest_play_stats_chunk makes one call per game", {
  withr::local_envvar(CFBD_API_KEY = "test-key")
  calls <- new.env(parent = emptyenv())
  calls$seen <- list()
  testthat::local_mocked_bindings(
    cfbd_game_get = function(endpoint, query = list()) {
      calls$seen[[length(calls$seen) + 1L]] <- list(
        endpoint = endpoint,
        query = query
      )
      # A game CFBD has no attribution for returns an empty body.
      if (query$gameId == 402L) {
        return(tibble::tibble())
      }
      mk_play_stats_raw()
    },
    .env = asNamespace("cfb2nfl")
  )
  out <- ingest_play_stats_chunk(c(401L, 402L, 401L))
  expect_length(calls$seen, 2L)
  expect_equal(calls$seen[[1]]$endpoint, "/plays/stats")
  expect_equal(calls$seen[[1]]$query, list(gameId = 401L))
  expect_equal(nrow(out), 2L)
  expect_equal(out$clock_seconds, c(59L, 59L))
})

test_that("clean_plays types the schema and looks up playTypeId", {
  plays <- mk_plays()
  expect_type(plays$id, "character")
  expect_type(plays$gameId, "integer")
  expect_type(plays$driveId, "character")
  expect_type(plays$ppa, "double")
  expect_type(plays$scoring, "logical")
  expect_equal(plays$playTypeId, c(53L, 5L, 53L))
  # A response missing a field (older seasons) still yields the full schema.
  raw <- ingest_flatten_plays(mk_plays_raw(), 2010L, 1L, "regular")
  raw$wallclock <- NULL
  old <- clean_plays(raw, mk_play_types())
  expect_named(old, names(plays))
  expect_true(all(is.na(old$wallclock)))
})

test_that("clean_play_stats types the schema; NULL gives the empty table", {
  ps <- clean_play_stats(
    unnest_clock(mk_play_stats_raw()),
    mk_play_stat_types()
  )
  expect_equal(ps$statTypeId, c(7L, 6L))
  expect_type(ps$athleteId, "character")
  expect_type(ps$stat, "double")
  empty <- clean_play_stats(NULL, mk_play_stat_types())
  expect_equal(nrow(empty), 0L)
  expect_named(empty, names(ps))
  expect_type(empty$statTypeId, "integer")
  expect_type(empty$athleteId, "character")
})

test_that("splice_games replaces pulled games and keeps the rest", {
  types <- mk_play_stat_types()
  build <- \(x) clean_play_stats(x, types)
  path <- withr::local_tempfile(fileext = ".parquet")
  # Nothing pulled, nothing published: the empty typed table.
  seeded <- splice_games(NULL, build, path, "gameId")
  expect_equal(nrow(seeded), 0L)
  arrow::write_parquet(seeded, path)
  # A pulled game is added.
  raw <- unnest_clock(mk_play_stats_raw())
  pulled <- splice_games(raw, build, path, "gameId")
  expect_equal(nrow(pulled), 2L)
  arrow::write_parquet(pulled, path)
  # Not pulled (or an empty pull): the published file is kept as is.
  expect_equal(nrow(splice_games(NULL, build, path, "gameId")), 2L)
  expect_equal(nrow(splice_games(tibble::tibble(), build, path, "gameId")), 2L)
  # A new game is appended; a re-pulled game replaces its own rows.
  other <- dplyr::mutate(raw, gameId = 402L, playId = "40210")
  revised <- dplyr::mutate(raw, stat = c(12L, 1L))
  out <- splice_games(dplyr::bind_rows(revised, other), build, path, "gameId")
  expect_equal(nrow(out), 4L)
  expect_equal(out$stat[out$gameId == 401L], c(12, 1))
})

test_that("splice_games keys on the named column and refuses a schema change", {
  path <- withr::local_tempfile(fileext = ".parquet")
  build <- \(x) {
    x %||% tibble::tibble(game_identifier = integer(), v = integer())
  }
  arrow::write_parquet(
    tibble::tibble(game_identifier = 1:2, v = c(10L, 20L)),
    path
  )
  out <- splice_games(
    tibble::tibble(game_identifier = 2L, v = 99L),
    build,
    path,
    "game_identifier"
  )
  expect_equal(out$v[order(out$game_identifier)], c(10L, 99L))
  expect_error(
    splice_games(
      tibble::tibble(game_identifier = 2L, w = 1L),
      build,
      path,
      "game_identifier"
    ),
    "do not match"
  )
})

test_that("play_stats_games_to_pull: new games now, past on demand", {
  d <- as.Date("2026-11-15")
  plays_games <- tibble::tibble(
    season = c(2026L, 2026L, 2026L, 2025L),
    gameId = c(1L, 2L, 3L, 9L)
  )
  # Games 1 and 2 are published, so only game 3 is pulled.
  expect_equal(
    play_stats_games_to_pull(2026L, plays_games, c(1L, 2L), date = d),
    3L
  )
  # Nothing published yet: the whole season so far.
  expect_equal(
    play_stats_games_to_pull(2026L, plays_games, NULL, date = d),
    c(1L, 2L, 3L)
  )
  # A past season only with the backfill flag.
  expect_length(
    play_stats_games_to_pull(2025L, plays_games, NULL, date = d),
    0L
  )
  expect_equal(
    play_stats_games_to_pull(
      2025L,
      plays_games,
      NULL,
      backfill = TRUE,
      date = d
    ),
    9L
  )
})

test_that("refresh_config is opt-in and refuses a full-window backfill", {
  expect_false(refresh_config("true", "", "false")$backfill)
  expect_false(refresh_config("false", "", "true")$backfill)
  expect_error(refresh_config("true", "", "true"), "full season window")
  expect_true(refresh_config("true", "2025", "true")$backfill)
  expect_true(refresh_config("TRUE")$enabled)
  expect_false(refresh_config("false")$enabled)
})

test_that("contract_play_stats passes when empty and guards the pull", {
  plays <- mk_plays()
  types <- mk_play_stat_types()
  roster <- tibble::tibble(playerId = c("5327659", "5141629"))
  empty <- clean_play_stats(NULL, types)
  expect_true(pointblank::all_passed(
    contract_play_stats(empty, plays, roster, stop_on_fail = FALSE)
  ))
  ps <- clean_play_stats(unnest_clock(mk_play_stats_raw()), types)
  expect_true(pointblank::all_passed(
    contract_play_stats(ps, plays, roster, stop_on_fail = FALSE)
  ))
  # Athlete ids outside the roster namespace.
  expect_false(pointblank::all_passed(
    contract_play_stats(
      ps,
      plays,
      tibble::tibble(playerId = "1"),
      stop_on_fail = FALSE
    )
  ))
  # A game at the 2,000-row cap looks truncated.
  capped <- tibble::tibble(
    gameId = 401L,
    season = 2026L,
    playId = "40111",
    athleteId = "5327659",
    statTypeId = rep(c(7L, 6L), 1000L),
    statType = "Rush",
    stat = 1
  ) |>
    dplyr::mutate(athleteId = as.character(dplyr::row_number()))
  expect_false(pointblank::all_passed(
    contract_play_stats(
      capped,
      plays,
      tibble::tibble(playerId = capped$athleteId),
      stop_on_fail = FALSE
    )
  ))
})

test_that("contract_schema checks the play dimensions' keys and size", {
  full <- dict_rows("play_types", n = 40L)
  expect_true(passes(full, "play_types"))
  expect_false(passes(dict_rows("play_types", n = 3L), "play_types"))
  expect_false(passes(dplyr::mutate(full, id = 1L), "play_types"))
  expect_false(passes(dplyr::mutate(full, text = NA_character_), "play_types"))
  expect_true(passes(dict_rows("play_stat_types", n = 25L), "play_stat_types"))
  expect_false(passes(dict_rows("play_stat_types", n = 24L), "play_stat_types"))
})

test_that("clean_plays normalizes CFBD's out-of-range situations", {
  raw <- ingest_flatten_plays(mk_plays_raw(), 2010L, 1L, "regular")
  raw$down <- c(-1L, 5L, 2L)
  raw$yardsToGoal <- c(65L, 238L, -22L)
  raw$period <- c(0L, 1L, 6L)
  raw$clock_minutes <- c(58L, 14L, 0L)
  out <- clean_plays(raw, mk_play_types())
  # -1 is the pre-2014 code for a non-scrimmage play, the later 0.
  expect_equal(out$down, c(0L, NA, 2L))
  expect_equal(out$yardsToGoal, c(65L, NA, NA))
  expect_equal(out$period, c(NA, 1L, 6L))
  expect_equal(out$clock_minutes, c(NA, 14L, 0L))
})

test_that("the play-stats contract gates a lazy table like an in-memory one", {
  skip_if_not_installed("arrow")
  plays <- mk_plays()
  types <- mk_play_stat_types()
  ps <- clean_play_stats(unnest_clock(mk_play_stats_raw()), types)
  roster <- tibble::tibble(playerId = c("5327659", "5141629"))
  expect_true(pointblank::all_passed(
    contract_play_stats(
      as_lazy(ps),
      as_lazy(plays),
      roster,
      stop_on_fail = FALSE
    )
  ))
  expect_false(pointblank::all_passed(
    contract_play_stats(
      as_lazy(ps),
      as_lazy(plays[0, ]),
      roster,
      stop_on_fail = FALSE
    )
  ))
})
