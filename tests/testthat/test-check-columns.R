test_that("check_columns passes tables and names what is missing", {
  df <- data.frame(a = 1, b = 2)
  expect_identical(check_columns(df, c("a", "b")), df)
  expect_error(check_columns(df, c("a", "z")), "z")
  expect_error(check_columns(1:3), "data frame")
  expect_no_error(check_columns(df[0, ], "a"))
  f <- function(data) check_columns(data, "z")
  expect_error(f(df), "data")
})

test_that("check_columns reads an Arrow schema without collecting", {
  skip_if_not_installed("arrow")
  tab <- arrow::arrow_table(a = 1, b = 2)
  expect_no_error(check_columns(tab, "a"))
  expect_error(check_columns(tab, "z"), "z")
})

test_that("check_connection accepts an open connection only", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  expect_no_error(check_connection(con))
  DBI::dbDisconnect(con)
  expect_error(check_connection(con), "connection")
  expect_error(check_connection("x"), "connection")
})
