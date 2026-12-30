# Shared by test-zero-rows.R and data-raw/discover-zero-rows.R (F30, #274):
# how a registry row's inputs are built and how its function is called.

# A registry input: a fixture name, or `@<R expression>` evaluated in the
# package namespace for a scalar (`@2019:2025`) or a table the callers derive
# (`@membership_coaches(load_fixture("fact_membership_season"), ...)`).
zero_row_input <- function(spec) {
  out <- if (startsWith(spec, "@")) {
    eval(parse(text = substring(spec, 2L)), envir = asNamespace("cfb2nfl"))
  } else {
    load_fixture(spec)
  }
  if (is.data.frame(out) || inherits(out, c("Dataset", "arrow_dplyr_query"))) {
    dplyr::collect(out)
  } else {
    out
  }
}

# Every table input emptied; scalars stay.
zero_row_empty <- function(inputs) {
  lapply(inputs, \(o) if (is.data.frame(o)) o[0, , drop = FALSE] else o)
}

# A caller f(x, rest) with `x` as the first argument and `rest` named. A
# dbplyr builder (decision 0081) runs as its callers run it, through
# compute_derived(), since its window functions need a lazy table.
zero_row_caller <- function(f) {
  first <- names(formals(f))[1]
  lazy <- any(grepl("dbplyr::", deparse(body(f)), fixed = TRUE))
  function(x, rest = list()) {
    args <- c(stats::setNames(list(x), first), rest)
    if (lazy) {
      do.call(compute_derived, c(list(f), args))
    } else {
      do.call(f, args)
    }
  }
}
