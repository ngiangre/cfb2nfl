# Number and text formatting shared by posts and cards (feature F25). Each
# was copied inline into most posts; one tested copy here replaces them.

#' Format a number with thousands separators
#'
#' @param x Numbers (or numeric strings).
#' @param digits Digits after the decimal point.
#' @return A character vector, e.g. `"1,234"`.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' fmt(c(1234, 1234567))
#' fmt(0.4567, digits = 2)
#' }
fmt <- function(x, digits = 0) {
  stopifnot(
    is.numeric(x) || is.character(x) || all(is.na(x)),
    is.numeric(digits)
  )
  formatC(as.numeric(x), big.mark = ",", format = "f", digits = digits)
}

#' Format a share as a percent
#'
#' @param x Shares in `[0, 1]`.
#' @param digits Digits after the decimal point.
#' @return A character vector, e.g. `"12.3%"`.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' pct(c(0.0412, 0.5))
#' pct(0.0412, digits = 0)
#' }
pct <- function(x, digits = 1) {
  stopifnot(is.numeric(x) || all(is.na(x)), is.numeric(digits))
  sprintf("%.*f%%", digits, 100 * x)
}

#' Wilson interval for a binomial share
#'
#' The range the true rate plausibly occupies given `x` successes in `n`
#' trials; unlike the plain normal interval it stays inside `[0, 1]` and
#' behaves at small `n` and at shares near 0 or 1.
#'
#' @param x Successes.
#' @param n Trials.
#' @param z Normal quantile (1.96 for a 95% interval).
#' @return A named numeric vector `c(lo, hi)`.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' # 12 drafted of 40 eligible players: 30%, plausibly 18% to 45%.
#' wilson(12, 40)
#' # Stays inside [0, 1] at the edges.
#' wilson(0, 15)
#' }
wilson <- function(x, n, z = 1.96) {
  stopifnot(
    is.numeric(x) || is.logical(x),
    is.numeric(n) || is.logical(n),
    is.numeric(z)
  )
  p <- x / n
  d <- 1 + z^2 / n
  c <- (p + z^2 / (2 * n)) / d
  h <- (z / d) * sqrt(p * (1 - p) / n + z^2 / (4 * n^2))
  c(lo = pmax(0, c - h), hi = pmin(1, c + h))
}

#' Join words as an English list
#'
#' @param x A character vector.
#' @return One string, e.g. `"a, b and c"`.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' and_join(c("Alabama", "LSU", "Troy"))
#' and_join(c("Alabama", "LSU"))
#' }
and_join <- function(x) {
  stopifnot(is.atomic(x))
  sub(", ([^,]*)$", " and \\1", paste(x, collapse = ", "))
}

#' Check that an input carries the columns a function reads
#'
#' The boundary check of the F30 design rules: call it first in a function
#' that takes a table, so a wrong input fails with the argument's name and the
#' missing columns instead of a `NULL` column deep in a pipeline. Accepts a
#' data frame, an Arrow dataset or query, or a lazy dbplyr table (columns are
#' read from the schema; nothing is collected). Returns `x` invisibly, so it
#' can sit inside a pipe.
#'
#' @param x The table.
#' @param required Column names the function needs; `NULL` checks only that
#'   `x` is a table.
#' @param arg The argument name for the message (default: the caller's name
#'   for `x`).
#' @param call The environment the error is reported from.
#'
#' @return `x`, invisibly.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' check_columns(load_fixture("outcomes"), c("season", "team"))
#' }
check_columns <- function(
  x,
  required = NULL,
  arg = rlang::caller_arg(x),
  call = rlang::caller_env()
) {
  table_like <- is.data.frame(x) ||
    inherits(x, c("ArrowTabular", "Dataset", "arrow_dplyr_query", "tbl_lazy"))
  if (!table_like) {
    cli::cli_abort(
      "{.arg {arg}} must be a data frame or a lazy table, not {.cls {class(x)[1]}}.",
      call = call
    )
  }
  have <- if (inherits(x, "tbl_lazy")) colnames(x) else names(x)
  absent <- setdiff(required, have)
  if (length(absent)) {
    cli::cli_abort(
      c(
        "{.arg {arg}} is missing {.val {absent}}.",
        "i" = "It needs {.val {required}}."
      ),
      call = call
    )
  }
  invisible(x)
}

#' Check that an input is a live DBI connection
#'
#' @param con The connection.
#' @param arg The argument name for the message.
#' @param call The environment the error is reported from.
#'
#' @return `con`, invisibly.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' check_connection(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
check_connection <- function(
  con,
  arg = rlang::caller_arg(con),
  call = rlang::caller_env()
) {
  if (!inherits(con, "DBIConnection") || !DBI::dbIsValid(con)) {
    cli::cli_abort(
      "{.arg {arg}} must be an open DBI connection.",
      call = call
    )
  }
  invisible(con)
}
