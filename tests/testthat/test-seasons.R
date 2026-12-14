# Season calendar and the CFB2NFL_REFRESH_SEASONS selector (decision 0034).
# Pure date and string logic: no API calls, no network.

test_that("current_season flips on August 1, not earlier or later", {
  expect_identical(current_season(as.Date("2026-01-15")), 2025L)
  expect_identical(current_season(as.Date("2026-07-31")), 2025L)
  expect_identical(current_season(as.Date("2026-08-01")), 2026L)
  expect_identical(current_season(as.Date("2026-12-31")), 2026L)
})

test_that("January bowls belong to the prior season", {
  # The national championship is played in mid-January.
  expect_identical(current_season(as.Date("2027-01-11")), 2026L)
})

test_that("draft_season flips on May 1, the day after the late-April draft", {
  expect_identical(draft_season(as.Date("2026-01-15")), 2025L)
  expect_identical(draft_season(as.Date("2026-04-30")), 2025L)
  expect_identical(draft_season(as.Date("2026-05-01")), 2026L)
  expect_identical(draft_season(as.Date("2026-12-31")), 2026L)
})

test_that("draft_season differs from current_season only from May to July", {
  for (d in c("2026-05-01", "2026-06-15", "2026-07-31")) {
    expect_identical(draft_season(as.Date(d)), 2026L)
    expect_identical(current_season(as.Date(d)), 2025L)
  }
  for (d in c("2026-08-01", "2026-11-05", "2027-01-15", "2027-04-30")) {
    expect_identical(draft_season(as.Date(d)), current_season(as.Date(d)))
  }
})

test_that("refresh_season_for maps each source group on its calendar", {
  jan <- as.Date("2026-01-15")
  # CFB season data is the season that ended in December.
  expect_identical(refresh_season_for("games", jan), 2025L)
  expect_identical(refresh_season_for("roster", jan), 2025L)
  # Recruiting is the class enrolled in the current CFB season.
  expect_identical(refresh_season_for("recruiting", jan), 2025L)
  # Draft-keyed sources: the draft has not happened yet in January.
  expect_identical(refresh_season_for("picks", jan), 2025L)
  expect_identical(refresh_season_for("nfl_draft_picks", jan), 2025L)
  # NFL seasons run September to February, keyed by starting year.
  expect_identical(refresh_season_for("nfl_player_stats", jan), 2025L)

  apr30 <- as.Date("2026-04-30")
  expect_identical(refresh_season_for("picks", apr30), 2025L)
  expect_identical(refresh_season_for("games", apr30), 2025L)

  may1 <- as.Date("2026-05-01")
  expect_identical(refresh_season_for("picks", may1), 2026L)
  expect_identical(refresh_season_for("combine", may1), 2026L)
  expect_identical(refresh_season_for("games", may1), 2025L)

  dec31 <- as.Date("2026-12-31")
  expect_identical(refresh_season_for("games", dec31), 2026L)
  expect_identical(refresh_season_for("recruiting", dec31), 2026L)
})

test_that("refresh_season_for rejects unknown or non-season sources", {
  expect_error(refresh_season_for("teams"), "Unknown season-keyed source")
  expect_error(refresh_season_for(c("games", "roster")), "single source name")
  expect_error(refresh_season_for(NA_character_), "single source name")
})

test_that("an unset or empty selector is the full window to the current season", {
  d <- as.Date("2026-11-05")
  expect_identical(refresh_seasons("", source = "games", date = d), 2010:2026)
  expect_identical(refresh_seasons(NA, source = "games", date = d), 2010:2026)
  expect_identical(refresh_seasons(NULL, source = "games", date = d), 2010:2026)
  # Recruiting's window runs to the enrolled class, not the incoming one.
  expect_identical(
    refresh_seasons("", source = "recruiting", date = d),
    2010:2026
  )
  # The env var is read when the spec is not given.
  withr::with_envvar(
    c(CFB2NFL_REFRESH_SEASONS = NA),
    expect_identical(refresh_seasons(source = "games", date = d), 2010:2026)
  )
})

test_that("the selector accepts current, a single year, a range and a list", {
  d <- as.Date("2026-11-05")
  expect_identical(
    refresh_seasons("current", source = "games", date = d),
    2026L
  )
  expect_identical(
    refresh_seasons("current", source = "recruiting", date = d),
    2026L
  )
  expect_identical(refresh_seasons("2024", source = "games", date = d), 2024L)
  expect_identical(
    refresh_seasons("2010:2012", source = "games", date = d),
    2010:2012
  )
  expect_identical(
    refresh_seasons("2021,2023:2024", source = "games", date = d),
    c(2021L, 2023L, 2024L)
  )
  # Whitespace, duplicates and out-of-order tokens are normalised.
  expect_identical(
    refresh_seasons(" 2024 , 2022 ,2024", source = "games", date = d),
    c(2022L, 2024L)
  )
  expect_identical(
    refresh_seasons("current,2024", source = "games", date = d),
    c(2024L, 2026L)
  )
})

