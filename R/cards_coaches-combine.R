# Shared builders for the head-coach and combine cards (feature F25, batch
# coaches-combine). Each card reads these instead of recomputing the same
# population, join or position grouping inline.

#' Draftees linked to the head coach of their college seasons
#'
#' One row per draftee-coach pair from [link_coaches_picks()], with the
#' draftee's position harmonized to the shared position groups. The `"last"`
#' rule keeps the coach of the draftee's final college season; `"any"` keeps
#' every coach of any season he played.
#'
#' @param picks,roster,coaches The `picks`, `roster` and `coaches` tables.
#' @param rule `"last"` (last school) or `"any"` (every season).
#' @param min_year First draft class kept.
#' @return A tibble, one row per draft pick and head coach credited under
#'   `rule` (key `year`, `overall`, `coach_id`; picks before `min_year`
#'   dropped): the [link_coaches_picks()] columns plus the pick's position
#'   `group`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' links <- coach_draftee_links(
#'   example_picks(),
#'   example_roster(),
#'   example_coaches(),
#'   rule = "any"
#' )
#' links[c("year", "name", "season", "coach_name", "group")]
#' }
coach_draftee_links <- function(
  picks,
  roster,
  coaches,
  rule = c("last", "any"),
  min_year = 2014L
) {
  rule <- rlang::arg_match(rule)
  link_coaches_picks(
    picks,
    roster,
    coaches,
    rule = rule,
    reused = reused_ids(roster)
  ) |>
    dplyr::filter(.data$year >= .env$min_year) |>
    dplyr::mutate(group = harmonize_position(.data$position, "picks"))
}

#' Head-coach tenure, and whether the coach produced a draftee
#'
#' Counts the seasons each head coach held the job in a window, with a
#' tenure bin, and flags the coaches whose draftees are in `producer_ids`.
#'
#' @param coaches The `coaches` table (`coach_id`, `season`).
#' @param producer_ids Coach ids with at least one draftee.
#' @param from,to The seasons the tenure counts (inclusive).
#' @return One row per coach active in the window: `coach_id`, `seasons`,
#'   `produced` and `tenure_bin` (an ordered factor).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' coaches <- example_coaches()
#' links <- coach_draftee_links(
#'   example_picks(),
#'   example_roster(),
#'   coaches,
#'   rule = "any"
#' )
#' # Saban and DeBoer each coached a draftee (Brooks, 2026).
#' coach_tenure(
#'   coaches,
#'   producer_ids = unique(links$coach_id),
#'   from = 2022L,
#'   to = 2025L
#' )
#' }
coach_tenure <- function(coaches, producer_ids, from = 2013L, to = 2025L) {
  coaches |>
    dplyr::filter(.data$season >= .env$from, .data$season <= .env$to) |>
    dplyr::distinct(.data$coach_id, .data$season) |>
    dplyr::count(.data$coach_id, name = "seasons") |>
    dplyr::mutate(
      produced = .data$coach_id %in% .env$producer_ids,
      tenure_bin = cut(
        .data$seasons,
        breaks = c(0, 1, 3, 6, 13),
        labels = c(
          "1 season",
          "2 to 3 seasons",
          "4 to 6 seasons",
          "7 or more seasons"
        )
      )
    )
}
