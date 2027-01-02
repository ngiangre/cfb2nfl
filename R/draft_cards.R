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
#' risk <- eligible_risk_set(load_fixture("outcomes"))
#' risk[c("playerId", "season", "draft_year", "status_end_of_season")]
#' }
eligible_risk_set <- function(outcomes) {
  check_columns(
    outcomes,
    c(
      "draft_eligible",
      "outcome_observed_next_draft",
      "outcome_drafted_next_draft",
      "outcome_signed_undrafted_free_agent_next_draft",
      "outcome_national_football_league_entry_next_draft"
    )
  )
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
#' risk <- eligible_risk_set(load_fixture("outcomes"))
#' outcome_ledger(risk)
#' }
outcome_ledger <- function(risk) {
  check_columns(
    risk,
    c(
      "outcome_drafted_next_draft",
      "outcome_signed_undrafted_free_agent_next_draft",
      "outcome_national_football_league_entry_next_draft"
    )
  )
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
#' risk <- eligible_risk_set(load_fixture("outcomes"))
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
#' entrants ruled out before they could be draft-eligible, and the roster
#' players with no draft-eligible season yet.
#'
#' @param outcomes The `outcomes` table.
#' @param roster_pos One position (and team) per player-season, as the cards
#'   build it from the roster.
#'
#' @return A list with `endings`, `study_pop`, `never` and `not_yet` (one row
#'   per person with no eligible season who is not ruled out: `playerId`).
#'   The three person sets partition the people in `outcomes`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' population_endings(load_fixture("outcomes"), load_fixture("roster"))
#' }
population_endings <- function(outcomes, roster_pos) {
  endings <- career_endings(outcomes, roster_pos) |>
    label_endings()
  never <- never_eligible_entrants(outcomes, roster_pos)
  everyone <- unique(with_person_id(outcomes)$person_identifier)
  not_yet <- tibble::tibble(
    playerId = setdiff(everyone, c(endings$playerId, never$playerId))
  )
  stopifnot(
    !anyDuplicated(c(endings$playerId, never$playerId, not_yet$playerId)),
    nrow(endings) + nrow(never) + nrow(not_yet) == length(everyone)
  )
  list(
    endings = endings,
    study_pop = dplyr::filter(endings, .data$group != "Position not recorded"),
    never = never,
    not_yet = not_yet
  )
}

#' Figure: the study population flow
#'
#' From every player on a college roster down to the study population, with
#' side boxes for the players not yet draft-eligible, ruled out, or with no
#' recorded position, and the study population split into its career endings,
#' drafted split again by round (F22).
#'
#' @param endings Labelled career endings ([population_endings()]).
#' @param never Ruled-out entrants ([never_eligible_entrants()]).
#' @param not_yet People with no draft-eligible season yet
#'   (`population_endings()$not_yet`).
#' @param n_roster Distinct roster players in `outcomes`.
#' @param caption The figure caption.
#'
#' @return A ggplot.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' pop <- population_endings(load_fixture("outcomes"), load_fixture("roster"))
#' plot_population_flow(
#'   pop$endings,
#'   pop$never,
#'   pop$not_yet,
#'   n_roster = nrow(pop$endings) + nrow(pop$never) + nrow(pop$not_yet)
#' )
#' }
plot_population_flow <- function(
  endings,
  never,
  not_yet,
  n_roster,
  caption = NULL
) {
  rlang::check_installed("ggplot2")
  study_pop <- dplyr::filter(endings, .data$group != "Position not recorded")
  state_fill <- ending_palette()
  state_lab <- c(ending_labels(), playing = "Still playing")
  n_players <- nrow(endings)
  n_no_pos <- sum(endings$group == "Position not recorded")
  n_not_yet <- nrow(not_yet)
  stopifnot(n_players + nrow(never) + n_not_yet == n_roster)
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
        "Not yet draft-eligible\n%s (%s)",
        fmt(n_not_yet),
        pct(n_not_yet / n_roster)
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
#' plot_final_seasons(load_fixture("outcomes"), load_fixture("roster"))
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
  # Only the two palest leaves are outlined, so the pale segments read
  # against the white background. group = leaf keeps the stack in palette
  # order (the tooltip would otherwise set the groups).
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
        " of all roster players were drafted"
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
#' pop <- population_endings(load_fixture("outcomes"), load_fixture("roster"))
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
      linewidth = 0.9,
      # NA counts (zero or empty cells) are dropped by design on a log scale.
      na.rm = TRUE
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(tooltip = .data$tooltip, data_id = .data$outcome),
      size = 1.8,
      na.rm = TRUE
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

#' Figure: where the model puts its probabilities, or just their average
#'
#' The distribution behind every exit count (decision 0076). One row per state,
#' continuing at the bottom. With `show = "average"` each row carries a black
#' grey dot at the mean probability the model gives the class's player-seasons and
#' a red diamond at the share that really happened, joined by an arrow from the
#' outcome to the guess that reads as the miss. With `show = "distribution"` a grey dot marks each
#' player-season's own probability over a box of their spread, and the red
#' diamond sits against that spread instead of against a single number. Both
#' modes share an unscaled 0-100% axis, so a state's chance can be read against
#' another's.
#'
#' @param predictions The `exit_model_predictions` rows.
#' @param caption The figure caption.
#' @param show `"average"` for the mean predicted probability per state, or
#'   `"distribution"` for the player-seasons' own probabilities.
#' @param sample How many player-season probabilities to draw in each state and
#'   class of the distribution view (default 500). The box still uses all of
#'   them, and the caption says when the dots are a sample. `Inf` draws every
#'   one.
#'
#' @return A ggplot.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_probabilities(
#'   load_fixture("exit_model_predictions"),
#'   show = "average"
#' )
#' }
plot_exit_probabilities <- function(
  predictions,
  caption = NULL,
  show = c("average", "distribution"),
  sample = 500
) {
  rlang::check_installed("ggplot2")
  show <- match.arg(show)
  rlang::check_installed("ggiraph")
  labels <- exit_state_labels()[exit_states()]
  long <- predictions |>
    dplyr::filter(!is.na(.data$draft_class)) |>
    dplyr::rename(
      class_label = "draft_class",
      state = "status_end_of_season"
    ) |>
    dplyr::select(
      "class_label",
      "state",
      dplyr::starts_with("probability_")
    ) |>
    tidyr::pivot_longer(
      dplyr::starts_with("probability_"),
      names_to = "event",
      values_to = "probability"
    ) |>
    dplyr::mutate(event = sub("^probability_", "", .data$event)) |>
    dplyr::filter(.data$event %in% exit_states()) |>
    dplyr::mutate(
      class_label = factor(
        as.character(.data$class_label),
        levels = sort(unique(as.character(.data$class_label)))
      ),
      event_label = factor(labels[.data$event], levels = unname(labels))
    )
  summary <- long |>
    dplyr::group_by(.data$class_label, .data$event_label) |>
    dplyr::summarise(
      expected = mean(.data$probability),
      happened = mean(.data$state == .data$event),
      players = dplyr::n(),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      expected_tip = paste0(
        .data$event_label,
        ", ",
        .data$class_label,
        ": the model expects ",
        pct(.data$expected),
        " (",
        fmt(.data$expected * .data$players),
        " of ",
        fmt(.data$players),
        " players)"
      ),
      happened_tip = paste0(
        .data$event_label,
        ", ",
        .data$class_label,
        ": ",
        pct(.data$happened),
        " really ended this way"
      )
    )
  # Thousands of dots per row would be a grey smear, so the clouds are a sample;
  # the boxes and the diamonds still use every player-season.
  dotted <- long
  sampled <- FALSE
  if (show == "distribution" && is.finite(sample) && sample < nrow(long)) {
    dotted <- withr::with_seed(1L, {
      long |>
        dplyr::group_by(dplyr::across(dplyr::all_of(c(
          "class_label",
          "event_label"
        )))) |>
        dplyr::slice_sample(n = sample) |>
        dplyr::ungroup()
    })
    sampled <- nrow(dotted) < nrow(long)
  }
  if (sampled) {
    caption <- paste(
      c(
        caption,
        paste0(
          "Dots are a random sample of up to ",
          fmt(sample),
          " player-seasons in each state and class; the boxes use all of them"
        )
      ),
      collapse = "\n"
    )
  }
  # The head stops short of the dot so the arrow reads instead of hiding under
  # the marker; the gap shrinks with the miss so a small one still shows.
  arrows <- summary |>
    dplyr::mutate(
      miss = abs(.data$expected - .data$happened),
      toward = sign(.data$expected - .data$happened),
      gap = pmin(0.03, .data$miss * 0.45),
      tail = .data$happened + .data$toward * .data$gap * 0.3,
      head = .data$expected - .data$toward * .data$gap
    )
  # An unscaled percent axis: the reader can weigh one state's probability
  # against another's, which a logged axis would distort.
  scale_x <- ggplot2::scale_x_continuous(
    labels = scales::label_percent(accuracy = 1),
    breaks = c(0, 0.25, 0.5, 0.75, 1),
    limits = c(0, 1)
  )
  marks <- purrr::compact(list(
    if (show == "average") {
      ggiraph::geom_segment_interactive(
        data = arrows,
        ggplot2::aes(
          x = .data$tail,
          xend = .data$head,
          y = .data$event_label,
          yend = .data$event_label
        ),
        colour = "grey55",
        linewidth = 0.9,
        arrow = grid::arrow(length = grid::unit(0.18, "cm"), type = "closed")
      )
    },
    if (show == "distribution") {
      ggplot2::geom_jitter(
        data = dotted,
        ggplot2::aes(.data$probability, .data$event_label),
        position = ggplot2::position_jitter(
          height = 0.25,
          width = 0,
          seed = 1L
        ),
        size = 0.4,
        # A sampled cloud needs heavier ink than the full one.
        alpha = if (sampled) 0.3 else 0.05,
        colour = "grey30"
      )
    },
    if (show == "distribution") {
      ggplot2::geom_boxplot(
        data = long,
        ggplot2::aes(
          .data$probability,
          .data$event_label,
          fill = .data$event_label
        ),
        width = 0.45,
        outlier.shape = NA,
        alpha = 0.45,
        colour = "grey20",
        linewidth = 0.35
      )
    },
    if (show == "average") {
      ggiraph::geom_point_interactive(
        data = summary,
        ggplot2::aes(
          .data$expected,
          .data$event_label,
          tooltip = .data$expected_tip
        ),
        colour = "grey30",
        shape = 16,
        size = 2.6
      )
    },
    ggiraph::geom_point_interactive(
      data = summary,
      ggplot2::aes(
        .data$happened,
        .data$event_label,
        tooltip = .data$happened_tip
      ),
      colour = "#C0392B",
      size = 3.4,
      shape = 18
    )
  ))
  ggplot2::ggplot(long) +
    marks +
    ggplot2::facet_wrap(~ .data$class_label, ncol = 3) +
    scale_x +
    ggplot2::scale_fill_manual(values = exit_state_palette(), guide = "none") +
    ggplot2::labs(
      title = if (show == "average") {
        "The share the model expects against the share that happened"
      } else {
        "Where the model puts each player-season's chance"
      },
      subtitle = if (show == "average") {
        paste(
          "The dot is the mean probability, the diamond the share that",
          "happened, and the arrow runs from the outcome to the guess"
        )
      } else {
        paste(
          "A grey dot per sampled player-season, a box for the whole",
          "spread, and a red diamond for the share that happened"
        )
      },
      x = "Predicted probability",
      y = NULL,
      caption = caption
    ) +
    theme_card(base_size = 15)
}

#' Figure: how well the exit model's probabilities are calibrated
#'
#' One reliability panel per draft class (decision 0076): each of the five
#' end-of-season states gets a line, its predicted probabilities cut into ten
#' equal-count deciles. A point is a decile's mean prediction against the share
#' of those row-states that really happened, with a 95% Wilson interval; a
#' line on the dashed diagonal is perfectly calibrated, and a line above it
#' means the state happened more often than predicted.
#'
#' @param predictions The `exit_model_predictions` rows.
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips, one facet per draft class.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_calibration(load_fixture("exit_model_predictions"))
#' }
plot_exit_calibration <- function(predictions, caption = NULL) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  labels <- exit_state_labels()
  states <- exit_states()
  long <- predictions |>
    dplyr::select(dplyr::all_of(c(
      "draft_class",
      "status_end_of_season",
      paste0("probability_", states)
    ))) |>
    tidyr::pivot_longer(
      dplyr::all_of(paste0("probability_", states)),
      names_to = "state",
      names_prefix = "probability_",
      values_to = "probability"
    ) |>
    dplyr::mutate(
      happened = as.numeric(.data$status_end_of_season == .data$state)
    )
  # Deciles are cut inside each class and state: ten bins of the state's own
  # predicted probabilities, so a rare state's top decile still has rows.
  binned <- long |>
    dplyr::group_by(.data$draft_class, .data$state) |>
    dplyr::mutate(bin = dplyr::ntile(.data$probability, 10L)) |>
    dplyr::group_by(.data$draft_class, .data$state, .data$bin) |>
    dplyr::summarise(
      predicted = mean(.data$probability),
      observed = mean(.data$happened),
      n = dplyr::n(),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      interval = Map(wilson, round(.data$observed * .data$n), .data$n),
      lower = vapply(.data$interval, `[[`, numeric(1), "lo"),
      upper = vapply(.data$interval, `[[`, numeric(1), "hi")
    ) |>
    dplyr::select(-dplyr::all_of("interval"))
  plot_data <- binned |>
    dplyr::mutate(
      state = factor(labels[.data$state], levels = unname(labels[states])),
      class_label = factor(
        as.character(.data$draft_class),
        levels = as.character(sort(unique(.data$draft_class)))
      ),
      tip = paste0(
        "Draft class ",
        .data$draft_class,
        ", ",
        .data$state,
        " (decile ",
        .data$bin,
        "): predicted near ",
        sprintf("%.1f", 100 * .data$predicted),
        "%, ",
        sprintf("%.1f", 100 * .data$observed),
        "% happened (",
        fmt(.data$n),
        " row-states)"
      )
    )
  ggplot2::ggplot(
    plot_data,
    ggplot2::aes(
      .data$predicted,
      .data$observed,
      colour = .data$state,
      group = .data$state
    )
  ) +
    ggplot2::geom_abline(
      slope = 1,
      intercept = 0,
      colour = "black",
      linetype = "dashed"
    ) +
    ggplot2::geom_line(linewidth = 1) +
    ggiraph::geom_pointrange_interactive(
      ggplot2::aes(
        ymin = .data$lower,
        ymax = .data$upper,
        tooltip = .data$tip
      ),
      size = 0.2,
      linewidth = 0.8
    ) +
    ggplot2::facet_wrap(~ .data$class_label, ncol = 3) +
    # Above the diagonal more happened than the model guessed; below it less.
    ggplot2::annotate(
      "text",
      x = 0.02,
      y = 0.98,
      label = "Model under-predicts",
      hjust = 0,
      vjust = 1,
      size = 4,
      colour = "grey50",
      fontface = "bold"
    ) +
    ggplot2::annotate(
      "text",
      x = 0.98,
      y = 0.02,
      label = "Model over-predicts",
      hjust = 1,
      vjust = 0,
      size = 4,
      colour = "grey50",
      fontface = "bold"
    ) +
    ggplot2::scale_colour_manual(
      values = exit_state_palette()[unname(labels[states])],
      name = NULL
    ) +
    ggplot2::scale_x_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::scale_y_continuous(labels = scales::label_percent(accuracy = 1)) +
    ggplot2::coord_cartesian(xlim = c(0, 1), ylim = c(0, 1)) +
    ggplot2::labs(
      title = "How well the exit model's probabilities are calibrated",
      subtitle = paste(
        "One line per ending, in ten equal-count deciles of its prediction;",
        "the bars are 95% intervals"
      ),
      x = "Predicted probability",
      y = "Observed probability",
      caption = caption
    ) +
    theme_card(base_size = 16) +
    ggplot2::theme(
      legend.position = "top",
      panel.spacing.x = grid::unit(1.2, "lines")
    )
}

#' Figure: how well the exit model ranks the players who enter the NFL
#'
#' Precision against shortlist size, one panel per NFL route (drafted, signed
#' undrafted free agent, either route together) and draft class, with one curve
#' per position group inside each panel (decision 0076). Each route ranks
#' players by its own probability within their position group, so a point is
#' the share of that group's top `k` who reached the NFL that way. A curve
#' starts high at the top of the ranking and falls as the shortlist widens;
#' the tooltips carry the group's own rate for the route.
#'
#' @param predictions The `exit_model_predictions` rows.
#' @param sizes Shortlist sizes to score. `NULL` uses 10, 25, 50 and 100, then
#'   every 100 up to the group's own entrant count in that class, ending at
#'   that count.
#' @param classes Draft classes to show (default 2023-2026).
#' @param caption The figure caption.
#'
#' @return A ggplot with `ggiraph` tooltips, one panel per route and class.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' plot_exit_top_n(
#'   load_fixture("exit_model_predictions"),
#'   sizes = 1,
#'   classes = 2022:2025
#' )
#' }
plot_exit_top_n <- function(
  predictions,
  sizes = NULL,
  classes = 2023:2026,
  caption = NULL
) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  routes <- c(
    "Drafted" = "probability_drafted",
    "Signed undrafted" = "probability_signed_undrafted_free_agent",
    "Either NFL route" = "probability_national_football_league_entry"
  )
  long <- predictions |>
    dplyr::filter(.data$draft_class %in% classes) |>
    dplyr::select(dplyr::all_of(c(
      "draft_class",
      "position_group",
      "status_end_of_season",
      unname(routes)
    ))) |>
    tidyr::pivot_longer(
      dplyr::all_of(unname(routes)),
      names_to = "column",
      values_to = "probability"
    ) |>
    dplyr::mutate(
      route = factor(
        names(routes)[match(.data$column, routes)],
        levels = names(routes)
      ),
      pos_group = factor(
        .data$position_group,
        levels = position_group_levels()
      ),
      hit = dplyr::case_when(
        .data$route == "Drafted" ~ .data$status_end_of_season == "drafted",
        .data$route == "Signed undrafted" ~
          .data$status_end_of_season == "signed_undrafted_free_agent",
        .default = .data$status_end_of_season %in%
          c("drafted", "signed_undrafted_free_agent")
      )
    )
  # The default sizes ask the same question at every scale: a handful of
  # names, then every hundred up to the group's own entrant count (the point
  # where precision is also the share of that group the shortlist finds).
  sizes_for <- function(n_rows, entrants) {
    wanted <- if (is.null(sizes)) {
      hundreds <- if (entrants >= 200) seq(200, entrants, by = 100) else NULL
      c(10, 25, 50, 100, hundreds, entrants)
    } else {
      sizes
    }
    sort(unique(wanted[wanted >= 1 & wanted <= n_rows]))
  }
  curve <- long |>
    dplyr::group_by(.data$draft_class, .data$route, .data$pos_group) |>
    dplyr::arrange(dplyr::desc(.data$probability), .by_group = TRUE) |>
    dplyr::group_modify(function(one, key) {
      cumulative <- cumsum(one$hit)
      k <- sizes_for(nrow(one), sum(one$hit))
      # Index into the cumulative hits before naming the column, so the
      # expression cannot read the new `hits` column instead.
      found <- cumulative[k]
      tibble::tibble(
        sizes = k,
        hits = found,
        precision = found / k,
        base_rate = mean(one$hit),
        entrants = sum(one$hit)
      )
    }) |>
    dplyr::ungroup()
  if (!nrow(curve)) {
    cli::cli_abort(
      "No shortlist size fits the scored rows; ask for smaller `sizes`."
    )
  }
  curve <- curve |>
    dplyr::mutate(
      class_label = factor(
        as.character(.data$draft_class),
        levels = as.character(sort(unique(.data$draft_class)))
      ),
      tip = paste0(
        "Draft class ",
        .data$draft_class,
        ", ",
        .data$route,
        ", ",
        .data$pos_group,
        ", top ",
        fmt(.data$sizes),
        ": ",
        fmt(.data$hits),
        " reached the NFL that way (",
        sprintf("%.1f", 100 * .data$precision),
        "%; a random shortlist this size gives ",
        sprintf("%.1f", 100 * .data$base_rate),
        "%)"
      )
    )
  ggplot2::ggplot(
    curve,
    ggplot2::aes(
      .data$sizes,
      .data$precision,
      colour = .data$pos_group,
      group = .data$pos_group
    )
  ) +
    # na.rm: sizes beyond the x limits below are cropped by design.
    ggplot2::geom_line(linewidth = 1, na.rm = TRUE) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(tooltip = .data$tip),
      size = 1.2,
      na.rm = TRUE
    ) +
    # One panel per route (down) and draft class (across).
    ggplot2::facet_grid(route ~ class_label) +
    # Log sizes, so the handful at the top of the ranking is as readable as
    # the full-entrant-count end of the curve. A group's own entrant count
    # keeps most curves inside a hundred, so three breaks cover the range.
    ggplot2::scale_x_log10(
      breaks = c(10, 100),
      limits = c(2.5, 200),
      labels = scales::label_comma()
    ) +
    ggplot2::scale_y_continuous(
      labels = scales::label_percent(accuracy = 1),
      breaks = c(0, 0.5, 1),
      limits = c(0, 1)
    ) +
    scale_colour_position(name = NULL) +
    ggplot2::labs(
      title = "How well the model ranks the players who enter the NFL",
      subtitle = paste(
        "One line per position group; panels are the NFL route (down) and",
        "the draft class (across)"
      ),
      x = "Players on the shortlist (log scale)",
      y = "Reached the NFL",
      caption = caption
    ) +
    theme_card(base_size = 16) +
    ggplot2::theme(
      legend.position = "top",
      panel.spacing.x = grid::unit(1.2, "lines"),
      # Route names run beside the panels, so they read straight across.
      strip.placement = "outside",
      strip.text.y.right = ggplot2::element_text(angle = 0, size = 12)
    )
}

