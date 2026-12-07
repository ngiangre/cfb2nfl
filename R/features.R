# Features: longitudinal (career-sequence) change features (decision 0003).
# Each player's seasons are linked chronologically by athlete id and lag/delta
# features are attached to the player-season row. Lags may only use prior-season
# data (no leakage from the predicted draft class); the model stage enforces the
# out-of-time split.

#' Flag athlete ids whose roster span exceeds a plausible single career
#'
#' CFBD athlete ids are occasionally **reused across distinct individuals**: the
#' same id (one name, one team) appears on rosters across an impossible span —
#' e.g. a Cal DB listed 2010-2023. These are almost certainly multiple real
#' players sharing a recycled id, not one career (decision 0022). Returns the
#' suspect ids so downstream steps can exclude them from the career/model
#' population.
#'
#' @param roster Cleaned roster from [clean_roster()].
#' @param max_span Maximum plausible span in seasons (default 7; NCAA eligibility
#'   allows at most ~5-6 seasons even with the COVID year and medical hardship).
#'
#' @return A character vector of `playerId`s whose first-to-last roster
#'   season span exceeds `max_span` (empty when none does).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' roster <- example_roster()
#' reused_ids(roster) # no toy career is implausibly long
#' # A 2012 roster row on id 101 makes its span 14 seasons: a reused id.
#' longer <- dplyr::bind_rows(
#'   roster,
#'   tibble::tibble(playerId = "101", season = 2012L, team = "Auburn")
#' )
#' reused_ids(longer)
#' }
reused_ids <- function(roster, max_span = 7L) {
  roster |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      span = max(.data$season) - min(.data$season) + 1L,
      .groups = "drop"
    ) |>
    dplyr::filter(.data$span > .env$max_span) |>
    dplyr::pull(.data$playerId)
}

#' Summarize each player's college career from the roster backbone
#'
#' Collapses the roster player-season grain (question 4 of the Explore plan) to
#' one row per player: seasons on a roster, first/last season, gap seasons
#' (years absent between first and last — an injury- or redshirt-shaped gap),
#' and transfer count (distinct teams minus one). Built on the **roster**
#' backbone so it includes no-stat seasons, unlike `player_stats`.
#'
#' Ids whose roster span exceeds `max_span` are excluded: a span that long is
#' CFBD id reuse across distinct individuals, not one career (decision 0022).
#'
#' @param roster Cleaned roster from [clean_roster()] with `playerId`, `season`,
#'   `team`.
#' @param max_span Maximum plausible career span in seasons (see
#'   [reused_ids()]).
#'
#' @return A tibble, one row per `playerId` (reused ids excluded): `seasons`,
#'   `first_season`, `last_season`, `teams`, `gap_seasons` and `transfers`
#'   (distinct teams minus one).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' build_career_summary(example_roster())
#' # Dupree's two schools count as one transfer.
#' }
build_career_summary <- function(roster, max_span = 7L) {
  roster |>
    dplyr::filter(!.data$playerId %in% reused_ids(roster, max_span)) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      seasons = dplyr::n_distinct(.data$season),
      first_season = min(.data$season),
      last_season = max(.data$season),
      teams = dplyr::n_distinct(.data$team),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      gap_seasons = .data$last_season - .data$first_season + 1L - .data$seasons,
      transfers = .data$teams - 1L,
      .after = "teams"
    )
}

#' Count transfers by season and tier direction
#'
#' Aggregates the per-season change features ([add_change_features()]) into
#' season × direction counts for the Explore question-5 viz. Direction is the
#' season-aware tier move (decision 0003): `up` (to a higher tier), `down`,
#' `lateral`. A transfer between seasons separated by a gap is still caught
#' (lag compares to the prior observed season), but a transfer to/from a season
#' with no roster row is invisible at this grain.
#'
#' @param ps_change Player-season table with `season`, `transferred`,
#'   `transfer_direction` (see [add_change_features()]).
#'
#' @return One row per `season` × `transfer_direction` with `n_transfers`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' ps_change <- example_target("ps_change")
#' transfer_counts(ps_change) # Dupree's 2024 move from Troy to LSU is "up"
#' }
transfer_counts <- function(ps_change) {
  ps_change |>
    dplyr::filter(.data$transferred) |>
    dplyr::count(.data$season, .data$transfer_direction, name = "n_transfers")
}

