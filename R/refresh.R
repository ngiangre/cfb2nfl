# Refresh mode: whether a build ingests (refresh_enabled()), which seasons and
# games a refresh pulls (refresh_seasons(), play_stats_games_to_pull()), and
# how the pulled rows replace their own seasons or games in the published
# parquet (splice_seasons(), splice_play_stats(); decision 0034).
#
# No API calls: pure functions of a date, environment variables, and local
# files. The ingest targets call these to decide what to pull and to merge it.

#' Source groups for season-keyed refresh
#'
#' Maps each season-keyed source to the calendar rule that decides its
#' "current" season (decision 0034, section 3).
#'
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' refresh_source_groups[c("roster", "recruiting", "picks", "nfl_pbp")]
#' table(refresh_source_groups)
#' }
refresh_source_groups <- c(
  games = "cfb",
  game_team_stats = "cfb",
  game_player_stats = "cfb",
  player_stats = "cfb",
  roster = "cfb",
  coaches = "cfb",
  plays = "cfb",
  play_stats = "cfb",
  recruiting = "recruiting",
  picks = "draft",
  nfl_draft_picks = "draft",
  combine = "draft",
  nfl_rosters = "nfl",
  nfl_player_stats = "nfl",
  nfl_pbp = "nfl",
  nfl_participation = "nfl",
  nfl_snap_counts = "nfl",
  nfl_rosters_weekly = "nfl"
)

#' Play-level NFL sources and their first season
#'
#' The NFL play-by-play, participation, snap-count and weekly-roster tables
#' (feature F23) start in 2022: only the seasons the next investigations use.
#' Widening the window is a change to `nfl_play_min_season` plus a full NFL
#' pull (`data-raw/refresh-nfl.R`).
#'
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' nfl_play_sources
#' nfl_play_min_season
#' }
nfl_play_sources <- c(
  "nfl_pbp",
  "nfl_participation",
  "nfl_snap_counts",
  "nfl_rosters_weekly"
)

#' @rdname nfl_play_sources
#' @keywords internal
nfl_play_min_season <- 2022L

#' Published names of the play-level NFL tables
#'
#' The two play-level NFL sources keep their F23 source keys (`nfl_pbp`,
#' `nfl_participation`) in target and function names, but the published
#' parquet files and DuckDB tables carry the spelled-out names (F26 slice 8,
#' decision 0070). `nfl_snap_counts` and `nfl_rosters_weekly` keep their
#' source names as published (`nfl_snap_counts.parquet`, and the weekly
#' roster through its `fact_membership_week` fact).
#'
#' @return A named character vector, source key -> published table name.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' nfl_play_published_names()
#' }
nfl_play_published_names <- function() {
  c(
    nfl_pbp = "national_football_league_play_by_play",
    nfl_participation = "national_football_league_participation"
  )
}

#' The season a source's `current` selector refers to
#'
#' Also the upper bound of the source's window: nothing later than this season
#' is ingested.
#'
#' @param source One of the names in `refresh_source_groups`.
#' @param date A date (or anything [as.Date()] accepts).
#'
#' @return A single integer season: the source group's current season on
#'   `date` ([current_season()] for college, recruiting and NFL sources,
#'   [draft_season()] for draft sources).
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # In mid-May the 2026 draft is done but the 2025 college season is still
#' # the latest one.
#' refresh_season_for("roster", as.Date("2026-05-15"))
#' refresh_season_for("picks", as.Date("2026-05-15"))
#' }
refresh_season_for <- function(source, date = Sys.Date()) {
  group <- refresh_source_group(source)
  season <- switch(
    group,
    cfb = current_season(date),
    # The class enrolled this season: CFBD assigns athlete ids to a class
    # once it enrolls, and the cleaned table keeps only recruits with an id,
    # so the incoming class (all ids missing) would add no rows.
    recruiting = current_season(date),
    draft = draft_season(date),
    nfl = current_season(date)
  )
  as.integer(season)
}

#' Validate a source name and return its group
#'
#' @param source A single source name.
#'
#' @return A single string, the source's group: `"cfb"`, `"recruiting"`,
#'   `"draft"` or `"nfl"`. Errors on an unknown source.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' refresh_source_group("plays")
#' refresh_source_group("combine")
#' }
refresh_source_group <- function(source) {
  if (!is.character(source) || length(source) != 1L || is.na(source)) {
    cli::cli_abort("{.arg source} must be a single source name.")
  }
  if (!source %in% names(refresh_source_groups)) {
    cli::cli_abort(c(
      "Unknown season-keyed source {.val {source}}.",
      "i" = "Known sources: {.val {names(refresh_source_groups)}}."
    ))
  }
  unname(refresh_source_groups[[source]])
}

#' Seasons to ingest for one source
#'
#' Parses the `CFB2NFL_REFRESH_SEASONS` selector (decision 0034, section 2).
#' An unset or empty spec means the full window, `min_season` through the
#' source's current season. Otherwise the spec is a comma-separated list of
#' tokens, each one of:
#'
#' - `current`: the source's current season ([refresh_season_for()]);
#' - a single year, e.g. `2024`;
#' - an inclusive range, e.g. `2010:2025`.
#'
#' Seasons outside the source's window (before `min_season` or after the
#' current season) are dropped with a warning.
#'
#' @param spec The selector string. Defaults to the `CFB2NFL_REFRESH_SEASONS`
#'   environment variable.
#' @param source A season-keyed source name (see `refresh_source_groups`).
#' @param min_season The earliest season in the window.
#' @param date The date the window is evaluated at.
#'
#' @return An integer vector of seasons, sorted and unique, all inside
#'   `min_season` to the source's current season; a selector that names none of
#'   them is an error.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' on <- as.Date("2025-11-15")
#' refresh_seasons("", "roster", min_season = 2022, date = on) # full window
#' refresh_seasons("current", "roster", date = on)
#' refresh_seasons("2021, 2023:2024", "roster", date = on)
#' # Out-of-window seasons are dropped with a warning.
#' refresh_seasons("2008:2011", "roster", date = on)
#' }
refresh_seasons <- function(
  spec = Sys.getenv("CFB2NFL_REFRESH_SEASONS", ""),
  source,
  min_season = 2010L,
  date = Sys.Date()
) {
  max_season <- refresh_season_for(source, date)
  min_season <- as.integer(min_season)
  if (length(min_season) != 1L || is.na(min_season)) {
    cli::cli_abort("{.arg min_season} must be a single year.")
  }
  if (min_season > max_season) {
    cli::cli_abort(
      "The window for {.val {source}} is empty ({min_season} to {max_season})."
    )
  }

  if (is.null(spec) || length(spec) == 0L || is.na(spec[[1]])) {
    spec <- ""
  }
  if (!is.character(spec) || length(spec) != 1L) {
    cli::cli_abort("The refresh seasons selector must be a single string.")
  }
  spec <- trimws(spec)
  if (!nzchar(spec)) {
    return(seq.int(min_season, max_season))
  }

  # strsplit() drops a trailing empty token, so restore it explicitly.
  tokens <- strsplit(spec, ",", fixed = TRUE)[[1]]
  if (endsWith(spec, ",")) {
    tokens <- c(tokens, "")
  }
  tokens <- trimws(tokens)
  if (any(!nzchar(tokens))) {
    cli::cli_abort(c(
      "Empty token in the refresh seasons selector {.val {spec}}.",
      "i" = "Use a comma-separated list, e.g. {.val 2021,2023:2025}."
    ))
  }

  seasons <- unlist(lapply(tokens, parse_season_token, max_season = max_season))
  seasons <- sort(unique(as.integer(seasons)))

  in_window <- seasons >= min_season & seasons <= max_season
  if (any(!in_window)) {
    cli::cli_warn(
      "Dropping seasons outside the {.val {source}} window ({min_season} to {max_season}): {seasons[!in_window]}."
    )
  }
  seasons <- seasons[in_window]
  if (length(seasons) == 0L) {
    cli::cli_abort(
      "The refresh seasons selector {.val {spec}} selects no season in the {.val {source}} window ({min_season} to {max_season})."
    )
  }
  seasons
}

