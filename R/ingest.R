# Ingestion: pure functions that pull raw CFBD data and return tibbles.
# Writing to disk / parquet is the pipeline's job (see _targets.R), not these
# functions'. Refactored from the original data-raw/DATASET.R (decision 0004).

#' Base CFBD API URL
#'
#' @return A length-one character string, the API root that every CFBD
#'   request in [cfbd_request()] starts from.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' cfbd_base_url()
#' }
cfbd_base_url <- function() {
  "https://api.collegefootballdata.com"
}

#' Build an authenticated CFBD API request
#'
#' Thin request builder over `httr2`: attaches the bearer token from the
#' `CFBD_API_KEY` environment variable and a retry policy (decision 0028) so
#' transient CFBD failures (rate limiting, 503 outages) are retried with
#' exponential backoff instead of failing the whole refresh — the weekly CI
#' refresh makes ~60 back-to-back calls and CFBD sheds load with 503s.
#'
#' @param endpoint API path, e.g. `"/draft/picks"`.
#' @param query Named list of query parameters (optional).
#'
#' @param throttle Optional pacing in requests per second (e.g. `0.5` = one
#'   call every 2 s); `NULL` (default) paces nothing.
#' @param retry_max_tries Most attempts for one call, retries included
#'   (default 5).
#' @param retry_max_seconds Most seconds to keep retrying one call (default
#'   120).
#' @return An unsent `httr2_request` for `endpoint` with the bearer token,
#'   user agent, retry policy and query attached; [cfbd_get()] performs it.
#'   Errors when `CFBD_API_KEY` is unset.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Building a request makes no call, so a placeholder key is enough.
#' req <- withr::with_envvar(
#'   c(CFBD_API_KEY = "placeholder-key"),
#'   cfbd_request("/draft/picks", list(year = 2025))
#' )
#' req$url
#' }
cfbd_request <- function(
  endpoint,
  query = list(),
  throttle = NULL,
  retry_max_tries = 5,
  retry_max_seconds = 120
) {
  rlang::check_installed("httr2", reason = "to call the CFBD API.")
  key <- Sys.getenv("CFBD_API_KEY")
  if (!nzchar(key)) {
    cli::cli_abort(
      "{.envvar CFBD_API_KEY} is not set; cannot call the CFBD API."
    )
  }
  req <- httr2::request(cfbd_base_url()) |>
    httr2::req_url_path_append(endpoint) |>
    httr2::req_headers(Authorization = paste("Bearer", key)) |>
    httr2::req_user_agent("cfb2nfl (https://github.com)") |>
    # 429/503 are transient by default; broaden to all server-side 5xx. 5
    # tries with exponential backoff (~1s..16s) rides out short outages
    # without dragging a refresh for minutes per call. High-volume pulls
    # (the /games family) pass a longer retry budget instead of relying on
    # backoff alone.
    httr2::req_retry(
      max_tries = retry_max_tries,
      max_seconds = retry_max_seconds,
      is_transient = \(resp) {
        # Any 5xx (CFBD has thrown 525 Cloudflare errors alongside the usual
        # 500/502/503/504) plus the 429 rate limit.
        httr2::resp_status(resp) == 429 || httr2::resp_status(resp) >= 500
      }
    )
  # Paced cadence (requests per second) for high-volume endpoints; requests
  # without `throttle` are unaffected. All throttled requests share httr2's
  # realm, so the pacing holds across the whole refresh process.
  if (!is.null(throttle)) {
    req <- req |> httr2::req_throttle(rate = throttle)
  }
  if (length(query)) {
    req <- httr2::req_url_query(req, !!!query)
  }
  req
}

#' Log a CFBD call when a call log is configured
#'
#' Appends one line (time, endpoint, query) to the file named by
#' `CFB2NFL_CALL_LOG`, if set, so a refresh can report how many calls it made
#' against the monthly quota (decision 0034). Retries inside one call are not
#' counted separately.
#'
#' @param endpoint API path.
#' @param query Named list of query parameters.
#' @return `NULL`, invisibly.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' log <- tempfile()
#' withr::with_envvar(
#'   c(CFB2NFL_CALL_LOG = log),
#'   cfbd_log_call("/roster", list(year = 2025))
#' )
#' readLines(log)
#' }
cfbd_log_call <- function(endpoint, query = list()) {
  log <- Sys.getenv("CFB2NFL_CALL_LOG")
  if (nzchar(log)) {
    q <- paste(names(query), unlist(query), sep = "=", collapse = "&")
    cat(
      format(Sys.time(), "%Y-%m-%dT%H:%M:%S"),
      "\t",
      endpoint,
      "\t",
      q,
      "\n",
      file = log,
      append = TRUE,
      sep = ""
    )
  }
  invisible(NULL)
}

