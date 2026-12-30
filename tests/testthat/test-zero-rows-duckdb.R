# Zero rows in, zero rows out for the functions that read the bundle through
# a connection (F30, #274): the same reader on fixture_duckdb() and on its
# empty twin, fixture_duckdb(empty = TRUE), gives the same columns, and zero
# rows from the empty one.
skip_if_not_installed("duckdb")
skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")

with_bundles <- function(code) {
  full <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  none <- DBI::dbConnect(
    duckdb::duckdb(),
    fixture_duckdb(empty = TRUE),
    read_only = TRUE
  )
  on.exit({
    DBI::dbDisconnect(full, shutdown = TRUE)
    DBI::dbDisconnect(none, shutdown = TRUE)
  })
  code(full, none)
}
expect_zero_rows_like <- function(empty, some) {
  empty <- dplyr::collect(empty)
  some <- dplyr::collect(some)
  expect_gt(nrow(some), 0L)
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(some))
}

test_that("the empty fixture bundle has every table and view, with zero rows", {
  with_bundles(\(full, none) {
    expect_setequal(DBI::dbListTables(none), DBI::dbListTables(full))
    n <- DBI::dbGetQuery(none, "SELECT COUNT(*) AS n FROM fact_game")$n
    expect_identical(as.integer(n), 0L)
  })
})

test_that("play_log_names and team_display keep their columns on zero rows", {
  with_bundles(\(full, none) {
    ids <- DBI::dbGetQuery(
      full,
      "SELECT identifier_value FROM dimension_identifier LIMIT 5"
    )$identifier_value
    expect_zero_rows_like(play_log_names(none, ids), play_log_names(full, ids))
    expect_zero_rows_like(team_display(none), team_display(full))
  })
})

test_that("stat_reporting_cells keeps its columns on zero rows", {
  with_bundles(\(full, none) {
    expect_zero_rows_like(
      stat_reporting_cells(none),
      stat_reporting_cells(full)
    )
  })
})

test_that("the semantic-view readers keep their columns on zero rows", {
  with_bundles(\(full, none) {
    expect_zero_rows_like(tbl_college_roster(none), tbl_college_roster(full))
    expect_zero_rows_like(tbl_roster_enrolled(none), tbl_roster_enrolled(full))
    expect_zero_rows_like(tbl_team_draft(none), tbl_team_draft(full))
    expect_zero_rows_like(tbl_team_season(none), tbl_team_season(full))
  })
})
