# Shared builders for the career-endings cards (feature F25), on top of the
# competing-outcomes functions (R/competing_outcomes.R).

#' Label career endings for the cards
#'
#' Orders `group` as a factor in the position-group order (plus "Position
#' not recorded") and names whether the player has a matched recruiting
#' record.
#'
#' @param endings Output of [career_endings()].
#' @return `endings` with `group` a factor and a `recruited` column.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' labelled <- label_endings(endings)
#' labelled[c("player", "group", "ending", "recruited")]
#' levels(labelled$group)[1:3]
#' }
label_endings <- function(endings) {
  check_columns(endings, c("group", "high_school_graduation_year_imputed"))
  endings |>
    dplyr::mutate(
      group = factor(
        .data$group,
        c(position_group_levels(), "Position not recorded")
      ),
      recruited = dplyr::if_else(
        .data$high_school_graduation_year_imputed,
        "No matched recruiting record",
        "Matched recruiting record"
      )
    )
}

#' Colours of the career endings
#'
#' One colour per ending, shared by every career-endings figure: the two NFL
#' routes carry the colour, the endings without the NFL stay pale grey.
#'
#' @return A named character vector, ending label to hex colour.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' ending_palette()
#' }
ending_palette <- function() {
  c(
    "Drafted" = "#1B9E77",
    "Signed undrafted" = "#7570B3",
    "Eligibility ended, undrafted" = "#D1D5DB",
    "Left the data" = "#E5E7EB",
    "Still playing" = "#F3F4F6"
  )
}

#' Cumulative percent of each NFL route, and of either route
#'
#' [ending_incidence()] for drafted and signed undrafted, plus "either NFL
#' route" estimated as one ending so it carries its own interval.
#'
#' @param endings Output of [career_endings()].
#' @param by Grouping column, or `NULL` for everyone together.
#' @return A tibble, one row per `by` value, `time` and route: the
#'   [ending_incidence()] rows for `drafted`, `signed_undrafted_free_agent` and `nfl` (either
#'   route), with a reader-facing `route` factor.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' route <- route_incidence(endings, by = NULL)
#' route[c("time", "route", "estimate", "n_risk")]
#' }
route_incidence <- function(endings, by = "group") {
  check_columns(endings, c("ending", "time", by))
  route_lab <- c(
    drafted = "Drafted",
    signed_undrafted_free_agent = "Signed undrafted",
    nfl = "Either NFL route"
  )
  either <- endings |>
    dplyr::mutate(
      ending = dplyr::if_else(
        .data$ending == "signed_undrafted_free_agent",
        "drafted",
        .data$ending
      )
    ) |>
    ending_incidence(by = by) |>
    dplyr::filter(.data$state == "drafted") |>
    dplyr::mutate(state = "nfl")
  ending_incidence(endings, by = by) |>
    dplyr::filter(
      .data$state %in% c("drafted", "signed_undrafted_free_agent")
    ) |>
    dplyr::bind_rows(either) |>
    dplyr::mutate(route = factor(route_lab[.data$state], route_lab))
}

#' Position groups with too few players at risk to show
#'
#' @param ci [ending_incidence()] output by group.
#' @param horizon The eligible season the cards compare at.
#' @param min_risk Fewest players at risk for a group to be shown.
#' @return Character vector of group names.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' ci <- ending_incidence(endings, by = "group")
#' # The cards hide groups with fewer than 30 players at risk; every toy group is thin.
#' thin_position_groups(ci, horizon = 1L)
#' }
thin_position_groups <- function(ci, horizon, min_risk = 30) {
  check_columns(ci, c("time", "n_risk", "group"))
  stopifnot(is.numeric(horizon), is.numeric(min_risk))
  ci |>
    dplyr::filter(.data$time == horizon, .data$n_risk < min_risk) |>
    dplyr::distinct(.data$group) |>
    dplyr::pull(.data$group) |>
    as.character()
}

