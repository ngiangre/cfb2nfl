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
      data = dplyr::filter(
        flow_end,
        !.data$state %in% c("drafted", "signed_undrafted_free_agent")
      ),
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
    # The two entry routes are what the rest of the page uses downstream,
    # so they get a heavier border than the other endings.
    ggplot2::geom_label(
      data = dplyr::filter(
        flow_end,
        .data$state %in% c("drafted", "signed_undrafted_free_agent")
      ),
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
      lineheight = 1,
      border.colour = "#111827",
      linewidth = 1.4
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
      title = "Analysis population",
      subtitle = paste(
        "Each box counts players at each stage;",
        "from all data to the analysis population"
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
#' @param seasons Final college seasons to break out; earlier seasons count
#'   only in the All bar.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_final_seasons(example_target("outcomes"), example_roster())
#' }
plot_final_seasons <- function(
  outcomes,
  roster_pos,
  caption = NULL,
  seasons = 2022:2026
) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  leaves <- population_leaves(outcomes, roster_pos)
  leaf_fill <- leaf_palette()
  leaf_fill <- leaf_fill[names(leaf_fill) %in% levels(droplevels(leaves$leaf))]
  # Horizontal bars: the All bar at the top carries every player in the study
  # window, so its leaf counts match the flow diagram's boxes; the season bars
  # below break the same leaves by the player's final college season.
  counts <- dplyr::bind_rows(
    dplyr::count(
      dplyr::filter(leaves, .data$final_season %in% seasons),
      .data$final_season,
      .data$leaf
    ),
    dplyr::count(leaves, .data$leaf) |>
      dplyr::mutate(final_season = NA_integer_)
  ) |>
    dplyr::mutate(
      share = .data$n / sum(.data$n),
      total = sum(.data$n),
      .by = "final_season"
    ) |>
    dplyr::mutate(
      when = dplyr::if_else(
        is.na(.data$final_season),
        "All",
        as.character(.data$final_season)
      )
    )
  counts <- counts |>
    dplyr::mutate(
      tooltip = sprintf(
        "%s, %s: %s players, %s of the %s in the bar",
        .data$when,
        tolower(.data$leaf),
        fmt(.data$n),
        pct(.data$share),
        fmt(.data$total)
      )
    )
  # Only the two palest leaves are outlined: an outline on every segment
  # would hide the thin draft-round slivers. group = leaf keeps the stack in
  # palette order (the tooltip would otherwise set the groups).
  bars <- ggplot2::ggplot(
    counts,
    ggplot2::aes(100 * .data$share, .data$when, fill = .data$leaf)
  ) +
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
    ggplot2::scale_y_discrete(
      limits = c(as.character(sort(seasons)), "All"),
      expand = ggplot2::expansion(add = 0.6)
    ) +
    ggplot2::scale_x_continuous(
      labels = \(x) paste0(x, "%"),
      expand = ggplot2::expansion(mult = c(0, 0.01))
    ) +
    ggplot2::guides(
      fill = ggplot2::guide_legend(
        ncol = 1,
        reverse = TRUE,
        override.aes = list(colour = "#9CA3AF")
      )
    )
  drafted_all <- sum(
    counts$share[
      is.na(counts$final_season) & grepl("^Drafted", counts$leaf)
    ]
  )
  # Players whose final college season precedes the shown range appear only in
  # the All bar.
  before <- dplyr::filter(leaves, !.data$final_season %in% seasons)
  caption_notes <- c(
    caption,
    if (nrow(before) > 0) {
      paste0(
        fmt(nrow(before)),
        " players whose final college season precedes ",
        min(seasons),
        " count only in the All bar."
      )
    }
  )
  bars +
    ggplot2::labs(
      title = "Every college roster player, by how the path ended",
      subtitle = paste0(
        "By final college season; ",
        pct(drafted_all),
        " of all roster players were drafted, darker green for an earlier round"
      ),
      x = "Share of players",
      y = "Final college season",
      fill = NULL,
      caption = paste(
        caption_notes[!is.na(caption_notes) & caption_notes != ""],
        collapse = " "
      )
    ) +
    theme_cfb2nfl() +
    ggplot2::theme(legend.position = "right")
}

#' Figure: when each outcome happens in a college career
#'
#' One row of panels per position group and one column per final college
#' season plus a pooled All column. Each player counts as playing in every
#' eligible season he reaches and takes his ending's row in the season it
#' happens; the counts are of the position group's players still eligible
#' that season, on a log scale to follow them as careers lengthen (F22).
#'
#' @param endings Labelled career endings ([population_endings()]).
#' @param caption The figure caption.
#' @param seasons Final college seasons to break out; earlier seasons count
#'   only in the All column.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' pop <- population_endings(example_target("outcomes"), example_roster())
#' plot_ending_seasons(pop$endings)
#' }
plot_ending_seasons <- function(endings, caption = NULL, seasons = 2022:2026) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  state_lab <- c(ending_labels(), playing = "Still playing")
  state_fill <- ending_palette()
  d <- dplyr::filter(endings, .data$group != "Position not recorded") |>
    dplyr::mutate(
      # Drop the unused level: complete() expands every factor level, and an
      # empty group would plot an all-zero line with its own tooltips.
      group = droplevels(.data$group),
      # Players whose final season is outside the shown range pool into All.
      when = dplyr::if_else(
        .data$final_season %in% seasons,
        as.character(.data$final_season),
        NA_character_
      )
    )
  # A requested season no ending falls in (the window's last season precedes
  # the next draft) renders as an empty column, so drop it.
  seasons <- sort(intersect(seasons, unique(d$final_season)))
  # Person-period rows: one per player per eligible season at risk.
  pp <- d |>
    dplyr::filter(.data$time > 0) |>
    dplyr::mutate(season_index = purrr::map(.data$time, seq_len)) |>
    tidyr::unnest("season_index") |>
    dplyr::mutate(
      end_time = .data$time,
      time = .data$season_index,
      state = dplyr::if_else(
        .data$time == .data$end_time & .data$ending != "censored",
        .data$ending,
        "playing"
      ),
      outcome = factor(state_lab[.data$state], names(state_fill))
    )
  counts <- dplyr::bind_rows(
    dplyr::count(
      dplyr::filter(pp, !is.na(.data$when)),
      .data$group,
      .data$outcome,
      .data$state,
      .data$when,
      .data$time
    ),
    dplyr::count(pp, .data$group, .data$outcome, .data$state, .data$time) |>
      dplyr::mutate(when = "All")
  ) |>
    tidyr::complete(
      .data$group,
      # nesting(), not a bare cross: state is 1:1 with outcome, and crossing
      # them would plant four bogus zero rows in every panel's line.
      tidyr::nesting(outcome, state),
      .data$when,
      time = 1:max(pp$time),
      fill = list(n = 0L)
    ) |>
    dplyr::filter(sum(.data$n) > 0, .by = "state") |>
    dplyr::mutate(risk = sum(.data$n), .by = c("when", "group", "time")) |>
    dplyr::mutate(
      # A position x season cell nobody reaches has no risk set: NA, so the
      # line ends there instead of pretending counts of zero. Zero counts are
      # NA too: log scales cannot place them.
      count = dplyr::if_else(.data$n > 0, .data$n, NA_real_),
      share = dplyr::if_else(.data$risk > 0, .data$n / .data$risk, NA_real_),
      total = .data$risk,
      tooltip = dplyr::if_else(
        .data$n > 0,
        sprintf(
          "%s, %s, eligible season %d: %s %s players, %s of the %s %s players that season",
          .data$when,
          tolower(.data$outcome),
          .data$time,
          fmt(.data$n),
          tolower(.data$group),
          pct(.data$share),
          fmt(.data$total),
          tolower(.data$group)
        ),
        NA_character_
      )
    ) |>
    dplyr::mutate(
      outcome = droplevels(.data$outcome),
      when = factor(.data$when, c("All", as.character(sort(seasons))))
    )
  before <- sum(!d$final_season %in% seasons)
  caption_notes <- c(
    trimws(caption),
    if (before > 0) {
      paste0(
        fmt(before),
        " players last on a college roster before ",
        min(seasons),
        " - only in 'All'"
      )
    }
  )
  # The palette is built for stacked fills; as lines the palest greys vanish
  # on white, so darken them, keeping the grey ordering by outcome.
  state_line <- state_fill
  state_line["Eligibility ended, undrafted"] <- "#9CA3AF"
  state_line["Left the data"] <- "#D1D5DB"
  state_line["Still playing"] <- "#4B5563"
  ggplot2::ggplot(
    counts,
    ggplot2::aes(.data$time, .data$count, colour = .data$outcome)
  ) +
    ggiraph::geom_line_interactive(
      ggplot2::aes(data_id = .data$outcome),
      linewidth = 0.9
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(tooltip = .data$tooltip, data_id = .data$outcome),
      size = 1.8
    ) +
    ggplot2::facet_grid(
      rows = ggplot2::vars(.data$group),
      cols = ggplot2::vars(.data$when),
      scales = "free_y",
      labeller = ggplot2::labeller(group = ggplot2::label_wrap_gen(12))
    ) +
    ggplot2::scale_colour_manual(
      values = state_line,
      breaks = names(state_line),
      drop = TRUE,
      guide = ggplot2::guide_legend(title = NULL, ncol = 1)
    ) +
    ggplot2::scale_x_continuous(
      breaks = seq(
        min(counts$time, na.rm = TRUE),
        max(counts$time, na.rm = TRUE)
      )
    ) +
    ggplot2::scale_y_log10(
      labels = scales::label_comma(),
      breaks = 10^seq(0, ceiling(log10(max(counts$n))))
    ) +
    ggplot2::labs(
      title = "When each outcome happens over college careers",
      subtitle = paste(
        "Players by eligible season, log scale; All pools the shown seasons"
      ),
      x = "Eligible season",
      y = "Players (log scale)",
      caption = paste(
        caption_notes[!is.na(caption_notes) & trimws(caption_notes) != ""],
        collapse = "\n"
      )
    ) +
    theme_cfb2nfl() +
    ggplot2::theme(
      legend.position = "right",
      # Rotated strip labels: horizontal ones overflow the narrow right edge.
      strip.text.y = ggplot2::element_text(
        angle = 270,
        size = ggplot2::rel(0.75)
      ),
      strip.text.y.right = ggplot2::element_text(
        angle = 270,
        size = ggplot2::rel(0.75)
      )
    )
}