#' Perform an authenticated CFBD API request
#'
#' Performs the request from [cfbd_request()] and returns the parsed body as a
#' tibble.
#'
#' @param endpoint API path, e.g. `"/draft/picks"`.
#' @param query Named list of query parameters (optional).
#' @param throttle Optional pacing in requests per second (e.g. `0.5` = one
#'   call every 2 s) for high-volume endpoints; `NULL` (default) paces nothing.
#' @param retry_max_tries,retry_max_seconds Retry policy passed through to
#'   [cfbd_request()].
#'
#' @return A tibble of the JSON response simplified to vectors: one row per
#'   record the endpoint returns, its columns as CFBD names them (nested
#'   objects stay list- or data-frame columns).
#' @seealso [cfbd_request()] for the request and retry policy;
#'   [cfbd_log_call()] for the call log.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   cfbd_get("/teams", list(conference = "SEC"))[c("id", "school")]
#' }
#' }
cfbd_get <- function(
  endpoint,
  query = list(),
  throttle = NULL,
  retry_max_tries = 5,
  retry_max_seconds = 120
) {
  rlang::check_installed(c("httr2", "tibble"), reason = "to call the CFBD API.")
  cfbd_log_call(endpoint, query)
  cfbd_request(
    endpoint,
    query,
    throttle = throttle,
    retry_max_tries = retry_max_tries,
    retry_max_seconds = retry_max_seconds
  ) |>
    httr2::req_perform() |>
    httr2::resp_body_json(simplifyVector = TRUE) |>
    tibble::as_tibble()
}

#' Ingest team metadata (logos, colors, conference)
#'
#' Pulls `/teams` — the team **dimension** table, one row per program with
#' display metadata (colors, mascot, abbreviation, conference). The raw `logos`
#' block is a list of the same image at several resolutions in light and `-dark`
#' variants; like the other ingest functions (which unnest `hometownInfo` /
#' `seasons`), this flattens it here into `logo_light` / `logo_dark` so the
#' persisted parquet stays flat. The nested home-venue `location` object is
#' flattened the same way to `venue`, `city`, `state`, `latitude` and
#' `longitude` (no extra API call). Deduping duplicate school names is a
#' cleaning concern, handled in [clean_teams()].
#'
#' @return A flat tibble, one row per team row returned by `/teams` (school names
#'   may still repeat until [clean_teams()] dedupes them).
#' @family ingest stage
#' @export
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_teams()[c("school", "conference", "logo_light", "latitude")]
#' }
#' }
ingest_teams <- function() {
  rlang::check_installed("purrr")
  first_match <- function(x, pattern) {
    if (length(x)) x[grep(pattern, x)][1] else NA_character_
  }
  # A location field absent from every team comes back as a missing column.
  location_col <- function(location, name, empty) {
    x <- location[[name]]
    if (is.null(x)) rep(empty, NROW(location)) else x
  }
  raw <- cfbd_get("/teams")
  location <- raw$location %||% data.frame(row.names = seq_len(nrow(raw)))
  raw |>
    dplyr::transmute(
      id = .data$id,
      school = .data$school,
      mascot = .data$mascot,
      abbreviation = .data$abbreviation,
      conference = .data$conference,
      classification = .data$classification,
      color = .data$color,
      alternateColor = .data$alternateColor,
      logo_light = purrr::map_chr(
        .data$logos,
        first_match,
        pattern = "/logos/"
      ),
      logo_dark = purrr::map_chr(
        .data$logos,
        first_match,
        pattern = "/logos-dark/"
      ),
      venue = location_col(location, "name", NA_character_),
      city = location_col(location, "city", NA_character_),
      state = location_col(location, "state", NA_character_),
      latitude = as.double(location_col(location, "latitude", NA_real_)),
      longitude = as.double(location_col(location, "longitude", NA_real_))
    )
}