test_that("the selector follows the source's calendar, not a fixed window", {
  # On 2026-01-15 the CFB window ends at 2025, so 2026 is out of window.
  jan <- as.Date("2026-01-15")
  expect_identical(
    refresh_seasons("current", source = "games", date = jan),
    2025L
  )
  expect_warning(
    out <- refresh_seasons("2025,2026", source = "games", date = jan),
    "Dropping seasons"
  )
  expect_identical(out, 2025L)
})

test_that("seasons outside the window are dropped with a warning", {
  d <- as.Date("2026-11-05")
  expect_warning(
    out <- refresh_seasons("2025,2027", source = "games", date = d),
    "Dropping seasons outside"
  )
  expect_identical(out, 2025L)

  expect_warning(
    out <- refresh_seasons(
      "2005:2011",
      source = "games",
      min_season = 2010L,
      date = d
    ),
    "Dropping seasons outside"
  )
  expect_identical(out, 2010:2011)
})

test_that("a selector that clamps to nothing is an error", {
  d <- as.Date("2026-11-05")
  expect_error(
    suppressWarnings(refresh_seasons("2027", source = "games", date = d)),
    "selects no season"
  )
  expect_error(
    suppressWarnings(refresh_seasons("2000", source = "games", date = d)),
    "selects no season"
  )
})

test_that("invalid selector strings abort with a helpful message", {
  d <- as.Date("2026-11-05")
  expect_error(
    refresh_seasons("abc", source = "games", date = d),
    "Unrecognized token"
  )
  expect_error(
    refresh_seasons("2024-2025", source = "games", date = d),
    "Unrecognized token"
  )
  expect_error(
    refresh_seasons("20240", source = "games", date = d),
    "Unrecognized token"
  )
  expect_error(
    refresh_seasons("2024 2025", source = "games", date = d),
    "Unrecognized token"
  )
  expect_error(
    refresh_seasons("2025:2021", source = "games", date = d),
    "runs backwards"
  )
  expect_error(
    refresh_seasons("2021,,2023", source = "games", date = d),
    "Empty token"
  )
  expect_error(
    refresh_seasons("2021,", source = "games", date = d),
    "Empty token"
  )
  expect_error(
    refresh_seasons(c("2024", "2025"), source = "games", date = d),
    "single string"
  )
  expect_error(
    refresh_seasons(list(2024), source = "games", date = d),
    "single string"
  )
})

test_that("bad arguments to the selector are rejected", {
  d <- as.Date("2026-11-05")
  expect_error(
    refresh_seasons("", source = "teams", date = d),
    "Unknown season-keyed source"
  )
  expect_error(
    refresh_seasons(
      "",
      source = "games",
      min_season = c(2010L, 2011L),
      date = d
    ),
    "single year"
  )
  expect_error(
    refresh_seasons("", source = "games", min_season = 2030L, date = d),
    "empty"
  )
})

# ---- season splice (decision 0034) -------------------------------------------

splice_fixture <- function(dir) {
  path <- file.path(dir, "t.parquet")
  arrow::write_parquet(
    tibble::tibble(season = c(2024L, 2024L, 2025L, 2025L), x = c(1, 2, 3, 4)),
    path
  )
  path
}

test_that("splice_seasons replaces only the refreshed seasons", {
  path <- splice_fixture(withr::local_tempdir())
  fresh <- tibble::tibble(season = c(2025L, 2025L, 2025L), x = c(30, 40, 50))
  out <- splice_seasons(fresh, path, "season", 2025L)
  expect_equal(sort(out$x), c(1, 2, 30, 40, 50))
  expect_equal(sum(out$season == 2024L), 2L)
})

test_that("splice_seasons drops fresh rows outside the refreshed seasons", {
  # A builder that recomputes the full history must not re-append the other
  # seasons (decision 0073: the doubled statistic_team_game).
  path <- splice_fixture(withr::local_tempdir())
  fresh <- tibble::tibble(
    season = c(2024L, 2024L, 2025L, 2025L, 2025L),
    x = c(1, 2, 30, 40, 50)
  )
  out <- splice_seasons(fresh, path, "season", 2025L)
  expect_equal(sort(out$x), c(1, 2, 30, 40, 50))
})