# ---- the exit model's figures (stage 1, F17, decision 0076) ----------------

#' The end-of-season states, labelled for readers
#'
#' The [exit_states()] codes and the censoring code as the figure labels print
#' them.
#'
#' @return A named character vector, state code to label.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' exit_state_labels()
#' }
exit_state_labels <- function() {
  c(
    continuing = "Continuing",
    drafted = "Drafted",
    signed_undrafted_free_agent = "Signed undrafted",
    final_roster_season_without_national_football_league_entry = "Eligibility ended, undrafted",
    left_data = "Left the data",
    censored = "Not yet settled"
  )
}

#' The end-of-season states' colours
#'
#' One colour per state, fixed across the exit figures (decision 0076): the
#' drafted green and signed-undrafted purple of the endings palette, the
#' eligibility-ended state a mid grey, the left-the-data state a pale grey,
#' continuing paler still and censoring fading out.
#'
#' @return A named character vector, state label to hex colour.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' exit_state_palette()
#' }
exit_state_palette <- function() {
  c(
    "Continuing" = "#E5E7EB",
    "Drafted" = "#1B9E77",
    "Signed undrafted" = "#7570B3",
    "Eligibility ended, undrafted" = "#9CA3AF",
    "Left the data" = "#D1D5DB",
    "Not yet settled" = "#F3F4F6"
  )
}

