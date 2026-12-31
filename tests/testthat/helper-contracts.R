# Shared by the contract tests that build data from a dictionary.

# A tibble that satisfies a dictionary: every column, typed from the dict.
dict_rows <- function(name, n = 3L) {
  cols <- read_dict(name)$columns
  fill <- list(
    int32 = \(i) seq_len(n) + 0L,
    double = \(i) seq_len(n) + 0.5,
    string = \(i) as.character(seq_len(n)),
    logical = \(i) rep(TRUE, n)
  )
  out <- lapply(cols, \(col) fill[[col$type]](col))
  out <- stats::setNames(out, vapply(cols, \(col) col$name, character(1)))
  out <- tibble::as_tibble(out)
  for (col in cols) {
    if (!is.null(col$range)) {
      out[[col$name]] <- rep(as.integer(col$range[[1]]), n)
    }
  }
  out
}

passes <- \(data, name) {
  pointblank::all_passed(
    contract_schema(data, read_source_specs()[[name]], stop_on_fail = FALSE)
  )
}
