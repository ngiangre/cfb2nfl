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

#' Rows per season of the published play-level NFL tables
#'
#' Evidence for the weekly refresh: compared before and after a run, only the
#' refreshed seasons should move (`data-current.yaml`, `data-raw/refresh-nfl.R`).
#'
#' @param data_dir Directory holding the published parquet.
#' @return A tibble, one row per published play-level NFL table and season,
#'   with `table`, `season` and `rows`; tables not yet published are absent
#'   (zero rows when none is).
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' # The toy play-by-play and participation, published to a data directory.
#' dir <- tempfile()
#' dir.create(dir)
#' arrow::write_parquet(example_nfl_pbp(), file.path(dir, "nfl_pbp.parquet"))
#' arrow::write_parquet(
#'   example_nfl_participation(),
#'   file.path(dir, "nfl_participation.parquet")
#' )
#' nfl_play_row_counts(dir)
#' }
nfl_play_row_counts <- function(data_dir = "data") {
  counts <- lapply(nfl_play_sources, function(s) {
    path <- file.path(data_dir, paste0(s, ".parquet"))
    if (!file.exists(path)) {
      return(NULL)
    }
    arrow::read_parquet(path, col_select = "season") |>
      dplyr::count(.data$season, name = "rows") |>
      dplyr::mutate(table = s, .before = 1)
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
  min_ratio = 0.5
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
  if (!setequal(names(fresh), names(old))) {
    cli::cli_abort(c(
      "Fresh rows for {.path {path}} do not match the published columns.",
      "x" = "Added: {.val {setdiff(names(fresh), names(old))}}; missing: {.val {setdiff(names(old), names(fresh))}}.",
      "i" = "A schema change needs a full refresh (unset {.envvar CFB2NFL_REFRESH_SEASONS})."
    ))
  }
  old_n <- table(factor(old[[season_col]], levels = seasons))
  new_n <- table(factor(fresh[[season_col]], levels = seasons))
  shrunk <- seasons[old_n > 0 & new_n < min_ratio * old_n]
  if (length(shrunk) > 0) {
    cli::cli_abort(c(
      "Refreshed seasons shrank below {min_ratio * 100}% of their published rows in {.path {path}}: {shrunk}.",
      "i" = "Published: {as.integer(old_n[as.character(shrunk)])}; fresh: {as.integer(new_n[as.character(shrunk)])}. The pull is likely truncated; nothing was written."
    ))
  }
  out <- dplyr::bind_rows(
    old[!old[[season_col]] %in% seasons, , drop = FALSE],
    fresh[, names(old)]
  )
  if (!is.null(dedupe)) {
    out <- dedupe(out)
  }
  out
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
#' @param games The published games table (`season`, `seasonType`, `week`,
#'   `completed`), or `NULL`.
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
    games |>
      dplyr::filter(.data$season %in% game_seasons, .data$completed) |>
      dplyr::distinct(.data$season, .data$seasonType, .data$week) |>
      nrow()
  }
  known <- if (is.null(games)) integer() else unique(games$season)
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
#' for comes back empty, so it is retried on the next run), plus every game
#' that kicked off in the last `settle_days` days, re-pulled once so a
#' correction CFBD makes in the days after a game is picked up. For a **past**
#' season: every game with plays, but only when `backfill` is `TRUE`
#' ([play_stats_enabled()]); otherwise none.
#'
#' @param season One season.
#' @param plays_games Distinct `(season, gameId)` from `plays`.
#' @param games Cleaned games (`id`, `startDate`).
#' @param published_ids `gameId`s already in the published `play_stats`.
#' @param backfill Pull a whole past season?
#' @param settle_days Re-pull window, in days before `date`.
#' @param date The date of the pull.
#' @return An integer vector of game ids to query, in `plays_games` order:
#'   for the current season, unpublished games plus games that kicked off
#'   within `settle_days`; for a past season, all its games when `backfill`,
#'   else none.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' plays_games <- tibble::tibble(season = 2025L, gameId = c(401L, 402L, 403L))
#' games <- tibble::tibble(
#'   id = c(401L, 402L, 403L),
#'   startDate = c(
#'     "2025-10-25T19:30:00.000Z",
#'     "2025-11-08T19:30:00.000Z",
#'     "2025-11-15T19:30:00.000Z"
#'   )
#' )
#' # Game 401 is published and settled; 402 is published but recent; 403 is new.
#' play_stats_games_to_pull(
#'   2025L,
#'   plays_games,
#'   games,
#'   published_ids = c(401L, 402L),
#'   date = as.Date("2025-11-16")
#' )
#' # A past season pulls nothing unless it is a backfill.
#' play_stats_games_to_pull(
#'   2025L,
#'   plays_games,
#'   games,
#'   integer(),
#'   date = as.Date("2026-09-15")
#' )
#' }
play_stats_games_to_pull <- function(
  season,
  plays_games,
  games,
  published_ids,
  backfill = FALSE,
  settle_days = 8L,
  date = Sys.Date()
) {
  ids <- unique(plays_games$gameId[plays_games$season == season])
  if (season != current_season(date)) {
    return(if (isTRUE(backfill)) ids else integer())
  }
  kickoff <- as.Date(substr(games$startDate, 1L, 10L))
  recent <- games$id[!is.na(kickoff) & kickoff >= as.Date(date) - settle_days]
  ids[!ids %in% published_ids | ids %in% recent]
}

#' Build the published play-stats table
#'
#' Play stats grow game by game (decision 0045), so the pulled games replace
#' exactly their own rows in the published table and every other game is kept
#' as published. A game the pull returned nothing for keeps its published
#' rows, so an empty response can never delete good data. For re-pulled
#' games, the number of rows that changed is reported, and appended to the
#' file named by `CFB2NFL_REVISION_LOG` when set: the measure of how often
#' CFBD revises a game after the fact (decision 0045; temporary, removed once
#' the rate is known). Before any pull exists, the empty typed table is
#' written.
#'
#' @param raw Raw play stats for the pulled games, or `NULL` (nothing pulled).
#' @param play_stat_types Cleaned dimension ([clean_play_stat_types()]).
#' @param path The published parquet.
#' @return A tibble, one row per athlete-play-stat (the published
#'   `play_stats` schema): the published rows of games not pulled, then the
#'   cleaned pulled rows. With nothing pulled, the published table (or the
#'   empty typed table) unchanged.
#' @family refresh mode
#' @keywords internal
#' @examples
#' \dontrun{
#' types <- clean_play_stat_types(example_play_stat_types_raw())
#' path <- tempfile(fileext = ".parquet")
#' # Nothing published or pulled yet: the empty typed table.
#' arrow::write_parquet(splice_play_stats(NULL, types, path), path)
#' # The first pull of game 401 adds its rows.
#' pulled <- unnest_clock(example_play_stats_raw())
#' first <- splice_play_stats(pulled, types, path)
#' first[c("gameId", "playId", "athleteId", "statType", "stat")]
#' arrow::write_parquet(first, path)
#' # A re-pull after CFBD revises the rush to 14 yards replaces the game's rows.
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
  repulled <- intersect(pulled, old$gameId)
  if (length(repulled)) {
    before <- old[old$gameId %in% repulled, names(fresh)]
    after <- fresh[fresh$gameId %in% repulled, ]
    added <- dplyr::setdiff(after, before)
    dropped <- dplyr::setdiff(before, after)
    changed <- nrow(added) + nrow(dropped)
    games_changed <- length(union(added$gameId, dropped$gameId))
    cli::cli_inform(
      "Re-pulled {length(repulled)} game{?s}: {changed} play-stat row{?s} changed in {games_changed} game{?s}."
    )
    log <- Sys.getenv("CFB2NFL_REVISION_LOG")
    if (nzchar(log)) {
      by_type <- dplyr::count(dplyr::bind_rows(added, dropped), .data$statType)
      cat(
        format(Sys.Date()),
        length(repulled),
        games_changed,
        nrow(before),
        changed,
        paste(by_type$statType, by_type$n, sep = ":", collapse = ";"),
        sep = "\t",
        file = log,
        append = TRUE
      )
      cat("\n", file = log, append = TRUE)
    }
  }
  dplyr::bind_rows(old[!old$gameId %in% pulled, ], fresh[, names(old)])
}