#' Figure: how each draft class's eligible seasons end
#'
#' The stage-1 response as a 100%-stacked bar per draft class (decision 0076):
#' every state including the censored one, so the reader sees what the model
#' predicts and what it cannot score. The bars are shares of the class's
#' eligible player-seasons; the counts ride the tooltips.
#'
#' @param rows Rows carrying `draft_class` and the observed
#'   `status_end_of_season` (including `censored`).
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_breakdown(example_target("exit_model_predictions"))
#' }
plot_exit_breakdown <- function(rows, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  labels <- exit_state_labels()
  counts <- rows |>
    dplyr::count(.data$draft_class, .data$status_end_of_season) |>
    dplyr::group_by(.data$draft_class) |>
    dplyr::mutate(
      share = .data$n / sum(.data$n),
      state = factor(
        labels[.data$status_end_of_season],
        levels = unname(labels)
      ),
      class_label = factor(as.character(.data$draft_class)),
      tip = paste0(
        "Draft class ",
        .data$draft_class,
        ", ",
        .data$state,
        ": ",
        fmt(.data$n),
        " of ",
        fmt(sum(.data$n)),
        " eligible player-seasons (",
        sprintf("%.1f", 100 * .data$share),
        "%)"
      )
    ) |>
    dplyr::ungroup()
  ggplot2::ggplot(
    counts,
    ggplot2::aes(.data$class_label, .data$share, fill = .data$state)
  ) +
    ggiraph::geom_col_interactive(
      ggplot2::aes(tooltip = .data$tip),
      width = 0.8,
      # First level at the bottom: the states read up from staying put.
      position = ggplot2::position_fill(reverse = TRUE)
    ) +
    ggplot2::scale_fill_manual(values = exit_state_palette(), name = NULL) +
    ggplot2::scale_y_continuous(
      labels = scales::label_percent(accuracy = 1),
      expand = ggplot2::expansion(mult = c(0, 0.02))
    ) +
    ggplot2::labs(
      title = "How each draft class's eligible seasons ended",
      subtitle = paste(
        "One bar per draft class; the last band is not yet settled",
        "and is never scored"
      ),
      x = "Draft class",
      y = "Share of eligible player-seasons",
      caption = caption
    ) +
    theme_card()
}

