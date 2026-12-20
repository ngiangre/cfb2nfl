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
  expect_true(all(load_fixture("outcomes")$playerId %in% running_cast()))
})

test_that("fixture_duckdb holds the bundle's tables", {
  con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  expect_true("nfl_snap_counts" %in% DBI::dbListTables(con))
})