#' Share of careers with at least one transfer
#'
#' Career-grain transfer rate from [build_career_summary()] — the full roster
#' backbone, so it includes players with no stat line (the `ps_change`-based
#' per-season counts do not). A player changing teams is a transfer; a gap
#' season (e.g. sitting out) between two schools still counts once.
#'
#' @param career Per-player career summary (see [build_career_summary()]).
#'
#' @return A one-row tibble with `players`, `transferred`, and `share`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' career <- build_career_summary(example_roster())
#' transfer_rate(career) # one of four players transferred
#' }
transfer_rate <- function(career) {
  career |>
    dplyr::summarise(
      players = dplyr::n(),
      transferred = sum(.data$transfers > 0L),
      share = .data$transferred / .data$players
    )
}

#' Flag approximate redshirt seasons and careers
#'
#' Formalizes the Explore plan's redshirt definition (question 12) with two
#' signals, both **approximate**:
#'
#' 1. **Stat-gap rule** — a roster season with no stat line that is followed by
#'   another observed season. This is the classic redshirt shape (sat a year,
#'   returned); the "followed by another season" guard excludes a final-year
#'   absence, which is just as likely an injury or an early departure.
#' 2. **Fifth-year signal** — the player was ever observed at `class_year` 5,
#'   the endpoint's eligibility class beyond the nominal four-year window.
#'
#' Per-season: `redshirt_season` (rule 1). Per-career: `redshirt_career`
#' (any rule-1 season) and `fifth_year_career` (rule 2). A `class_year` 5
#' player may be a grad transfer rather than a redshirt, and a no-stat season
#' may be a season ending early — the flags are redshirt-*shaped*, not
#' certified.
#'
#' @param roster Cleaned roster (see [clean_roster()]) with `playerId`,
#'   `season`, `class_year`.
#' @param player_stats Cleaned long stats (see [clean_player_stats()]) with
#'   `playerId`, `season`.
#'
#' @return `roster` with the same rows (one per player-season) plus
#'   `has_stats`, `redshirt_season` (no stat line, and a later season follows),
#'   `redshirt_career` (any such season) and `fifth_year_career` (ever listed
#'   at class year 5).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Marcus Lee has no stat line in 2024 but plays on: a redshirt-shaped season.
#' flagged <- flag_redshirt(example_roster(), example_player_stats())
#' flagged[
#'   flagged$playerId == "102",
#'   c("season", "has_stats", "redshirt_season", "redshirt_career")
#' ]
#' }
flag_redshirt <- function(roster, player_stats) {
  stat_seasons <- player_stats |>
    dplyr::distinct(.data$playerId, .data$season) |>
    dplyr::mutate(has_stats = TRUE)

  career_bounds <- roster |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(last_season = max(.data$season), .groups = "drop")

  roster |>
    dplyr::left_join(stat_seasons, by = c("playerId", "season")) |>
    dplyr::mutate(has_stats = dplyr::coalesce(.data$has_stats, FALSE)) |>
    dplyr::left_join(career_bounds, by = "playerId") |>
    dplyr::group_by(.data$playerId) |>
    dplyr::mutate(
      redshirt_season = !.data$has_stats & .data$season < .data$last_season,
      redshirt_career = any(.data$redshirt_season),
      fifth_year_career = any(.data$class_year == 5L, na.rm = TRUE)
    ) |>
    dplyr::ungroup() |>
    dplyr::select(-dplyr::all_of("last_season"))
}

