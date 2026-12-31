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
#' Also flags a picks id whose draft years are more than `max_span` apart, or
#' that is drafted twice in one year (the same reuse, seen on the draft table).
#'
#' @param roster Cleaned roster from [clean_roster()], or `NULL` to flag from
#'   `picks` alone.
#' @param max_span Maximum plausible span in seasons (default 7; NCAA eligibility
#'   allows at most ~5-6 seasons even with the COVID year and medical hardship).
#' @param picks Optional cleaned picks from [clean_source()].
#'
#' @return A character vector of ids whose first-to-last roster season span
#'   (or, for `picks`, draft-year span) exceeds `max_span`, or that is drafted
#'   twice in one year (empty when none is).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' roster <- load_fixture("roster")
#' reused_ids(roster) # no cast career is implausibly long
#' # A 2012 roster row on Joe Burrow's id makes his span 8 seasons: a reused id.
#' longer <- dplyr::bind_rows(
#'   roster,
#'   tibble::tibble(playerId = "3915511", season = 2012L, team = "Auburn")
#' )
#' reused_ids(longer)
#' reused_ids(picks = load_fixture("picks"))
#' }
reused_ids <- function(roster = NULL, max_span = 7L, picks = NULL) {
  from_roster <- if (is.null(roster)) {
    character()
  } else {
    roster |>
      dplyr::group_by(.data$playerId) |>
      dplyr::summarise(
        span = max(.data$season) - min(.data$season) + 1L,
        .groups = "drop"
      ) |>
      dplyr::filter(.data$span > .env$max_span) |>
      dplyr::pull(.data$playerId)
  }
  from_picks <- if (is.null(picks)) {
    character()
  } else {
    picks |>
      dplyr::group_by(.data$collegeAthleteId) |>
      dplyr::summarise(
        span = max(.data$year) - min(.data$year),
        dup = anyDuplicated(.data$year) > 0L,
        .groups = "drop"
      ) |>
      dplyr::filter(.data$span > .env$max_span | .data$dup) |>
      dplyr::pull(.data$collegeAthleteId) |>
      id_text()
  }
  unique(c(as.character(from_roster), from_picks))
}

#' Recycled athlete ids in a roster, as a lazy table
#'
#' [reused_ids()] for lazy tables: the ids whose roster span exceeds
#' `max_span`, one row each (decision 0022).
#'
#' @param roster Lazy roster with `playerId` and `season`.
#' @param max_span Longest plausible career in seasons.
#' @return A lazy table with one column, `playerId`.
#' @family features stage
#' @keywords internal
#' @examples
#' \dontrun{
#' compute_derived(
#'   \(roster) reused_players(roster),
#'   roster = load_fixture("roster")
#' )
#' }
reused_players <- function(roster, max_span = 7L) {
  roster |>
    dplyr::filter(!is.na(.data$playerId)) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      span = max(.data$season, na.rm = TRUE) -
        min(.data$season, na.rm = TRUE) +
        1L,
      .groups = "drop"
    ) |>
    dplyr::filter(.data$span > .env$max_span) |>
    dplyr::select("playerId")
}

#' Summarize each player's college career from the roster backbone
#'
#' Collapses the roster player-season grain (question 4 of the Explore plan) to
#' one row per player: seasons on a roster, first/last season, gap seasons
#' (years absent between first and last — an injury- or redshirt-shaped gap),
#' and transfer count (distinct teams minus one). Built on the **roster**
#' backbone so it includes no-stat seasons, unlike `statistic_player_season`.
#'
#' Ids whose roster span exceeds `max_span` are excluded: a span that long is
#' CFBD id reuse across distinct individuals, not one career (decision 0022).
#'
#' The one implementation of the `career` target and the `career_summary`
#' DuckDB view (decision 0081): it takes a lazy table and returns a lazy
#' table. Run it on data frames with [compute_derived()]. Missing teams do
#' not count towards `teams` (SQL `COUNT(DISTINCT)`).
#'
#' @param roster A lazy table of the enrolled roster with `playerId`, `season`
#'   and `team`.
#' @param max_span Maximum plausible career span in seasons (see
#'   [reused_ids()]).
#'
#' @return A lazy table, one row per `playerId` (reused ids excluded), ordered
#'   by `playerId`: `seasons`, `first_season`, `last_season`, `teams`,
#'   `gap_seasons` and `transfers` (distinct teams minus one).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' compute_derived(build_career_summary, roster = load_fixture("roster"))
#' # A player's two schools count as one transfer.
#' }
build_career_summary <- function(roster, max_span = 7L) {
  check_columns(roster, c("playerId", "season", "team"))
  stopifnot("`max_span` must be a number." = is.numeric(max_span))
  roster |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      seasons = dplyr::n_distinct(.data$season),
      first_season = min(.data$season, na.rm = TRUE),
      last_season = max(.data$season, na.rm = TRUE),
      teams = dplyr::n_distinct(.data$team),
      .groups = "drop"
    ) |>
    dplyr::filter(
      .data$last_season - .data$first_season + 1L <= .env$max_span
    ) |>
    dplyr::mutate(
      seasons = as.integer(.data$seasons),
      first_season = as.integer(.data$first_season),
      last_season = as.integer(.data$last_season),
      teams = as.integer(.data$teams),
      gap_seasons = as.integer(
        .data$last_season - .data$first_season + 1L - .data$seasons
      ),
      transfers = as.integer(.data$teams - 1L)
    ) |>
    dplyr::arrange(.data$playerId)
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
#' @param player_season_changes Player-season table with `season`,
#'   `transferred`, `transfer_direction` (see [add_change_features()]).
#'
#' @return One row per `season` × `transfer_direction` with `n_transfers`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' player_season_changes <- load_fixture("player_season_changes")
#' transfer_counts(player_season_changes) # one row per move, by direction
#' }
transfer_counts <- function(player_season_changes) {
  check_columns(
    player_season_changes,
    c("season", "transferred", "transfer_direction")
  )
  player_season_changes |>
    dplyr::filter(.data$transferred) |>
    dplyr::count(.data$season, .data$transfer_direction, name = "n_transfers")
}

