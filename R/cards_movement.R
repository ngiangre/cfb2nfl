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
#' @param ps_change The `ps_change` table.
#' @return The transferred rows, with `direction`, `from_tier`, `to_tier` and
#'   `group` added.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' events <- transfer_events(example_target("ps_change"))
#' events[c(
#'   "playerId",
#'   "season",
#'   "prev_team",
#'   "team",
#'   "direction",
#'   "from_tier",
#'   "to_tier"
#' )]
#' }
transfer_events <- function(ps_change) {
  tier_names <- c(`1` = "FCS and below", `2` = "Group of Five", `3` = "Power")
  direction_names <- c(
    up = "To a higher tier",
    lateral = "Same tier",
    down = "To a lower tier"
  )
  ps_change |>
    dplyr::filter(.data$transferred %in% TRUE) |>
    dplyr::mutate(
      direction = factor(
        unname(direction_names[.data$transfer_direction]),
        levels = transfer_direction_levels()
      ),
      from_tier = factor(
        unname(tier_names[as.character(.data$prev_tier)]),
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
#' @param ps_change The `ps_change` table.
#' @param through The last season to include (the last complete college
#'   season).
#' @return One row per season: `season`, `seasons`, `transfers` and `share`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' transfer_share_by_season(example_target("ps_change"), through = 2025L)
#' }
transfer_share_by_season <- function(ps_change, through) {
  ps_change |>
    dplyr::filter(.data$season <= through) |>
    dplyr::group_by(.data$season) |>
    dplyr::summarise(
      seasons = dplyr::n(),
      transfers = sum(.data$transferred %in% TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(share = .data$transfers / .data$seasons)
}