#' Colours of the model leaderboard figures
#'
#' One meaning, one colour (decision 0054): the published model blue, a hue no
#' outcome or position group uses, and every other candidate dark grey.
#'
#' @return A named character vector, `Published model` and `Other candidate`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' leaderboard_palette()
#' }
leaderboard_palette <- function() {
  c("Published model" = "#2563EB", "Other candidate" = "#374151")
}

#' The leaderboard's verdict in plain words
#'
#' The title and the rule sentence of the leaderboard card (F31), computed
#' from [select_forecast_candidate()] so no number is typed: whether the best
#' alternative beat the published model on the selection classes and on the
#' holdout class, by how much (as a share of the published model's joint log
#' loss), and what that means for the published forecast.
#'
#' @param selection One task's row of [select_forecast_candidate()].
#' @param selection_classes,holdout The classes ranked on and the holdout
#'   class, for the words.
#' @param better How many alternatives beat the published model on the
#'   selection classes with their whole paired interval below zero, or `NULL`
#'   to leave the count out of the title.
#'
#' @return A list of two strings: `title` and `rule`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' leaderboard_verdict(select_forecast_candidate(
#'   load_fixture("forecast_leaderboard")
#' ))
#' }
leaderboard_verdict <- function(
  selection,
  selection_classes = 2022:2025,
  holdout = 2026L,
  better = NULL
) {
  check_columns(
    selection,
    c(
      "runner_up_label",
      "selection_baseline",
      "selection_difference",
      "holdout_baseline",
      "holdout_difference",
      "holdout_difference_upper",
      "verdict"
    )
  )
  if (nrow(selection) != 1L) {
    cli::cli_abort("{.arg selection} must be one task's row.")
  }
  span <- paste(min(selection_classes), "to", max(selection_classes))
  gap <- function(diff, base) pct(abs(diff) / base)
  sel_gap <- gap(selection$selection_difference, selection$selection_baseline)
  hold_gap <- gap(selection$holdout_difference, selection$holdout_baseline)
  name <- selection$runner_up_label
  led <- isTRUE(selection$selection_difference < 0)
  counted <- if (is.null(better) || better < 1L) {
    NULL
  } else {
    paste0(
      if (better == 1L) "One alternative" else paste(better, "alternatives"),
      " beat the published model on ",
      span,
      ", "
    )
  }
  title <- if (identical(selection$verdict, "switch_candidate")) {
    paste0(
      name,
      " beat the published model: ",
      sel_gap,
      " lower log loss on ",
      span,
      ", ",
      hold_gap,
      " on ",
      holdout
    )
  } else if (led && !is.null(counted)) {
    paste0(
      counted,
      "but the best, ",
      tolower(name),
      ", had ",
      hold_gap,
      if (isTRUE(selection$holdout_difference > 0)) {
        " higher log loss"
      } else {
        " lower log loss"
      },
      " on ",
      holdout,
      ", so the published model stays"
    )
  } else if (led) {
    paste0(
      "No alternative beat the published model: the best on ",
      span,
      " had ",
      hold_gap,
      if (isTRUE(selection$holdout_difference > 0)) {
        " higher log loss"
      } else {
        " lower log loss"
      },
      " on ",
      holdout
    )
  } else {
    paste0(
      "No alternative beat the published model: the best, ",
      tolower(name),
      ", had ",
      sel_gap,
      " higher log loss on ",
      span
    )
  }
  rule <- paste0(
    "Rule (decision 0087): rank on ",
    span,
    ", then test only the best alternative (",
    tolower(name),
    if (led) ", " else ", not better, ",
    if (led) paste0(sel_gap, " lower log loss") else NULL,
    ") once on ",
    holdout,
    "; it must win there with the whole paired interval below zero. ",
    "The published forecast ",
    if (identical(selection$verdict, "switch_candidate")) {
      "switches only through its own decision record."
    } else {
      "keeps the published model."
    }
  )
  list(title = title, rule = rule)
}

