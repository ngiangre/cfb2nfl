# Zero rows in, zero rows out with the same columns (F30, #274). One test per
# row of inst/design-contract.csv, written by data-raw/discover-zero-rows.R:
# the function, the fixture its callers pass as its first argument, and the
# input for any other required argument (`other_arguments`, `arg=fixture` or
# `arg=@<expression>` pairs separated by `;`; see helper-zero-rows.R).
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
  # Split each pair at its first `=`: an expression may hold more.
  pairs <- strsplit(spec, ";", fixed = TRUE)[[1]]
  stats::setNames(sub("^[^=]*=", "", pairs), sub("=.*", "", pairs))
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
  used <- used[!startsWith(used, "@")]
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
      skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
      call <- zero_row_caller(get(fn, envir = asNamespace("cfb2nfl")))
      rest <- lapply(others, zero_row_input)
      g <- \(x) call(x, rest)
      full <- zero_row_input(fixture)
      # The fixture must be a real input: the function runs on it ...
      some <- expect_no_warning(suppressMessages(g(full)))
      # min()/max() over dplyr's empty prototype may warn; the contract here
      # is the columns.
      # Zero rows in means every table input is empty.
      none <- zero_row_empty(rest)
      empty <- suppressMessages(suppressWarnings(
        call(full[0, , drop = FALSE], none)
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
