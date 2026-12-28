# Shared builders for the movement cards (feature F25): the transfer events
# behind the transfer cards and the same-group share behind the position
# cards.

#' Transfer directions, in plot order
#'
#' A move to a stronger tier is up, to a weaker one down, within a tier
#' lateral (decision 0003).
#' @return A character vector of direction labels.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' transfer_direction_levels()
#' }
transfer_direction_levels <- function() {
  c("To a higher tier", "Same tier", "To a lower tier")
}

#' Conference tiers, weakest first
#'
#' The tier labels the transfer cards draw a move from and to, in
#' [conference_tier_levels()] order, weakest first.
#' @return A character vector of tier labels.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' transfer_tier_levels()
#' }
transfer_tier_levels <- function() {
  c("FCS and below", "Group of Five", "Power")
}

#' The transfer events, with their direction and tiers
#'
#' One row per player-season at a school different from the player's previous
#' observed season (`ps_change`, `transferred`). The direction compares the
#' conference tiers of the two schools; the position group is the roster
#' position's group ([position_group()]).
#'
#' @param player_season_changes The `player_season_changes` table.
#' @return The transferred rows, with `direction`, `from_tier`, `to_tier` and
#'   `group` added.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' events <- transfer_events(load_fixture("player_season_changes"))
#' events[c(
#'   "playerId",
#'   "season",
#'   "previous_team",
#'   "team",
#'   "direction",
#'   "from_tier",
#'   "to_tier"
#' )]
#' }
transfer_events <- function(player_season_changes) {
  check_columns(
    player_season_changes,
    c("transferred", "transfer_direction", "previous_tier", "tier", "position")
  )
  tier_names <- c(`1` = "FCS and below", `2` = "Group of Five", `3` = "Power")
  direction_names <- c(
    up = "To a higher tier",
    lateral = "Same tier",
    down = "To a lower tier"
  )
  player_season_changes |>
    dplyr::filter(.data$transferred %in% TRUE) |>
    dplyr::mutate(
      direction = factor(
        unname(direction_names[.data$transfer_direction]),
        levels = transfer_direction_levels()
      ),
      from_tier = factor(
        unname(tier_names[as.character(.data$previous_tier)]),
        levels = transfer_tier_levels()
      ),
      to_tier = factor(
        unname(tier_names[as.character(.data$tier)]),
        levels = transfer_tier_levels()
      ),
      group = position_group(.data$position)
    )
}