#' Parse one token of the seasons selector
#'
#' @param token A single trimmed token.
#' @param max_season The source's current season (the value of `current`).
#'
#' @return An integer vector of the seasons the token names (one for
#'   `current` or a year, several for a range). Errors on any other token.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' parse_season_token("current", max_season = 2025L)
#' parse_season_token("2019:2021", max_season = 2025L)
#' }
parse_season_token <- function(token, max_season) {
  if (identical(token, "current")) {
    return(max_season)
  }
  if (grepl("^[0-9]{4}$", token)) {
    return(as.integer(token))
  }
  if (grepl("^[0-9]{4}:[0-9]{4}$", token)) {
    bounds <- as.integer(strsplit(token, ":", fixed = TRUE)[[1]])
    if (bounds[[1]] > bounds[[2]]) {
      cli::cli_abort(
        "Range {.val {token}} runs backwards; write it as {.val {paste0(bounds[[2]], ':', bounds[[1]])}}."
      )
    }
    return(seq.int(bounds[[1]], bounds[[2]]))
  }
  cli::cli_abort(c(
    "Unrecognized token {.val {token}} in the refresh seasons selector.",
    "i" = "Use {.val current}, a year such as {.val 2024}, or a range such as {.val 2010:2025}."
  ))
}

#' Does the selector cover a source's full window?
#'
#' A full-window refresh rebuilds the table from scratch (today's behavior);
#' anything narrower splices into the published table ([splice_seasons()]).
#'
#' @inheritParams refresh_seasons
#' @return A single logical: `TRUE` when the selector selects every season in
#'   the source's window (the build rebuilds the table), `FALSE` when it
#'   splices.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' on <- as.Date("2025-11-15")
#' refresh_is_full("", "roster", date = on)
#' refresh_is_full("current", "roster", date = on)
#' }
refresh_is_full <- function(
  spec = Sys.getenv("CFB2NFL_REFRESH_SEASONS", ""),
  source,
  min_season = 2010L,
  date = Sys.Date()
) {
  setequal(
    refresh_seasons(spec, source, min_season, date),
    refresh_seasons("", source, min_season, date)
  )
}

#' Seasons to pull for a play-level NFL source
#'
#' The play-level NFL tables follow the same `CFB2NFL_REFRESH_SEASONS`
#' selector as every other season-keyed source, but only inside their own
#' window (`nfl_play_min_season` to the current NFL season). A selector that
#' names no season in that window, such as a college backfill of 2015,
#' selects nothing here instead of aborting, so the NFL tables are kept as
#' published. A college selector that overlaps the window (`2021:2023`) also
#' re-pulls those NFL seasons; nflverse costs no CFBD calls.
#'
#' @inheritParams refresh_seasons
#' @return An integer vector of seasons inside the play-level window
#'   (`min_season` to the current NFL season), sorted; empty when the selector
#'   names none of them.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' on <- as.Date("2025-11-15")
#' nfl_refresh_seasons("2021:2023", "nfl_pbp", date = on)
#' # A college backfill outside the window selects nothing here.
#' nfl_refresh_seasons("2015", "nfl_pbp", date = on)
#' }
nfl_refresh_seasons <- function(
  spec = Sys.getenv("CFB2NFL_REFRESH_SEASONS", ""),
  source,
  min_season = nfl_play_min_season,
  date = Sys.Date()
) {
  window <- refresh_seasons("", source, min_season, date)
  # Parse against an open lower bound so out-of-window years drop silently;
  # malformed or all-future selectors still abort as they do for CFB sources.
  selected <- suppressWarnings(refresh_seasons(spec, source, 1L, date))
  window[window %in% selected]
}

#' Does the selector cover a play-level NFL source's whole window?
#'
#' @inheritParams nfl_refresh_seasons
#' @return A single logical: `TRUE` when every season from `min_season` to
#'   the current NFL season is selected.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' on <- as.Date("2025-11-15")
#' nfl_refresh_is_full("", "nfl_pbp", date = on)
#' nfl_refresh_is_full("current", "nfl_pbp", date = on)
#' }
nfl_refresh_is_full <- function(
  spec = Sys.getenv("CFB2NFL_REFRESH_SEASONS", ""),
  source,
  min_season = nfl_play_min_season,
  date = Sys.Date()
) {
  identical(
    nfl_refresh_seasons(spec, source, min_season, date),
    refresh_seasons("", source, min_season, date)
  )
}

