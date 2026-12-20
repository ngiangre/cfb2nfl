# Bundle the CFBD fixtures into one archive and publish it to the private data
# release, so CI downloads one small file instead of building the derived
# tables from a local targets store (F30, decision 0077).
#
#   Rscript data-raw/publish-fixtures.R --yes             # bundle only (dry run)
#   Rscript data-raw/publish-fixtures.R --yes --publish   # and upload
#
# Run `Rscript data-raw/make-fixtures.R` first; republish whenever it changes.
# The asset `fixtures-cfbd.tar.gz` goes to the private `data-latest` release
# only (data_repo()/data_token(), R/release.R); no other asset is touched, and
# the script stops if the release's other assets differ after the upload.
# 0 CFBD calls.

args <- commandArgs(trailingOnly = TRUE)
yes <- "--yes" %in% args
publish <- "--publish" %in% args

pkgload::load_all(quiet = TRUE)

archive <- file.path("data", cfbd_fixture_archive)
max_bytes <- 50 * 1024^2
if (!yes) {
  if (!interactive()) {
    stop("Re-run with --yes to bundle.")
  }
  if (
    !tolower(readline("Bundle the CFBD fixtures? [y/N] ")) %in% c("y", "yes")
  ) {
    stop("Cancelled; nothing was bundled.")
  }
}

invisible(bundle_cfbd_fixtures(archive))
size <- file.size(archive)
cat(sprintf(
  "%s: %d fixtures, %.2f MB.\n",
  archive,
  length(list.files(
    file.path(app_sys("extdata", "fixtures"), "cfbd"),
    "\\.parquet$"
  )),
  size / 1024^2
))
if (size > max_bytes) {
  stop("The archive is over 50 MB; trim the cast before publishing.")
}
if (!publish) {
  cat("Dry run: nothing uploaded (add --publish).\n")
  quit(save = "no")
}

list_assets <- function() {
  id <- gh::gh(
    "GET /repos/{repo}/releases/tags/data-latest",
    repo = data_repo(),
    .token = data_token()
  )$id
  assets <- gh::gh(
    "GET /repos/{repo}/releases/{id}/assets",
    repo = data_repo(),
    id = id,
    .token = data_token(),
    .limit = 100
  )
  stats::setNames(
    vapply(assets, \(a) a$size, numeric(1)),
    vapply(assets, \(a) a$name, character(1))
  )
}
before <- list_assets()
# A cached pb_list() made pb_upload() silently upload nothing (2026-11-22).
piggyback::.pb_cache_clear()
piggyback::pb_upload(
  archive,
  repo = data_repo(),
  tag = "data-latest",
  overwrite = TRUE,
  .token = data_token()
)
# The asset list lags a fresh upload by a minute or so: poll.
for (attempt in 1:6) {
  after <- list_assets()
  if (isTRUE(unname(after[cfbd_fixture_archive]) == size)) {
    break
  }
  Sys.sleep(20)
}
if (!isTRUE(unname(after[cfbd_fixture_archive]) == size)) {
  stop("The archive is not on the release at its local size.")
}
others <- setdiff(names(before), cfbd_fixture_archive)
if (
  !identical(before[others], after[others]) ||
    !all(names(after) %in% c(names(before), cfbd_fixture_archive))
) {
  stop("Other release assets changed during the upload.")
}
cat(sprintf(
  "Published %s (%d bytes); %d other assets unchanged.\n",
  cfbd_fixture_archive,
  size,
  length(others)
))