#' Figure: the exits the model expects against the ones that happened
#'
#' Per event and draft class, the predicted exits (the probabilities summed,
#' open dot) against the real count (dark dot), with an arrow from the guess to
#' what happened annotated over or under by the gap (decision 0076). The five
#' states are the model's own units; the entry event is the ranking's
#' shortlist. Facets share no scale because the states are not the same size.
#'
#' @param scores The `exit_model_scores` rows.
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_predicted_observed(example_target("exit_model_scores"))
#' }
plot_exit_predicted_observed <- function(scores, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  labels <- exit_state_labels()
  labels[["national_football_league_entry"]] <- "NFL entry"
  entry <- scores |>
    dplyr::filter(
      .data$scope == "pooled",
      .data$variant == "full",
      .data$event != "joint"
    ) |>
    dplyr::mutate(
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
      ),
      event_label = factor(
        labels[.data$event],
        levels = unname(labels[c(
          "drafted",
          "signed_undrafted_free_agent",
          "national_football_league_entry",
          "final_roster_season_without_national_football_league_entry",
          "continuing",
          "left_data"
        )])
      )
    )
  notes <- entry |>
    dplyr::mutate(
      gap = .data$predicted_exits - .data$real_exits,
      note = sprintf(
        "%s by %.0f",
        dplyr::if_else(.data$gap > 0, "over", "under"),
        abs(.data$gap)
      ),
      span = max(c(.data$predicted_exits, .data$real_exits), na.rm = TRUE) -
        min(c(.data$predicted_exits, .data$real_exits), na.rm = TRUE),
      end = .data$real_exits -
        sign(.data$real_exits - .data$predicted_exits) * 0.08 * .data$span
    )
  ggplot2::ggplot(
    entry,
    ggplot2::aes(.data$class_label, .data$real_exits)
  ) +
    ggplot2::geom_segment(
      data = notes,
      ggplot2::aes(
        xend = .data$class_label,
        y = .data$predicted_exits,
        yend = .data$end
      ),
      arrow = grid::arrow(length = grid::unit(0.18, "cm"), type = "closed"),
      colour = "grey70",
      linewidth = 0.9
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        tooltip = paste0(
          .data$event_label,
          ", ",
          .data$class_label,
          ": ",
          fmt(.data$real_exits),
          " observed of ",
          fmt(.data$n_test),
          " eligible seasons"
        )
      ),
      size = 3.6,
      colour = "grey20"
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        y = .data$predicted_exits,
        tooltip = paste0(
          .data$event_label,
          ", ",
          .data$class_label,
          ": predicted, the probabilities add up to ",
          fmt(.data$predicted_exits)
        )
      ),
      size = 3.2,
      shape = 21,
      fill = "white",
      colour = "grey35",
      stroke = 1.3
    ) +
    ggplot2::geom_text(
      data = dplyr::filter(notes, .data$class_label != "All"),
      ggplot2::aes(
        .data$class_label,
        (.data$real_exits + .data$predicted_exits) / 2,
        label = .data$note
      ),
      angle = 90,
      hjust = 0,
      nudge_x = 0.32,
      size = 2.8,
      colour = "grey35"
    ) +
    ggplot2::facet_wrap(~ .data$event_label, scales = "free_y") +
    ggplot2::scale_y_continuous(labels = scales::label_comma()) +
    ggplot2::labs(
      title = "The exits the model expects against the ones that happened",
      subtitle = paste(
        "Open is the predicted count, dark what happened;",
        "arrows run from the guess to the outcome"
      ),
      x = "Draft class",
      y = "Eligible player-seasons",
      caption = caption
    ) +
    theme_card() +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 45, hjust = 1)
    )
}

