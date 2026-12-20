# Pull the play-level NFL tables (feature F23: nfl_pbp, nfl_participation,
# nfl_snap_counts, nfl_rosters_weekly) from nflverse, derive the weekly
# membership fact, and rebuild everything downstream without touching any CFBD
# source. nflverse needs no API key and costs no CFBD calls.
#
#   Rscript data-raw/refresh-nfl.R --yes             # full NFL window, 2022 on
#   Rscript data-raw/refresh-nfl.R 2024 --yes        # re-pull one season
#   Rscript data-raw/refresh-nfl.R --yes --publish   # and upload
#
# The first pull must be the full window: a season splice needs a published
# table to splice into. The selector is CFB2NFL_REFRESH_SEASONS syntax,
# applied inside the NFL window (nfl_refresh_seasons()).
#
# How it stays off CFBD: only the NFL ingest/assets and their derived weekly
# fact are built in refresh mode; everything downstream (contracts, the DuckDB,
# the explorer) is then built in track mode, which reads the published parquet
# and calls no API. It stops before publishing if the CFBD call log is not
# empty or any non-NFL parquet changed, or if local data/ no longer matches
# data-latest.
# Pull the current release first (data-raw/pull-data.R) so the DuckDB is
# built from current tables.

args <- commandArgs(trailingOnly = TRUE)
spec <- args[!startsWith(args, "--")][1]
if (is.na(spec)) {
  spec <- ""
}
yes <- "--yes" %in% args
publish <- "--publish" %in% args

pkgload::load_all(quiet = TRUE)

nfl_paths <- file.path(
  "data",
  paste0(nfl_play_published_names()[nfl_play_sources], ".parquet")
)
names(nfl_paths) <- nfl_play_sources
# The mixed player-game statistic table is spliced from the fresh snap
# counts below (decision 0067), so it belongs to the NFL asset set.
nfl_paths <- c(
  nfl_paths,
  statistic_player_game = "data/statistic_player_game.parquet"
)
nfl_assets <- c(nfl_paths, "data/fact_membership_week.parquet")
seasons <- lapply(
  stats::setNames(nm = nfl_play_sources),
  \(s) nfl_refresh_seasons(spec, s)
)
if (all(lengths(seasons) == 0L)) {
  stop(
    "The selector `",
    spec,
    "` names no season from ",
    nfl_play_min_season,
    " on."
  )
}
cat("NFL seasons selected by `", spec, "`:\n", sep = "")
for (s in nfl_play_sources) {
  cat(sprintf("  %-20s %s\n", s, paste(range(seasons[[s]]), collapse = "-")))
}
cat("CFBD calls expected: 0 (nflverse only).\n")

if (!yes) {
  if (!interactive()) {
    stop("Re-run with --yes to pull from nflverse.")
  }
  if (!tolower(readline("Pull these seasons? [y/N] ")) %in% c("y", "yes")) {
    stop("Cancelled; nothing was pulled.")
  }
}

others <- setdiff(
  list.files("data", "\\.parquet$", full.names = TRUE),
  nfl_assets
)
before_md5 <- tools::md5sum(others)
before_rows <- nfl_play_row_counts()

call_log <- tempfile("cfbd-calls-", fileext = ".tsv")
Sys.setenv(
  CFB2NFL_REFRESH = "true",
  CFB2NFL_REFRESH_SEASONS = spec,
  CFB2NFL_CALL_LOG = call_log
)
nfl_targets <- c(
  paste0("raw_", nfl_play_sources),
  paste0(setdiff(nfl_play_sources, "nfl_rosters_weekly"), "_file"),
  "nfl_rosters_weekly_cleaned"
)
# Targets does not see env vars, so force the selected pull.
targets::tar_invalidate(tidyselect::any_of(nfl_targets))
# tar_make() evaluates `names` in its own process: inline the vector.
rlang::inject(targets::tar_make(names = tidyselect::any_of(!!nfl_targets)))

# Populate only the dimensions upstream of the fact. A full track pass here
# would deliberately null the refresh-only weekly roster before the fact reads it.
Sys.setenv(CFB2NFL_REFRESH = "false")
targets::tar_make(
  names = tidyselect::any_of(c(
    "dimension_place_base",
    "dimension_organization"
  ))
)

# Only the derived fact writes in this pass; shortcut keeps every upstream
# ingest target out of the build, including the CFBD sources of the dimensions.
Sys.setenv(CFB2NFL_REFRESH = "true")
targets::tar_invalidate(tidyselect::any_of("fact_membership_week_file"))
targets::tar_make(
  names = tidyselect::any_of("fact_membership_week_file"),
  shortcut = TRUE
)

# Splice the NFL rows of the mixed player-game statistic table straight from
# the freshly written snap counts; the college rows are kept as published and
# no CFBD call is made (decision 0067).
refresh_nfl_statistic_player_game(
  "data/statistic_player_game.parquet",
  sort(unique(unlist(seasons)))
)

# Everything downstream in track mode: published parquet only, no API.
Sys.setenv(CFB2NFL_REFRESH = "false")
targets::tar_make()

made <- if (file.exists(call_log)) length(readLines(call_log)) else 0L
changed <- names(before_md5)[tools::md5sum(others) != before_md5]

rows <- dplyr::full_join(
  before_rows,
  nfl_play_row_counts(),
  by = c("table", "season"),
  suffix = c("_before", "_after")
)
cat("\nRows per season:\n")
print(as.data.frame(rows))
cat(sprintf("\nCFBD calls made: %d.\n", made))
if (made > 0L) {
  stop("CFBD calls were made; not publishing. See ", call_log, ".")
}
if (length(changed) > 0L) {
  stop(
    "Non-NFL parquet changed; not publishing: ",
    paste(changed, collapse = ", ")
  )
}
cat("Non-NFL parquet unchanged.\n")

if (publish) {
  # The DuckDB bundles every table, so the local non-NFL parquet must match
  # the release, or the upload would replace newer published tables with a
  # stale local copy. GitHub reports sizes, not checksums: compare those.
  release <- piggyback::pb_list(
    repo = data_repo(),
    tag = "data-latest",
    .token = data_token()
  )
  local <- file.size(others)
  published <- release$size[match(basename(others), release$file_name)]
  stale <- basename(others)[is.na(published) | published != local]
  if (length(stale) > 0L) {
    stop(
      "Local data/ differs from data-latest (",
      paste(stale, collapse = ", "),
      "); run data-raw/pull-data.R, then this script again."
    )
  }
  # pb_list() above caches the release; with that cache in place pb_upload()
  # silently uploaded nothing (2026-11-22), so clear it and confirm each
  # asset through the GitHub API.
  piggyback::.pb_cache_clear()
  upload <- unname(c(
    nfl_assets[file.exists(nfl_assets)],
    "data/cfb2nfl.duckdb"
  ))
  for (f in upload) {
    piggyback::pb_upload(
      f,
      repo = data_repo(),
      tag = "data-latest",
      overwrite = TRUE,
      .token = data_token()
    )
  }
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
  on_release <- stats::setNames(
    vapply(assets, \(a) a$size, numeric(1)),
    vapply(assets, \(a) a$name, character(1))
  )
  missing <- upload[
    on_release[basename(upload)] != file.size(upload) |
      is.na(on_release[basename(upload)])
  ]
  if (length(missing) > 0L) {
    stop("Upload did not land for: ", paste(basename(missing), collapse = ", "))
  }
  cat("Published and verified; dispatch site.yaml to rebuild the site.\n")
}