#' Share of careers with at least one transfer
#'
#' Career-grain transfer rate from [build_career_summary()] — the full roster
#' backbone, so it includes players with no stat line (the `player_season_changes`-based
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
#' career <- compute_derived(build_career_summary, roster = load_fixture("roster"))
#' transfer_rate(career) # one of four players transferred
#' }
transfer_rate <- function(career) {
  check_columns(career, "transfers")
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
#' @param statistic_player_season Long player-season statistics
#'   (`statistic_player_season`) with `identifier_value`, `season` and, when
#'   present, `league`; only college rows count.
#'
#' @return `roster` with the same rows (one per player-season) plus
#'   `has_stats`, `redshirt_season` (no stat line, and a later season follows),
#'   `redshirt_career` (any such season) and `fifth_year_career` (ever listed
#'   at class year 5).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Joe Burrow has no stat line in 2014 or 2015 but plays on: redshirt-shaped seasons.
#' flagged <- flag_redshirt(
#'   load_fixture("roster"),
#'   load_fixture("statistic_player_season")
#' )
#' flagged[
#'   flagged$playerId == "3915511",
#'   c("season", "has_stats", "redshirt_season", "redshirt_career")
#' ]
#' }
flag_redshirt <- function(roster, statistic_player_season) {
  check_columns(roster, c("playerId", "season", "class_year"))
  check_columns(statistic_player_season, c("identifier_value", "season"))
  stat_seasons <- college_player_season(statistic_player_season) |>
    dplyr::distinct(playerId = .data$identifier_value, .data$season) |>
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
#' - `head_coach_changed` — head coach differs from prior season;
#' - `followed_coach` — same head coach as prior season *and* transferred.
#'
#' Requires the tier and coach columns already attached
#' ([link_tiers()], [link_coaches()]).
#'
#' @param player_season Player-season table with `team`, `tier`,
#'   `coach_identifier`.
#'
#' @return `player_season` with the same rows, sorted by `playerId` and
#'   `season`, plus `previous_team`, `previous_tier`,
#'   `previous_coach_identifier`, `transferred`, `transfer_direction`
#'   (`up`, `lateral`, `down`, `NA` in a first season), `head_coach_changed`
#'   and `followed_coach`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' ps <- load_fixture("ps_tier") # player-seasons with coach and tier
#' out <- add_change_features(ps)
#' cols <- c(
#'   "playerId",
#'   "season",
#'   "team",
#'   "transferred",
#'   "transfer_direction",
#'   "head_coach_changed"
#' )
#' out[out$playerId %in% c("3915511", "4688380"), cols]
#' }
add_change_features <- function(player_season) {
  check_columns(
    player_season,
    c("playerId", "season", "team", "tier", "coach_identifier")
  )
  player_season |>
    dplyr::arrange(.data$playerId, .data$season) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::mutate(
      previous_team = dplyr::lag(.data$team),
      previous_tier = dplyr::lag(.data$tier),
      previous_coach_identifier = dplyr::lag(.data$coach_identifier),
      transferred = !is.na(.data$previous_team) &
        .data$team != .data$previous_team,
      transfer_direction = dplyr::case_when(
        is.na(.data$previous_tier) | is.na(.data$tier) ~ NA_character_,
        .data$tier > .data$previous_tier ~ "up",
        .data$tier < .data$previous_tier ~ "down",
        TRUE ~ "lateral"
      ),
      head_coach_changed = !is.na(.data$previous_coach_identifier) &
        .data$coach_identifier != .data$previous_coach_identifier,
      followed_coach = .data$transferred &
        !is.na(.data$previous_coach_identifier) &
        .data$coach_identifier == .data$previous_coach_identifier
    ) |>
    dplyr::ungroup()
}

#' Read transfers on the roster backbone
#'
#' The transfer reading that covers every roster season, linemen and seasons
#' with no stat line included. A player's roster seasons are sorted by season
#' and each is compared with his previous roster season (`prev_team`,
#' `prev_season`), so a season skipped in between (a redshirt, an injury
#' absence) does not hide the move. [add_change_features()] reads the same
#' move on the stat-line seasons only.
#'
#' The tier of each school is read from `team_season` in the season of the
#' move, so a program that changed conference is placed where it stood. A
#' player's first roster season has no prior season, so `transferred` is `NA`
#' there, not `FALSE`.
#'
#' A split transfer (CFBD gives one athlete two ids, decision 0057) reads as one
#' person when `person` maps both ids to the same `person_identifier`: the move is then
#' seen between the two ids' seasons. Without a map each `playerId` is its own
#' person. Where a person has two rows in one season (a mid-season second team,
#' or two ids), the row with the first team name is kept, so the result does
#' not depend on row order. The dropped id's season reads `NA`.
#'
#' @param roster Cleaned roster ([clean_roster()]) with `playerId`, `season`
#'   and `team`.
#' @param team_season Team-season table with `team`, `season` and `tier`
#'   ([build_team_season()]).
#' @param person Optional table with one row per `playerId` and its
#'   `person_identifier`, such as `distinct(outcomes, playerId, person_identifier)`. `NULL`
#'   (default) reads each `playerId` as its own person.
#'
#' @return One row per person-season (see above), with `playerId`, `person_identifier`,
#'   `season`, `team`, `prev_season`, `prev_team`, `gap` (`TRUE` when the
#'   previous roster season is more than one season back, so a consumer can
#'   require consecutive seasons; `NA` in a first season), `transferred`
#'   (`TRUE` when the team differs from the previous roster season, `NA` in a
#'   first roster season), `tier`, `prev_tier`, and `transfer_direction`
#'   (`up`, `lateral`, `down`; `NA` when not a transfer or a tier is unknown).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Joe Burrow left Ohio State for LSU in 2018, read from the roster.
#' moves <- roster_transfers(
#'   load_fixture("roster_enrolled"),
#'   load_fixture("team_season")
#' )
#' moves[moves$playerId == "3915511", c("season", "team", "transfer_direction")]
#' }
roster_transfers <- function(roster, team_season, person = NULL) {
  tiers <- team_season |>
    dplyr::distinct(.data$team, .data$season, .keep_all = TRUE) |>
    dplyr::select("team", "season", "tier")
  prior_tiers <- tiers |>
    dplyr::rename(
      prev_team = "team",
      prev_season = "season",
      prev_tier = "tier"
    )
  if (is.null(person)) {
    person <- roster |>
      dplyr::distinct(.data$playerId) |>
      dplyr::mutate(person_identifier = .data$playerId)
  }
  stopifnot(!anyDuplicated(person$playerId))
  roster |>
    dplyr::left_join(
      dplyr::select(person, "playerId", "person_identifier"),
      by = "playerId"
    ) |>
    dplyr::mutate(
      person_identifier = dplyr::coalesce(
        .data$person_identifier,
        .data$playerId
      )
    ) |>
    # One row per person-season: ties go to the first team by name, so the
    # result does not depend on the order the rows arrive in.
    dplyr::arrange(
      .data$person_identifier,
      .data$season,
      .data$team,
      .data$playerId
    ) |>
    dplyr::distinct(.data$person_identifier, .data$season, .keep_all = TRUE) |>
    # Rows are sorted by person, so the previous season is the previous row
    # when it is the same person's (a grouped lag() over every person took
    # about 15 s on the full roster).
    dplyr::mutate(
      same_person = .data$person_identifier ==
        dplyr::lag(.data$person_identifier, default = ""),
      prev_season = dplyr::if_else(
        .data$same_person,
        dplyr::lag(.data$season),
        NA
      ),
      prev_team = dplyr::if_else(.data$same_person, dplyr::lag(.data$team), NA),
      gap = dplyr::if_else(
        is.na(.data$prev_season),
        NA,
        .data$season - .data$prev_season > 1L
      ),
      transferred = dplyr::if_else(
        is.na(.data$prev_team),
        NA,
        .data$team != .data$prev_team
      ),
      same_person = NULL
    ) |>
    dplyr::left_join(tiers, by = c("team", "season")) |>
    dplyr::left_join(prior_tiers, by = c("prev_team", "prev_season")) |>
    dplyr::mutate(
      transfer_direction = dplyr::case_when(
        !(.data$transferred %in% TRUE) ~ NA_character_,
        is.na(.data$prev_tier) | is.na(.data$tier) ~ NA_character_,
        .data$tier > .data$prev_tier ~ "up",
        .data$tier < .data$prev_tier ~ "down",
        TRUE ~ "lateral"
      )
    ) |>
    dplyr::select(
      "playerId",
      "person_identifier",
      "season",
      "team",
      "prev_season",
      "prev_team",
      "gap",
      "transferred",
      "tier",
      "prev_tier",
      "transfer_direction"
    )
}

#' Read each roster season for a head-coach change, on the player's own school
#'
#' Adds the head-coach columns to [roster_transfers()] output. The move (stayed
#' or transferred, the previous roster season, gaps) is read there; this
#' function only compares the school's head coaches across that same pair of
#' seasons.
#'
#' - **Stayed** (`transferred` is `FALSE`): `coach_change` is `TRUE` when the
#'   school's head-coach set in this season differs from its set in the
#'   previous roster season, or when the school had more than one head coach
#'   this season (a midseason change). The set is the `coaches` rows of
#'   `(school, season)`, so a school with two head coaches in a season (the
#'   `link_coaches()` many-to-many) counts as one set, not as duplicate rows.
#' - **Transferred** (`transferred` is `TRUE`): a coaching change is not read
#'   at the old school, so `coach_change` is `NA`. `followed_coach` is `TRUE`
#'   when a head coach of the new school in this season also coached the old
#'   school in the previous roster season; otherwise the player moved to
#'   another coach.
#' - **Gap seasons** are read like any other: when the previous roster season
#'   is more than one season back (`gap` is `TRUE`), the coach comparison is
#'   still against that previous observed season's school coaches. Filter on
#'   `gap` to drop them.
#'
#' A first roster season (no previous roster season) has no reading, and so
#' does a row with no coach record for its school-season (or the previous
#' one): those readings are `NA`, never a made-up "same coach". The output has
#' the input's rows, in the input's order.
#'
#' @param transfers [roster_transfers()] output: `person_identifier`, `season`, `team`,
#'   `prev_season`, `prev_team`, `transferred` and `gap`.
#' @param coaches Head-coach-seasons (`coach_id`, `school`, `season`; the
#'   `coaches` table). Rows with a missing `school` or `coach_id` are ignored.
#'
#' @return `transfers` with the same rows, plus `coach_set` and
#'   `prev_coach_set` (the school-season's head-coach ids joined by `|`, this
#'   season and the previous roster season), `coach_change` (`TRUE`, `FALSE`
#'   or `NA`; stayed seasons only), `mid_season_change` (the school had more
#'   than one head coach this season), `followed_coach`, and `route`:
#'   `"stayed, same coach"`, `"stayed, coach changed"`,
#'   `"transferred, followed coach"`, `"transferred, other coach"`, or `NA`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' transfers <- roster_transfers(
#'   load_fixture("roster_enrolled"),
#'   load_fixture("team_season")
#' )
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' out <- coach_change_reading(transfers, coaches)
#' out[out$playerId == "3915511", c("season", "team", "route")]
#' }
coach_change_reading <- function(transfers, coaches) {
  check_columns(
    transfers,
    c("team", "season", "prev_team", "prev_season", "transferred")
  )
  check_columns(coaches, c("school", "season", "coach_id"))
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

  rows <- transfers |>
    dplyr::mutate(.row = dplyr::row_number()) |>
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
  stayed <- !is.na(rows$transferred) & !rows$transferred

  # A transfer keeps the coach when a head coach of the new school this season
  # also coached the old school in the previous roster season.
  moved <- rows |>
    dplyr::filter(dplyr::coalesce(.data$transferred, FALSE)) |>
    dplyr::select(".row", "team", "season", "prev_team", "prev_season") |>
    dplyr::inner_join(heads, by = c("team", "season")) |>
    dplyr::inner_join(
      dplyr::rename(heads, prev_team = "team", prev_season = "season"),
      by = c("prev_team", "prev_season", "coach_id")
    )

  rows |>
    dplyr::mutate(
      followed_coach = .data$.row %in% moved$.row,
      coach_change = dplyr::case_when(
        !stayed ~ NA,
        is.na(.data$coach_set) | is.na(.data$prev_coach_set) ~ NA,
        TRUE ~ .data$coach_set != .data$prev_coach_set |
          dplyr::coalesce(.data$heads_now > 1L, FALSE)
      ),
      mid_season_change = .data$heads_now > 1L,
      route = dplyr::case_when(
        is.na(.data$coach_set) | is.na(.data$prev_coach_set) ~ NA_character_,
        stayed & .data$coach_change ~ "stayed, coach changed",
        stayed ~ "stayed, same coach",
        .data$followed_coach ~ "transferred, followed coach",
        dplyr::coalesce(.data$transferred, FALSE) ~ "transferred, other coach",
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
#' stat-line season off the roster. Stat-line features come from
#'   `player_season_changes`,
#' one row per player-season (the first of a season's head coaches); a season
#' with no stat line keeps them `NA` and takes its team, position and tier from
#' the roster and `team_season`. `has_stat_line` marks the difference, so a
#' model can treat "no stat line" as a category instead of imputing zeros.
#' The roster/recruiting/team tier (F17, decision 0058) adds `position_group`
#' (from that season's position, never the NFL position) and the name-guarded
#' HS recruiting ratings, with `recruiting_status` carrying "unrated" as a
#' real category (`rated` / `unrated` / `absent`), never imputed.
#' Labels are not joined here: they come from `outcomes`, keyed the same way.
#'
#' @param player_season_changes Stat-line player-seasons with change features
#'   ([add_change_features()]).
#' @param ps_pop Stat-line population (the `ps_pop` target).
#' @param roster Cleaned roster ([clean_roster()]).
#' @param career Career summary ([build_career_summary()]).
#' @param team_season Team-season table with `tier` ([build_team_season()]).
#' @param ps_recruit Player-seasons with HS recruiting ratings
#'   ([link_recruiting()]).
#'
#' @return A tibble, one row per `(playerId, season)` in [outcomes_backbone()].
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' mt <- build_model_table(
#'   load_fixture("player_season_changes"),
#'   load_fixture("ps_pop"),
#'   load_fixture("roster_enrolled"),
#'   load_fixture("career"),
#'   load_fixture("team_season"),
#'   load_fixture("ps_recruit")
#' )
#' # Burrow's first two roster seasons have no stat line, so their stat features are NA.
#' mt[mt$playerId == "3915511", c("season", "has_stat_line", "team", "tier", "weight")]
#' }
build_model_table <- function(
  player_season_changes,
  ps_pop,
  roster,
  career,
  team_season,
  ps_recruit
) {
  keys <- outcomes_backbone(ps_pop, roster, career)
  stat <- player_season_changes |>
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
  # Recruiting ratings are fixed before enrollment (decision 0058's
  # roster_recruiting_team tier): the name-guarded link, then "unrated" as a
  # category — a matched recruit the feed never rated is not missing data.
  rec <- ps_recruit |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE) |>
    dplyr::select(
      "playerId",
      "season",
      "recruit_matched",
      "hs_stars",
      "hs_rating",
      "hs_national_rank"
    )
  out <- keys |>
    dplyr::left_join(stat, by = c("playerId", "season")) |>
    dplyr::left_join(ros, by = c("playerId", "season")) |>
    dplyr::mutate(
      team = dplyr::coalesce(.data$team, .data$roster_team),
      position = dplyr::coalesce(.data$position, .data$roster_position),
      position_group = position_group(.data$position)
    ) |>
    dplyr::left_join(
      dplyr::select(team_season, "team", "season", team_tier = "tier"),
      by = c("team", "season")
    ) |>
    dplyr::left_join(rec, by = c("playerId", "season")) |>
    dplyr::mutate(
      tier = dplyr::coalesce(.data$tier, .data$team_tier),
      recruiting_status = dplyr::case_when(
        !.data$recruit_matched %in% TRUE ~ "absent",
        is.na(.data$hs_stars) ~ "unrated",
        TRUE ~ "rated"
      )
    ) |>
    dplyr::select(-"roster_team", -"roster_position", -"team_tier")
  stopifnot(nrow(out) == nrow(keys))
  out
}

#' College rows of the player-season statistic table
#'
#' `statistic_player_season` pools CFBD and nflverse rows under `league`;
#' the college consumers (stat lines, arcs, conference evidence) read only the
#' CFBD ones. A table without a `league` column is already college-only.
#'
#' @param statistic_player_season Long player-season statistics.
#' @return The college rows, collected into a tibble.
#' @family features stage
#' @keywords internal
#' @examples
#' \dontrun{
#' college_player_season(load_fixture("statistic_player_season"))
#' }
college_player_season <- function(statistic_player_season) {
  out <- dplyr::collect(statistic_player_season)
  if ("league" %in% names(out)) {
    out <- out[out$league == "college_football_data", ]
  }
  out
}

#' Pivot long stats into a wide player-season stat table
#'
#' Reshapes the long `statistic_player_season` (one row per player-season-
#' category-statistic value, college rows only) into a wide table, one row per
#' `(playerId, season, team)` with one numeric column per
#' `(category, statistic)` pair, named `<category>_<statistic>` (the source
#' names already spelled in snake case). `team` and `conference` are the
#' recorded names. Values are summed over duplicate pairs; pairs a
#' player-season never logged are `NA`. Built on the fly where an investigation
#' needs wide stats; it is not bundled into the DuckDB asset (decisions 0026,
#' 0041).
#'
#' @param statistic_player_season Long player-season statistics
#'   (`statistic_player_season`).
#'
#' @return A tibble, one row per `(playerId, season, team)` with `conference`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' wide <- build_player_season_stats(load_fixture("statistic_player_season"))
#' wide[c("playerId", "season", "rushing_yds", "rushing_car", "defensive_tot")]
#' }
build_player_season_stats <- function(statistic_player_season) {
  check_columns(
    statistic_player_season,
    c(
      "identifier_value",
      "season",
      "recorded_team_name",
      "recorded_conference",
      "statistic_category",
      "statistic",
      "statistic_value"
    )
  )
  college_player_season(statistic_player_season) |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      .data$season,
      team = .data$recorded_team_name,
      conference = .data$recorded_conference,
      # statistic repeats across categories (td in passing AND rushing), so
      # the category must be in the name.
      stat_col = paste(.data$statistic_category, .data$statistic, sep = "_"),
      stat_value = .data$statistic_value
    ) |>
    tidyr::pivot_wider(
      id_cols = c("playerId", "season", "team", "conference"),
      names_from = "stat_col",
      values_from = "stat_value",
      values_fn = sum,
      values_fill = NA_real_
    )
}

#' The season-stat feature set
#'
#' The starter statistics the season-stat tier carries (F17): the volume and
#' scoring measures common to every position group with a stat line. The list
#' grows deliberately; each entry becomes three `model_table` columns
#' (`season_<stat>`, `career_<stat>`, `previous_<stat>`), declared in
#' `inst/ontology/features.yml`.
#'
#' @return A character vector of `category_statistic` pairs.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' season_stat_features()[1:3]
#' }
season_stat_features <- function() {
  c(
    "passing_yds",
    "passing_tds",
    "rushing_yds",
    "rushing_tds",
    "receiving_yds",
    "receiving_rec",
    "receiving_tds",
    "defensive_tot",
    "defensive_sacks"
  )
}

#' Add the season-stat tier features to the model table
#'
#' The information set is the whole career through season *s* (decision 0058),
#' so each starter statistic ([season_stat_features()]) becomes three columns:
#' `season_<stat>` (this season's value, `NA` without a stat line),
#' `career_<stat>` (the cumulative sum over the player's stat-line seasons
#' through *s*; a statistic the player never logged contributes 0) and
#' `previous_<stat>` (the prior stat-line season's value, `NA` on the first).
#' `stat_seasons` counts the stat-line seasons through *s*, so a model can
#' separate "no stats" from "few seasons of stats". Built on
#' [build_player_season_stats()], college rows only. That wide table sits at
#' `(playerId, season, team)` grain, so a mid-season transfer carries two
#' rows; the join sums the stints into the single player-season (a statistic
#' neither stint logged stays `NA`).
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param statistic_player_season Long player-season statistics
#'   (`statistic_player_season`).
#'
#' @return `model_table` with the season-stat columns appended.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' mt <- build_model_table(
#'   load_fixture("player_season_changes"),
#'   load_fixture("ps_pop"),
#'   load_fixture("roster_enrolled"),
#'   load_fixture("career"),
#'   load_fixture("team_season"),
#'   load_fixture("ps_recruit")
#' ) |>
#'   add_season_stat_features(load_fixture("statistic_player_season"))
#' mt[mt$playerId == "3915511", c("season", "has_stat_line", "season_rushing_yds")]
#' }
add_season_stat_features <- function(model_table, statistic_player_season) {
  check_columns(model_table, c("playerId", "season", "has_stat_line"))
  stats <- season_stat_features()
  # The statistic tables name touchdowns `<category>_td` (decision 0067);
  # the features keep their declared `_tds` names (features.yml).
  source <- sub("_tds$", "_td", stats)
  wide <- build_player_season_stats(statistic_player_season)
  # Every statistic gets its columns whether or not any row logged it, so
  # the table's shape does not depend on the rows (zero rows included).
  for (s in setdiff(source, names(wide))) {
    wide[[s]] <- rep(NA_real_, nrow(wide))
  }
  wide <- dplyr::rename(wide, dplyr::all_of(stats::setNames(source, stats)))
  present <- stats
  # The wide table is at (playerId, season, team) grain, so a mid-season
  # transfer carries two rows. The model grain is the player-season: sum the
  # stints, and a statistic neither stint logged stays NA (a season the
  # player played but never logged the statistic is not a 0).
  season <- wide |>
    dplyr::group_by(.data$playerId, .data$season) |>
    dplyr::summarise(
      dplyr::across(
        dplyr::all_of(present),
        \(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)
      ),
      .groups = "drop"
    ) |>
    dplyr::rename_with(
      \(x) paste0("season_", x, recycle0 = TRUE),
      dplyr::all_of(present)
    )
  # The cumulative and lagged views are derived on the model grain, ordered by
  # season within the player: a season without a stat line contributes 0 to
  # the career-so-far total and still stands, knowable at s.
  model_table |>
    dplyr::left_join(season, by = c("playerId", "season")) |>
    dplyr::mutate(dplyr::across(
      dplyr::starts_with("season_"),
      \(x) dplyr::if_else(.data$has_stat_line %in% TRUE, x, NA_real_)
    )) |>
    dplyr::arrange(.data$playerId, .data$season) |>
    dplyr::mutate(
      stat_seasons = run_cumsum(
        as.integer(dplyr::coalesce(.data$has_stat_line %in% TRUE, FALSE)),
        player_runs(.data$playerId)
      )
    ) |>
    (\(d) {
      add_career_previous(
        d,
        grep("^season_", names(d), value = TRUE),
        \(x) paste0("career_", sub("^season_", "", x)),
        \(x) paste0("previous_", sub("^season_", "", x))
      )
    })()
}

#' Career-so-far and previous-season views of per-season columns
#'
#' For each column of `cols`, adds `career_<name>` (the running total over the
#' player's seasons, a missing season counting 0) and `previous_<name>` (the
#' prior row's value, `NA` on a player's first row). The vectorised form of a
#' grouped `cumsum()`/`lag()` over `across()`, which spent about a minute on
#' the 336,000-row model table: rows are ordered by player and season once,
#' then every column is one pass over the whole vector with the player
#' boundaries marked, so the values are identical.
#'
#' @param data Player-season rows with `playerId` and `season`.
#' @param cols Names of the per-season columns, in the order their views are
#'   added.
#' @param career,previous Functions from a column name to the new name.
#'
#' @return `data` ordered by `playerId` and `season`, with the views added
#'   after its existing columns, `career` then `previous` for each column.
#' @family features stage
#' @keywords internal
#' @examples
#' \dontrun{
#' d <- data.frame(playerId = c("a", "a", "b"), season = c(2020, 2021, 2020))
#' d$season_snaps <- c(10, NA, 5)
#' add_career_previous(
#'   d,
#'   "season_snaps",
#'   \(x) paste0("career_", sub("^season_", "", x)),
#'   \(x) paste0("previous_", sub("^season_", "", x))
#' )
#' }
add_career_previous <- function(data, cols, career, previous) {
  data <- dplyr::arrange(data, .data$playerId, .data$season)
  n <- nrow(data)
  if (!n) {
    # Same columns on zero rows: the views take their source column's type
    # (the running total is numeric, as coalesce(x, 0) makes it).
    for (col in cols) {
      data[[career(col)]] <- numeric()
      data[[previous(col)]] <- data[[col]]
    }
    return(data)
  }
  runs <- player_runs(data$playerId)
  for (col in cols) {
    x <- data[[col]]
    data[[career(col)]] <- run_cumsum(dplyr::coalesce(x, 0), runs)
    lagged <- x[c(NA_integer_, seq_len(n - 1L))]
    lagged[runs$starts] <- NA
    data[[previous(col)]] <- lagged
  }
  data
}

#' Where each player's rows start
#'
#' The first row of each player in rows already ordered by player, and the
#' player's number, for the vectorised running totals.
#'
#' @param id Player ids, ordered so each player's rows are adjacent.
#' @return List: `starts` (logical, first row of each player) and `group`
#'   (integer player number per row).
#' @family features stage
#' @keywords internal
#' @examples
#' \dontrun{
#' player_runs(c("a", "a", "b"))
#' }
player_runs <- function(id) {
  n <- length(id)
  same <- (id[-1L] == id[-n]) %in% TRUE | (is.na(id[-1L]) & is.na(id[-n]))
  starts <- c(TRUE, !same)
  list(starts = starts, group = cumsum(starts))
}

#' A running total that restarts at each player's first row
#'
#' @param v Numeric values, ordered by player.
#' @param runs Result of [player_runs()] for the same rows.
#' @return Numeric vector, the cumulative sum within each player.
#' @family features stage
#' @keywords internal
#' @examples
#' \dontrun{
#' run_cumsum(c(1, 2, 5), player_runs(c("a", "a", "b")))
#' }
run_cumsum <- function(v, runs) {
  running <- cumsum(v)
  before <- running[runs$starts] - v[runs$starts]
  running - before[runs$group]
}

#' The play-level feature set
#'
#' The starter measures the play-level tier carries (F17): involvement volume
#' and the count/yardage breakdowns the box scores do not give (targets) or
#' miss entirely for many defenders (sacks, pass breakups, hurries,
#' interceptions). Each entry reads one CFBD play statistic, as a row count
#' (a `count` measure) or the sum of `statistic_value` (a `value` measure,
#' yards). The list grows deliberately; each entry becomes three
#' `model_table` columns (`season_play_<measure>`, `career_play_<measure>`,
#' `previous_play_<measure>`), declared in `inst/ontology/features.yml`.
#'
#' @return A named list; the name is the measure, each element carries
#'   `statistic` (the CFBD play statistic) and `kind` (`count` or `value`).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' play_level_features()$targets
#' }
play_level_features <- function() {
  list(
    plays = list(statistic = NULL, kind = "count"),
    rush_attempts = list(statistic = "Rush", kind = "count"),
    rush_yds = list(statistic = "Rush", kind = "value"),
    targets = list(statistic = "Target", kind = "count"),
    receptions = list(statistic = "Reception", kind = "count"),
    receiving_yds = list(statistic = "Reception", kind = "value"),
    sacks = list(statistic = "Sack", kind = "count"),
    pass_breakups = list(statistic = "Pass Breakup", kind = "count"),
    qb_hurries = list(statistic = "QB Hurry", kind = "count"),
    interceptions = list(statistic = "Interception", kind = "count")
  )
}

#' The first season with play-level stats
#'
#' Play stats are pulled per game (decision 0045) and only 2024 on are
#' backfilled so far; seasons before this carry `NA` play-level features —
#' not observed, not zero. Seasons inside coverage with no rows for a
#' measure are a real 0.
#'
#' @return A single integer season.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' play_level_first_season()
#' }
play_level_first_season <- function() 2024L

#' Add the play-level tier features to the model table
#'
#' The play-level tier's information set is the career through season *s*
#' (decision 0058), so each measure ([play_level_features()]) becomes three
#' columns: `season_play_<measure>` (this season's value, `NA` before
#' [play_level_first_season()]), `career_play_<measure>` (the cumulative sum
#' over the covered seasons through *s*) and `previous_play_<measure>` (the
#' prior covered season's value, `NA` on the first). `play_seasons` counts
#' the covered seasons through *s*. The tier trains on the 2024-2026 draft
#' classes (`training_classes` in `inst/ontology/features.yml`, decision
#' 0058): fully trained once the 2023 play stats arrive with issue #95 —
#' until then, the first fully trained class is 2025.
#'
#' The join is by `(playerId, season)` on the CFBD athlete id
#' (`identifier_value`). Ids CFBD recycles across individuals (decision 0022)
#' are a known limit at this grain, as they are for the season tier.
#' Linemen keep these columns too: decision 0058's rule that they carry only
#' roster, recruiting and team features is a fit-time filter, not a
#' table-shape one.
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param statistic_player_play Long athlete-play statistics
#'   (`statistic_player_play`; a lazy Arrow dataset is fine).
#'
#' @return `model_table` with the play-level columns appended.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' mt <- build_model_table(
#'   load_fixture("player_season_changes"),
#'   load_fixture("ps_pop"),
#'   load_fixture("roster_enrolled"),
#'   load_fixture("career"),
#'   load_fixture("team_season"),
#'   load_fixture("ps_recruit")
#' ) |>
#'   add_play_level_features(load_fixture("statistic_player_play"))
#' mt[mt$playerId == "3915511", c("season", "season_play_rush_yds")]
#' }
add_play_level_features <- function(model_table, statistic_player_play) {
  specs <- play_level_features()
  # One aggregate call over the lazy dataset: rows and value sums per
  # statistic, then the measures are derived on the small collected frame.
  agg <- statistic_player_play |>
    dplyr::group_by(.data$identifier_value, .data$season, .data$statistic) |>
    dplyr::summarise(
      n = dplyr::n(),
      value = sum(.data$statistic_value, na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::collect()
  wide <- agg |>
    tidyr::pivot_wider(
      names_from = "statistic",
      values_from = c("n", "value"),
      values_fill = 0
    ) |>
    dplyr::left_join(
      agg |>
        dplyr::group_by(.data$identifier_value, .data$season) |>
        dplyr::summarise(plays = sum(.data$n), .groups = "drop"),
      by = c("identifier_value", "season")
    )
  season <- wide |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      season = .data$season,
      plays = dplyr::coalesce(.data$plays, 0),
      !!!purrr::map(specs[names(specs) != "plays"], \(spec) {
        if (spec$kind == "count") {
          dplyr::coalesce(wide[[paste0("n_", spec$statistic)]], 0)
        } else {
          dplyr::coalesce(wide[[paste0("value_", spec$statistic)]], 0)
        }
      })
    ) |>
    dplyr::rename_with(\(x) paste0("season_play_", x), -c("playerId", "season"))
  first <- play_level_first_season()
  # The season frame is unique per (playerId, season); the join must not
  # fan the model grain out or collapse it.
  n_in <- nrow(model_table)
  out <- model_table |>
    dplyr::left_join(season, by = c("playerId", "season")) |>
    dplyr::mutate(dplyr::across(
      dplyr::starts_with("season_play_"),
      \(x) {
        dplyr::if_else(
          .data$season >= first,
          as.numeric(dplyr::coalesce(x, 0)),
          NA_real_
        )
      }
    )) |>
    # The career-so-far views are derived on the model grain, ordered by
    # season within the player: uncovered seasons contribute 0 and the
    # lagged view stays NA until the prior season is covered.
    dplyr::arrange(.data$playerId, .data$season) |>
    dplyr::mutate(
      play_seasons = run_cumsum(
        as.integer(.data$season >= first),
        player_runs(.data$playerId)
      )
    ) |>
    (\(d) {
      add_career_previous(
        d,
        grep("^season_play_", names(d), value = TRUE),
        \(x) paste0("career_play_", sub("^season_play_", "", x)),
        \(x) paste0("previous_play_", sub("^season_play_", "", x))
      )
    })()
  stopifnot(nrow(out) == n_in)
  out
}

#' Percentile of each player-season stat within position group and season
#'
#' Ranks every player-season's value of a chosen stat against the other
#' players of the same position group in the same season (the share of that
#' group-season's stat lines with a lower value, `percent_rank()`). Only
#' players with a stat line enter the reference, so a player who recorded
#' nothing is absent, not ranked at zero. A player's counting stats on two
#' teams in one season are summed first.
#'
#' @param stats Long season stats: `playerId`, `season`, `category`,
#'   `statistic`, `value`.
#' @param positions Roster positions: `playerId`, `season`, `position`.
#' @param specs The stats to rank: `group` (a [position_group()] label),
#'   `category`, `statistic` and a reader-facing `label`.
#' @return One row per player-season and spec with `playerId`, `season`,
#'   `group`, `label`, `value`, `percentile` and `n_reference` (stat lines in
#'   that group-season).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' stats <- tibble::tibble(
#'   playerId = c("1", "2", "3"),
#'   season = 2020L,
#'   category = "passing",
#'   statistic = "yds",
#'   value = c(100, 300, 200)
#' )
#' positions <- tibble::tibble(
#'   playerId = c("1", "2", "3"),
#'   season = 2020L,
#'   position = "QB"
#' )
#' specs <- tibble::tibble(
#'   group = "Quarterback",
#'   category = "passing",
#'   statistic = "yds",
#'   label = "Passing yards"
#' )
#' build_stat_percentiles(stats, positions, specs)
#' }
build_stat_percentiles <- function(stats, positions, specs) {
  check_columns(
    stats,
    c("playerId", "season", "category", "statistic", "value")
  )
  check_columns(positions, c("playerId", "season", "position"))
  check_columns(specs, c("group", "category", "statistic", "label"))
  pos <- positions |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE) |>
    dplyr::transmute(
      .data$playerId,
      .data$season,
      group = position_group(.data$position)
    )
  stats |>
    dplyr::inner_join(specs, by = c("category", "statistic")) |>
    dplyr::summarise(
      value = sum(.data$value, na.rm = TRUE),
      .by = c("playerId", "season", "category", "statistic", "group", "label")
    ) |>
    # The spec names the group, so a player the roster puts elsewhere that
    # season drops out of the reference.
    dplyr::inner_join(pos, by = c("playerId", "season", "group")) |>
    dplyr::mutate(
      percentile = dplyr::percent_rank(.data$value),
      n_reference = dplyr::n(),
      .by = c("group", "label", "season")
    ) |>
    dplyr::select(
      "playerId",
      "season",
      "group",
      "label",
      "value",
      "percentile",
      "n_reference"
    )
}
