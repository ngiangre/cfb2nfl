#' Real fixtures for tests, examples and cards
#'
#' The published rows for the [running_cast()] players, written by
#' `data-raw/make-fixtures.R`. nflverse fixtures ship with the repo; CFBD
#' fixtures are built on each machine from its own `data/` (CFBD's terms bar
#' redistributing API data) and are gitignored.
#'
#' @param name A fixture name, such as `"outcomes"` or `"nfl_draft_picks"`.
#' @return `load_fixture()`: a tibble with the published table's columns.
#'   `fixture_names()`: a character vector of the fixtures available here.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' load_fixture("nfl_draft_picks")
#' fixture_names()
#' }
load_fixture <- function(name) {
  stopifnot(is.character(name), length(name) == 1L)
  path <- fixture_path(name)
  if (!length(path)) {
    cli::cli_abort(c(
      "No fixture {.val {name}}.",
      "i" = "Available here: {.val {fixture_names()}}.",
      "i" = "CFBD fixtures are built from {.path data/}: run {.code Rscript data-raw/make-fixtures.R}."
    ))
  }
  tibble::as_tibble(arrow::read_parquet(path))
}

#' @rdname load_fixture
#' @export
fixture_names <- function() {
  sort(tools::file_path_sans_ext(basename(fixture_files())))
}

#' A DuckDB of the fixtures
#'
#' Every available fixture as a table, in a temporary file written once per
#' session. Read it where an example or test needs a connection.
#'
#' @return The path to the DuckDB file.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' DBI::dbListTables(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
fixture_duckdb <- function() {
  path <- fixture_cache$duckdb
  if (is.null(path) || !file.exists(path)) {
    path <- tempfile("cfb2nfl-fixture-", fileext = ".duckdb")
    con <- DBI::dbConnect(duckdb::duckdb(), path)
    on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
    for (name in fixture_names()) {
      DBI::dbWriteTable(con, name, load_fixture(name))
    }
    fixture_cache$duckdb <- path
  }
  path
}

fixture_cache <- new.env(parent = emptyenv())

#' The fixture files on disk
#'
#' @return `fixture_files()`: the paths of every fixture parquet, nflverse and
#'   CFBD. `fixture_path(name)`: the path of the one named `name`, or
#'   `character(0)` when it is not built here.
#' @param name A fixture name.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' basename(fixture_files())
#' fixture_path("nfl_draft_picks")
#' }
fixture_files <- function() {
  dir <- app_sys("extdata", "fixtures")
  list.files(dir, pattern = "\\.parquet$", recursive = TRUE, full.names = TRUE)
}

#' @rdname fixture_files
fixture_path <- function(name) {
  files <- fixture_files()
  files[tools::file_path_sans_ext(basename(files)) == name]
}
