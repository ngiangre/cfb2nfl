test_that("nflverse fixtures ship with the repo and load as tibbles", {
  picks <- load_fixture("nfl_draft_picks")
  expect_s3_class(picks, "tbl_df")
  expect_gt(nrow(picks), 0L)
  expect_true(all(c("season", "round", "pick", "gsis_id") %in% names(picks)))
})

test_that("an unknown fixture names what is available", {
  expect_error(load_fixture("no_such_table"), "Available here")
})

test_that("CFBD fixtures cover the running cast when built locally", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  # The cast, plus the few teammates `fixture_cast_extra` adds in make-fixtures.R.
  played <- load_fixture("outcomes")$playerId
  expect_true(all(running_cast() %in% played))
  expect_lte(length(setdiff(played, running_cast())), 4L)
})

test_that("fixture_duckdb holds the bundle's tables", {
  con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  expect_true("nfl_snap_counts" %in% DBI::dbListTables(con))
})

test_that("the widened cast gives the involvement and signing builders rows", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  signed <- explorer_udfa_signings(
    load_fixture("outcomes"),
    membership_nfl_roster(load_fixture("fact_membership_season")),
    tibble::tibble(nfl_team = character(), city = character())
  )
  expect_gt(nrow(signed), 1L)
  expect_false(anyNA(signed$udfa_team))

  con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  # 2024 Miami: the play log and CFBD's jersey-style text both start there.
  scr <- game_scrimmage(game_plays(con, 401635589L))
  epa <- game_epa_model(
    scr,
    game_ep_fit(DBI::dbGetQuery(con, "SELECT * FROM plays"))
  )
  game <- game_involvement(
    con,
    401635589L,
    2024L,
    epa,
    c("Miami", "Florida A&M")
  )
  expect_gt(nrow(game$involvement), 0L)
  expect_true("Play-stats log" %in% game$involvement$source)
  expect_gt(nrow(season_involvement(con, 2024L)$involvement), 0L)
})