#' Figure: each candidate's joint log loss against the published model
#'
#' The leaderboard card's figure (F31): every candidate's paired difference in
#' joint log loss from the published model on the selection classes, with its
#' 95% interval, ranked; the published model sits at zero in its own colour
#' and the rest are dark grey. Candidates more than `floor_gap` worse (the
#' training-shares floor) are left off the axis so the close race stays
#' readable, and the subtitle says how far behind they were. The tooltips
#' carry each candidate's estimate, interval, holdout result and fit time.
#'
#' @param leaderboard One task's [build_leaderboard()] table (`summary`
#'   grain).
#' @param selection Its [select_forecast_candidate()] row.
#' @param caption The figure caption ([card_caption()]).
#' @param primary The metric shown.
#' @param floor_gap Candidates whose difference exceeds this share of the
#'   published model's value are left off the axis.
#'
#' @return A ggplot with `ggiraph` interactive points.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' board <- load_fixture("forecast_leaderboard")
#' plot_leaderboard(board, select_forecast_candidate(board), "Data: fixture")
#' }
plot_leaderboard <- function(
  leaderboard,
  selection,
  caption = NULL,
  primary = "joint_log_loss",
  floor_gap = 0.05
) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  check_columns(
    leaderboard,
    c(
      "window",
      "label",
      "baseline",
      "metric",
      "estimate",
      "lower",
      "upper",
      "difference",
      "difference_lower",
      "difference_upper",
      "fit_seconds"
    )
  )
  rows <- dplyr::filter(leaderboard, .data$metric == .env$primary)
  holdout <- rows |>
    dplyr::filter(.data$window == "holdout") |>
    dplyr::select(
      "label",
      hold_estimate = "estimate",
      hold_difference = "difference"
    )
  d <- rows |>
    dplyr::filter(.data$window == "selection") |>
    dplyr::left_join(holdout, by = "label") |>
    dplyr::mutate(
      role = dplyr::if_else(
        .data$baseline,
        "Published model",
        "Other candidate"
      ),
      label = forcats::fct_reorder(.data$label, -.data$estimate),
      tip = paste0(
        .data$label,
        "\nJoint log loss, ",
        .data$first_class,
        " to ",
        .data$last_class,
        ": ",
        fmt(.data$estimate, 3),
        " (",
        fmt(.data$lower, 3),
        " to ",
        fmt(.data$upper, 3),
        ")",
        dplyr::if_else(
          .data$baseline,
          "",
          paste0(
            "\nMinus the published model: ",
            fmt(.data$difference, 4),
            " (",
            fmt(.data$difference_lower, 4),
            " to ",
            fmt(.data$difference_upper, 4),
            ")"
          )
        ),
        "\nHoldout class: ",
        fmt(.data$hold_estimate, 3),
        "\nFit time, four folds: ",
        fmt(.data$fit_seconds / 60, 1),
        " minutes"
      )
    )
  base_value <- d$estimate[d$baseline][1L]
  far <- d$difference > floor_gap * base_value & !d$baseline
  off_axis <- d[far, , drop = FALSE]
  d <- d[!far, , drop = FALSE]
  span <- paste(min(d$first_class), "to", max(d$last_class))
  verdict <- leaderboard_verdict(
    selection,
    selection_classes = seq(min(d$first_class), max(d$last_class)),
    better = sum(!d$baseline & d$difference_upper < 0, na.rm = TRUE)
  )
  left_off <- if (nrow(off_axis)) {
    paste0(
      " Left off the scale: ",
      paste0(
        tolower(as.character(off_axis$label)),
        ", ",
        pct(off_axis$difference / base_value),
        " higher log loss",
        collapse = "; "
      ),
      "."
    )
  } else {
    ""
  }
  # The one holdout test the rule allows, on the same axis: the runner-up's
  # paired difference on the holdout class.
  hold_rows <- rows |>
    dplyr::filter(
      .data$window == "holdout",
      .data$candidate == selection$runner_up[1L]
    ) |>
    dplyr::mutate(
      label = factor(.data$label, levels = levels(d$label)),
      marker = paste(.data$first_class, "holdout, tested once"),
      tip = paste0(
        .data$label,
        ", ",
        .data$first_class,
        " holdout: minus the published model ",
        fmt(.data$difference, 4),
        " (",
        fmt(.data$difference_lower, 4),
        " to ",
        fmt(.data$difference_upper, 4),
        ")"
      )
    )
  ggplot2::ggplot(
    d,
    ggplot2::aes(.data$difference, .data$label, colour = .data$role)
  ) +
    ggplot2::geom_vline(
      xintercept = 0,
      colour = leaderboard_palette()[["Published model"]],
      linewidth = 0.6
    ) +
    ggplot2::geom_linerange(
      ggplot2::aes(
        xmin = .data$difference_lower,
        xmax = .data$difference_upper
      ),
      linewidth = 1.2
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(tooltip = .data$tip, data_id = .data$label),
      size = 3.5
    ) +
    ggplot2::geom_linerange(
      data = hold_rows,
      ggplot2::aes(
        xmin = .data$difference_lower,
        xmax = .data$difference_upper,
        y = .data$label
      ),
      colour = leaderboard_palette()[["Other candidate"]],
      linewidth = 0.8,
      position = ggplot2::position_nudge(y = -0.3),
      inherit.aes = FALSE
    ) +
    ggiraph::geom_point_interactive(
      data = hold_rows,
      ggplot2::aes(
        .data$difference,
        .data$label,
        shape = .data$marker,
        tooltip = .data$tip
      ),
      colour = leaderboard_palette()[["Other candidate"]],
      fill = "white",
      size = 3.5,
      stroke = 1.2,
      position = ggplot2::position_nudge(y = -0.3),
      inherit.aes = FALSE
    ) +
    ggplot2::scale_shape_manual(
      values = stats::setNames(21, unique(hold_rows$marker)),
      name = NULL
    ) +
    # The published row and the blue line name themselves; a colour key
    # would only repeat them.
    ggplot2::scale_colour_manual(
      values = leaderboard_palette(),
      guide = "none"
    ) +
    ggplot2::labs(
      title = verdict$title,
      subtitle = paste0(
        "Joint log loss minus the published model's over the ",
        span,
        " draft classes (95% paired intervals); left of the published ",
        "model's blue line is better. Hollow: the best one's single test on the held-back class.",
        left_off
      ),
      x = "Difference in joint log loss (lower is better)",
      y = NULL,
      caption = caption
    ) +
    theme_card() +
    ggplot2::theme(
      legend.position = "top",
      legend.justification = "left",
      legend.box = "horizontal",
      legend.box.just = "left"
    )
}

