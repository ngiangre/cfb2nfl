# Data-release stamp: the date the published data assets were released,
# written when the assets are downloaded (data-raw/pull-data.R, site.yaml)
# and read by card captions.

#' Record the date of the downloaded data release
#'
#' Run after downloading `data-latest` (`data-raw/pull-data.R`, the
#' `site.yaml` download step). The DuckDB's own `_meta` timestamp cannot be
#' used: every fresh `tar_make()` rebuilds the bundle and restamps it, so it
#' would date the build, not the release.
#'
#' @param dest The data directory the release was downloaded into.
#' @param repo,tag The release to read the asset timestamp from.
#' @return `record_release_date()` and `write_release_stamp()`: the stamp
#'   file path (`<dest>/.release-date`), invisibly. The file holds the release
#'   date as `YYYY-MM-DD`.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' # Writing a stamp needs no network.
#' dest <- tempfile()
#' dir.create(dest)
#' stamp <- write_release_stamp(
#'   as.POSIXct("2026-11-29 06:12:00", tz = "UTC"),
#'   dest
#' )
#' readLines(stamp)
#' # Reading the release's timestamp from GitHub needs a network and a token.
#' if (interactive()) {
#'   record_release_date(dest)
#' }
#' }
record_release_date <- function(
  dest = "data",
  repo = data_repo(),
  tag = "data-latest"
) {
  assets <- piggyback::pb_list(repo = repo, tag = tag, .token = data_token())
  ts <- assets$timestamp[assets$file_name == "cfb2nfl.duckdb"]
  write_release_stamp(ts[[1]], dest)
}

#' @rdname record_release_date
#' @param time The release asset's upload time.
#' @export
write_release_stamp <- function(time, dest = "data") {
  path <- file.path(dest, ".release-date")
  writeLines(format(as.Date(time, tz = "UTC"), "%Y-%m-%d"), path)
  invisible(path)
}

#' The data release date
#'
#' The date of the `data-latest` release the local data came from, read from
#' the stamp [record_release_date()] writes on download.
#'
#' @param dir The data directory.
#' @return A single `Date`, read from `<dir>/.release-date`. Errors when the
#'   stamp is missing (download the release first).
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' dest <- tempfile()
#' dir.create(dest)
#' write_release_stamp(as.Date("2026-11-29"), dest)
#' data_release_date(dest)
#' }
data_release_date <- function(dir = file.path(card_root(), "data")) {
  path <- file.path(dir, ".release-date")
  if (!file.exists(path)) {
    cli::cli_abort(c(
      "No data release stamp at {.path {path}}.",
      "i" = "Download the release with {.file data-raw/pull-data.R}, which records its date."
    ))
  }
  as.Date(readLines(path, n = 1, warn = FALSE))
}

#' The private repository that holds the data release
#'
#' The `data-latest` release lives in its own private repository, because
#' CFBD's terms bar publishing its API data as a bulk download. Both values come
#' from the environment, set as the Actions variable `CFB2NFL_DATA_REPO` and
#' secret `CFB2NFL_DATA_TOKEN` in CI, and in `.Renviron` locally.
#'
#' @return `data_repo()`: the repository as `owner/name`. `data_token()`: a
#'   token with access to it, from `CFB2NFL_DATA_TOKEN`, falling back to the
#'   token `gh` finds (`GITHUB_PAT`, `GITHUB_TOKEN`).
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' withr::with_envvar(
#'   c(CFB2NFL_DATA_REPO = "owner/cfb2nfl-data"),
#'   data_repo()
#' )
#' }
data_repo <- function() {
  repo <- Sys.getenv("CFB2NFL_DATA_REPO")
  if (!nzchar(repo)) {
    cli::cli_abort(c(
      "{.envvar CFB2NFL_DATA_REPO} is not set.",
      "i" = "Set it to the private data repository, as {.val owner/name}."
    ))
  }
  repo
}

#' @rdname data_repo
#' @export
data_token <- function() {
  token <- Sys.getenv("CFB2NFL_DATA_TOKEN")
  if (nzchar(token)) token else gh::gh_token()
}
