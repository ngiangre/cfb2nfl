# Zero rows in, zero rows out with the same columns (F30, #274). One test per
# row of inst/design-contract.csv, written by data-raw/discover-zero-rows.R:
# the function, the fixture its callers pass as its first argument, and the
# full fixtures for any other required argument (`other_arguments`,
# `arg=fixture` pairs separated by `;`).
registry <- utils::read.csv(
  app_sys("design-contract.csv"),
  stringsAsFactors = FALSE,
  check.names = FALSE,
  na.strings = character()
)
other_fixtures <- function(spec) {
  if (!nzchar(spec)) {
    return(character())
  }
  pairs <- strsplit(strsplit(spec, ";", fixed = TRUE)[[1]], "=", fixed = TRUE)
  stats::setNames(
    vapply(pairs, `[`, "", 2L),
    vapply(pairs, `[`, "", 1L)
  )
}

test_that("every registry row names a function and fixtures", {
  expect_true(all(vapply(
    registry[["function"]],
    exists,
    NA,
    envir = asNamespace("cfb2nfl")
  )))
  used <- c(
    registry$fixture,
    unlist(lapply(registry$other_arguments, other_fixtures))
  )
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  expect_true(all(used %in% fixture_names()))
})

for (i in seq_len(nrow(registry))) {
  local({
    fn <- registry[["function"]][i]
    fixture <- registry$fixture[i]
    others <- other_fixtures(registry$other_arguments[i])
    test_that(paste0(fn, " keeps its columns on zero rows"), {
      # CFBD fixtures are restored from the private release; fork PRs lack it.
      skip_if_not(
        all(c(fixture, others) %in% fixture_names()),
        "CFBD fixtures not built"
      )
      f <- get(fn, envir = asNamespace("cfb2nfl"))
      rest <- lapply(others, \(nm) dplyr::collect(load_fixture(nm)))
      g <- \(x) do.call(f, c(list(x), rest))
      full <- dplyr::collect(load_fixture(fixture))
      # The fixture must be a real input: the function runs on it ...
      some <- expect_no_warning(suppressMessages(g(full)))
      # min()/max() over dplyr's empty prototype may warn; the contract here
      # is the columns.
      # Zero rows in means every table input is empty.
      none <- lapply(rest, \(o) o[0, , drop = FALSE])
      empty <- suppressMessages(suppressWarnings(
        do.call(f, c(list(full[0, , drop = FALSE]), none))
      ))
      expect_s3_class(empty, "data.frame")
      expect_identical(nrow(empty), 0L)
      expect_identical(names(empty), names(some))
      # ... and reads it: with every column renamed, the answer changes (a
      # fixture it never reads would pass the checks above with NULL columns).
      blind <- full
      names(blind) <- paste0("zz_", names(full))
      blind_out <- tryCatch(
        suppressMessages(suppressWarnings(g(blind))),
        error = \(e) e
      )
      expect_false(identical(blind_out, some))
    })
  })
}
