# Rebuild the derived `outcomes` table (decision 0032) from the cleaned tables
# already in the targets store, then everything downstream, without any API
# call. `outcomes.parquet` is written only in refresh mode, and a plain
# refresh-mode build re-pulls every CFBD source, so this builds the one
# target in refresh mode and the rest in track mode.
#
#   Rscript data-raw/refresh-outcomes.R --yes             # rebuild locally
#   Rscript data-raw/refresh-outcomes.R --yes --publish   # and upload
#   Rscript data-raw/refresh-outcomes.R --roster --yes    # re-pull the roster
#   Rscript data-raw/refresh-outcomes.R --roster --no-pull --yes --publish
#     # publish a roster already re-pulled, without pulling it again
#
# `--roster` first re-pulls the whole `/roster` window (one CFBD call per
# season, about 17), for a roster schema change that a season-scoped splice
# refuses; then `fact_membership_season.parquet` and `outcomes.parquet` are
# published. It stops if more calls than seasons were
# made or any other parquet changed.
#
# How it stays off CFBD: `tar_make(names = outcomes_file, shortcut = TRUE)`
# builds only `outcomes_file` from the stored upstream values, so no `raw_*`
# ingest and no always-tracked `*_file` asset runs. It stops before
# publishing if the CFBD call log is not empty, any other parquet changed,
# or local data/ no longer matches data-latest. Pull the current release
# first (data-raw/pull-data.R) and build once in track mode, so the store
# holds current upstream tables.
#
# Publish and merge the change that needed this in one sitting, Monday to
# Saturday: the merge's site build then reads the new table, and no Sunday
# data-current.yaml run rebuilds it with the old code in between.

args <- commandArgs(trailingOnly = TRUE)
yes <- "--yes" %in% args
publish <- "--publish" %in% args
with_roster <- "--roster" %in% args
pull_roster <- with_roster && !"--no-pull" %in% args

pkgload::load_all(quiet = TRUE)

path <- "data/outcomes.parquet"
membership_path <- "data/fact_membership_season.parquet"
rebuilt <- c(
  path,
  if (with_roster) {
    membership_path
  }
)
# The full roster window: no season selector, so roster_cleaned covers it whole.
Sys.unsetenv("CFB2NFL_REFRESH_SEASONS")
expected_calls <- if (pull_roster) {
  length(refresh_seasons(source = "roster"))
} else {
  0L
}
cat("Rebuilds ", paste(rebuilt, collapse = " and "), ".\n", sep = "")
cat("CFBD calls expected: ", expected_calls, ".\n", sep = "")
if (!yes) {
  if (!interactive()) {
    stop("Re-run with --yes to rebuild.")
  }
  if (!tolower(readline("Rebuild outcomes? [y/N] ")) %in% c("y", "yes")) {
    stop("Cancelled; nothing was rebuilt.")
  }
}

others <- setdiff(list.files("data", "\\.parquet$", full.names = TRUE), rebuilt)
before_md5 <- tools::md5sum(others)
before <- if (file.exists(path)) arrow::read_parquet(path) else NULL

call_log <- tempfile("cfbd-calls-", fileext = ".tsv")
Sys.setenv(CFB2NFL_CALL_LOG = call_log)
if (with_roster) {
  if (pull_roster) {
    roster_targets <- c("raw_roster", "roster_cleaned")
    Sys.setenv(CFB2NFL_REFRESH = "true")
    targets::tar_invalidate(tidyselect::any_of(roster_targets))
    rlang::inject(targets::tar_make(
      names = tidyselect::any_of(!!roster_targets),
      shortcut = TRUE
    ))
  }
  # Only the base place and organization dimensions precede the fact. Do not
  # run the full track build here: it deliberately nulls refresh-only sources.
  Sys.setenv(CFB2NFL_REFRESH = "false")
  targets::tar_make(
    names = tidyselect::any_of(c(
      "dimension_place_base",
      "dimension_organization"
    ))
  )
  built <- targets::tar_meta(fields = "name")$name
  roster_available <- "roster_cleaned" %in%
    built &&
    !is.null(targets::tar_read_raw("roster_cleaned"))
  if (pull_roster && !roster_available) {
    stop("The roster pull did not produce a cleaned roster; not rebuilding.")
  }
  if (pull_roster) {
    Sys.setenv(CFB2NFL_REFRESH = "true")
    roster_input <- targets::tar_read_raw("roster_cleaned")
    organization <- targets::tar_read("dimension_organization")
    targets::tar_invalidate(tidyselect::any_of("fact_membership_season_file"))
    # Only the roster was pulled. Splice that role over the published fact;
    # running the full-fact target here would erase the null coach/NFL inputs.
    parquet_asset("data/fact_membership_season.parquet", function() {
      build_college_player_membership(roster_input, organization) |>
        splice_fact_membership_roster(membership_path)
    })
  }
  # --no-pull always reuses the published fact from the earlier roster pull.
  # A stored cleaned roster can be stale or season-scoped, so never splice it.
  Sys.setenv(CFB2NFL_REFRESH = "false")
  targets::tar_make()
}
Sys.setenv(CFB2NFL_REFRESH = "true")
targets::tar_invalidate(tidyselect::any_of("outcomes_file"))
targets::tar_make(names = tidyselect::any_of("outcomes_file"), shortcut = TRUE)