#' Figure: how well the exit model's probabilities are calibrated
#'
#' Two views of the same question (decision 0076): the intercept and slope of
#' each state's logistic recalibration (per class, open, and across classes,
#' dark), and one joint reliability panel pooling every row-state probability
#' bin. A state above the intercept line happened more often than predicted; a
#' slope below 1 means the probabilities are more spread out than the outcomes.
#'
#' @param scores The `exit_model_scores` rows.
#' @param predictions The `exit_model_predictions` rows (for the joint panel).
#' @param caption The figure caption.
#'
#' @return A patchwork of three ggplots.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_calibration(
#'   example_target("exit_model_scores"),
#'   example_target("exit_model_predictions")
#' )
#' }
plot_exit_calibration <- function(scores, predictions, caption = NULL) {
  rlang::check_installed(c("ggplot2", "patchwork"))
  labels <- exit_state_labels()
  entry <- scores |>
    dplyr::filter(
      .data$scope == "pooled",
      .data$variant == "full",
      .data$event %in% exit_states()
    ) |>
    dplyr::mutate(
      event_label = factor(labels[.data$event], levels = unname(labels)),
      all = is.na(.data$draft_class),
      class_label = dplyr::if_else(
        .data$all,
        "All",
        as.character(.data$draft_class)
      ),
      across = factor(
        dplyr::if_else(.data$all, "All classes", "One class"),
        levels = c("One class", "All classes")
      )
    ) |>
    dplyr::arrange(.data$across)
  theme_panels <- theme_card(base_size = 16) +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 35, hjust = 1),
      legend.position = "top"
    )
  dot <- function(value, lab) {
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        y = .data[[value]],
        tooltip = paste0(
          .data$event_label,
          ", ",
          .data$class_label,
          ": ",
          lab,
          " ",
          sprintf("%.2f", .data[[value]])
        )
      ),
      size = 3.2
    )
  }
  p_intercept <- ggplot2::ggplot(
    entry,
    ggplot2::aes(.data$event_label, colour = .data$across, alpha = .data$across)
  ) +
    ggplot2::geom_hline(
      yintercept = 0,
      colour = "grey60",
      linetype = "dashed"
    ) +
    dot("calibration_intercept", "intercept") +
    ggplot2::scale_colour_manual(
      values = c(
        `One class` = "grey65",
        `All classes` = "grey20"
      )
    ) +
    ggplot2::scale_alpha_manual(
      values = c(`One class` = 0.8, `All classes` = 1)
    ) +
    ggplot2::labs(
      title = "As often as predicted?",
      subtitle = "Intercept; above 0 means more often than predicted",
      colour = NULL,
      alpha = NULL,
      x = NULL,
      y = "Calibration intercept"
    ) +
    theme_panels
  p_slope <- ggplot2::ggplot(
    entry,
    ggplot2::aes(.data$event_label, colour = .data$across, alpha = .data$across)
  ) +
    ggplot2::geom_hline(
      yintercept = 1,
      colour = "grey60",
      linetype = "dashed"
    ) +
    dot("calibration_slope", "slope") +
    ggplot2::scale_colour_manual(
      values = c(
        `One class` = "grey65",
        `All classes` = "grey20"
      )
    ) +
    ggplot2::scale_alpha_manual(
      values = c(`One class` = 0.8, `All classes` = 1)
    ) +
    ggplot2::labs(
      title = "As spread out as the outcomes?",
      subtitle = "Slope; below 1 means too confident",
      colour = NULL,
      alpha = NULL,
      x = NULL,
      y = "Calibration slope"
    ) +
    theme_panels
  # One joint reliability panel: every state's probability against whether it
  # happened, binned in ten equal-count bins.
  states <- paste0("probability_", exit_states())
  long <- predictions |>
    dplyr::select(
      dplyr::all_of(c("status_end_of_season", states))
    ) |>
    tidyr::pivot_longer(
      dplyr::all_of(states),
      names_to = "state",
      names_prefix = "probability_",
      values_to = "probability"
    ) |>
    dplyr::mutate(
      happened = as.numeric(.data$status_end_of_season == .data$state)
    )
  binned <- long |>
    dplyr::mutate(bin = dplyr::ntile(.data$probability, 10L)) |>
    dplyr::group_by(.data$bin) |>
    dplyr::summarise(
      predicted = mean(.data$probability),
      observed = mean(.data$happened),
      n = dplyr::n(),
      .groups = "drop"
    )
  p_reliability <- ggplot2::ggplot(
    binned,
    ggplot2::aes(.data$predicted, .data$observed)
  ) +
    ggplot2::geom_abline(
      slope = 1,
      intercept = 0,
      colour = "grey60",
      linetype = "dashed"
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        size = .data$n,
        tooltip = paste0(
          "Binned predictions near ",
          sprintf("%.1f", 100 * .data$predicted),
          "%: ",
          sprintf("%.1f", 100 * .data$observed),
          "% happened (",
          fmt(.data$n),
          " row-states)"
        )
      ),
      colour = "grey20"
    ) +
    ggplot2::scale_size_area(max_size = 5, guide = "none") +
    ggplot2::scale_x_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::scale_y_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::coord_cartesian(xlim = c(0, 1), ylim = c(0, 1)) +
    ggplot2::labs(
      title = "Every state's probability, binned",
      subtitle = "Each dot is a tenth of the row-states; the line is a perfect forecast",
      x = "Predicted probability",
      y = "Share that happened"
    ) +
    theme_card(base_size = 16)
  (p_intercept | p_slope) /
    p_reliability +
    patchwork::plot_annotation(
      title = "How well the exit model's probabilities are calibrated",
      caption = caption,
      theme = theme_card(base_size = 16)
    )
}