#' Share of each season's players who were at a new school
#'
#' A transfer season counts as a share of the player-seasons in that season.
#' Seasons after `through` are left out, so a season still being played does
#' not bias the rate.
#'
#' @param player_season_changes The `player_season_changes` table.
#' @param through The last season to include (the last complete college
#'   season).
#' @return One row per season: `season`, `seasons`, `transfers` and `share`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' transfer_share_by_season(load_fixture("player_season_changes"), through = 2025L)
#' }
transfer_share_by_season <- function(player_season_changes, through) {
  check_columns(player_season_changes, c("season", "transferred"))
  stopifnot(is.numeric(through), length(through) == 1)
  player_season_changes |>
    dplyr::filter(.data$season <= through) |>
    dplyr::group_by(.data$season) |>
    dplyr::summarise(
      seasons = dplyr::n(),
      transfers = sum(.data$transferred %in% TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(share = .data$transfers / .data$seasons)
}

#' Each eligible season's move: stayed, or the direction of its transfer
#'
#' Labels the risk set ([eligible_risk_set()], joined to
#' [roster_transfers()]) by the move that began the season: `Stayed` when the
#' player was at the same school as the previous roster season, otherwise
#' [transfer_direction_levels()]. Seasons with no roster reading (`transferred`
#' is `NA`), and transfers whose tier is unknown, are left out.
#'
#' @param risk The risk set with `transferred` and `transfer_direction` from
#'   [roster_transfers()].
#' @return `risk` with the seasons that have a move, and a `move` factor with
#'   levels `Stayed` and [transfer_direction_levels()].
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(load_fixture("outcomes"))
#' moves <- transfer_moves(dplyr::left_join(
#'   risk,
#'   roster_transfers(load_fixture("roster_enrolled"), load_fixture("team_season")),
#'   by = c("playerId", "season")
#' ))
#' table(moves$move)
#' }
transfer_moves <- function(risk) {
  check_columns(risk, c("transferred", "transfer_direction"))
  direction <- c(
    up = "To a higher tier",
    lateral = "Same tier",
    down = "To a lower tier"
  )
  risk |>
    dplyr::filter(!is.na(.data$transferred)) |>
    dplyr::mutate(
      move = dplyr::if_else(
        .data$transferred %in% TRUE,
        unname(direction[.data$transfer_direction]),
        "Stayed"
      ),
      move = factor(
        .data$move,
        levels = c("Stayed", transfer_direction_levels())
      )
    ) |>
    dplyr::filter(!is.na(.data$move))
}

#' Attach each risk-set season's roster move, by person and season
#'
#' Joins [roster_transfers()] to the risk set on `person_identifier` and `season`, so a
#' split transfer (decision 0057) reads as the move on the second athlete id's
#' first season. A season with no roster reading keeps `NA`.
#'
#' @param risk The risk set ([eligible_risk_set()]) with `person_identifier` and
#'   `season`.
#' @param transfers [roster_transfers()] output, with `person_identifier`.
#' @return `risk`, one row per row of `risk`, with `transferred` and
#'   `transfer_direction` added.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(load_fixture("outcomes"))
#' transfers <- roster_transfers(
#'   load_fixture("roster_enrolled"),
#'   load_fixture("team_season"),
#'   person = dplyr::distinct(load_fixture("outcomes"), playerId, person_identifier)
#' )
#' join_transfers(risk, transfers)
#' }
join_transfers <- function(risk, transfers) {
  keys <- transfers |>
    dplyr::select(
      "person_identifier",
      "season",
      "transferred",
      "transfer_direction"
    )
  out <- dplyr::left_join(risk, keys, by = c("person_identifier", "season"))
  stopifnot(nrow(out) == nrow(risk))
  out
}

#' Drafted share of each move, with a 95% interval
#'
#' @param moves [transfer_moves()] output.
#' @param outcome The logical `outcomes` label to count: `outcome_drafted_next_draft`
#'   (drafted) or `outcome_national_football_league_entry_next_draft` (entered the NFL).
#' @return One row per `move`: `seasons`, `drafted` (the count of `outcome`),
#'   `share` and its Wilson interval `lo`/`hi`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(load_fixture("outcomes"))
#' moves <- transfer_moves(dplyr::left_join(
#'   risk,
#'   roster_transfers(load_fixture("roster_enrolled"), load_fixture("team_season")),
#'   by = c("playerId", "season")
#' ))
#' transfer_draft_rates(moves)
#' transfer_draft_rates(moves, outcome = "outcome_national_football_league_entry_next_draft")
#' }
transfer_draft_rates <- function(
  moves,
  outcome = "outcome_drafted_next_draft"
) {
  stopifnot(is.character(outcome), length(outcome) == 1)
  check_columns(moves, c("move", outcome))
  rates <- moves |>
    dplyr::group_by(.data$move, .drop = FALSE) |>
    dplyr::summarise(
      seasons = dplyr::n(),
      drafted = sum(.data[[outcome]]),
      .groups = "drop"
    )
  # A move with no seasons keeps its row, with no share or interval.
  ci <- vapply(
    seq_len(nrow(rates)),
    \(i) {
      if (rates$seasons[i] == 0L) {
        return(c(lo = NA_real_, hi = NA_real_))
      }
      wilson(rates$drafted[i], rates$seasons[i])
    },
    numeric(2)
  )
  rates |>
    dplyr::mutate(
      share = dplyr::if_else(
        .data$seasons > 0L,
        .data$drafted / .data$seasons,
        NA_real_
      ),
      lo = ci["lo", ],
      hi = ci["hi", ]
    )
}

#' Drafted seasons against the stayed rate of the same position and season number
#'
#' A transfer season's expected drafted count is the stayed rate for its own
#' position group and eligible-season number, summed over the transfer
#' seasons. Observed over expected then compares moves with the position and
#' season-number mix held fixed (decision 0058: an adjusted association, not a
#' cause). A transfer season with no stayed season in its cell is counted in
#' `seasons` but not in `matched`, and is left out of `expected` and `ratio`.
#'
#' @param moves [transfer_moves()] output.
#' @return One row per transfer `move`: `seasons` (all), `matched`, `drafted`
#'   and `expected` (both over the matched seasons), and `ratio` (`drafted` over
#'   `expected`, `NA` when nothing matched).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(load_fixture("outcomes"))
#' moves <- transfer_moves(dplyr::left_join(
#'   risk,
#'   roster_transfers(load_fixture("roster_enrolled"), load_fixture("team_season")),
#'   by = c("playerId", "season")
#' ))
#' moves <- add_position_group(moves, load_fixture("roster_enrolled"))
#' transfer_expected_drafted(moves)
#' }
transfer_expected_drafted <- function(moves) {
  check_columns(
    moves,
    c("move", "group", "eligible_season_index", "outcome_drafted_next_draft")
  )
  stayed <- moves |>
    dplyr::filter(.data$move == "Stayed") |>
    dplyr::group_by(.data$group, .data$eligible_season_index) |>
    dplyr::summarise(
      p = mean(.data$outcome_drafted_next_draft),
      .groups = "drop"
    )
  transfers <- moves |>
    dplyr::filter(.data$move != "Stayed") |>
    dplyr::mutate(move = droplevels(.data$move)) |>
    dplyr::left_join(stayed, by = c("group", "eligible_season_index")) |>
    dplyr::mutate(matched = !is.na(.data$p), p = dplyr::coalesce(.data$p, 0))
  transfers |>
    dplyr::group_by(.data$move, .drop = FALSE) |>
    dplyr::summarise(
      seasons = dplyr::n(),
      matched = sum(.data$matched),
      drafted = sum(.data$outcome_drafted_next_draft & .data$matched),
      expected = sum(.data$p),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      ratio = dplyr::if_else(
        .data$expected > 0,
        .data$drafted / .data$expected,
        NA_real_
      )
    )
}