#' Add between-season change features
#'
#' Sorts each athlete's seasons chronologically and derives:
#' - `transferred` — team differs from prior season;
#' - `transfer_direction` — `up` / `lateral` / `down` from the tier delta;
#' - `hc_changed` — head coach differs from prior season;
#' - `followed_coach` — same head coach as prior season *and* transferred.
#'
#' Requires the tier and coach columns already attached
#' ([link_tiers()], [link_coaches()]).
#'
#' @param player_season Player-season table with `team`, `tier`, `coach_id`.
#'
#' @return `player_season` with the same rows, sorted by `playerId` and
#'   `season`, plus `prev_team`, `prev_tier`, `prev_coach_id`, `transferred`,
#'   `transfer_direction` (`up`, `lateral`, `down`, `NA` in a first season),
#'   `hc_changed` and `followed_coach`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' ps <- example_target("ps_tier") # player-seasons with coach and tier
#' out <- add_change_features(ps)
#' cols <- c(
#'   "playerId",
#'   "season",
#'   "team",
#'   "transferred",
#'   "transfer_direction",
#'   "hc_changed"
#' )
#' out[out$playerId %in% c("101", "201"), cols]
#' }
add_change_features <- function(player_season) {
  player_season |>
    dplyr::arrange(.data$playerId, .data$season) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::mutate(
      prev_team = dplyr::lag(.data$team),
      prev_tier = dplyr::lag(.data$tier),
      prev_coach_id = dplyr::lag(.data$coach_id),
      transferred = !is.na(.data$prev_team) & .data$team != .data$prev_team,
      transfer_direction = dplyr::case_when(
        is.na(.data$prev_tier) | is.na(.data$tier) ~ NA_character_,
        .data$tier > .data$prev_tier ~ "up",
        .data$tier < .data$prev_tier ~ "down",
        TRUE ~ "lateral"
      ),
      hc_changed = !is.na(.data$prev_coach_id) &
        .data$coach_id != .data$prev_coach_id,
      followed_coach = .data$transferred &
        !is.na(.data$prev_coach_id) &
        .data$coach_id == .data$prev_coach_id
    ) |>
    dplyr::ungroup()
}

