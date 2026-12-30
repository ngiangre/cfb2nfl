# Finds, for each compute function the design check says has no zero-row test,
# a fixture whose zero-row slice it accepts and answers with a zero-row table
# (F30, #274). Writes inst/design-contract.csv (function, fixture, argument),
# the registry tests/testthat/test-zero-rows.R replays. Run from the repo root:
#   DESIGN_CHECK_OUT=/tmp/v.csv Rscript data-raw/design-check... then this.
args <- commandArgs(trailingOnly = TRUE)
viol <- utils::read.csv(args[[1]])
pkgload::load_all(quiet = TRUE)
todo <- unique(viol$function.[viol$rule == "zero_rows"])
if (!length(todo)) {
  todo <- unique(viol[["function"]][viol$rule == "zero_rows"])
}
fx <- fixture_names()
cache <- new.env()
slice0 <- function(name) {
  if (is.null(cache[[name]])) {
    cache[[name]] <- tryCatch(
      load_fixture(name)[0, , drop = FALSE],
      error = \(e) NULL
    )
  }
  cache[[name]]
}
try_call <- function(f, x) {
  tryCatch(
    {
      setTimeLimit(elapsed = 20, transient = TRUE)
      suppressWarnings(suppressMessages(f(x)))
    },
    error = \(e) e,
    finally = setTimeLimit()
  )
}
rows <- list()
for (fn in todo) {
  f <- get(fn, envir = asNamespace("cfb2nfl"))
  first <- names(formals(f))[1]
  for (nm in fx) {
    z <- slice0(nm)
    if (is.null(z)) {
      next
    }
    out <- try_call(f, z)
    if (inherits(out, "condition")) {
      next
    }
    if (is.data.frame(out) && nrow(out) == 0L) {
      rows[[fn]] <- data.frame(
        `function` = fn,
        fixture = nm,
        argument = first,
        check.names = FALSE
      )
      break
    }
  }
}
reg <- do.call(rbind, rows)
utils::write.csv(reg, "inst/design-contract.csv", row.names = FALSE)
cat(nrow(reg), "of", length(todo), "functions registered\n")