test_that("splice_seasons adds a new season and keeps column order", {
  path <- splice_fixture(withr::local_tempdir())
  fresh <- tibble::tibble(x = 9, season = 2026L)
  out <- splice_seasons(fresh, path, "season", 2026L)
  expect_equal(names(out), c("season", "x"))
  expect_equal(nrow(out), 5L)
})

test_that("splice_seasons returns the fresh table on a full refresh", {
  fresh <- tibble::tibble(season = 2010L, x = 1)
  expect_identical(
    splice_seasons(
      fresh,
      "does-not-exist.parquet",
      "season",
      2010L,
      full = TRUE
    ),
    fresh
  )
})

test_that("splice_seasons refuses to run without the published file", {
  expect_error(
    splice_seasons(
      tibble::tibble(season = 2025L),
      "nope.parquet",
      "season",
      2025L
    ),
    "data-latest"
  )
})

test_that("splice_seasons refuses a schema change", {
  path <- splice_fixture(withr::local_tempdir())
  fresh <- tibble::tibble(season = 2025L, x = 1, y = 2)
  expect_error(splice_seasons(fresh, path, "season", 2025L), "full refresh")
})

test_that("splice_seasons refuses a truncated pull", {
  path <- splice_fixture(withr::local_tempdir())
  fresh <- tibble::tibble(season = 2025L, x = 1)
  # 1 of 2 published rows is exactly the 50% floor: allowed.
  expect_equal(nrow(splice_seasons(fresh, path, "season", 2025L)), 3L)
  expect_error(
    splice_seasons(fresh, path, "season", 2025L, min_ratio = 0.75),
    "shrank"
  )
  # Refreshing a season that returns no rows at all is a truncation.
  expect_error(
    splice_seasons(
      tibble::tibble(season = integer(), x = double()),
      path,
      "season",
      2024L
    ),
    "shrank"
  )
})

test_that("splice_seasons re-dedupes recruiting to one row per athlete", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "r.parquet")
  old <- tibble::tibble(
    playerId = c("a", "b"),
    hs_class = c(2025L, 2026L),
    stars = c(3L, 3L),
    rating = c(0.85, 0.80)
  )
  arrow::write_parquet(old, path)
  # "a" reappears in the refreshed 2026 class with a higher rating.
  fresh <- tibble::tibble(
    playerId = c("a", "b"),
    hs_class = c(2026L, 2026L),
    stars = c(4L, 3L),
    rating = c(0.90, 0.81)
  )
  out <- splice_seasons(
    fresh,
    path,
    "hs_class",
    2026L,
    dedupe = clean_recruiting_duplicates
  )
  expect_equal(nrow(out), 2L)
  expect_equal(out$rating[out$playerId == "a"], 0.90)
  expect_equal(out$rating[out$playerId == "b"], 0.81)
})

test_that("splice_seasons within = 'role' replaces only that role's seasons", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "fact.parquet")
  arrow::write_parquet(
    tibble::tibble(
      season = rep(c(2024L, 2025L), each = 2L),
      role = rep(c("college_player", "college_head_coach"), 2L),
      value = c(1, 11, 2, 12)
    ),
    path
  )
  out <- splice_seasons(
    tibble::tibble(
      season = c(2025L, 2025L),
      role = "college_player",
      value = c(20, 21)
    ),
    path,
    "season",
    2025L,
    within = "role"
  )
  expect_equal(nrow(out), 5L)
  expect_equal(
    out$value[out$season == 2025L & out$role == "college_player"],
    c(20, 21)
  )
  expect_equal(
    out$value[out$season == 2025L & out$role == "college_head_coach"],
    12
  )
  expect_equal(out$value[out$season == 2024L], c(1, 11))
})

test_that("splice_seasons within = 'role' guards each role separately", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "fact.parquet")
  arrow::write_parquet(
    tibble::tibble(
      season = 2025L,
      role = c("college_player", "college_player", "college_head_coach"),
      value = c(1, 2, 3)
    ),
    path
  )
  # college_head_coach is not in the fresh pull, so it is not a refreshed group:
  # it is carried over, not treated as a shrunken season.
  expect_no_error(
    splice_seasons(
      tibble::tibble(season = 2025L, role = "college_player", value = 9),
      path,
      "season",
      2025L,
      within = "role"
    )
  )
  # A role that is refreshed and comes back truncated is refused.
  expect_error(
    splice_seasons(
      tibble::tibble(season = 2025L, role = "college_player", value = 9),
      path,
      "season",
      2025L,
      within = "role",
      min_ratio = 0.75
    ),
    "shrank"
  )
  # One row of two is exactly the floor for the refreshed role.
  out <- splice_seasons(
    tibble::tibble(season = 2025L, role = "college_player", value = 9),
    path,
    "season",
    2025L,
    within = "role"
  )
  expect_equal(nrow(out), 2L)
  expect_equal(out$value[out$role == "college_head_coach"], 3)
})

