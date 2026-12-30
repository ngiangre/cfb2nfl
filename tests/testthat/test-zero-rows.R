# Zero rows in, zero rows out with the same columns (F30, #274). One test per
# row of inst/design-contract.csv, written by data-raw/discover-zero-rows.R:
# the function, a real fixture, and the argument the fixture is passed as.
registry <- utils::read.csv(
  app_sys("design-contract.csv"),
  stringsAsFactors = FALSE,
  check.names = FALSE
)

test_that("every registry row names a function and a fixture", {
  expect_true(all(vapply(
    registry[["function"]],
    exists,
    NA,
    envir = asNamespace("cfb2nfl")
  )))
  expect_true(all(registry$fixture %in% fixture_names()))
})

for (i in seq_len(nrow(registry))) {
  local({
    fn <- registry[["function"]][i]
    fixture <- registry$fixture[i]
    test_that(paste0(fn, " keeps its columns on zero rows"), {
      f <- get(fn, envir = asNamespace("cfb2nfl"))
      full <- dplyr::collect(load_fixture(fixture))
      # The fixture must be a real input: the function runs on it ...
      some <- expect_no_warning(suppressMessages(f(full)))
      # min()/max() over dplyr's empty prototype may warn; the contract here
      # is the columns.
      empty <- suppressWarnings(f(full[0, , drop = FALSE]))
      expect_s3_class(empty, "data.frame")
      expect_identical(nrow(empty), 0L)
      expect_identical(names(empty), names(some))
      # ... and reads it: with every column renamed, the answer changes (a
      # fixture it never reads would pass the checks above with NULL columns).
      blind <- full
      names(blind) <- paste0("zz_", names(full))
      blind_out <- tryCatch(
        suppressMessages(suppressWarnings(f(blind))),
        error = \(e) e
      )
      expect_false(identical(blind_out, some))
    })
  })
}