#' Read each season for a head-coach change, on the player's own school
#'
#' For each player-season, compares the season with the player's previous
#' season on a roster, and reads what happened to his head coach. Only a
#' consecutive prior season counts: a season after a gap, or the first season,
#' has no reading (`route` is `NA`).
#'
#' - **Stayed** (same school as the prior season): `coach_change` is `TRUE`
#'   when the school's head-coach set differs from the prior season's, or when
#'   the school had more than one head coach this season (a midseason change).
#'   The set is the `coaches` rows of `(school, season)`, so a school with two
#'   head coaches in a season (the `link_coaches()` many-to-many) counts as
#'   one set, not as duplicate rows.
#' - **Transferred** (a different school): a coaching change is not read at the
#'   old school, so `coach_change` is `NA`. `followed_coach` is `TRUE` when a
#'   head coach of the new school in this season also coached the old school
#'   in the prior season; otherwise the player moved to another coach.
#'
#' A row with no coach record for its school-season (or the prior one) has
#' `NA` readings, never a made-up "same coach". The output has the input's
#' rows, in the input's order. The transfer rule (a different school in the
#' consecutive season) is the one [add_change_features()] uses, applied to the
#' roster backbone.
#'
#' @param player_season Player-seasons with `season` and `team`, one row per
#'   `key` and `season` (for example `outcomes`, keyed by `person_id`).
#' @param coaches Head-coach-seasons (`coach_id`, `school`, `season`; the
#'   `coaches` table). Rows with a missing `school` or `coach_id` are ignored.
#' @param key The person key: `"person_id"` (default) or `"playerId"`.
#'
#' @return `player_season` with the same rows, plus `prev_season`,
#'   `prev_team`, `stayed`, `transferred`, `followed_coach`, `coach_change`
#'   (`TRUE`, `FALSE` or `NA`; stayed seasons only), `mid_season_change` (the
#'   school had more than one head coach in the season), `coach_set` and
#'   `prev_coach_set` (the school-season's head-coach ids joined by `|`, this
#'   season and the prior one), and `route`: `"stayed, same coach"`,
#'   `"stayed, coach changed"`, `"transferred, followed coach"`,
#'   `"transferred, other coach"`, or `NA`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' out <- coach_change_reading(
#'   example_target("outcomes"),
#'   example_coaches()
#' )
#' out[out$person_id == "101", c("season", "team", "route")]
#' }
coach_change_reading <- function(
  player_season,
  coaches,
  key = c("person_id", "playerId")
) {
  key <- rlang::arg_match(key)
  heads <- coaches |>
    dplyr::filter(!is.na(.data$school), !is.na(.data$coach_id)) |>
    dplyr::distinct(
      team = .data$school,
      season = .data$season,
      coach_id = .data$coach_id
    )
  sets <- heads |>
    dplyr::arrange(.data$team, .data$season, .data$coach_id) |>
    dplyr::group_by(.data$team, .data$season) |>
    dplyr::summarise(
      coach_set = paste(.data$coach_id, collapse = "|"),
      heads = dplyr::n(),
      .groups = "drop"
    )

  rows <- player_season |>
    dplyr::mutate(.row = dplyr::row_number()) |>
    dplyr::arrange(.data[[key]], .data$season) |>
    dplyr::group_by(.data[[key]]) |>
    dplyr::mutate(
      prior_season = dplyr::lag(.data$season),
      prior_team = dplyr::lag(.data$team)
    ) |>
    dplyr::ungroup() |>
    dplyr::mutate(
      prev_season = dplyr::if_else(
        !is.na(.data$prior_season) & .data$season - .data$prior_season == 1L,
        .data$prior_season,
        NA_integer_
      ),
      prev_team = dplyr::if_else(
        !is.na(.data$prev_season),
        .data$prior_team,
        NA_character_
      ),
      stayed = !is.na(.data$prev_team) &
        !is.na(.data$team) &
        .data$team == .data$prev_team,
      transferred = !is.na(.data$prev_team) &
        !is.na(.data$team) &
        .data$team != .data$prev_team
    ) |>
    dplyr::select(-dplyr::all_of(c("prior_season", "prior_team"))) |>
    dplyr::left_join(
      dplyr::rename(sets, coach_set_now = "coach_set", heads_now = "heads"),
      by = c("team", "season")
    ) |>
    dplyr::left_join(
      dplyr::rename(
        sets,
        prev_team = "team",
        prev_season = "season",
        prev_coach_set = "coach_set",
        heads_prev = "heads"
      ),
      by = c("prev_team", "prev_season")
    ) |>
    dplyr::rename(coach_set = "coach_set_now")

  # A transfer keeps the coach when a head coach of the new school this season
  # also coached the old school in the prior season.
  moved <- rows |>
    dplyr::filter(.data$transferred) |>
    dplyr::select(".row", "team", "season", "prev_team", "prev_season") |>
    dplyr::inner_join(heads, by = c("team", "season")) |>
    dplyr::inner_join(
      dplyr::rename(heads, prev_team = "team", prev_season = "season"),
      by = c("prev_team", "prev_season", "coach_id")
    )

  rows |>
    dplyr::mutate(
      followed_coach = .data$.row %in% moved$.row & .data$transferred,
      coach_change = dplyr::case_when(
        !.data$stayed ~ NA,
        is.na(.data$coach_set) | is.na(.data$prev_coach_set) ~ NA,
        TRUE ~ .data$coach_set != .data$prev_coach_set |
          dplyr::coalesce(.data$heads_now > 1L, FALSE)
      ),
      mid_season_change = .data$heads_now > 1L,
      route = dplyr::case_when(
        is.na(.data$coach_set) | is.na(.data$prev_coach_set) ~ NA_character_,
        .data$stayed & .data$coach_change ~ "stayed, coach changed",
        .data$stayed ~ "stayed, same coach",
        .data$followed_coach ~ "transferred, followed coach",
        .data$transferred ~ "transferred, other coach",
        TRUE ~ NA_character_
      )
    ) |>
    dplyr::arrange(.data$.row) |>
    dplyr::select(-dplyr::all_of(c(".row", "heads_now", "heads_prev")))
}

