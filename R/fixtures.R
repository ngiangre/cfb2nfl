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
  files <- fixture_files()
  path <- files[tools::file_path_sans_ext(basename(files)) == name]
  if (!length(path)) {
    cli::cli_abort(c(
      "No fixture {.val {name}}.",
      "i" = "Available here: {.val {fixture_names()}}.",
      "i" = "CFBD fixtures are built from {.path data/}: run {.code Rscript data-raw/make-fixtures.R}."
    ))
  }
  # Read each fixture once per session: examples and tests ask for the same
  # few tables hundreds of times, and a tibble is copied on modification.
  key <- paste0("fixture:", name)
  if (is.null(fixture_cache[[key]])) {
    fixture_cache[[key]] <- tibble::as_tibble(arrow::read_parquet(path))
  }
  fixture_cache[[key]]
}

#' @rdname load_fixture
#' @export
fixture_names <- function() {
  sort(tools::file_path_sans_ext(basename(fixture_files())))
}

#' A DuckDB of the fixtures
#'
#' The published bundle's tables, built from the fixtures with
#' [build_duckdb()] (plus the wide `player_season_stats` the app opens first
#' and the semantic views), in a temporary file written once per session.
#' Read it where an example or test needs a connection. Without the CFBD
#' fixtures it holds only the nflverse ones.
#'
#' @param empty `TRUE` for the same tables and views with zero rows, the
#'   connection a zero-row test of a reader passes (F30, #274).
#' @return The path to the DuckDB file.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' DBI::dbListTables(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
fixture_duckdb <- function(empty = FALSE) {
  stopifnot("`empty` must be TRUE or FALSE." = rlang::is_bool(empty))
  key <- if (empty) "duckdb_empty" else "duckdb"
  path <- fixture_cache[[key]]
  if (is.null(path) || !file.exists(path)) {
    path <- tempfile("cfb2nfl-fixture-", fileext = ".duckdb")
    have <- fixture_names()
    bundle <- c(
      "picks",
      "recruiting",
      "outcomes",
      "combine",
      "nfl_snap_counts",
      "person_season",
      "player_game",
      "fact_game",
      "fact_team_game",
      "fact_play",
      "fact_membership_season",
      "fact_membership_week",
      "fact_assessment",
      "statistic_player_play",
      "statistic_player_game",
      "statistic_team_game",
      "statistic_player_season",
      "statistic_team_season",
      "statistic_player_career",
      "dimension_season",
      "dimension_place",
      "dimension_organization",
      "dimension_identifier",
      "dimension_person"
    )
    full <- all(c("outcomes", "dimension_organization") %in% have)
    tables <- stats::setNames(
      lapply(if (full) intersect(bundle, have) else have, load_fixture),
      if (full) intersect(bundle, have) else have
    )
    if (full) {
      tables$player_season_stats <- build_player_season_stats(
        tables$statistic_player_season
      )
      tables$fact_organization_membership <-
        build_fact_organization_membership(
          tables$dimension_organization,
          load_fixture("tiers"),
          membership_coaches(
            tables$fact_membership_season,
            tables$dimension_organization
          ),
          tables$statistic_player_season
        )
    }
    if (empty) {
      tables <- lapply(tables, \(x) dplyr::collect(x)[0, , drop = FALSE])
    }
    suppressMessages(build_duckdb(
      tables,
      db_path = path,
      views = if (full) semantic_views() else list()
    ))
    fixture_cache[[key]] <- path
  }
  path
}

fixture_cache <- new.env(parent = emptyenv())

#' The fixture files on disk
#'
#' @return The paths of every fixture parquet, nflverse and CFBD.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' basename(fixture_files())
#' }
fixture_files <- function() {
  dir <- app_sys("extdata", "fixtures")
  list.files(dir, pattern = "\\.parquet$", recursive = TRUE, full.names = TRUE)
}

#' The CFBD fixtures as one release asset
#'
#' CFBD fixtures are gitignored, so CI cannot build the derived ones (they are
#' cut from the local targets store). `bundle_cfbd_fixtures()` packs every
#' parquet under `inst/extdata/fixtures/cfbd/` into one gzipped tar, which
#' `data-raw/publish-fixtures.R` uploads to the private `data-latest` release;
#' `restore_cfbd_fixtures()` downloads it and unpacks it in place (what
#' `check.yaml` runs). Republish whenever `data-raw/make-fixtures.R` changes.
#'
#' @param archive Path of the tar to write (`bundle_cfbd_fixtures()`).
#' @param repo,token The private data repository and a token that can read it.
#' @param dest The fixtures directory the `cfbd/` folder is restored into.
#' @return `bundle_cfbd_fixtures()`: the archive path. `restore_cfbd_fixtures()`:
#'   the restored parquet paths, invisibly.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' archive <- bundle_cfbd_fixtures(tempfile(fileext = ".tar.gz"))
#' file.size(archive)
#' # Needs CFB2NFL_DATA_REPO and a token with read access.
#' if (nzchar(Sys.getenv("CFB2NFL_DATA_REPO"))) {
#'   restore_cfbd_fixtures()
#' }
#' }
bundle_cfbd_fixtures <- function(
  archive = file.path("data", cfbd_fixture_archive),
  dest = app_sys("extdata", "fixtures")
) {
  files <- list.files(file.path(dest, "cfbd"), "\\.parquet$")
  if (!length(files)) {
    cli::cli_abort(
      "No CFBD fixtures in {.path {file.path(dest, 'cfbd')}}: run {.code Rscript data-raw/make-fixtures.R}."
    )
  }
  dir.create(dirname(archive), recursive = TRUE, showWarnings = FALSE)
  archive <- file.path(normalizePath(dirname(archive)), basename(archive))
  withr::with_dir(
    dest,
    utils::tar(
      archive,
      file.path("cfbd", files),
      compression = "gzip",
      tar = "internal"
    )
  )
  archive
}

#' @rdname bundle_cfbd_fixtures
restore_cfbd_fixtures <- function(
  repo = data_repo(),
  token = data_token(),
  dest = app_sys("extdata", "fixtures")
) {
  scratch <- tempfile("fixtures-")
  dir.create(scratch)
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)
  piggyback::pb_download(
    file = cfbd_fixture_archive,
    repo = repo,
    tag = "data-latest",
    dest = scratch,
    overwrite = TRUE,
    .token = token
  )
  dir.create(dest, recursive = TRUE, showWarnings = FALSE)
  utils::untar(file.path(scratch, cfbd_fixture_archive), exdir = dest)
  invisible(list.files(file.path(dest, "cfbd"), full.names = TRUE))
}

cfbd_fixture_archive <- "fixtures-cfbd.tar.gz"