# Everything downstream in track mode: published parquet only, no API.
Sys.setenv(CFB2NFL_REFRESH = "false")
targets::tar_make()

made <- if (file.exists(call_log)) length(readLines(call_log)) else 0L
changed <- names(before_md5)[tools::md5sum(others) != before_md5]

after <- arrow::read_parquet(path)
summ <- function(x, label) {
  if (is.null(x)) {
    return(NULL)
  }
  data.frame(
    table = label,
    rows = nrow(x),
    players = length(unique(x$playerId)),
    eligible = sum(x$draft_eligible),
    drafted = sum(x$outcome_drafted_next_draft %in% TRUE),
    signed_undrafted_free_agent = sum(
      x$outcome_signed_undrafted_free_agent_next_draft %in% TRUE
    )
  )
}
print(rbind(summ(before, "before"), summ(after, "after")), row.names = FALSE)
cat(sprintf("\nCFBD calls made: %d (expected %d).\n", made, expected_calls))
if (made > expected_calls) {
  stop("More CFBD calls than expected; not publishing. See ", call_log, ".")
}
if (length(changed) > 0L) {
  stop(
    "Other parquet changed; not publishing: ",
    paste(changed, collapse = ", ")
  )
}
cat("Other parquet unchanged.\n")

if (publish) {
  # The DuckDB bundles every table, so the local parquet must match the
  # release, or the upload would replace newer published tables with a stale
  # local copy. GitHub reports sizes, not checksums: compare those.
  release <- piggyback::pb_list(
    repo = data_repo(),
    tag = "data-latest",
    .token = data_token()
  )
  local <- stats::setNames(file.size(others), others)
  published <- release$size[match(basename(others), release$file_name)]
  stale <- basename(others)[
    is.na(local) | is.na(published) | published != local
  ]
  if (length(stale) > 0L) {
    stop(
      "Local data/ differs from data-latest (",
      paste(stale, collapse = ", "),
      "); run data-raw/pull-data.R, then this script again."
    )
  }
  if (with_roster) {
    # The roster splice must retain the release's coach/NFL roles, including
    # when --no-pull publishes a fact spliced by an earlier invocation.
    release_dir <- tempfile("membership-release-")
    dir.create(release_dir)
    piggyback::pb_download(
      file = basename(membership_path),
      repo = data_repo(),
      tag = "data-latest",
      dest = release_dir,
      overwrite = TRUE,
      .token = data_token()
    )
    release_roles <- arrow::read_parquet(file.path(
      release_dir,
      basename(membership_path)
    )) |>
      dplyr::filter(.data$role != "college_player")
    local_roles <- arrow::read_parquet(membership_path) |>
      dplyr::filter(.data$role != "college_player") |>
      dplyr::select(tidyselect::all_of(names(release_roles)))
    roles_match <- identical(
      dplyr::arrange(local_roles, dplyr::across(dplyr::everything())),
      dplyr::arrange(release_roles, dplyr::across(dplyr::everything()))
    )
    if (!roles_match) {
      stop(
        "Local coach/NFL membership roles differ from data-latest; not publishing."
      )
    }
  }
  # A cached pb_list() made pb_upload() silently upload nothing (2026-11-22):
  # clear it and confirm each asset through the GitHub API.
  piggyback::.pb_cache_clear()
  upload <- c(rebuilt, "data/cfb2nfl.duckdb")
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
  # The asset list lags a fresh upload by a minute or so (2026-11-24: the
  # first check saw the old sizes of files that had landed), so poll.
  for (attempt in 1:6) {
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
    if (length(missing) == 0L) {
      break
    }
    Sys.sleep(30)
  }
  if (length(missing) > 0L) {
    stop("Upload did not land for: ", paste(basename(missing), collapse = ", "))
  }
  cat("Published and verified; merge, or dispatch site.yaml.\n")
}
