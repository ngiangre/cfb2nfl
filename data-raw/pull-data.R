# Pull the latest published data assets from the `data-latest` GitHub release
# (decision 0017). The scheduled data-refresh Action rebuilds and uploads them
# weekly, so most local work needs no API call: download, then run
# `targets::tar_make()` in track mode (default; no CFBD_API_KEY required).

pkgload::load_all(quiet = TRUE)
dir.create("data", showWarnings = FALSE)
piggyback::pb_download(
  repo = data_repo(),
  tag = "data-latest",
  dest = "data",
  .token = data_token()
)
# Stamp the release date for card captions (data_release_date()); the
# DuckDB's own _meta timestamp dates each rebuild, not the release.
record_release_date("data")
