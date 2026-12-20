# The example queries frozen from inst/data-model.md (2026-12-03) keep
# running as the data model changes (F26 slice 1). A dropped table that a
# query still joins fails here before a reader hits it.

fixture <- checkout_path(
  "tests",
  "testthat",
  "fixtures",
  "data-model-queries-2026-12-03.sql"
)
# A NULL fixture means no source checkout (R CMD check): skip the file.
skip_if(is.null(fixture), "no source checkout (R CMD check)")

queries <- function() {
  text <- readLines(fixture, warn = FALSE)
  text <- text[!startsWith(text, "--")]
  block <- paste(text, collapse = "\n")
  # One statement per semicolon-terminated chunk.
  parts <- strsplit(block, ";\\s*(\n|$)")[[1]]
  parts[nzchar(trimws(parts))]
}

referenced_tables <- function(sql) {
  m <- regmatches(
    sql,
    gregexec(
      "(?i)\\b(?:FROM|JOIN)\\s+([A-Za-z_][A-Za-z0-9_]*)",
      sql,
      perl = TRUE
    )
  )
  refs <- unique(unlist(lapply(m, function(x) if (length(x)) x[2, ] else NULL)))
  # A CTE name is not a table.
  ctes <- regmatches(
    sql,
    gregexec(
      "(?i)\\bWITH\\s+([A-Za-z_][A-Za-z0-9_]*)\\s+AS\\s*\\(",
      sql,
      perl = TRUE
    )
  )
  cte_names <- unique(unlist(lapply(ctes, function(x) {
    if (length(x)) x[2, ] else NULL
  })))
  setdiff(refs, cte_names)
}

run_query <- function(con, sql) {
  out <- tryCatch(DBI::dbGetQuery(con, sql), error = identity)
  if (inherits(out, "error")) {
    stop(out$message, call. = FALSE)
  }
  invisible(TRUE)
}

test_that("the frozen example queries exist and parse", {
  expect_true(file.exists(fixture))
  expect_true(length(queries()) >= 7L)
})

test_that("every query runs on the fixture bundle", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  for (sql in queries()) {
    expect_error(run_query(con, sql), NA)
  }
})

test_that("no table a frozen query references is missing from the bundle", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  tables <- DBI::dbListTables(con)
  referenced <- unique(unlist(lapply(queries(), referenced_tables)))
  missing <- setdiff(referenced, tables)
  expect_length(missing, 0L)
})

test_that("every query runs on the real bundle", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  db <- file.path(pkgload::pkg_path(), "data", "cfb2nfl.duckdb")
  skip_if_not(file.exists(db), "real DuckDB not present")
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  for (sql in queries()) {
    expect_error(run_query(con, sql), NA)
  }
})