#' Figure: each candidate against the published model, draft class by class
#'
#' The finer grain of the leaderboard card (F31): one panel per candidate,
#' its paired difference in joint log loss from the published model in every
#' draft class with a 95% interval, the published model as the zero line and
#' the holdout class shaded, so a reader sees whether a lead holds every
#' year.
#'
#' @param by_class One task's [build_leaderboard()] table at `class` grain.
#' @param holdout The holdout class to shade.
#' @param caption The figure caption ([card_caption()]).
#' @param primary The metric shown.
#'
#' @return A ggplot with `ggiraph` interactive points.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' if (dir.exists("_targets")) { # needs a built pipeline store
#'   plot_leaderboard_by_class(targets::tar_read(forecast_leaderboard_by_class))
#' }
#' }
plot_leaderboard_by_class <- function(
  by_class,
  holdout = 2026L,
  caption = NULL,
  primary = "joint_log_loss"
) {
  rlang::check_installed(c("ggplot2", "ggiraph"))
  check_columns(
    by_class,
    c(
      "first_class",
      "label",
      "baseline",
      "metric",
      "estimate",
      "difference",
      "difference_lower",
      "difference_upper"
    )
  )
  d <- by_class |>
    dplyr::filter(.data$metric == .env$primary, !.data$baseline) |>
    dplyr::mutate(
      draft_class = .data$first_class,
      label = forcats::fct_reorder(.data$label, .data$difference),
      better = .data$difference_upper < 0,
      tip = paste0(
        .data$label,
        ", ",
        .data$draft_class,
        dplyr::if_else(.data$draft_class == holdout, " (holdout)", ""),
        "\nJoint log loss ",
        fmt(.data$estimate, 3),
        ", minus the published model: ",
        fmt(.data$difference, 4),
        " (",
        fmt(.data$difference_lower, 4),
        " to ",
        fmt(.data$difference_upper, 4),
        ")"
      )
    )
  leads <- d |>
    dplyr::summarise(
      years = sum(.data$better),
      classes = dplyr::n(),
      .by = "label"
    )
  best <- leads[which.max(leads$years), ]
  ggplot2::ggplot(
    d,
    ggplot2::aes(factor(.data$draft_class), .data$difference)
  ) +
    ggplot2::annotate(
      "rect",
      xmin = match(holdout, sort(unique(d$draft_class))) - 0.45,
      xmax = match(holdout, sort(unique(d$draft_class))) + 0.45,
      ymin = -Inf,
      ymax = Inf,
      fill = "#F3F4F6"
    ) +
    ggplot2::geom_hline(
      yintercept = 0,
      colour = leaderboard_palette()[["Published model"]],
      linewidth = 0.6
    ) +
    ggplot2::geom_linerange(
      ggplot2::aes(
        ymin = .data$difference_lower,
        ymax = .data$difference_upper
      ),
      colour = leaderboard_palette()[["Other candidate"]],
      linewidth = 1
    ) +
    ggiraph::geom_point_interactive(
      ggplot2::aes(tooltip = .data$tip, data_id = .data$label),
      colour = leaderboard_palette()[["Other candidate"]],
      size = 2.5
    ) +
    ggplot2::facet_wrap(ggplot2::vars(.data$label), scales = "free_y") +
    ggplot2::labs(
      title = if (best$years == best$classes) {
        paste0(
          as.character(best$label),
          " beat the published model in all ",
          best$classes,
          " draft classes"
        )
      } else {
        paste0(
          "No candidate beat the published model in every class: the most ",
          "consistent, ",
          tolower(as.character(best$label)),
          ", did in ",
          best$years,
          " of ",
          best$classes
        )
      },
      subtitle = paste0(
        "Joint log loss minus the published model's (the blue line), per ",
        "draft class, with 95% paired intervals; below the line forecasts ",
        "better. The shaded ",
        holdout,
        " class is the holdout."
      ),
      x = "Draft class",
      y = "Minus the published model",
      caption = caption
    ) +
    theme_card()
}