test_that("splice_seasons within = 'role' refuses a schema change and keeps other seasons", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "fact.parquet")
  arrow::write_parquet(
    tibble::tibble(season = 2025L, role = "college_player", value = 1),
    path
  )
  expect_error(
    splice_seasons(
      tibble::tibble(
        season = 2025L,
        role = "college_player",
        value = 1,
        extra = 2
      ),
      path,
      "season",
      2025L,
      within = "role"
    ),
    "full refresh"
  )
})

test_that("splice_seasons within = 'role' does not shrink an absent role", {
  dir <- withr::local_tempdir()
  path <- file.path(dir, "fact.parquet")
  arrow::write_parquet(
    tibble::tibble(
      season = c(2024L, 2025L),
      role = "national_football_league_player",
      value = c(1, 2)
    ),
    path
  )
  # Refreshing 2024 for a role with no fresh rows must not delete it.
  out <- splice_seasons(
    tibble::tibble(
      season = 2025L,
      role = "national_football_league_player",
      value = 20
    ),
    path,
    "season",
    2025L,
    within = "role"
  )
  expect_equal(nrow(out), 2L)
})

test_that("refresh_is_full distinguishes the full window from a slice", {
  d <- as.Date("2026-11-05")
  expect_true(refresh_is_full("", "roster", date = d))
  expect_true(refresh_is_full("2010:2026", "roster", date = d))
  expect_false(refresh_is_full("current", "roster", date = d))
  expect_true(refresh_is_full("2010:2026", "recruiting", date = d))
  expect_false(refresh_is_full("2011:2026", "recruiting", date = d))
})

test_that("play-level NFL sources follow the selector inside their 2022 window", {
  d <- as.Date("2026-11-22")
  expect_identical(nfl_refresh_seasons("", "nfl_pbp", date = d), 2022:2026)
  expect_identical(nfl_refresh_seasons("current", "nfl_pbp", date = d), 2026L)
  expect_identical(
    nfl_refresh_seasons("2021:2023", "nfl_snap_counts", date = d),
    2022:2023
  )
  # A college backfill of earlier seasons skips the NFL sources, no abort.
  expect_identical(
    nfl_refresh_seasons("2015", "nfl_rosters_weekly", date = d),
    integer(0)
  )
  expect_no_warning(nfl_refresh_seasons("2010:2021", "nfl_pbp", date = d))
  expect_error(nfl_refresh_seasons("abc", "nfl_pbp", date = d), "Unrecognized")
})

test_that("nfl_refresh_is_full is the whole 2022-to-current NFL window", {
  d <- as.Date("2026-11-22")
  expect_true(nfl_refresh_is_full("", "nfl_pbp", date = d))
  expect_true(nfl_refresh_is_full("2010:2026", "nfl_pbp", date = d))
  expect_false(nfl_refresh_is_full("current", "nfl_pbp", date = d))
  expect_false(nfl_refresh_is_full("2015", "nfl_pbp", date = d))
})

test_that("play-level NFL sources take the NFL calendar", {
  for (s in nfl_play_sources) {
    expect_identical(refresh_source_group(s), "nfl")
  }
  # The Super Bowl in February still belongs to the prior season.
  expect_identical(
    nfl_refresh_seasons("current", "nfl_pbp", date = as.Date("2027-03-10")),
    2026L
  )
})

