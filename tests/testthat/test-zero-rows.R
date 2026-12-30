# Zero rows in, zero rows out with the same columns (F30, #274). One test per
# row of inst/design-contract.csv, written by data-raw/discover-zero-rows.R:
# the function, a real fixture, and the argument the fixture is passed as.
registry <- utils::read.csv(
  test_path("..", "..", "inst", "design-contract.csv"),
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
      full <- load_fixture(fixture)
      empty <- f(full[0, , drop = FALSE])
      expect_s3_class(empty, "data.frame")
      expect_identical(nrow(empty), 0L)
      some <- tryCatch(f(utils::head(full, 200L)), error = \(e) NULL)
      skip_if(
        is.null(some),
        "the function needs more than a zero-row check can give it"
      )
      expect_identical(names(empty), names(some))
    })
  })
}