#' Splice a play-level NFL source into its published table
#'
#' The `*_file` build for the play-level NFL tables: clean the pulled rows and
#' splice them over the selected seasons ([splice_seasons()]), rebuilding the
#' table on a full-window pull. `NULL` when the selector names no NFL season,
#' so [parquet_asset()] keeps the published file.
#'
#' @param raw The pulled rows (`NULL` when nothing was pulled).
#' @param clean The table's clean function.
#' @param source The source name (one of `nfl_play_sources`).
#' @param path The published parquet.
#' @return The cleaned table to publish: the published rows of unselected
#'   seasons plus `clean(raw)` for the selected ones ([splice_seasons()]), or
#'   `NULL` when `CFB2NFL_REFRESH_SEASONS` names no NFL season.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # Published: two seasons of a toy play table.
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(
#'   tibble::tibble(
#'     season = c(2024L, 2025L),
#'     play_id = c(1L, 2L),
#'     epa = c(0.4, -0.1)
#'   ),
#'   path
#' )
#' # The weekly run re-pulls 2025: its rows are replaced, 2024's are kept.
#' pulled <- tibble::tibble(
#'   season = 2025L,
#'   play_id = c(2L, 3L),
#'   epa = c(-0.2, 1.1)
#' )
#' withr::with_envvar(
#'   c(CFB2NFL_REFRESH_SEASONS = "2025"),
#'   splice_nfl_play(pulled, clean = identity, source = "nfl_pbp", path = path)
#' )
#' # A college-only backfill leaves the NFL table as published.
#' withr::with_envvar(
#'   c(CFB2NFL_REFRESH_SEASONS = "2015"),
#'   splice_nfl_play(pulled, clean = identity, source = "nfl_pbp", path = path)
#' )
#' }
splice_nfl_play <- function(raw, clean, source, path) {
  seasons <- nfl_refresh_seasons(source = source)
  if (length(seasons) == 0L) {
    return(NULL)
  }
  splice_seasons(
    clean(raw),
    path,
    "season",
    seasons,
    full = nfl_refresh_is_full(source = source)
  )
}

#' Rows per season of the published play-level NFL tables and membership fact
#'
#' Evidence for the weekly refresh: compared before and after a run, only the
#' refreshed seasons should move (`data-current.yaml`, `data-raw/refresh-nfl.R`).
#' The weekly roster source is reported through its derived membership fact.
#'
#' @param data_dir Directory holding the published parquet.
#' @return A tibble, one row per published NFL table and season, with `table`,
#'   `season` and `rows`; tables not yet published are absent (zero rows when
#'   none is).
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # The toy play-by-play and participation, published to a data directory.
#' dir <- tempfile()
#' dir.create(dir)
#' arrow::write_parquet(
#'   load_fixture("national_football_league_play_by_play"),
#'   file.path(dir, "national_football_league_play_by_play.parquet")
#' )
#' arrow::write_parquet(
#'   load_fixture("national_football_league_participation"),
#'   file.path(dir, "national_football_league_participation.parquet")
#' )
#' nfl_play_row_counts(dir)
#' }
nfl_play_row_counts <- function(data_dir = "data") {
  sources <- stats::setNames(nfl_play_sources, nfl_play_sources)
  sources[names(nfl_play_published_names())] <- unname(
    nfl_play_published_names()
  )
  sources[["nfl_rosters_weekly"]] <- "fact_membership_week"
  counts <- lapply(names(sources), function(s) {
    path <- file.path(data_dir, paste0(sources[[s]], ".parquet"))
    if (!file.exists(path)) {
      return(NULL)
    }
    arrow::read_parquet(path, col_select = "season") |>
      dplyr::count(.data$season, name = "rows") |>
      dplyr::mutate(table = sources[[s]], .before = 1)
  })
  dplyr::bind_rows(
    tibble::tibble(table = character(), season = integer(), rows = integer()),
    counts
  )
}

#' Splice freshly cleaned seasons into the published table
#'
#' A season-scoped refresh (decision 0034) re-ingests only some seasons. The
#' published asset stays one parquet per table (one `data-latest` release, no
#' partition directories), so the fresh rows replace exactly those seasons'
#' rows in the existing file and every other season is kept as published.
#'
#' Guards, all failing before anything is written:
#' - the existing file must be present (download `data-latest` first);
#' - the fresh rows must have the published columns (a schema change needs a
#'   full refresh, which rebuilds every season);
#' - no refreshed season may shrink below `min_ratio` of its published rows,
#'   so a truncated or failed pull cannot silently replace good data. A season
#'   with no published rows (a new season) is not checked.
#'
#' @param fresh The freshly cleaned rows for `seasons`.
#' @param path The published parquet to splice into.
#' @param season_col The table's season column (e.g. `"season"`, `"hs_class"`).
#' @param seasons The seasons `fresh` replaces.
#' @param full When `TRUE`, `fresh` is the whole table and is returned as is.
#' @param dedupe Optional function applied after binding (e.g. to restore a
#'   one-row-per-athlete key, see [clean_recruiting_duplicates()]).
#' @param min_ratio Smallest allowed fresh-to-published row ratio per season.
#' @param within Optional column that further partitions each season's
#'   replacement (e.g. `"role"` on `fact_membership_season`). When given, a
#'   refresh replaces only the `(season, within)` groups present in `fresh`;
#'   the season's other groups are kept, and the shrink guard runs per group.
#' @param required_groups Group strings from `groups()` that must be treated as
#'   refreshed even when absent from `fresh`, so an empty required pull fails
#'   the shrink guard instead of silently retaining published rows.
#' @param allow_new_columns Whether fresh-only columns may be added to the
#'   published schema as typed missing values on its retained rows. Used by the
#'   full-roster refresh, whose source can gain a column without a full rebuild.
#' @return A tibble with the published columns: the published rows of every
#'   season not in `seasons`, then `fresh` (then `dedupe()` when given). With
#'   `full = TRUE`, `fresh` unchanged. Errors, writing nothing, on a missing
#'   file, a column mismatch or a shrunken season.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' path <- tempfile(fileext = ".parquet")
#' published <- tibble::tibble(
#'   playerId = c("101", "102", "101"),
#'   season = c(2024L, 2024L, 2025L)
#' )
#' arrow::write_parquet(published, path)
#' # A season-scoped refresh of 2025 adds a newly rostered player.
#' fresh <- tibble::tibble(playerId = c("101", "201"), season = 2025L)
#' splice_seasons(fresh, path, "season", seasons = 2025L)
#' # A truncated pull (2024 comes back empty) is refused and nothing is written.
#' try(splice_seasons(published[0, ], path, "season", seasons = 2024L))
#' }
splice_seasons <- function(
  fresh,
  path,
  season_col,
  seasons,
  full = FALSE,
  dedupe = NULL,
  min_ratio = 0.5,
  within = NULL,
  required_groups = NULL,
  allow_new_columns = FALSE
) {
  if (isTRUE(full)) {
    return(fresh)
  }
  if (!file.exists(path)) {
    cli::cli_abort(c(
      "Season-scoped refresh needs the published {.path {path}} to splice into.",
      "i" = "Download the {.val data-latest} release first ({.file data-raw/pull-data.R}), or run a full refresh."
    ))
  }
  old <- arrow::read_parquet(path)
  added <- setdiff(names(fresh), names(old))
  missing <- setdiff(names(old), names(fresh))
  if (length(missing) || (length(added) && !allow_new_columns)) {
    cli::cli_abort(c(
      "Fresh rows for {.path {path}} do not match the published columns.",
      "x" = "Added: {.val {added}}; missing: {.val {missing}}.",
      "i" = "A schema change needs a full refresh (unset {.envvar CFB2NFL_REFRESH_SEASONS}), or a full-roster refresh for new roster columns."
    ))
  }
  for (column in added) {
    old[[column]] <- fresh[[column]][rep(NA_integer_, nrow(old))]
  }
  groups <- function(x) {
    season <- as.character(x[[season_col]])
    if (is.null(within)) {
      season
    } else {
      paste(season, x[[within]], sep = "|")
    }
  }
  refreshed <- if (is.null(within)) {
    # Every refreshed season is replaced, even when `fresh` has no rows for it.
    as.character(seasons)
  } else {
    fresh |>
      dplyr::filter(.data[[season_col]] %in% seasons) |>
      dplyr::distinct(.data[[season_col]], .data[[within]]) |>
      dplyr::mutate(
        group = paste(.data[[season_col]], .data[[within]], sep = "|")
      ) |>
      dplyr::pull("group")
  }
  refreshed <- union(refreshed, required_groups)
  old_groups <- groups(old)
  old_n <- tabulate(
    match(old_groups[old[[season_col]] %in% seasons], refreshed),
    length(refreshed)
  )
  new_n <- tabulate(match(groups(fresh), refreshed), length(refreshed))
  shrunk <- refreshed[old_n > 0 & new_n < min_ratio * old_n]
  if (length(shrunk) > 0) {
    idx <- match(shrunk, refreshed)
    cli::cli_abort(c(
      "Refreshed seasons shrank below {min_ratio * 100}% of their published rows in {.path {path}}: {shrunk}.",
      "i" = "Published: {old_n[idx]}; fresh: {new_n[idx]}. The pull is likely truncated; nothing was written."
    ))
  }
  # Only the refreshed groups may arrive from `fresh`: a builder that
  # recomputes the full history (e.g. from a spliced published input) must
  # not re-append every other season (the doubled-table bug the 2026-12-13
  # refresh exposed on statistic_team_game).
  out <- dplyr::bind_rows(
    old[
      !(old[[season_col]] %in% seasons & old_groups %in% refreshed),
      ,
      drop = FALSE
    ],
    fresh[groups(fresh) %in% refreshed, names(old), drop = FALSE]
  )
  if (!is.null(dedupe)) {
    out <- dedupe(out)
  }
  out
}

#' Splice the season membership fact
#'
#' College players follow the roster selector. Coaches and NFL season rosters
#' are whole-table pulls, so every group present for those roles is refreshed;
#' unselected college-player seasons stay as published.
#'
#' @param fresh Output of [build_fact_membership_season()].
#' @param path The published membership parquet to splice into.
#' @param seasons College roster seasons being refreshed.
#' @param full Whether `fresh` covers the complete college roster window.
#' @param allow_new_columns Whether to permit fresh-only columns, filling their
#'   values on retained published rows with typed missing values.
#' @return The spliced membership fact, or `fresh` on a full refresh.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' season <- load_fixture("fact_membership_season")
#' fresh <- build_fact_membership_season(
#'   load_fixture("roster"),
#'   membership_coaches(season, org),
#'   membership_nfl_roster(season),
#'   org
#' )
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(fresh, path)
#' splice_fact_membership_season(fresh, path, seasons = 2025L)
#' }
splice_fact_membership_season <- function(
  fresh,
  path,
  seasons = refresh_seasons(source = "roster"),
  full = refresh_is_full(source = "roster"),
  allow_new_columns = FALSE
) {
  other_role_seasons <- fresh$season[fresh$role != "college_player"]
  fresh <- dplyr::filter(
    fresh,
    .data$role != "college_player" | .data$season %in% seasons
  )
  splice_seasons(
    fresh,
    path,
    "season",
    sort(unique(c(seasons, other_role_seasons))),
    full = full,
    within = "role",
    required_groups = paste(seasons, "college_player", sep = "|"),
    allow_new_columns = allow_new_columns
  )
}

#' Splice only college players into the season membership fact
#'
#' Used by the full-roster outcomes refresh, which has no freshly pulled coach
#' or NFL-season-roster input. Those roles come from the published fact, so a
#' full roster window is still a role-scoped splice rather than a full-fact
#' replacement.
#'
#' @param fresh Output of [build_college_player_membership()].
#' @inheritParams splice_fact_membership_season
#' @return The published fact with only its college-player seasons replaced.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' season <- load_fixture("fact_membership_season")
#' fresh <- build_fact_membership_season(
#'   load_fixture("roster"),
#'   membership_coaches(season, org),
#'   membership_nfl_roster(season),
#'   org
#' )
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(fresh, path)
#' splice_fact_membership_roster(
#'   build_college_player_membership(load_fixture("roster"), org),
#'   path,
#'   seasons = 2025L
#' )
#' }
splice_fact_membership_roster <- function(
  fresh,
  path,
  seasons = refresh_seasons(source = "roster")
) {
  if (!file.exists(path)) {
    cli::cli_abort(c(
      "Roster refresh needs the published {.path {path}} to preserve coach and NFL roles.",
      "i" = "Download the {.val data-latest} release first ({.file data-raw/pull-data.R})."
    ))
  }
  if (any(fresh$role != "college_player")) {
    cli::cli_abort("{.arg fresh} must contain only college-player rows.")
  }
  published <- arrow::read_parquet(path)
  other_role_columns <- c(
    "school_name",
    "coach_name",
    "coach_conference",
    "head_coach_games",
    "head_coach_wins",
    "head_coach_losses",
    "simple_rating_system",
    "sp_plus_overall",
    "sp_plus_offense",
    "sp_plus_defense",
    "player_name",
    "team_code",
    "status_code",
    "years_experience",
    "college_text",
    "rookie_year"
  )
  dropped <- setdiff(
    setdiff(names(published), names(fresh)),
    other_role_columns
  )
  if (length(dropped)) {
    cli::cli_abort(
      "The roster pull dropped published college columns: {.val {dropped}}."
    )
  }
  fresh <- dplyr::bind_rows(
    dplyr::filter(published, .data$role != "college_player"),
    fresh
  )
  splice_fact_membership_season(
    fresh,
    path,
    seasons = seasons,
    full = FALSE,
    allow_new_columns = TRUE
  )
}

#' Splice the weekly membership fact by NFL season
#'
#' @param fresh Output of [build_fact_membership_week()].
#' @param path The published membership parquet to splice into.
#' @param seasons NFL weekly-roster seasons being refreshed.
#' @param full Whether `fresh` covers the complete play-level NFL window.
#' @return The spliced membership fact, `fresh` on a full refresh, or `NULL`
#'   when the selector names no NFL season.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' weekly <- membership_nfl_roster_weekly(load_fixture("fact_membership_week"))
#' fresh <- build_fact_membership_week(weekly, org)
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(fresh, path)
#' splice_fact_membership_week(fresh, path, seasons = 2020L)
#' }
splice_fact_membership_week <- function(
  fresh,
  path,
  seasons = nfl_refresh_seasons(source = "nfl_rosters_weekly"),
  full = nfl_refresh_is_full(source = "nfl_rosters_weekly")
) {
  if (length(seasons) == 0L) {
    return(NULL)
  }
  splice_seasons(fresh, path, "season", seasons, full = full)
}

#' Estimate the CFBD calls a refresh will make
#'
#' Mirrors the ingest call patterns: one call per season for player stats,
#' roster, and recruiting; two `/games` calls per season (regular and
#' postseason); one `/games/teams`, one `/games/players`, and one `/plays`
#' call per played week; plus one call each for the whole-table
#' `/draft/picks`, `/coaches`, `/teams`, `/plays/types`, and
#' `/plays/stats/types`. Week counts come from the published games; a season
#' not yet published is assumed to have `default_weeks` played weeks. The
#' opt-in per-game `/plays/stats` pull ([play_stats_enabled()]) adds one call
#' per game in `play_stats_games`. nflverse sources cost no CFBD calls.
#'
#' @param seasons Named list of season vectors for `games`, `player_stats`,
#'   `roster`, and `recruiting` (as from [refresh_seasons()]).
#' @param games The published games: `fact_game` (`season`, `season_type`,
#'   `week`, `completed`) or cleaned games (`seasonType`), or `NULL`.
#' @param default_weeks Played weeks assumed for an unpublished season.
#' @param play_stats_games Games the per-game play-stats pull will query (0
#'   when it is off).
#' @return A named integer vector of estimated CFBD calls by endpoint
#'   (`games`, `game_team_stats`, `game_player_stats`, `plays`, `play_stats`,
#'   `player_stats`, `roster`, `recruiting`, `whole_tables`), then their
#'   `total`.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # Published games: two completed regular-season weeks of 2025.
#' games <- tibble::tibble(
#'   season = 2025L,
#'   seasonType = "regular",
#'   week = c(1L, 1L, 2L),
#'   completed = TRUE
#' )
#' seasons <- list(
#'   games = 2025L,
#'   player_stats = 2025L,
#'   roster = 2025L,
#'   recruiting = 2025L
#' )
#' estimate_refresh_calls(seasons, games)
#' # An unpublished season is assumed to have 16 played weeks.
#' estimate_refresh_calls(list(games = 2026L), games)["total"]
#' }
estimate_refresh_calls <- function(
  seasons,
  games = NULL,
  default_weeks = 16L,
  play_stats_games = 0L
) {
  game_seasons <- seasons$games
  weeks <- if (is.null(games)) {
    0L
  } else {
    nrow(game_week_slots(games, game_seasons, completed_only = TRUE))
  }
  known <- if (is.null(games)) {
    integer()
  } else {
    unique(collect_cols(games, "season")$season)
  }
  weeks <- weeks + default_weeks * sum(!game_seasons %in% known)
  calls <- c(
    games = 2L * length(game_seasons),
    game_team_stats = as.integer(weeks),
    game_player_stats = as.integer(weeks),
    plays = as.integer(weeks),
    play_stats = as.integer(play_stats_games),
    player_stats = length(seasons$player_stats),
    roster = length(seasons$roster),
    recruiting = length(seasons$recruiting),
    whole_tables = 5L
  )
  c(calls, total = sum(calls))
}

#' Is the pipeline running in refresh (re-ingest) mode?
#'
#' Refresh mode is opt-in via the `CFB2NFL_REFRESH` environment variable so the
#' pipeline can run offline against committed/downloaded parquet by default
#' (decision 0017). The site build and ordinary analysis leave it unset.
#'
#' @return A single logical: `TRUE` when `CFB2NFL_REFRESH` parses as true
#'   (`"true"`, `"TRUE"`, `"T"`), otherwise `FALSE`.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' withr::with_envvar(c(CFB2NFL_REFRESH = "true"), refresh_enabled())
#' withr::with_envvar(c(CFB2NFL_REFRESH = NA), refresh_enabled())
#' }
refresh_enabled <- function() {
  isTRUE(as.logical(Sys.getenv("CFB2NFL_REFRESH", "false")))
}

#' Materialize (in refresh mode) or track a parquet data asset
#'
#' The pipeline's ingest targets call this (decision 0017). In **refresh mode**
#' ([refresh_enabled()]) it calls `build()` and writes the result to `path`; in
#' **track mode** (the default) it assumes `path` already exists — committed, or
#' downloaded from the `data-latest` release — and simply returns it, so the DAG
#' runs with no API key. Returned so a `format = "file"` target can track it.
#'
#' @param path Destination parquet path.
#' @param build A zero-argument function returning the table to write (e.g. an
#'   `ingest_*()` function). Only evaluated in refresh mode. It may return
#'   `NULL` when the refresh selects none of the table's seasons; the
#'   published file is then kept as is.
#'
#' @return `path`, visibly, so a `format = "file"` target tracks it. In
#'   refresh mode the file now holds `build()`'s table (unchanged when
#'   `build()` returns `NULL`); in track mode the file must already exist, or
#'   it errors.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' path <- tempfile(fileext = ".parquet")
#' build <- function() tibble::tibble(team = c("Georgia", "Troy"))
#' # Refresh mode builds and writes the table.
#' withr::with_envvar(c(CFB2NFL_REFRESH = "true"), parquet_asset(path, build))
#' arrow::read_parquet(path)
#' # Track mode only checks the file is there; build() is never called.
#' withr::with_envvar(c(CFB2NFL_REFRESH = NA), parquet_asset(path, stop))
#' }
parquet_asset <- function(path, build) {
  if (refresh_enabled()) {
    rlang::check_installed("arrow", reason = "to write a parquet data asset.")
    out <- build()
    if (!is.null(out)) {
      dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
      arrow::write_parquet(out, path)
    } else if (!file.exists(path)) {
      cli::cli_abort(c(
        "The refresh selected nothing to write for {.path {path}}, and it is not published yet.",
        "i" = "Download the {.val data-latest} release, or pull the table's full window."
      ))
    }
  } else if (!file.exists(path)) {
    cli::cli_abort(c(
      "Data asset {.path {path}} not found and refresh is off.",
      "i" = "Set {.envvar CFB2NFL_REFRESH=true} to ingest it, or download the {.val data-latest} release."
    ))
  }
  path
}

#' Materialize (in refresh mode) or track the two game facts together
#'
#' The pair counterpart of [parquet_asset()] (decision 0066): `fact_game` and
#' `fact_team_game` describe the same games, so one target owns both files and
#' a refresh invalidates and publishes them together. In **refresh mode** the
#' freshly cleaned games become both facts ([build_fact_game()],
#' [build_fact_team_game()]) and, unless the refresh is full, are spliced into
#' the published pair by [splice_game_facts()]. Both results are validated
#' and both writes are staged before either replaces its published file, so
#' a failed check or write cannot leave one fact new and the other stale. In
#' **track mode** both files must already exist.
#'
#' @param paths Named character vector of the two destination parquet paths
#'   (`fact_game`, `fact_team_game`).
#' @param games Freshly cleaned games ([clean_games()]) for the refreshed
#'   seasons, or a zero-argument function returning them (so track mode never
#'   evaluates it). Read only in refresh mode.
#' @param seasons The refreshed game seasons ([refresh_seasons()]); `NULL`
#'   means the whole window.
#' @param full Whether `games` covers the complete window, so nothing is
#'   spliced. Defaults to `seasons` being `NULL`.
#' @return `paths`, so a `format = "file"` target tracks both. Select one with
#'   [game_fact_path()].
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' paths <- c(
#'   fact_game = file.path(tempdir(), "fact_game.parquet"),
#'   fact_team_game = file.path(tempdir(), "fact_team_game.parquet")
#' )
#' withr::with_envvar(
#'   c(CFB2NFL_REFRESH = "true"),
#'   game_facts_asset(paths, load_fixture("games"))
#' )
#' arrow::read_parquet(paths[["fact_game"]])[1:3, 1:4]
#' }
game_facts_asset <- function(
  paths,
  games,
  seasons = NULL,
  full = is.null(seasons)
) {
  if (refresh_enabled()) {
    rlang::check_installed("arrow", reason = "to write the game facts.")
    names(paths) <- names(paths) %||% c("fact_game", "fact_team_game")
    published <- paths[c("fact_game", "fact_team_game")]
    if (!isTRUE(full) && !length(seasons)) {
      # Nothing selected: the published pair stays as is.
      if (!all(file.exists(published))) {
        cli::cli_abort(c(
          "The refresh selected no game seasons, and {.path {published[!file.exists(published)]}} {?is/are} not published yet.",
          "i" = "Download the {.val data-latest} release, or pull the full window."
        ))
      }
      return(paths)
    }
    fresh <- if (is.function(games)) games() else games
    facts <- splice_game_facts(
      build_fact_game(fresh),
      build_fact_team_game(fresh),
      published,
      seasons = seasons,
      full = full
    )
    staged <- paste0(published, ".tmp")
    on.exit(unlink(staged[file.exists(staged)]), add = TRUE)
    dir.create(dirname(published[[1]]), showWarnings = FALSE, recursive = TRUE)
    for (i in seq_along(facts)) {
      arrow::write_parquet(facts[[i]], staged[[i]])
    }
    if (!all(file.rename(staged, published))) {
      cli::cli_abort("Renaming the staged game facts into place failed.")
    }
  } else if (!all(file.exists(paths))) {
    cli::cli_abort(c(
      "Game fact asset(s) {.path {paths[!file.exists(paths)]}} not found and refresh is off.",
      "i" = "Download the {.val data-latest} release, or run {.code data-raw/convert-slice4.R} once."
    ))
  }
  paths
}

#' Splice fresh games into the published game facts
#'
#' `fact_game` and `fact_team_game` are refreshed as a pair (decision 0066).
#' The selected seasons' games come from the published `fact_game`; both
#' facts drop the rows of those `game_identifier`s and take the fresh rows in
#' their place, so `fact_team_game`, which has no season, is replaced entirely
#' through its games. The game side reuses [splice_seasons()] (missing file,
#' schema change and the per-season shrink guard). Before anything is
#' returned the pair is checked: unique game keys, exactly one `home` and one
#' `away` row per game, every team-game row naming a game and every game having
#' its two rows. Nothing is written here, so a failure leaves both published
#' files untouched; [game_facts_asset()] stages and renames the result.
#'
#' @param fresh_game Output of [build_fact_game()] for the refreshed games.
#' @param fresh_team_game Output of [build_fact_team_game()] for the same games.
#' @param paths Named character vector of the published `fact_game` and
#'   `fact_team_game` parquet paths.
#' @param seasons Selected game seasons.
#' @param full Whether the fresh tables cover the complete window; then they
#'   are returned unspliced (still checked).
#' @param min_ratio A selected season shrinking below this share of its
#'   published games aborts.
#' @return A list with the spliced `fact_game` and `fact_team_game`, in that
#'   order (the fresh pair on a full refresh).
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' games <- load_fixture("games")
#' paths <- c(
#'   fact_game = tempfile(fileext = ".parquet"),
#'   fact_team_game = tempfile(fileext = ".parquet")
#' )
#' arrow::write_parquet(build_fact_game(games), paths[["fact_game"]])
#' arrow::write_parquet(build_fact_team_game(games), paths[["fact_team_game"]])
#' fresh <- games[games$season == 2024, ]
#' splice_game_facts(
#'   build_fact_game(fresh),
#'   build_fact_team_game(fresh),
#'   paths,
#'   seasons = 2024L
#' )
#' }
splice_game_facts <- function(
  fresh_game,
  fresh_team_game,
  paths,
  seasons,
  full = FALSE,
  min_ratio = 0.5
) {
  check_pair <- function(game, team, what) {
    ids <- game$game_identifier
    sides <- split(team$side, team$game_identifier)
    problems <- c(
      if (anyNA(ids) || anyDuplicated(ids)) "a missing or repeated game key",
      if (anyDuplicated(team[c("game_identifier", "side")])) {
        "a repeated team-game key"
      },
      if (!setequal(ids, team$game_identifier)) {
        "team-game rows and games name different games"
      },
      if (
        !all(vapply(
          sides,
          \(s) length(s) == 2L && setequal(s, c("home", "away")),
          logical(1)
        ))
      ) {
        "a game without exactly one home and one away row"
      }
    )
    if (length(problems)) {
      cli::cli_abort(c(
        "The {what} game facts are inconsistent: {problems}.",
        "i" = "Neither published game fact was written."
      ))
    }
  }
  check_pair(fresh_game, fresh_team_game, "fresh")
  if (isTRUE(full)) {
    return(list(fact_game = fresh_game, fact_team_game = fresh_team_game))
  }
  team_path <- paths[["fact_team_game"]]
  if (!file.exists(team_path)) {
    cli::cli_abort(c(
      "Season-scoped refresh needs the published {.path {team_path}} to splice into.",
      "i" = "Download the {.val data-latest} release first ({.file data-raw/pull-data.R}), or run a full refresh."
    ))
  }
  if (any(!fresh_game$season %in% seasons)) {
    cli::cli_abort(
      "Fresh games include seasons outside the selection ({.val {setdiff(unique(fresh_game$season), seasons)}}); nothing was written."
    )
  }
  old_game <- if (file.exists(paths[["fact_game"]])) {
    arrow::read_parquet(paths[["fact_game"]])
  }
  game <- splice_seasons(
    fresh_game,
    paths[["fact_game"]],
    "season",
    seasons,
    min_ratio = min_ratio
  )
  old_team <- arrow::read_parquet(team_path)
  added <- setdiff(names(fresh_team_game), names(old_team))
  missing <- setdiff(names(old_team), names(fresh_team_game))
  if (length(added) || length(missing)) {
    cli::cli_abort(c(
      "Fresh rows for {.path {team_path}} do not match the published columns.",
      "x" = "Added: {.val {added}}; missing: {.val {missing}}.",
      "i" = "A schema change needs a full refresh (unset {.envvar CFB2NFL_REFRESH_SEASONS})."
    ))
  }
  replaced <- old_game$game_identifier[old_game$season %in% seasons]
  team <- dplyr::bind_rows(
    old_team[!old_team$game_identifier %in% replaced, , drop = FALSE],
    fresh_team_game[, names(old_team)]
  )
  check_pair(game, team, "spliced")
  list(fact_game = game, fact_team_game = team)
}

#' Splice freshly cleaned plays into the published play fact
#'
#' The play fact keeps its own `season`, so the selected seasons' fresh rows
#' replace those seasons' published rows with [splice_seasons()] (missing
#' file, schema change and the per-season shrink guard included). The fresh
#' plays are built against the *current* game facts
#' ([build_fact_play()] stops on a play whose game is missing).
#'
#' @param plays Freshly cleaned plays ([clean_plays()]) for the refreshed
#'   seasons.
#' @param fact_game,fact_team_game The game facts to resolve games against.
#' @param path The published `fact_play` parquet.
#' @param seasons Selected play seasons.
#' @param full Whether `plays` covers the complete window.
#' @return The spliced play fact, `NULL` when no season was selected (keep the
#'   published file), or the fresh fact on a full refresh.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(
#'   build_fact_play(
#'     plays,
#'     load_fixture("fact_game"),
#'     load_fixture("fact_team_game")
#'   ),
#'   path
#' )
#' splice_fact_play(
#'   plays,
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game"),
#'   path,
#'   seasons = 2025L
#' )
#' }
splice_fact_play <- function(
  plays,
  fact_game,
  fact_team_game,
  path,
  seasons,
  full = FALSE
) {
  if (!isTRUE(full) && !length(seasons)) {
    return(NULL)
  }
  splice_seasons(
    build_fact_play(plays, fact_game, fact_team_game),
    path,
    "season",
    seasons,
    full = full
  )
}

#' Pick one game fact file from the pair
#'
#' [game_facts_asset()] returns both paths; a target tracking them by file
#' loses the vector's names, so this selects by file name.
#'
#' @param files The paths [game_facts_asset()] returned.
#' @param name `"fact_game"` or `"fact_team_game"`.
#' @return The one path whose file is `<name>.parquet`.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' game_fact_path(
#'   c("data/fact_team_game.parquet", "data/fact_game.parquet"),
#'   "fact_game"
#' )
#' }
game_fact_path <- function(files, name) {
  hit <- files[basename(files) == paste0(name, ".parquet")]
  if (length(hit) != 1L) {
    cli::cli_abort("Expected one {.val {name}} file among {.path {files}}.")
  }
  hit
}

#' Is the whole-season play-stats backfill switched on?
#'
#' `/plays/stats` costs one call per game (~1,700 per season), so pulling a
#' past season runs only when `CFB2NFL_PLAYS_STATS` is truthy (decision 0031,
#' Phase 2), and only for an explicit season selection: with the flag on, an
#' unset `CFB2NFL_REFRESH_SEASONS` (the full window, ~28,000 calls) is an
#' error. The current season does not need the flag; it is pulled game by game
#' as games are played ([play_stats_games_to_pull()], decision 0045).
#'
#' @param spec The seasons selector (see [refresh_seasons()]).
#' @return A single logical: `TRUE` when `CFB2NFL_PLAYS_STATS` is truthy and
#'   the selection is narrower than the full window, `FALSE` when the flag is
#'   off. Errors when the flag is on for the full window.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' withr::with_envvar(c(CFB2NFL_PLAYS_STATS = "true"), play_stats_enabled("2024"))
#' withr::with_envvar(c(CFB2NFL_PLAYS_STATS = NA), play_stats_enabled("2024"))
#' try(withr::with_envvar(c(CFB2NFL_PLAYS_STATS = "true"), play_stats_enabled("")))
#' }
play_stats_enabled <- function(
  spec = Sys.getenv("CFB2NFL_REFRESH_SEASONS", "")
) {
  on <- isTRUE(as.logical(Sys.getenv("CFB2NFL_PLAYS_STATS", "false")))
  if (on && refresh_is_full(spec, source = "play_stats")) {
    cli::cli_abort(c(
      "{.envvar CFB2NFL_PLAYS_STATS} is on for the full season window.",
      "i" = "Play stats cost one call per game (~2,100 per season); select seasons with {.envvar CFB2NFL_REFRESH_SEASONS}, e.g. {.val 2025}."
    ))
  }
  on
}

#' Games the play-stats pull should query
#'
#' Decision 0045. For the **current** season: every game with plays that the
#' published `play_stats` does not have yet (a game CFBD had not posted stats
#' for comes back empty, so it is retried on the next run). A published game
#' is not re-pulled: four weeks of measured re-pulls revised 0.1% of rows
#' (issue #68). For a **past** season: every game with plays, but only when
#' `backfill` is `TRUE` ([play_stats_enabled()]); otherwise none.
#'
#' @param season One season.
#' @param plays_games Distinct `(season, gameId)` from `plays`.
#' @param published_ids `gameId`s already in the published `play_stats`.
#' @param backfill Pull a whole past season?
#' @param date The date of the pull.
#' @return An integer vector of game ids to query, in `plays_games` order:
#'   for the current season, the unpublished games; for a past season, all
#'   its games when `backfill`, else none.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' plays_games <- tibble::tibble(season = 2025L, gameId = c(401L, 402L, 403L))
#' # Games 401 and 402 are published; 403 is new.
#' play_stats_games_to_pull(
#'   2025L,
#'   plays_games,
#'   published_ids = c(401L, 402L),
#'   date = as.Date("2025-11-16")
#' )
#' # A past season pulls nothing unless it is a backfill.
#' play_stats_games_to_pull(2025L, plays_games, integer(), date = as.Date("2026-09-15"))
#' }
play_stats_games_to_pull <- function(
  season,
  plays_games,
  published_ids,
  backfill = FALSE,
  date = Sys.Date()
) {
  ids <- unique(plays_games$gameId[plays_games$season == season])
  if (season != current_season(date)) {
    return(if (isTRUE(backfill)) ids else integer())
  }
  ids[!ids %in% published_ids]
}

#' Build the published play-stats table
#'
#' Play stats grow game by game (decision 0045), so the pulled games replace
#' exactly their own rows in the published table and every other game is kept
#' as published. A game the pull returned nothing for keeps its published
#' rows, so an empty response can never delete good data. Before any pull
#' exists, the empty typed table is written.
#'
#' @param raw Raw play stats for the pulled games, or `NULL` (nothing pulled).
#' @param play_stat_types Cleaned dimension ([clean_source()]).
#' @param path The published parquet.
#' @return A tibble, one row per athlete-play-stat (the published
#'   `play_stats` schema): the published rows of games not pulled, then the
#'   cleaned pulled rows. With nothing pulled, the published table (or the
#'   empty typed table) unchanged.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' play_stat_types_raw <- tibble::tibble(id = c(7L, 6L), name = c("Rush", "Tackle"))
#' types <- clean_source(play_stat_types_raw, source_specs()[["play_stat_types"]])
#' path <- tempfile(fileext = ".parquet")
#' # Nothing published or pulled yet: the empty typed table.
#' arrow::write_parquet(splice_play_stats(NULL, types, path), path)
#' # The first pull of game 401 adds its rows.
#' play_stats_raw <- tibble::tibble(
#'   gameId = 401L,
#'   season = 2025L,
#'   week = 10L,
#'   team = c("Alabama", "LSU"),
#'   opponent = c("LSU", "Alabama"),
#'   playId = "40111",
#'   clock = data.frame(minutes = c(14L, 14L), seconds = c(31L, 31L)),
#'   athleteId = c("101", "201"),
#'   athleteName = c("Avery Brooks", "Cole Dupree"),
#'   statType = c("Rush", "Tackle"),
#'   stat = c(12L, 1L)
#' )
#' pulled <- unnest_clock(play_stats_raw)
#' first <- splice_play_stats(pulled, types, path)
#' first[c("gameId", "playId", "athleteId", "statType", "stat")]
#' arrow::write_parquet(first, path)
#' # A backfill re-pull with the rush revised to 14 yards replaces the game's rows.
#' revised <- dplyr::mutate(pulled, stat = c(14L, 1L))
#' splice_play_stats(revised, types, path)[c("athleteId", "stat")]
#' }
splice_play_stats <- function(raw, play_stat_types, path) {
  old <- if (file.exists(path)) {
    arrow::read_parquet(path)
  } else {
    clean_play_stats(NULL, play_stat_types)
  }
  if (is.null(raw) || !nrow(raw)) {
    return(old)
  }
  fresh <- clean_play_stats(raw, play_stat_types)
  if (!setequal(names(fresh), names(old))) {
    cli::cli_abort(c(
      "Fresh play stats do not match the published columns in {.path {path}}.",
      "i" = "A schema change needs every pulled season re-pulled."
    ))
  }
  pulled <- unique(fresh$gameId)
  dplyr::bind_rows(old[!old$gameId %in% pulled, ], fresh[, names(old)])
}

# ---- statistic tables (F26 slice 5, decision 0067) -------------------------

#' Fresh player-game statistic rows from whatever raw arrived
#'
#' A refresh that pulled no college games (the NFL weekly run) or no snap
#' counts (a college backfill of a pre-2022 season) still builds the other
#' side: `NULL` becomes the empty typed table, whose rows contribute nothing.
#'
#' @param game_player_stats Cleaned college game box scores, or `NULL`.
#' @param nfl_snap_counts Cleaned NFL snap counts, or `NULL`.
#' @return The built `statistic_player_game` rows for both sides.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # Refresh mode only: the raw_* globals exist while the pipeline ingests.
#' if (exists("raw_game_player_stats")) {
#'   build_statistic_player_game_fresh(
#'     clean_game_player_stats(raw_game_player_stats),
#'     clean_nfl_snap_counts(raw_nfl_snap_counts)
#'   )
#' }
#' }
build_statistic_player_game_fresh <- function(
  game_player_stats,
  nfl_snap_counts
) {
  build_statistic_player_game(
    game_player_stats %||% clean_game_player_stats(NULL),
    nfl_snap_counts %||% clean_nfl_snap_counts(NULL)
  )
}

#' Fresh player-season statistic rows from whatever raw arrived
#'
#' The same NULL-tolerant pairing as [build_statistic_player_game_fresh()],
#' for the season grain: a college backfill leaves the NFL side empty and
#' vice versa.
#'
#' @param player_stats Cleaned college season stats, or `NULL`.
#' @param nfl_player_stats Cleaned NFL season totals, or `NULL`.
#' @param organization `dimension_organization`.
#' @return The built `statistic_player_season` rows for both sides.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # Refresh mode only: the raw_* globals exist while the pipeline ingests.
#' if (exists("raw_player_stats")) {
#'   build_statistic_player_season_fresh(
#'     clean_source(raw_player_stats, source_specs()$player_stats),
#'     clean_nfl_player_stats(raw_nfl_player_stats),
#'     dimension_organization
#'   )
#' }
#' }
build_statistic_player_season_fresh <- function(
  player_stats,
  nfl_player_stats,
  organization
) {
  build_statistic_player_season(
    player_stats %||% clean_source(NULL, source_specs()$player_stats),
    nfl_player_stats %||% clean_nfl_player_stats(NULL),
    organization
  )
}

#' Splice the player-play statistic table game by game
#'
#' The statistic form of [splice_play_stats()] (decision 0045): the pulled
#' games replace exactly their own rows in the published table (matched on
#' `game_identifier`, the per-game splice key the table carries) and every
#' other game is kept as published. A game the pull returned nothing for
#' keeps its published rows. Before any pull exists, the empty typed table
#' is written.
#'
#' @param raw Raw play stats for the pulled games, or `NULL` (nothing pulled).
#' @param play_stat_types Cleaned dimension ([clean_source()]).
#' @param path The published parquet.
#' @return A tibble of the published `statistic_player_play` schema.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' play_stat_types_raw <- tibble::tibble(id = c(7L, 6L), name = c("Rush", "Tackle"))
#' types <- clean_source(play_stat_types_raw, source_specs()[["play_stat_types"]])
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(splice_statistic_player_play(NULL, types, path), path)
#' play_stats_raw <- tibble::tibble(
#'   gameId = 401L,
#'   season = 2025L,
#'   week = 10L,
#'   team = c("Alabama", "LSU"),
#'   opponent = c("LSU", "Alabama"),
#'   playId = "40111",
#'   clock = data.frame(minutes = c(14L, 14L), seconds = c(31L, 31L)),
#'   athleteId = c("101", "201"),
#'   athleteName = c("Avery Brooks", "Cole Dupree"),
#'   statType = c("Rush", "Tackle"),
#'   stat = c(12L, 1L)
#' )
#' pulled <- unnest_clock(play_stats_raw)
#' first <- splice_statistic_player_play(pulled, types, path)
#' arrow::write_parquet(first, path)
#' revised <- dplyr::mutate(pulled, stat = c(14L, 1L))
#' splice_statistic_player_play(revised, types, path)
#' }
splice_statistic_player_play <- function(raw, play_stat_types, path) {
  old <- if (file.exists(path)) {
    arrow::read_parquet(path)
  } else {
    build_statistic_player_play(clean_play_stats(NULL, play_stat_types))
  }
  if (is.null(raw) || !nrow(raw)) {
    return(old)
  }
  fresh <- build_statistic_player_play(clean_play_stats(raw, play_stat_types))
  if (!setequal(names(fresh), names(old))) {
    cli::cli_abort(c(
      "Fresh play statistics do not match the published columns in {.path {path}}.",
      "i" = "A schema change needs every pulled season re-pulled."
    ))
  }
  pulled <- unique(fresh$game_identifier)
  dplyr::bind_rows(old[!old$game_identifier %in% pulled, ], fresh[, names(old)])
}

#' Splice NFL seasons into the published player-game statistic table
#'
#' The refresh-nfl path (decision 0049) rebuilds only the NFL assets, so the
#' mixed `statistic_player_game` gets its NFL rows spliced straight from the
#' freshly written `nfl_snap_counts.parquet` while the college rows are kept
#' exactly as published — no CFBD call, no pipeline target. A published file
#' is required.
#'
#' @param path The published `statistic_player_game.parquet`.
#' @param seasons The NFL seasons to replace.
#' @return The spliced tibble, invisibly (also written to `path`).
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # The splice rewrites the published parquet, so it needs a full refresh.
#' if (file.exists("data/statistic_player_game.parquet")) {
#'   refresh_nfl_statistic_player_game("data/statistic_player_game.parquet", 2026)
#' }
#' }
refresh_nfl_statistic_player_game <- function(path, seasons) {
  if (!file.exists(path)) {
    cli::cli_abort(c(
      "Season splice needs the published {.path {path}} to splice into.",
      "i" = "Run a full refresh first."
    ))
  }
  old <- arrow::read_parquet(path)
  fresh <- build_statistic_player_game(
    # The college side contributes nothing here; a 0-row tibble with the
    # cleaned columns (not NULL) keeps the pooled builder's routes total.
    clean_game_player_stats(tibble::tibble(
      gameId = integer(),
      season = integer(),
      week = integer(),
      seasonType = character(),
      team = character(),
      conference = character(),
      homeAway = character(),
      points = integer(),
      category = character(),
      statType = character(),
      playerId = character(),
      player = character(),
      stat = character()
    )),
    clean_nfl_snap_counts(arrow::read_parquet(
      "data/nfl_snap_counts.parquet"
    ))
  )
  fresh <- fresh[fresh$league == "national_football_league", , drop = FALSE]
  fresh <- fresh[fresh$season %in% seasons, , drop = FALSE]
  out <- dplyr::bind_rows(
    old[
      !(old$league == "national_football_league" & old$season %in% seasons),
      ,
      drop = FALSE
    ],
    fresh
  )
  arrow::write_parquet(out, path)
  invisible(out)
}

#' Seasons a mixed-league statistic table's splice covers
#'
#' `statistic_player_game` and `statistic_player_season` pool a CFBD source
#' and an NFL source, so a season-scoped splice must consider both sides'
#' windows (decision 0067): the union of the college source's selected
#' seasons and the NFL source's seasons inside the NFL window.
#'
#' @param college_source A CFBD source name (see `refresh_source_groups`).
#' @param nfl_source An NFL source name.
#' @param spec The seasons selector.
#' @param date The date the windows are evaluated at.
#' @return An integer vector of seasons, sorted and unique.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' statistic_refresh_seasons("game_player_stats", "nfl_snap_counts")
#' }
statistic_refresh_seasons <- function(
  college_source,
  nfl_source,
  spec = Sys.getenv("CFB2NFL_REFRESH_SEASONS", ""),
  date = Sys.Date()
) {
  sort(unique(c(
    refresh_seasons(spec, college_source, date = date),
    nfl_refresh_seasons(spec, nfl_source, date = date)
  )))
}
