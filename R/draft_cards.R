# Shared builders for the draft-outcome cards (feature F25): the eligible
# seasons every card counts over, and the outcome ledger, the card that
# graduated to the Analysis page.

#' Eligible seasons with a known draft outcome
#'
#' The risk set of the draft-outcome cards: every draft-eligible roster
#' season whose next draft has happened (`outcome_observed_next_draft`), with missing
#' outcome flags read as "did not happen".
#'
#' @param outcomes The `outcomes` table.
#' @return `outcomes` filtered to its draft-eligible rows with an observed
#'   outcome (fewer rows, same columns): one row per eligible player-season
#'   (key `playerId`, `season`).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(example_target("outcomes"))
#' risk[c("playerId", "season", "draft_year", "status_end_of_season")]
#' }
eligible_risk_set <- function(outcomes) {
  outcomes |>
    dplyr::filter(.data$draft_eligible, .data$outcome_observed_next_draft) |>
    dplyr::mutate(
      dplyr::across(
        c(
          "outcome_drafted_next_draft",
          "outcome_signed_undrafted_free_agent_next_draft",
          "outcome_national_football_league_entry_next_draft"
        ),
        \(x) dplyr::coalesce(x, FALSE)
      )
    )
}

#' How often eligible seasons end drafted, undrafted, or in the NFL
#'
#' @param risk The risk set ([eligible_risk_set()]).
#' @return One row per outcome: `outcome`, `events`, `at_risk`, `share` and
#'   its Wilson interval `lo`/`hi`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(example_target("outcomes"))
#' outcome_ledger(risk)
#' }
outcome_ledger <- function(risk) {
  events <- c(
    sum(risk$outcome_drafted_next_draft),
    sum(risk$outcome_signed_undrafted_free_agent_next_draft),
    sum(risk$outcome_national_football_league_entry_next_draft)
  )
  n <- nrow(risk)
  ci <- vapply(events, \(x) wilson(x, n), numeric(2))
  tibble::tibble(
    outcome = c(
      "Drafted, any round",
      "Signed as an undrafted free agent",
      "NFL entry (drafted or undrafted)"
    ),
    events = as.integer(events),
    at_risk = n,
    share = events / n,
    lo = ci["lo", ],
    hi = ci["hi", ]
  )
}

#' Figure: the outcome ledger
#'
#' One bar per outcome with its 95% interval and its share labelled past the
#' whisker, drafted in green and undrafted in purple as on every card.
#'
#' @param ledger [outcome_ledger()] output.
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' risk <- eligible_risk_set(example_target("outcomes"))
#' plot_outcome_ledger(outcome_ledger(risk))
#' }
plot_outcome_ledger <- function(ledger) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  d <- ledger |>
    dplyr::mutate(
      outcome = stats::reorder(.data$outcome, .data$share),
      route = dplyr::case_when(
        .data$outcome == "Drafted, any round" ~ "drafted",
        .data$outcome == "Signed as an undrafted free agent" ~ "undrafted",
        TRUE ~ "entry"
      ),
      tip = sprintf(
        "%s: %s of %s eligible seasons (%.1f%%, 95%% CI %.1f%% to %.1f%%)",
        .data$outcome,
        fmt(.data$events),
        fmt(.data$at_risk),
        100 * .data$share,
        100 * .data$lo,
        100 * .data$hi
      )
    )
  top <- ceiling(100 * max(d$hi) + 2)
  ggplot2::ggplot(d, ggplot2::aes(100 * .data$share, .data$outcome)) +
    ggiraph::geom_col_interactive(
      ggplot2::aes(
        fill = .data$route,
        tooltip = .data$tip,
        data_id = .data$outcome
      ),
      width = 0.65
    ) +
    ggplot2::geom_linerange(
      ggplot2::aes(xmin = 100 * .data$lo, xmax = 100 * .data$hi),
      linewidth = 0.8
    ) +
    ggplot2::geom_text(
      ggplot2::aes(x = 100 * .data$hi + 0.4, label = pct(.data$share)),
      hjust = 0,
      size = 6
    ) +
    ggplot2::scale_fill_manual(
      values = c(drafted = "#1B9E77", undrafted = "#7570B3", entry = "grey65"),
      guide = "none"
    ) +
    # Whole-percent breaks, so every tick label is the value it marks.
    ggplot2::scale_x_continuous(
      breaks = seq(0, top, by = 2),
      labels = \(x) paste0(x, "%"),
      limits = c(0, top)
    )
}

#' The recurring named players
#'
#' The players the posts and cards use as running examples, keyed on CFBD
#' athlete id, never on name (recruiting ids collide, decision 0013).
#'
#' @return A named character vector, name to athlete id.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' running_cast()
#' }
running_cast <- function() {
  c(
    "Joe Burrow" = "3915511",
    "Cam Ward" = "4688380",
    "Jordan Travis" = "4360799",
    "Shane Buechele" = "4039034",
    "Kyle Allen" = "559681"
  )
}
