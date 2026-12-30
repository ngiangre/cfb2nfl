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
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' links <- coach_draftee_links(
#'   load_fixture("picks"),
#'   load_fixture("roster"),
#'   coaches,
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
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' links <- coach_draftee_links(
#'   load_fixture("picks"),
#'   load_fixture("roster"),
#'   coaches,
#'   rule = "any"
#' )
#' # Coaches of the draftees in the fixtures, over their coaching seasons.
#' coach_tenure(
#'   coaches,
#'   producer_ids = unique(links$coach_id),
#'   from = 2014L,
#'   to = 2024L
#' )
#' }
coach_tenure <- function(coaches, producer_ids, from = 2013L, to = 2025L) {
  check_columns(coaches, c("coach_id", "season"))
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

#' Drafted and NFL-entry rates by head-coach route
#'
#' Per-season rates for the eligible seasons read by [coach_change_reading()],
#' one row per route (and optional extra grouping, such as the competition
#' tier) and outcome, each with its Wilson interval. A cell under
#' `min_at_risk` seasons is kept but flagged `thin`, so a figure can leave it
#' out and say so.
#'
#' @param risk The eligible seasons with a route ([eligible_risk_set()] of the
#'   [coach_change_reading()] output; rows with no route are dropped).
#' @param by Extra grouping columns, such as `"tier"`.
#' @param min_at_risk Smallest number of seasons a cell may rest on before it
#'   counts as thin.
#' @return A tibble: the `by` columns, `route`, `outcome` (`drafted` or
#'   `nfl entry`), `events`, `at_risk`, `share`, `lo`, `hi` and `thin`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' rd <- coach_change_reading(
#'   roster_transfers(load_fixture("roster_enrolled"), load_fixture("team_season")),
#'   coaches
#' )
#' risk <- dplyr::left_join(
#'   eligible_risk_set(load_fixture("outcomes")),
#'   dplyr::select(rd, "person_identifier", "season", "route"),
#'   by = c("person_identifier", "season")
#' )
#' coach_change_rates(risk, by = "tier", min_at_risk = 1L)
#' }
coach_change_rates <- function(risk, by = character(), min_at_risk = 30L) {
  check_columns(
    risk,
    c(
      "route",
      "outcome_drafted_next_draft",
      "outcome_national_football_league_entry_next_draft",
      by
    )
  )
  risk <- dplyr::filter(risk, !is.na(.data$route))
  out <- risk |>
    dplyr::group_by(dplyr::across(dplyr::all_of(c(by, "route")))) |>
    dplyr::summarise(
      at_risk = dplyr::n(),
      drafted = sum(.data$outcome_drafted_next_draft),
      `nfl entry` = sum(
        .data$outcome_national_football_league_entry_next_draft
      ),
      .groups = "drop"
    ) |>
    tidyr::pivot_longer(
      c("drafted", "nfl entry"),
      names_to = "outcome",
      values_to = "events"
    )
  ci <- vapply(
    seq_len(nrow(out)),
    \(i) wilson(out$events[i], out$at_risk[i]),
    numeric(2)
  )
  # vapply() over no cells returns a bare vector, not a 2-row matrix.
  ci <- matrix(ci, nrow = 2, dimnames = list(c("lo", "hi"), NULL))
  out |>
    dplyr::mutate(
      share = .data$events / .data$at_risk,
      lo = ci["lo", ],
      hi = ci["hi", ],
      thin = .data$at_risk < min_at_risk
    ) |>
    dplyr::select(
      dplyr::all_of(c(by, "route", "outcome")),
      "events",
      "at_risk",
      "share",
      "lo",
      "hi",
      "thin"
    )
}