#' Figure: how well the exit model ranks the players who enter the NFL
#'
#' The entry ranking's top-N precision per draft class (dark) against the same
#' size guess (open), the gap drawn as an arrow (decision 0076). N is the
#' class's real entrant count, so the shortlist is the size a picker trusting
#' the model would have drafted.
#'
#' @param scores The `exit_model_scores` rows.
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_top_n(example_target("exit_model_scores"))
#' }
plot_exit_top_n <- function(scores, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  entry <- scores |>
    dplyr::filter(
      .data$scope == "pooled",
      .data$variant == "full",
      .data$event == "national_football_league_entry"
    ) |>
    dplyr::mutate(
      base_rate = .data$real_exits / .data$n_test,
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
  notes <- entry |>
    dplyr::mutate(
      gap = 100 * (.data$top_n_precision - .data$base_rate),
      note = sprintf(
        "%.0f pts %s",
        abs(.data$gap),
        dplyr::if_else(.data$gap > 0, "above", "below")
      ),
      span = max(c(.data$top_n_precision, .data$base_rate), na.rm = TRUE) -
        min(c(.data$top_n_precision, .data$base_rate), na.rm = TRUE),
      end = .data$top_n_precision -
        sign(.data$top_n_precision - .data$base_rate) * 0.08 * .data$span
    )
  ggplot2::ggplot(
    entry,
    ggplot2::aes(.data$class_label, .data$top_n_precision)
  ) +
    ggplot2::geom_segment(
      data = notes,
      ggplot2::aes(
        xend = .data$class_label,
        y = .data$base_rate,
        yend = .data$end
      ),
      arrow = grid::arrow(length = grid::unit(0.18, "cm"), type = "closed"),
      colour = "grey70",
      linewidth = 0.9
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        tooltip = paste0(
          .data$class_label,
          ": ",
          sprintf("%.1f", 100 * .data$top_n_precision),
          "% of the top ",
          fmt(.data$top_n),
          " ranked rows entered the NFL (a guess gives ",
          sprintf("%.1f", 100 * .data$base_rate),
          "%)"
        )
      ),
      size = 4,
      colour = "grey20"
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(
        y = .data$base_rate,
        tooltip = paste0(
          .data$class_label,
          ": observed, ",
          fmt(.data$real_exits),
          " of ",
          fmt(.data$n_test),
          " eligible seasons (",
          sprintf("%.1f", 100 * .data$base_rate),
          "%)"
        )
      ),
      size = 3.5,
      shape = 21,
      fill = "white",
      colour = "grey35",
      stroke = 1.4
    ) +
    ggplot2::geom_text(
      data = notes,
      ggplot2::aes(
        .data$class_label,
        (.data$top_n_precision + .data$base_rate) / 2,
        label = .data$note
      ),
      angle = 90,
      hjust = 0,
      nudge_x = 0.32,
      size = 2.8,
      colour = "grey35"
    ) +
    ggplot2::scale_y_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::labs(
      title = "How well the model ranks the players who enter the NFL",
      subtitle = paste(
        "Top-N precision of the entry ranking (dark) against a",
        "same-size guess (open)"
      ),
      x = "Draft class",
      y = "Top-N precision",
      caption = caption
    ) +
    theme_card() +
    ggplot2::theme(
      axis.text.x = ggplot2::element_text(angle = 45, hjust = 1)
    )
}
