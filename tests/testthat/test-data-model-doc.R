# The person-namespace table in inst/data-model.md is parsable and checked
# against identifier_columns(), so the doc and the identifier dimension cannot
# drift apart (F26 slice 1).

doc_table <- function() {
  lines <- readLines(
    checkout_path("inst", "data-model.md"),
    warn = FALSE
  )
  start <- which(lines == "<!-- person-namespaces:start -->")
  end <- which(lines == "<!-- person-namespaces:end -->")
  rows <- lines[(start + 3):(end - 1)] # skip the header and its rule
  tibble::tibble(
    namespace = sub("^\\| ([^|]+) \\|.*$", "\\1", rows),
    columns = sub("^\\| [^|]+ \\| ([^|]+) \\|.*$", "\\1", rows)
  )
}

test_that("the person-namespace table matches identifier_columns()", {
  skip_without_checkout()
  table <- doc_table()
  expect_setequal(table$namespace, unname(identifier_namespaces))
  declared <- identifier_columns()
  for (i in seq_len(nrow(table))) {
    ns <- table$namespace[i]
    pairs <- trimws(strsplit(table$columns[i], ";")[[1]])
    want <- as.character(unlist(
      lapply(names(declared), function(tbl) {
        cols <- names(declared[[tbl]])[declared[[tbl]] == ns]
        if (!length(cols)) {
          return(NULL)
        }
        paste(tbl, cols, sep = ".")
      }),
      use.names = FALSE
    ))
    # The play-by-play gsis columns are read directly, not in the dimension.
    want <- want[!startsWith(want, "national_football_league_play_by_play.")]
    got <- paste(
      sub("\\..*$", "", pairs),
      sub("^[^.]*\\.", "", pairs),
      sep = "."
    )
    # The play-by-play gsis columns are read directly, not in the dimension.
    got <- got[!startsWith(got, "national_football_league_play_by_play.")]
    {
      info <- ns
      expect_setequal(got, want)
    }
  }
})