# ---- NFL outcomes via nflverse (decision 0014) ------------------------------
# These pull post-draft NFL data from nflverse (nflreadr), *not* CFBD, so they
# take no API key. They are linked to CFBD picks by draft slot, never by the
# CFBD `nflAthleteId` (a different id namespace; decision 0014).

# ---- play-level NFL tables (feature F23) ------------------------------------
# Play-by-play, participation, snap counts and weekly rosters, from 2022 on
# (`nfl_play_min_season`). nflverse rebuilds the current season nightly; the
# pipeline re-pulls the selected seasons and splices them in by season.

#' Seasons nflverse has started publishing
#'
#' nflverse loaders error or return nothing for a season that has not begun,
#' so every play-level NFL ingest drops seasons after
#' `nflreadr::most_recent_season()` (as [ingest_source()] does).
#'
#' @param seasons Integer vector of NFL seasons.
#' @return The integer seasons in `seasons` up to
#'   `nflreadr::most_recent_season()`, in their given order.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Far-future seasons are dropped (nflreadr reads only the date).
#' nfl_published_seasons(c(2023, 2024, 2099))
#' }
nfl_published_seasons <- function(seasons) {
  seasons <- as.integer(seasons)
  seasons[seasons <= nflreadr::most_recent_season()]
}

#' Ingest NFL player crosswalk (nflverse)
#'
#' Pulls nflverse's player table (`nflreadr::load_players()`), one row per NFL
#' player, and keeps the **pfr_id -> gsis_id crosswalk** plus the rookie and
#' last season. This is the only bridge that sees **undrafted free agents**:
#' `nfl_draft_picks` links by draft slot, so by construction it cannot attach
#' an NFL record to a combine invitee who went undrafted but still made a
#' roster. The join key is `pfr_id`, which the cleaned combine table carries
#' from nflverse on both sides (the same Pro-Football-Reference namespace, no
#' name guard needed).
#'
#' @return A tibble, one row per NFL player with a `pfr_id` (unique), with
#'   `pfr_id`, `gsis_id`, `rookie_season` and `last_season`; used by
#'   [link_combine()] to reach undrafted players.
#' @family ingest stage
#' @export
#' @examples
#' \dontrun{
#' # Downloads from nflverse (no API key); runs only in an interactive session.
#' if (interactive()) {
#'   head(ingest_nfl_players())
#' }
#' }
ingest_nfl_players <- function() {
  rlang::check_installed(
    "nflreadr",
    reason = "to pull the nflverse player crosswalk."
  )
  nflreadr::load_players() |>
    tibble::as_tibble() |>
    dplyr::select("pfr_id", "gsis_id", "rookie_season", "last_season") |>
    dplyr::filter(!is.na(.data$pfr_id)) |>
    dplyr::distinct(.data$pfr_id, .keep_all = TRUE)
}

# ---- game statistics (CFBD /games family) ----------------------------------
#
# Three endpoints, three grains (see inst/dict/games*.yml):
#   /games         -> `games`: one row per game (metadata: date, venue, points)
#   /games/teams   -> `game_team_stats`: one team-game-category-stat row
#   /games/players -> `game_player_stats`: one player-game-category-stat row
# /games/players carries the athlete `id`, so it joins the shared playerId
# namespace directly (decision 0003); the flattened rows attach `season`,
# `week`, `seasonType` from the loop so each table is self-describing.
#
# These pulls make ~700 week-level calls per season sweep, far more than the
# rest of the refresh combined, so they are paced (1 call / 1 s, shared httr2
# realm) and carry a longer retry budget: CFBD sheds load with 429/503 under
# sustained bursts, and the base 5-try/2-min policy (decision 0028) exhausts
# before the limit window resets.
cfbd_game_throttle <- 1
cfbd_game_retry_tries <- 10L
cfbd_game_retry_seconds <- 600