#' Colours of the study-population leaves
#'
#' [ending_palette()] with drafted as one drafted green
#' ([population_leaves()]) and, for the flow chart's round boxes, drafted
#' split into shades of the same green by round (round 1 darkest); plus the
#' three groups the flow chart sets aside in greys.
#'
#' @return A named character vector, leaf label to hex colour, in stack order.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' leaf_palette()
#' }
leaf_palette <- function() {
  rounds <- grDevices::colorRampPalette(c("#0A4A37", "#1B9E77", "#B8E6D6"))(7)
  names(rounds) <- paste("Drafted, round", 1:7)
  ends <- ending_palette()
  c(
    ends["Drafted"],
    rounds,
    ends[c(
      "Signed undrafted",
      "Eligibility ended, undrafted",
      "Left the data",
      "Still playing"
    )],
    "Position not recorded" = "#E5E7EB",
    "Ruled out" = "#4B5563",
    "Not yet draft-eligible" = "#9CA3AF"
  )
}

#' Every roster player on one leaf of the study-population flow chart
#'
#' The flow chart of the career-endings cards ends in leaves: never
#' draft-eligible, ruled out, position not recorded, and the study
#' population's endings. This puts each player on one, with drafted as a
#' single category (the round is kept for the flow chart's round boxes),
#' dated by the player's final season on a college roster. The
#' position group is the first eligible season's for eligible players (as in
#' [career_endings()]), the NFL entry season's for those ruled out, and the
#' final roster season's for the not yet eligible. A transfer CFBD split
#' across two ids is one player, keyed by his `person_identifier` (decision 0057).
#'
#' @inheritParams career_endings
#' @return One row per player in `outcomes`: `playerId` (the person's id),
#'   `final_season`,
#'   `group` (factor), `leaf` (factor, [leaf_palette()] order) and `round`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' population_leaves(load_fixture("outcomes"), roster_pos)
#' }
population_leaves <- function(outcomes, roster_pos) {
  # The final season is on the person's own id, so the roster position
  # there joins on it.
  outcomes <- with_person_id(outcomes)
  id <- outcomes$person_identifier
  final <- tibble::tibble(
    playerId = unique(id),
    final_season = unname(vapply(
      split(outcomes$season, factor(id, unique(id))),
      max,
      outcomes$season[NA_integer_][1]
    ))
  )
  endings <- career_endings(outcomes, roster_pos) |>
    dplyr::transmute(
      .data$playerId,
      .data$group,
      .data$round,
      leaf = dplyr::case_when(
        .data$group == "Position not recorded" ~ "Position not recorded",
        .data$ending == "drafted" ~ "Drafted",
        .data$ending == "censored" ~ "Still playing",
        .default = ending_labels()[.data$ending]
      )
    )
  ruled_out <- never_eligible_entrants(outcomes, roster_pos) |>
    dplyr::transmute(.data$playerId, .data$group, leaf = "Ruled out")
  pos <- dplyr::distinct(
    roster_pos,
    .data$playerId,
    .data$season,
    .keep_all = TRUE
  )
  never <- final |>
    dplyr::anti_join(endings, by = "playerId") |>
    dplyr::anti_join(ruled_out, by = "playerId") |>
    dplyr::left_join(pos, by = c("playerId", "final_season" = "season")) |>
    dplyr::transmute(
      .data$playerId,
      group = position_group(.data$position),
      leaf = "Not yet draft-eligible"
    )
  out <- dplyr::bind_rows(endings, ruled_out, never) |>
    dplyr::inner_join(final, by = "playerId") |>
    dplyr::mutate(
      group = factor(
        .data$group,
        c(position_group_levels(), "Position not recorded")
      ),
      leaf = factor(.data$leaf, names(leaf_palette()))
    ) |>
    dplyr::select("playerId", "final_season", "group", "leaf", "round")
  stopifnot(
    nrow(out) == nrow(final),
    !anyDuplicated(out$playerId),
    !anyNA(out$leaf)
  )
  out
}
