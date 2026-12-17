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

#' The card's career endings, study population and ruled-out entrants
#'
#' The preparation the population figures share (F22, F17): [career_endings()]
#' labelled, the study population (endings with a recorded position), and the
#' entrants ruled out before they could be draft-eligible.
#'
#' @param outcomes The `outcomes` table.
#' @param roster_pos One position (and team) per player-season, as the cards
#'   build it from the roster.
#'
#' @return A list with `endings`, `study_pop` and `never`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' population_endings(example_target("outcomes"), example_roster())
#' }
population_endings <- function(outcomes, roster_pos) {
  endings <- career_endings(outcomes, roster_pos) |>
    label_endings()
  list(
    endings = endings,
    study_pop = dplyr::filter(endings, .data$group != "Position not recorded"),
    never = never_eligible_entrants(outcomes, roster_pos)
  )
}

#' Figure: the study population flow
#'
#' From every player on a college roster down to the study population, with
#' side boxes for the players never draft-eligible, ruled out, or with no
#' recorded position, and the study population split into its career endings,
#' drafted split again by round (F22).
#'
#' @param endings Labelled career endings ([population_endings()]).
#' @param never Ruled-out entrants ([never_eligible_entrants()]).
#' @param n_roster Distinct roster players in `outcomes`.
#' @param caption The figure caption.
#'
#' @return A ggplot.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' pop <- population_endings(example_target("outcomes"), example_roster())
#' plot_population_flow(pop$endings, pop$never, n_roster = 4)
#' }
plot_population_flow <- function(endings, never, n_roster, caption = NULL) {
  rlang::check_installed("ggplot2")
  study_pop <- dplyr::filter(endings, .data$group != "Position not recorded")
  state_fill <- ending_palette()
  state_lab <- c(ending_labels(), playing = "Still playing")
  n_players <- nrow(endings)
  n_no_pos <- sum(endings$group == "Position not recorded")
  n_awaiting <- sum(study_pop$time == 0)
  step <- 3
  trunk_x <- -1.9
  flow_main <- tibble::tibble(
    label = c(
      "Players on a college roster",
      "Draft-eligible",
      "Study population"
    ),
    n = c(n_roster, n_players, nrow(study_pop)),
    y = c(4.65, 3, 2) * step
  ) |>
    dplyr::mutate(
      share = .data$n / dplyr::lag(.data$n),
      box = dplyr::if_else(
        is.na(.data$share),
        sprintf("%s\n%s", .data$label, fmt(.data$n)),
        sprintf("%s\n%s (%s)", .data$label, fmt(.data$n), pct(.data$share))
      )
    )
  flow_side <- tibble::tibble(
    label = c(
      sprintf(
        "Never draft-eligible\n%s (%s)",
        fmt(n_roster - n_players - nrow(never)),
        pct((n_roster - n_players - nrow(never)) / n_roster)
      ),
      sprintf(
        "Ruled out: reached the NFL\nbefore he could be eligible\n%s (%s)",
        fmt(nrow(never)),
        pct(nrow(never) / n_roster)
      ),
      sprintf(
        "Position not recorded\n%s (%s)",
        fmt(n_no_pos),
        pct(n_no_pos / n_players)
      )
    ),
    y = c(4.65 * step - 1.3, 4.65 * step - 3.4, 3 * step - 1.5)
  )
  flow_end <- study_pop |>
    dplyr::mutate(
      state = dplyr::if_else(
        .data$ending == "censored",
        "playing",
        .data$ending
      )
    ) |>
    dplyr::count(.data$state) |>
    dplyr::mutate(
      label = factor(state_lab[.data$state], names(state_fill)),
      share = .data$n / nrow(study_pop)
    ) |>
    dplyr::arrange(.data$label) |>
    dplyr::mutate(
      x = seq(-3.6, 3.6, length.out = dplyr::n()),
      box = sprintf(
        "%s\n%s (%s)",
        sub(", ", ",\n", .data$label),
        fmt(.data$n),
        pct(.data$share)
      ),
      text_colour = dplyr::if_else(
        .data$state %in% c("drafted", "signed_undrafted_free_agent"),
        "#FFFFFF",
        "#111827"
      )
    )
  h <- 0.5
  bar_y <- min(flow_main$y) - 1.1
  end_y <- bar_y - 1.25
  side_x <- 0.1
  # Drafted splits again by round, each box a share of the drafted players.
  round_fill <- leaf_palette()[paste("Drafted, round", 1:7)]
  round_bus_y <- end_y - 1.75
  round_y <- round_bus_y - 0.5
  drafted_x <- flow_end$x[flow_end$state == "drafted"]
  flow_round <- study_pop |>
    dplyr::filter(.data$ending == "drafted") |>
    dplyr::count(.data$round) |>
    dplyr::mutate(
      label = factor(paste("Drafted, round", .data$round), names(round_fill)),
      share = .data$n / sum(.data$n),
      x = seq(-4.15, 4.35, length.out = dplyr::n()),
      box = sprintf(
        "Round %d\n%s\n%s",
        .data$round,
        fmt(.data$n),
        pct(.data$share)
      ),
      text_colour = dplyr::if_else(.data$round <= 4, "#FFFFFF", "#111827")
    )
  stopifnot(
    sum(flow_round$n) == sum(study_pop$ending == "drafted"),
    !anyNA(flow_round$label)
  )
  ggplot2::ggplot() +
    ggplot2::geom_segment(
      data = tibble::tibble(
        y = head(flow_main$y, -1),
        yend = tail(flow_main$y, -1)
      ),
      ggplot2::aes(x = trunk_x, xend = trunk_x, y = y - h, yend = yend + h),
      arrow = grid::arrow(length = grid::unit(0.25, "cm"), type = "closed"),
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::geom_segment(
      data = flow_side,
      ggplot2::aes(x = trunk_x, xend = side_x - 0.05, y = y, yend = y),
      arrow = grid::arrow(length = grid::unit(0.25, "cm"), type = "closed"),
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::annotate(
      "segment",
      x = trunk_x,
      xend = trunk_x,
      y = min(flow_main$y) - h,
      yend = bar_y,
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::annotate(
      "segment",
      x = min(flow_end$x),
      xend = max(flow_end$x),
      y = bar_y,
      yend = bar_y,
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::geom_segment(
      data = flow_end,
      ggplot2::aes(x = x, xend = x, y = bar_y, yend = end_y + h),
      arrow = grid::arrow(length = grid::unit(0.25, "cm"), type = "closed"),
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::annotate(
      "segment",
      x = drafted_x,
      xend = drafted_x,
      y = end_y - 0.75,
      yend = round_bus_y,
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::annotate(
      "segment",
      x = min(flow_round$x),
      xend = max(flow_round$x),
      y = round_bus_y,
      yend = round_bus_y,
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::geom_segment(
      data = flow_round,
      ggplot2::aes(x = x, xend = x, y = round_bus_y, yend = round_y),
      arrow = grid::arrow(length = grid::unit(0.2, "cm"), type = "closed"),
      colour = "#4B5563",
      linewidth = 0.8
    ) +
    ggplot2::geom_label(
      data = flow_round,
      ggplot2::aes(
        x,
        round_y,
        label = box,
        fill = label,
        colour = text_colour
      ),
      vjust = 1,
      size = 4.6,
      # One border for all seven, so no rounds read as singled out.
      border.colour = "#4B5563",
      fontface = "bold",
      lineheight = 1
    ) +
    ggplot2::geom_label(
      data = flow_main,
      ggplot2::aes(trunk_x, y, label = box),
      size = 6,
      fontface = "bold",
      fill = "#FFFFFF",
      colour = "#111827",
      lineheight = 1
    ) +
    ggplot2::geom_label(
      data = flow_side,
      ggplot2::aes(side_x, y, label = label),
      hjust = 0,
      size = 5,
      fontface = "bold",
      fill = "#F3F4F6",
      colour = "#374151",
      lineheight = 1
    ) +
    ggplot2::geom_label(
      data = flow_end,
      ggplot2::aes(
        x,
        end_y + h,
        label = box,
        fill = label,
        colour = text_colour
      ),
      vjust = 1,
      size = 4.8,
      fontface = "bold",
      lineheight = 1
    ) +
    ggplot2::scale_fill_manual(
      values = c(state_fill, round_fill),
      guide = "none"
    ) +
    ggplot2::scale_colour_identity() +
    ggplot2::scale_x_continuous(limits = c(-4.6, 4.8)) +
    ggplot2::scale_y_continuous(
      limits = c(round_y - 1.6, max(flow_main$y) + 0.6)
    ) +
    ggplot2::labs(
      title = "From every roster player to the study population",
      subtitle = paste(
        "Each box is a count of players and its percent of the box above it;",
        "drafted splits by round"
      ),
      caption = caption
    ) +
    theme_card() +
    ggplot2::theme(
      axis.text = ggplot2::element_blank(),
      axis.title = ggplot2::element_blank(),
      panel.grid = ggplot2::element_blank()
    )
}

#' Figure: every roster player by final college season
#'
#' The stacked shares of every roster player's path, one bar per final college
#' season plus one pooled bar (F22). Seasons the data opens with, and seasons
#' whose roster jumped a quarter, are called out in the caption.
#'
#' @param outcomes The `outcomes` table.
#' @param roster_pos One position (and team) per player-season, for the
#'   season-by-season roster counts behind the caption's coverage note.
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_final_seasons(example_target("outcomes"), example_roster())
#' }
plot_final_seasons <- function(outcomes, roster_pos, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  leaves <- population_leaves(outcomes, roster_pos)
  leaf_fill <- leaf_palette()
  leaf_fill <- leaf_fill[names(leaf_fill) %in% levels(droplevels(leaves$leaf))]
  seasons <- sort(unique(leaves$final_season))
  all_x <- max(seasons) + 3
  # The data's first seasons hold players whose earlier seasons it never saw,
  # so few of them could reach an eligible season in it.
  early <- leaves |>
    dplyr::summarise(
      set_aside = mean(.data$leaf %in% c("Never draft-eligible", "Ruled out")),
      .by = "final_season"
    ) |>
    dplyr::arrange(.data$final_season) |>
    dplyr::filter(dplyr::cumall(.data$set_aside > 0.9)) |>
    dplyr::pull(.data$final_season)
  # Seasons in which the data adds a quarter or more players over the season
  # before: new programs and deeper rosters bring many one-season players.
  coverage_jumps <- roster_pos |>
    dplyr::count(.data$season) |>
    dplyr::arrange(.data$season) |>
    dplyr::filter(.data$n / dplyr::lag(.data$n) >= 1.25) |>
    dplyr::pull(.data$season)
  current <- max(seasons)
  # Share of each leaf in each final season, plus one bar for every season.
  leaf_shares <- function(d, by = NULL) {
    dplyr::bind_rows(
      dplyr::count(d, dplyr::across(dplyr::all_of(by)), final_season, leaf),
      dplyr::count(d, dplyr::across(dplyr::all_of(by)), leaf) |>
        dplyr::mutate(final_season = NA_integer_)
    ) |>
      dplyr::mutate(
        share = .data$n / sum(.data$n),
        total = sum(.data$n),
        .by = dplyr::all_of(c(by, "final_season"))
      ) |>
      dplyr::mutate(
        x = dplyr::coalesce(.data$final_season, all_x),
        when = dplyr::if_else(
          is.na(.data$final_season),
          "All seasons",
          paste("Final college season", .data$final_season)
        )
      )
  }
  # Only the two palest leaves are outlined: an outline on every segment
  # would hide the thin draft-round slivers. group = leaf keeps the stack in
  # palette order (the tooltip would otherwise set the groups).
  leaf_bars <- function(d) {
    ggplot2::ggplot(d, ggplot2::aes(x, 100 * .data$share, fill = .data$leaf)) +
      ggiraph::geom_col_interactive(
        ggplot2::aes(
          tooltip = .data$tooltip,
          data_id = .data$leaf,
          group = .data$leaf,
          colour = .data$leaf %in% c("Still playing", "Position not recorded")
        ),
        width = 0.85,
        linewidth = 0.3,
        position = ggplot2::position_stack(reverse = TRUE)
      ) +
      ggplot2::scale_colour_manual(
        values = c(`TRUE` = "#9CA3AF", `FALSE` = NA),
        guide = "none"
      ) +
      ggplot2::scale_fill_manual(
        values = leaf_fill,
        breaks = names(leaf_fill),
        drop = TRUE
      ) +
      ggplot2::scale_x_continuous(
        breaks = c(seq(min(seasons), max(seasons), by = 4), all_x),
        labels = c(seq(min(seasons), max(seasons), by = 4), "All"),
        expand = ggplot2::expansion(add = 0.6)
      ) +
      ggplot2::scale_y_continuous(
        labels = \(y) paste0(y, "%"),
        expand = ggplot2::expansion(mult = c(0, 0.01))
      ) +
      ggplot2::guides(
        fill = ggplot2::guide_legend(
          ncol = 1,
          reverse = TRUE,
          override.aes = list(colour = "#9CA3AF")
        )
      )
  }
  overall <- leaf_shares(leaves) |>
    dplyr::mutate(
      tooltip = sprintf(
        "%s, %s: %s players, %s of the %s",
        .data$when,
        tolower(.data$leaf),
        fmt(.data$n),
        pct(.data$share),
        fmt(.data$total)
      )
    )
  drafted_all <- sum(overall$share[
    is.na(overall$final_season) & grepl("^Drafted", overall$leaf)
  ])
  leaf_bars(overall) +
    ggplot2::labs(
      title = "Every college roster player, by how the path ended",
      subtitle = paste0(
        "By final college season; ",
        pct(drafted_all),
        " of all roster players were drafted, darker green for an earlier round"
      ),
      x = "Final college season",
      y = "Share of players",
      fill = NULL,
      caption = paste(
        c(
          caption,
          paste0(
            "Final season ",
            paste(early, collapse = " or "),
            ": too few seasons in the data to become eligible;"
          ),
          paste0(
            current,
            ", under way: never draft-eligible here is mostly not eligible yet;"
          ),
          paste0(
            and_join(coverage_jumps),
            ": a quarter or more players in the data than the season before."
          )
        ),
        collapse = " "
      )
    ) +
    theme_cfb2nfl() +
    ggplot2::theme(legend.position = "right")
}

#' Figure: when careers end, ending by ending
#'
#' Players of each position group by the eligible season their career ended
#' in, one panel per ending, still playing counted at its last season observed
#' (F22).
#'
#' @param endings Labelled career endings ([population_endings()]).
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' pop <- population_endings(example_target("outcomes"), example_roster())
#' plot_ending_seasons(pop$endings)
#' }
plot_ending_seasons <- function(endings, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  study_pop <- dplyr::filter(endings, .data$group != "Position not recorded")
  state_fill <- ending_palette()
  state_lab <- c(ending_labels(), playing = "Still playing")
  season_counts <- study_pop |>
    dplyr::mutate(
      group = droplevels(.data$group),
      state = dplyr::if_else(
        .data$ending == "censored",
        "playing",
        .data$ending
      )
    ) |>
    dplyr::count(.data$group, .data$state, .data$time) |>
    tidyr::complete(
      .data$group,
      .data$state,
      time = 0:max(endings$time),
      fill = list(n = 0L)
    ) |>
    dplyr::filter(.data$state == "playing" | .data$time > 0) |>
    dplyr::mutate(
      label = factor(state_lab[.data$state], names(state_fill)),
      share = .data$n / sum(.data$n),
      .by = "group"
    ) |>
    dplyr::filter(sum(.data$n) > 0, .by = "state")
  season_counts |>
    dplyr::mutate(
      tooltip = sprintf(
        "%s, eligible season %d: %s %s (%s of the group)",
        .data$group,
        .data$time,
        fmt(.data$n),
        dplyr::if_else(
          .data$state == "playing",
          dplyr::if_else(
            .data$time == 0,
            "still playing, awaiting their first draft",
            "still playing, counted through this season"
          ),
          tolower(.data$label)
        ),
        pct(.data$share)
      )
    ) |>
    ggplot2::ggplot(ggplot2::aes(.data$time, .data$n, colour = .data$group)) +
    ggiraph::geom_line_interactive(
      ggplot2::aes(data_id = .data$group),
      linewidth = 1.1
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(tooltip = .data$tooltip, data_id = .data$group),
      size = 2.2
    ) +
    ggplot2::facet_wrap(
      ~label,
      nrow = 1,
      scales = "free_y",
      labeller = ggplot2::label_wrap_gen(18)
    ) +
    scale_colour_position() +
    ggplot2::scale_x_continuous(breaks = 0:max(season_counts$time)) +
    ggplot2::scale_y_continuous(labels = scales::label_comma()) +
    ggplot2::labs(
      title = "When careers end, ending by ending",
      subtitle = paste(
        "Players by the eligible season their career ended in; still playing",
        "is counted at his last season observed"
      ),
      x = "Eligible season",
      y = "Players",
      colour = NULL,
      caption = caption
    ) +
    theme_cfb2nfl() +
    ggplot2::guides(colour = ggplot2::guide_legend(nrow = 2))
}

#' The forecast rungs, labelled for readers
#'
#' The [forecast_rungs()] keys as the labels the figures print.
#'
#' @return A named character vector, rung key to label.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' forecast_rung_labels()
#' }
forecast_rung_labels <- function() {
  c(
    drafted = "Drafted",
    national_football_league_entry = "NFL entry",
    signed_undrafted_free_agent = "Signed undrafted",
    draft_round_1 = "Round 1",
    draft_round_rounds_2_to_3 = "Rounds 2-3",
    draft_round_rounds_4_to_7 = "Rounds 4-7"
  )
}

#' Figure: the naive baseline's rank and honesty, side by side
#'
#' One rung's pooled scores as two panels: top-N precision against the guess
#' at the same N, and the entrants the probabilities add up to against the
#' real count (F17, decision 0074). The open dot is the guess or the expected
#' count; the dark dot is what happened.
#'
#' @param scores The `naive_baseline_scores` rows.
#' @param rung The rung key ([forecast_rungs()]).
#' @param title An overall patchwork title, `NULL` for none.
#' @param caption The figure caption.
#'
#' @return A patchwork of two ggplots.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_forecast_panels(
#'   example_target("naive_baseline_scores"),
#'   "national_football_league_entry"
#' )
#' }
plot_forecast_panels <- function(scores, rung, title = NULL, caption = NULL) {
  rlang::check_installed(c("ggplot2", "patchwork"))
  entry <- scores |>
    dplyr::filter(
      .data$scope == "pooled",
      .data$rung == .env$rung
    ) |>
    dplyr::mutate(
      base_rate = .data$n_events / .data$n_test,
      class_label = dplyr::if_else(
        is.na(.data$draft_class),
        "All",
        as.character(.data$draft_class)
      ),
      class_label = factor(
        .data$class_label,
        levels = c(
          sort(unique(.data$draft_class[!is.na(.data$draft_class)])),
          "All"
        )
      )
    )
  theme_panels <- theme_card(base_size = 16) +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 45, hjust = 1)
    )
  p_rank <- ggplot2::ggplot(
    entry,
    ggplot2::aes(.data$class_label, .data$top_n_precision)
  ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        tooltip = paste0(
          .data$class_label,
          ": ",
          sprintf("%.1f", 100 * .data$top_n_precision),
          "% of the top ",
          fmt(.data$top_n),
          " ranked rows were real entrants"
        )
      ),
      size = 4.5,
      colour = "grey25"
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        y = .data$base_rate,
        tooltip = paste0(
          .data$class_label,
          ": guessing, ",
          sprintf("%.1f", 100 * .data$base_rate),
          "% of ",
          fmt(.data$n_test),
          " eligible seasons"
        )
      ),
      size = 4,
      shape = 21,
      fill = "white",
      colour = "grey35",
      stroke = 1.5
    ) +
    ggplot2::scale_y_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::labs(
      title = "Ranks far above a guess",
      subtitle = "Top-N precision (dark) vs guessing (open)",
      x = NULL,
      y = "Top-N precision"
    ) +
    theme_panels
  p_count <- ggplot2::ggplot(
    entry,
    ggplot2::aes(.data$class_label, .data$real_entrants)
  ) +
    ggplot2::geom_segment(
      ggplot2::aes(
        xend = .data$class_label,
        y = .data$real_entrants,
        yend = .data$predicted_entrants
      ),
      colour = "grey70",
      linewidth = 1
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        tooltip = paste0(
          .data$class_label,
          ": ",
          fmt(.data$real_entrants),
          " real entrants among ",
          fmt(.data$n_test),
          " eligible seasons"
        )
      ),
      size = 4.5,
      colour = "grey25"
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        y = .data$predicted_entrants,
        tooltip = paste0(
          .data$class_label,
          ": the probabilities add up to ",
          fmt(.data$predicted_entrants),
          " expected entrants"
        )
      ),
      size = 4,
      shape = 21,
      fill = "white",
      colour = "grey35",
      stroke = 1.5
    ) +
    ggplot2::scale_y_continuous(labels = scales::label_comma()) +
    ggplot2::labs(
      title = "But expects too many",
      subtitle = "Expected entrants (open) vs real (dark)",
      x = NULL,
      y = "Entrants"
    ) +
    theme_panels
  (p_rank | p_count) +
    patchwork::plot_annotation(
      title = title,
      caption = caption,
      theme = theme_card(base_size = 16)
    )
}

#' Figure: the naive baseline's gap in each position group
#'
#' Per position group, across all classes: the drafted and NFL entry rungs'
#' top-N precision against the group's own guessing rate (F17, decision 0074).
#' A group whose dark dot sits close to its open dot is where a rung model has
#' to win.
#'
#' @param scores The `naive_baseline_scores` rows.
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_forecast_groups(example_target("naive_baseline_scores"))
#' }
plot_forecast_groups <- function(scores, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  by_group <- scores |>
    dplyr::filter(
      .data$scope == "position_group",
      is.na(.data$draft_class),
      .data$rung %in% c("drafted", "national_football_league_entry")
    ) |>
    dplyr::mutate(
      base_rate = .data$n_events / .data$n_test,
      rung_label = dplyr::recode(.data$rung, !!!forecast_rung_labels())
    )
  ggplot2::ggplot(
    by_group,
    ggplot2::aes(
      .data$top_n_precision,
      stats::reorder(.data$position_group, .data$top_n_precision)
    )
  ) +
    ggplot2::geom_segment(
      ggplot2::aes(xend = .data$base_rate, yend = .data$position_group),
      colour = "grey70",
      linewidth = 1
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        tooltip = paste0(
          .data$position_group,
          ", ",
          .data$rung_label,
          ": ",
          sprintf("%.1f", 100 * .data$top_n_precision),
          "% of the top ",
          fmt(.data$top_n),
          " ranked rows were real entrants"
        )
      ),
      size = 4.5,
      colour = "grey25"
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        x = .data$base_rate,
        tooltip = paste0(
          .data$position_group,
          ", ",
          .data$rung_label,
          ": guessing, ",
          sprintf("%.1f", 100 * .data$base_rate),
          "% of ",
          fmt(.data$n_test),
          " eligible seasons"
        )
      ),
      size = 3.5,
      shape = 21,
      fill = "white",
      colour = "grey35",
      stroke = 1.4
    ) +
    ggplot2::facet_wrap(~ .data$rung_label) +
    ggplot2::scale_x_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::labs(
      title = "The same gap in each position group",
      subtitle = "Across every draft class; open is the group's own guessing rate.",
      x = "Share of the top N that were real entrants",
      y = NULL,
      caption = caption
    ) +
    theme_card()
}