#' Perform a paced CFBD request for the /games and /plays families
#'
#' [cfbd_get()] with the high-volume policy: one call per second, shared
#' across the refresh, and a 10-try, 600-second retry budget. These pulls
#' make hundreds of week- and game-level calls per season, and CFBD sheds
#' load with 429/503 under sustained bursts (decision 0028).
#'
#' @inheritParams cfbd_get
#' @return A tibble, as from [cfbd_get()].
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   cfbd_game_get("/games", list(year = 2025, week = 10))[c(
#'     "id",
#'     "homeTeam",
#'     "awayTeam"
#'   )]
#' }
#' }
cfbd_game_get <- function(endpoint, query = list()) {
  cfbd_get(
    endpoint,
    query,
    throttle = cfbd_game_throttle,
    retry_max_tries = cfbd_game_retry_tries,
    retry_max_seconds = cfbd_game_retry_seconds
  )
}

#' Flatten one /games/players response to player-game-stat rows
#'
#' The raw response nests teams -> categories -> types -> athletes; each athlete
#' entry carries the shared CFBD athlete id. Unnested rows are tagged with the
#' season/week/seasonType of the pull so the table needs no join to `games` for
#' basic period filters.
#'
#' @param raw One `/games/players` tibble (list-column grain: one row per game).
#' @param season Season year of the pull.
#' @param week Week number of the pull.
#' @param season_type `regular` or `postseason`.
#' @return A flat tibble, one row per player-game-category-statType (one
#'   athlete each), with `gameId`, the pull's `season`/`week`/`seasonType`,
#'   team fields, `playerId` (text, the shared athlete namespace) and `stat`
#'   (text). The raw input to [clean_game_player_stats()].
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   id = 401L,
#'   teams = list(tibble::tibble(
#'     team = "Alabama",
#'     conference = "SEC",
#'     homeAway = "away",
#'     points = 27L,
#'     categories = list(tibble::tibble(
#'       name = "rushing",
#'       types = list(tibble::tibble(
#'         name = c("CAR", "YDS"),
#'         athletes = list(
#'           tibble::tibble(id = 101L, name = "Avery Brooks", stat = "18"),
#'           tibble::tibble(id = 101L, name = "Avery Brooks", stat = "112")
#'         )
#'       ))
#'     ))
#'   ))
#' ) # one game, nested by team
#' flat <- ingest_flatten_game_player_stats(raw, 2025L, 10L, "regular")
#' flat[c("gameId", "team", "category", "statType", "playerId", "player", "stat")]
#' }
ingest_flatten_game_player_stats <- function(raw, season, week, season_type) {
  purrr::map_dfr(seq_len(nrow(raw)), \(i) {
    game_id <- raw$id[[i]]
    teams <- raw$teams[[i]]
    purrr::map_dfr(seq_len(nrow(teams)), \(j) {
      t <- teams[j, ]
      cats <- t$categories[[1]]
      purrr::map_dfr(seq_len(nrow(cats)), \(k) {
        ty <- cats$types[[k]]
        purrr::map_dfr(seq_len(nrow(ty)), \(m) {
          # One row per athlete: a stat type lists every player who recorded
          # it, so take the whole columns, not their first element.
          athlete <- ty$athletes[[m]]
          tibble::tibble(
            gameId = game_id,
            season = season,
            week = week,
            seasonType = season_type,
            team = t$team,
            conference = t$conference,
            homeAway = t$homeAway,
            points = t$points,
            category = cats$name[[k]],
            statType = ty$name[[m]],
            playerId = as.character(athlete$id),
            player = as.character(athlete$name),
            stat = as.character(athlete$stat)
          )
        })
      })
    })
  })
}

#' Flatten one /games/teams response to team-game-stat rows
#'
#' Same nesting as the player endpoint, but `types` is a plain category/stat
#' frame per team (no per-player block).
#'
#' @inheritParams ingest_flatten_game_player_stats
#' @return A flat tibble, one row per team-game-category, with `gameId`, the
#'   pull's `season`/`week`/`seasonType`, team fields and `stat` (text). The
#'   raw input to [clean_game_team_stats()].
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   id = 401L,
#'   teams = list(tibble::tibble(
#'     teamId = 333L,
#'     team = "Alabama",
#'     conference = "SEC",
#'     homeAway = "away",
#'     points = 27L,
#'     stats = list(tibble::tibble(
#'       category = c("rushingYards", "totalYards"),
#'       stat = c("187", "402")
#'     ))
#'   ))
#' )
#' flat <- ingest_flatten_game_team_stats(raw, 2025L, 10L, "regular")
#' flat[c("gameId", "team", "homeAway", "category", "stat")]
#' }
ingest_flatten_game_team_stats <- function(raw, season, week, season_type) {
  purrr::map_dfr(seq_len(nrow(raw)), \(i) {
    game_id <- raw$id[[i]]
    teams <- raw$teams[[i]]
    purrr::map_dfr(seq_len(nrow(teams)), \(j) {
      t <- teams[j, ]
      stats <- t$stats[[1]]
      tibble::tibble(
        gameId = game_id,
        season = season,
        week = week,
        seasonType = season_type,
        teamId = t$teamId,
        team = t$team,
        conference = t$conference,
        homeAway = t$homeAway,
        points = t$points,
        category = stats$category,
        stat = stats$stat
      )
    })
  })
}

# ---- dynamic-branching chunks (decision 0029) ------------------------------
#
# The targets pipeline maps these one-call helpers over (season x season type)
# and (season x season type x week) grids, so a failed week pull resumes where
# it left off instead of re-ingesting the whole sweep.

#' Ingest game metadata for one season and season type
#'
#' One `/games` call; the per-season-type chunk target in `_targets.R` maps
#' over `season_type` so each call is cached independently (decision 0029).
#'
#' @param year Season year.
#' @param season_type `regular` or `postseason`.
#' @return A flat tibble, one row per game of that season and season type
#'   (venue name as `venue_name`), or `NULL` for an unplayed season type; the
#'   pipeline row-binds the chunks and [clean_games()] cleans them.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_games_chunk(2025, "regular")[c("id", "week", "homeTeam", "awayTeam")]
#' }
#' }
ingest_games_chunk <- function(year, season_type) {
  raw <- cfbd_game_get("/games", list(year = year, seasonType = season_type))
  if (!nrow(raw)) {
    return(NULL)
  }
  raw |>
    # `venue` is a flat venue-name string (venueId is top-level already).
    dplyr::mutate(venue_name = as.character(.data$venue)) |>
    dplyr::select(-dplyr::any_of("venue"))
}

#' Ingest one week of team game statistics
#'
#' One `/games/teams` call for a single season/week/season-type, flattened via
#' [ingest_flatten_game_team_stats()] — the week-level branch target in `_targets.R`
#' maps over this (decision 0029).
#'
#' @inheritParams ingest_games_chunk
#' @param week Week number.
#' @return A flat tibble, one row per team-game-category-stat.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_game_team_stats_chunk(2025, 10, "regular")
#' }
#' }
ingest_game_team_stats_chunk <- function(year, week, season_type) {
  raw <- cfbd_game_get(
    "/games/teams",
    list(year = year, week = week, seasonType = season_type)
  )
  ingest_flatten_game_team_stats(raw, year, week, season_type)
}

#' Ingest one week of player game statistics
#'
#' One `/games/players` call for a single season/week/season-type, flattened
#' via [ingest_flatten_game_player_stats()] (decision 0029).
#'
#' @inheritParams ingest_game_team_stats_chunk
#' @return A flat tibble, one row per player-game-category-statType-stat.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_game_player_stats_chunk(2025, 10, "regular")
#' }
#' }
ingest_game_player_stats_chunk <- function(year, week, season_type) {
  raw <- cfbd_game_get(
    "/games/players",
    list(year = year, week = week, seasonType = season_type)
  )
  ingest_flatten_game_player_stats(raw, year, week, season_type)
}

# ---- play-by-play (CFBD /plays family, decision 0031) ----------------------
#
# Four endpoints, four tables (see inst/dict/play*.yml):
#   /plays/types       -> `play_types`: the play-type dimension (one call)
#   /plays/stats/types -> `play_stat_types`: the play-stat-type dimension
#   /plays             -> `plays`: one row per play, one call per week
#   /plays/stats       -> `play_stats`: one row per athlete-play-stat, one
#                         call per GAME (the week grain silently caps at
#                         2,000 rows), so ~1,700 calls per season
# All share the /games family pacing and retry budget. `play_stats` is pulled
# incrementally for the current season (new games plus a one-week re-pull,
# decision 0045); past seasons are opt-in ([play_stats_enabled()]).

#' Unnest the clock block of a /plays or /plays/stats response
#'
#' CFBD nests the game clock as `clock = {minutes, seconds}` (time remaining in
#' the period); this flattens it to `clock_minutes` / `clock_seconds` so the
#' parquet stays flat.
#'
#' @param raw One `/plays` or `/plays/stats` tibble.
#' @return `raw` with the same rows, `clock` dropped and
#'   `clock_minutes`/`clock_seconds` added (`NA` when the response had no
#'   clock).
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   gameId = 401L,
#'   id = c("40111", "40112"),
#'   offense = "Alabama",
#'   defense = "LSU",
#'   period = 1L,
#'   clock = data.frame(minutes = c(14L, 13L), seconds = c(31L, 52L)),
#'   down = c(2L, 1L),
#'   distance = 10L,
#'   playType = "Rush",
#'   playText = c("Avery Brooks run for 12 yds", "A.Brooks rush for 3 yards"),
#'   ppa = c(1.31, 0.12)
#' )
#' str(raw$clock)
#' unnest_clock(raw)[c("id", "clock_minutes", "clock_seconds")]
#' }
unnest_clock <- function(raw) {
  clock <- raw$clock
  raw$clock <- NULL
  raw$clock_minutes <- if (is.data.frame(clock)) clock$minutes else NA_integer_
  raw$clock_seconds <- if (is.data.frame(clock)) clock$seconds else NA_integer_
  raw
}

#' Flatten one /plays response
#'
#' Unnests the clock ([unnest_clock()]) and stamps the season/week/seasonType
#' of the pull (`/plays` carries none of them), so the table needs no join to
#' `games` for period filters. An empty response (no plays that week) returns
#' `NULL`.
#'
#' @param raw One `/plays` tibble.
#' @param season Season year of the pull.
#' @param week Week number of the pull.
#' @param season_type `regular` or `postseason`.
#' @return `raw` with the same rows, the clock flattened ([unnest_clock()])
#'   and `season`, `week`, `seasonType` added, or `NULL` for an empty response.
#'   The raw input to [clean_plays()].
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' plays_raw <- tibble::tibble(
#'   gameId = 401L,
#'   id = c("40111", "40112"),
#'   offense = "Alabama",
#'   defense = "LSU",
#'   period = 1L,
#'   clock = data.frame(minutes = c(14L, 13L), seconds = c(31L, 52L)),
#'   down = c(2L, 1L),
#'   distance = 10L,
#'   playType = "Rush",
#'   playText = c("Avery Brooks run for 12 yds", "A.Brooks rush for 3 yards"),
#'   ppa = c(1.31, 0.12)
#' )
#' plays <- ingest_flatten_plays(plays_raw, 2025L, 10L, "regular")
#' plays[c("id", "playType", "clock_minutes", "season", "week")]
#' plays_raw <- tibble::tibble(
#'   gameId = 401L,
#'   id = c("40111", "40112"),
#'   offense = "Alabama",
#'   defense = "LSU",
#'   period = 1L,
#'   clock = data.frame(minutes = c(14L, 13L), seconds = c(31L, 52L)),
#'   down = c(2L, 1L),
#'   distance = 10L,
#'   playType = "Rush",
#'   playText = c("Avery Brooks run for 12 yds", "A.Brooks rush for 3 yards"),
#'   ppa = c(1.31, 0.12)
#' )
#' ingest_flatten_plays(plays_raw[0, ], 2025L, 11L, "regular")
#' }
ingest_flatten_plays <- function(raw, season, week, season_type) {
  if (!nrow(raw)) {
    return(NULL)
  }
  raw <- unnest_clock(raw)
  raw$season <- season
  raw$week <- week
  raw$seasonType <- season_type
  raw
}

#' Ingest one week of plays
#'
#' One `/plays` call for a single season/week/season-type (no row cap at this
#' grain), flattened via [ingest_flatten_plays()]. The week-level branch target in
#' `_targets.R` maps over this, like the game-stats chunks (decision 0029).
#'
#' @inheritParams ingest_game_team_stats_chunk
#' @return A flat tibble, one row per play, or `NULL` for a week with none.
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_plays_chunk(2025, 10, "regular")[c("id", "playType", "playText")]
#' }
#' }
ingest_plays_chunk <- function(year, week, season_type) {
  raw <- cfbd_game_get(
    "/plays",
    list(year = year, week = week, seasonType = season_type)
  )
  ingest_flatten_plays(raw, year, week, season_type)
}

#' Ingest one season of play stats, game by game
#'
#' One `/plays/stats` call per `gameId` (the only query unit that returns a
#' complete game; the week grain is capped at 2,000 rows). Branched at season
#' grain in `_targets.R` with the games looped here, so a season does not mint
#' ~2,100 targets (decision 0031).
#'
#' @param game_ids Game ids to pull (one season's games with plays).
#' @return A flat tibble, one row per athlete-play-stat across the games,
#'   clock flattened ([unnest_clock()]); games CFBD returns nothing for add no
#'   rows. The raw input to [clean_play_stats()].
#' @family ingest stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Live CFBD request (one call per game); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_play_stats_chunk(401752683)
#' }
#' }
ingest_play_stats_chunk <- function(game_ids) {
  purrr::map(unique(game_ids), \(g) {
    raw <- cfbd_game_get("/plays/stats", list(gameId = g))
    if (!nrow(raw)) {
      return(NULL)
    }
    # Unlike /plays, the response carries its own season and week.
    unnest_clock(raw)
  }) |>
    purrr::list_rbind()
}

#' Ingest a source from its spec
#'
#' Pulls the raw table a source spec describes (decision 0080). The method is
#' chosen by the spec's provider: `cfbd` calls the endpoint through
#' [cfbd_get()] (one call per season when the spec has a `season_param`, so
#' retries and pacing stay in one place), and `nflverse` calls the named
#' `nflreadr` loader. Spec `params` shape the pull: `unnest` (a nested column
#' to unnest), `rename`, `tag_season` (add the queried season), and for
#' nflverse `clamp_seasons` (drop seasons not yet played), `per_season` (one
#' load per season; an empty season is skipped with a message) and
#' `filter_seasons` (the loader takes no seasons, so filter its result). A spec
#' with an `ingest_hook` is pulled by that function instead.
#'
#' @param spec A `cfb2nfl_source` from [source_specs()].
#' @param seasons Integer seasons to pull; ignored by a source with no season
#'   parameter.
#'
#' @return A tibble of raw rows, the input to [clean_source()].
#' @family ingest stage
#' @export
#' @examples
#' \dontrun{
#' # Live CFBD request (one call against the monthly quota); runs only with CFBD_API_KEY set.
#' if (nzchar(Sys.getenv("CFBD_API_KEY"))) {
#'   ingest_source(source_specs()$picks)
#' }
#' }
ingest_source <- function(spec, seasons = 2010:2026) {
  UseMethod("ingest_source")
}

#' @rdname ingest_source
#' @export
ingest_source.cfb2nfl_source_cfbd <- function(spec, seasons = 2010:2026) {
  if (!is.null(spec$ingest_hook)) {
    return(match.fun(spec$ingest_hook)())
  }
  rlang::check_installed(c("purrr", "tidyr"))
  param <- spec$params$season_param
  pull_one <- function(season = NULL) {
    query <- if (is.null(param)) list() else rlang::list2(!!param := season)
    out <- cfbd_get(spec$endpoint, query = query)
    if (length(spec$params$rename)) {
      out <- dplyr::rename(out, dplyr::any_of(unlist(spec$params$rename)))
    }
    if (isTRUE(spec$params$tag_season)) {
      out <- dplyr::mutate(out, season = season)
    }
    out
  }
  out <- if (is.null(param)) {
    pull_one()
  } else {
    purrr::map(as.integer(seasons), pull_one) |> purrr::list_rbind()
  }
  if (!is.null(spec$params$unnest)) {
    out <- tidyr::unnest(out, cols = spec$params$unnest, names_sep = "_")
  }
  out
}

#' @rdname ingest_source
#' @export
ingest_source.cfb2nfl_source_nflverse <- function(spec, seasons = 2010:2026) {
  rlang::check_installed("nflreadr", reason = "to pull nflverse data.")
  loader <- getExportedValue("nflreadr", spec$loader)
  seasons <- as.integer(seasons)
  if (isTRUE(spec$params$clamp_seasons)) {
    seasons <- nfl_published_seasons(seasons)
  }
  if (isTRUE(spec$params$filter_seasons)) {
    out <- loader() |>
      tibble::as_tibble() |>
      dplyr::filter(.data$season %in% seasons)
    return(out)
  }
  if (isTRUE(spec$params$per_season)) {
    pulled <- lapply(seasons, function(s) {
      out <- suppressWarnings(loader(seasons = s))
      if (nrow(out) == 0L) {
        cli::cli_inform(
          "nflverse has not published {spec$name} for {s} yet."
        )
      }
      tibble::as_tibble(out)
    })
    return(dplyr::bind_rows(pulled))
  }
  out <- loader(seasons = seasons)
  if (tibble::is_tibble(out)) out else tibble::as_tibble(out)
}