test_that("estimate_refresh_calls counts calls per endpoint", {
  games <- tibble::tibble(
    season = c(2025L, 2025L, 2025L, 2026L, 2026L),
    seasonType = c("regular", "regular", "postseason", "regular", "regular"),
    week = c(1L, 2L, 1L, 1L, 2L),
    completed = c(TRUE, TRUE, TRUE, TRUE, FALSE)
  )
  seasons <- list(
    games = 2026L,
    player_stats = 2026L,
    roster = 2026L,
    recruiting = 2027L
  )
  est <- estimate_refresh_calls(seasons, games)
  expect_equal(est[["games"]], 2L)
  expect_equal(est[["game_team_stats"]], 1L)
  expect_equal(est[["plays"]], 1L)
  expect_equal(est[["play_stats"]], 0L)
  expect_equal(est[["total"]], 2L + 1L + 1L + 1L + 1L + 1L + 1L + 5L)
  # The opt-in per-game play-stats pull costs one call per game.
  est_ps <- estimate_refresh_calls(seasons, games, play_stats_games = 120L)
  expect_equal(est_ps[["total"]] - est[["total"]], 120L)
  # An unpublished season assumes the default week count.
  est_new <- estimate_refresh_calls(
    list(
      games = 2027L,
      player_stats = 2027L,
      roster = 2027L,
      recruiting = 2028L
    ),
    games,
    default_weeks = 15L
  )
  expect_equal(est_new[["game_player_stats"]], 15L)
})

test_that("contract_season_coverage flags a missing season", {
  ok <- contract_season_coverage(
    list(roster = c(2024L, 2025L, 2026L)),
    required = list(roster = 2024:2025),
    stop_on_fail = FALSE
  )
  expect_true(pointblank::all_passed(ok))
  gap <- contract_season_coverage(
    list(roster = c(2024L, 2026L)),
    required = list(roster = 2024:2025),
    stop_on_fail = FALSE
  )
  expect_false(pointblank::all_passed(gap))
})

test_that("required_seasons stops before each source's current season", {
  r <- required_seasons(c("roster", "recruiting"), date = as.Date("2026-11-05"))
  expect_equal(range(r$roster), c(2010L, 2025L))
  expect_equal(range(r$recruiting), c(2010L, 2025L))
})

test_that("splice_nfl_play keeps the published table when no NFL season is selected", {
  withr::local_envvar(CFB2NFL_REFRESH_SEASONS = "2015")
  expect_null(splice_nfl_play(
    tibble::tibble(),
    identity,
    "nfl_pbp",
    tempfile(fileext = ".parquet")
  ))
})

test_that("splice_nfl_play rebuilds on the full NFL window", {
  withr::local_envvar(CFB2NFL_REFRESH_SEASONS = "")
  fresh <- tibble::tibble(season = 2022:2026, x = 1:5)
  # Full window: no published file needed, the fresh table is the table.
  expect_identical(
    splice_nfl_play(fresh, identity, "nfl_pbp", tempfile(fileext = ".parquet")),
    fresh
  )
})

test_that("nfl_play_row_counts counts each published table's seasons", {
  skip_if_not_installed("arrow")
  dir <- withr::local_tempdir()
  arrow::write_parquet(
    data.frame(season = c(2025L, 2025L, 2026L)),
    file.path(dir, "national_football_league_play_by_play.parquet")
  )
  arrow::write_parquet(
    data.frame(season = c(2025L, 2026L, 2026L)),
    file.path(dir, "fact_membership_week.parquet")
  )
  out <- nfl_play_row_counts(dir)
  expect_identical(
    out$table,
    c(
      "national_football_league_play_by_play",
      "national_football_league_play_by_play",
      "fact_membership_week",
      "fact_membership_week"
    )
  )
  expect_identical(out$rows, c(2L, 1L, 1L, 2L))
  expect_identical(nrow(nfl_play_row_counts(withr::local_tempdir())), 0L)
})

test_that("refresh_nfl_statistic_player_game splices the NFL seasons", {
  skip_if_not_installed("arrow")
  withr::local_dir(withr::local_tempdir())
  dir.create("data")
  # The college side contributes nothing; the snap-count side is the NFL grain.
  snaps <- data.frame(
    game_id = c("2025_01_GB_CHI", "2026_01_GB_CHI"),
    pfr_game_id = c("2025_01_GB_CHI", "2026_01_GB_CHI"),
    season = c(2025L, 2026L),
    game_type = "REG",
    week = 1L,
    player = "Za'Darius Smith",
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
  )
  arrow::write_parquet(snaps, "data/nfl_snap_counts.parquet")
  old <- data.frame(
    game_identifier = "1",
    season = 2025L,
    league = "college_football_data",
    statistic_category = "passing",
    statistic = "pass_yards",
    identifier_namespace = "college_football_data_athlete",
    identifier_value = "1",
    statistic_value = 300
  )
  arrow::write_parquet(old, "data/statistic_player_game.parquet")

  out <- refresh_nfl_statistic_player_game(
    "data/statistic_player_game.parquet",
    2026
  )
  expect_setequal(
    unique(out$league),
    c("college_football_data", "national_football_league")
  )
  expect_true(2026L %in% out$season[out$league == "national_football_league"])
})