#' Build the model table on the roster population
#'
#' One row per player-season of the outcome population (decision 0050;
#' [outcomes_backbone()]): every roster season of a non-reused id, plus any
#' stat-line season off the roster. Stat-line features come from `ps_change`,
#' one row per player-season (the first of a season's head coaches); a season
#' with no stat line keeps them `NA` and takes its team, position and tier from
#' the roster and `team_season`. `has_stat_line` marks the difference, so a
#' model can treat "no stat line" as a category instead of imputing zeros.
#' Labels are not joined here: they come from `outcomes`, keyed the same way.
#'
#' @param ps_change Stat-line player-seasons with change features
#'   ([add_change_features()]).
#' @param ps_pop Stat-line population (the `ps_pop` target).
#' @param roster Cleaned roster ([clean_roster()]).
#' @param career Career summary ([build_career_summary()]).
#' @param team_season Team-season table with `tier` ([build_team_season()]).
#'
#' @return A tibble, one row per `(playerId, season)` in [outcomes_backbone()].
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' mt <- build_model_table(
#'   example_target("ps_change"),
#'   example_target("ps_pop"),
#'   example_target("roster_enrolled"),
#'   example_target("career"),
#'   example_target("team_season")
#' )
#' # Lee's 2024 roster season has no stat line, so its stat features are NA.
#' mt[mt$playerId == "102", c("season", "has_stat_line", "team", "tier", "weight")]
#' }
build_model_table <- function(ps_change, ps_pop, roster, career, team_season) {
  keys <- outcomes_backbone(ps_pop, roster, career)
  stat <- ps_change |>
    dplyr::arrange(.data$playerId, .data$season) |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE)
  ros <- roster |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE) |>
    dplyr::select(
      "playerId",
      "season",
      roster_team = "team",
      roster_position = "position",
      "weight"
    )
  out <- keys |>
    dplyr::left_join(stat, by = c("playerId", "season")) |>
    dplyr::left_join(ros, by = c("playerId", "season")) |>
    dplyr::mutate(
      team = dplyr::coalesce(.data$team, .data$roster_team),
      position = dplyr::coalesce(.data$position, .data$roster_position)
    ) |>
    dplyr::left_join(
      dplyr::select(team_season, "team", "season", team_tier = "tier"),
      by = c("team", "season")
    ) |>
    dplyr::mutate(tier = dplyr::coalesce(.data$tier, .data$team_tier)) |>
    dplyr::select(-"roster_team", -"roster_position", -"team_tier")
  stopifnot(nrow(out) == nrow(keys))
  out
}

#' Pivot long stats into a wide player-season stat table
#'
#' Reshapes the long `player_stats` (one row per player-season-category-
#' statType-stat) into a wide table, one row per `(playerId, season, team)` with
#' one numeric column per `(category, statType)` pair, named
#' `<category>_<statType>` (lowercased, non-alphanumerics to `_`). Values are
#' summed over duplicate pairs and coerced to double; pairs a player-season
#' never logged are `NA`. Built on the fly where an investigation needs wide
#' stats; it is not bundled into the DuckDB asset (decisions 0026, 0041).
#'
#' @param player_stats Cleaned long stats from [clean_player_stats()].
#'
#' @return A tibble, one row per `(playerId, season, team)`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' wide <- build_player_season_stats(example_player_stats())
#' wide[c("player", "season", "rushing_yds", "rushing_car", "defensive_tot")]
#' }
build_player_season_stats <- function(player_stats) {
  player_stats |>
    dplyr::mutate(
      # One column per (category, statType); statType repeats across categories
      # (TD in passing AND rushing), so the category must be in the name.
      stat_col = tolower(gsub(
        "[^A-Za-z0-9]+",
        "_",
        paste(.data$category, .data$statType)
      )),
      stat_value = suppressWarnings(as.numeric(.data$stat))
    ) |>
    tidyr::pivot_wider(
      id_cols = c(
        "playerId",
        "player",
        "season",
        "team",
        "conference",
        "position"
      ),
      names_from = "stat_col",
      values_from = "stat_value",
      values_fn = sum,
      values_fill = NA_real_
    )
}
