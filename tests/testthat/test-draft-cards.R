# Shared builders for the draft-outcome cards (feature F25).

outcomes_fixture <- function() {
  tibble::tibble(
    playerId = c("a", "a", "b", "c", "d", "e"),
    season = c(2019L, 2020L, 2020L, 2020L, 2021L, 2022L),
    draft_eligible = c(TRUE, TRUE, TRUE, FALSE, TRUE, TRUE),
    outcome_observed_next_draft = c(TRUE, TRUE, TRUE, TRUE, TRUE, FALSE),
    outcome_drafted_next_draft = c(FALSE, TRUE, NA, FALSE, FALSE, NA),
    outcome_signed_undrafted_free_agent_next_draft = c(
      FALSE,
      FALSE,
      NA,
      FALSE,
      TRUE,
      NA
    ),
    outcome_national_football_league_entry_next_draft = c(
      FALSE,
      TRUE,
      NA,
      FALSE,
      TRUE,
      NA
    ),
    outcome_draft_round_next_draft = c(NA, 1L, NA, NA, NA, NA)
  )
}

test_that("eligible_risk_set keeps eligible seasons with a known outcome and fills missing flags", {
  risk <- eligible_risk_set(outcomes_fixture())
  expect_equal(nrow(risk), 4L)
  expect_false(any(is.na(risk$outcome_drafted_next_draft)))
  expect_equal(sum(risk$outcome_national_football_league_entry_next_draft), 2L)
})

test_that("outcome_ledger counts each outcome over the eligible seasons with an interval", {
  ledger <- outcome_ledger(eligible_risk_set(outcomes_fixture()))
  expect_equal(
    ledger$outcome,
    c(
      "Drafted, any round",
      "Signed as an undrafted free agent",
      "NFL entry (drafted or undrafted)"
    )
  )
  expect_equal(ledger$events, c(1L, 1L, 2L))
  expect_true(all(ledger$at_risk == 4L))
  expect_equal(ledger$share, c(0.25, 0.25, 0.5))
  expect_true(all(ledger$lo <= ledger$share & ledger$share <= ledger$hi))
})

test_that("plot_outcome_ledger draws one bar per outcome and highlights the draft", {
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ggiraph")
  p <- plot_outcome_ledger(outcome_ledger(eligible_risk_set(outcomes_fixture())))
  expect_s3_class(p, "ggplot")
  built <- ggplot2::ggplot_build(p)
  expect_equal(nrow(built$data[[1]]), 3L)
  # Drafted green, undrafted purple, as on every card; entry stays grey.
  expect_setequal(built$data[[1]]$fill, c("#1B9E77", "#7570B3", "grey65"))
})

test_that("plot_outcome_ledger labels every axis tick with its true percent", {
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ggiraph")
  # Shares like the real ones, where default breaks fall on 2.5 and 7.5.
  ledger <- tibble::tibble(
    outcome = c(
      "Drafted, any round",
      "Signed as an undrafted free agent",
      "NFL entry (drafted or undrafted)"
    ),
    events = c(30L, 41L, 71L),
    at_risk = 1000L,
    share = c(0.030, 0.041, 0.071),
    lo = c(0.021, 0.030, 0.056),
    hi = c(0.042, 0.055, 0.089)
  )
  p <- plot_outcome_ledger(ledger)
  built <- ggplot2::ggplot_build(p)
  breaks <- built$layout$panel_params[[1]]$x$breaks
  breaks <- breaks[!is.na(breaks)]
  expect_true(all(breaks == round(breaks)))
})

test_that("running_cast names the recurring players by athlete id", {
  cast <- running_cast()
  expect_equal(
    names(cast),
    c("Joe Burrow", "Cam Ward", "Jordan Travis", "Shane Buechele", "Kyle Allen")
  )
  expect_true(all(grepl("^[0-9]+$", cast)))
})

test_that("add_position_group joins each season's roster position without adding rows", {
  risk <- eligible_risk_set(outcomes_fixture())
  roster <- tibble::tibble(
    playerId = c("a", "a", "a", "b"),
    season = c(2019L, 2020L, 2020L, 2020L),
    position = c("QB", "QB", "QB", "OT")
  )
  out <- add_position_group(risk, roster)
  expect_equal(nrow(out), nrow(risk))
  expect_equal(
    out$group,
    c("Quarterback", "Quarterback", "Offensive line", "Position not recorded")
  )
})

test_that("the analysis-page population builders return figures on the fixtures", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ggiraph")
  outcomes <- load_fixture("outcomes")
  roster_pos <- load_fixture("roster")
  pop <- population_endings(outcomes, roster_pos)
  expect_s3_class(pop$endings, "data.frame")
  expect_true(all(pop$study_pop$group != "Position not recorded"))
  expect_s3_class(
    plot_population_flow(
      pop$endings,
      pop$never,
      pop$not_yet,
      n_roster = dplyr::n_distinct(outcomes$person_identifier)
    ),
    "ggplot"
  )
  expect_s3_class(plot_final_seasons(outcomes, roster_pos), "ggplot")
  expect_s3_class(plot_ending_seasons(pop$endings), "ggplot")
  # The season columns share each row's y scale, and the line layer must carry
  # one row per point: complete() crossing state with outcome would plant
  # mismatched zero rows that zigzag every line (the vertical-segment bug).
  built <- ggplot2::ggplot_build(plot_ending_seasons(pop$endings))$data[[1]]
  expect_equal(
    built |>
      dplyr::group_by(.data$PANEL, .data$group, .data$x) |>
      dplyr::filter(dplyr::n_distinct(.data$y) > 1) |>
      nrow(),
    0L
  )
  # And every drawn colour group must plot at least one point: an unused
  # factor level surviving the filter would draw an empty line with its own
  # tooltips (counts of one sit at log10 = 0, so test for presence, not sign).
  expect_true(
    all(
      built |>
        dplyr::group_by(.data$group) |>
        dplyr::summarise(drawn = any(!is.na(.data$y))) |>
        dplyr::pull(.data$drawn)
    )
  )
  # The shares are of the position group's players still eligible that season:
  # the outcome rows must sum to 100% in every column x position x season cell.
  counts <- plot_ending_seasons(pop$endings)$data
  expect_equal(
    unique(
      counts |>
        dplyr::filter(!is.na(.data$share)) |>
        dplyr::group_by(.data$when, .data$group, .data$time) |>
        dplyr::summarise(total = sum(.data$share), .groups = "drop") |>
        dplyr::pull(.data$total)
    ),
    1
  )
})

test_that("the exit-model figures build on the fixture scores", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("patchwork")
  scores <- load_fixture("exit_model_scores")
  predictions <- load_fixture("exit_model_predictions")
  expect_setequal(
    exit_state_labels()[exit_states()],
    c(
      "Continuing",
      "Drafted",
      "Signed undrafted",
      "Eligibility ended, undrafted",
      "Left the data"
    )
  )
  # Every label the bars print has a colour of its own.
  expect_setequal(
    names(exit_state_palette()),
    unname(exit_state_labels())
  )
  calibration <- plot_exit_calibration(predictions)
  expect_s3_class(calibration, "ggplot")
  # One facet per draft class and one line per state, on the reliability axes.
  expect_equal(
    length(unique(calibration$data$class_label)),
    length(unique(predictions$draft_class))
  )
  expect_equal(nlevels(calibration$data$state), length(exit_states()))
  # The ranking figure is precision against shortlist size, one curve per
  # position group in a panel per NFL route and draft class: each curve ranks
  # within its group, so a point is the share of that group's shortlist who
  # reached the NFL that way.
  ranking <- plot_exit_top_n(predictions)
  expect_s3_class(ranking, "ggplot")
  expect_setequal(
    levels(ranking$data$route),
    c("Drafted", "Signed undrafted", "Either NFL route")
  )
  # Each panel holds every group with rows in its class and route.
  expect_setequal(
    as.character(unique(ranking$data$pos_group)),
    unique(predictions$position_group)
  )
  # A curve ends at its own group's entrant count (a group with no entrants
  # stops at its last shortlist size instead).
  expect_equal(
    ranking$data |>
      dplyr::summarise(
        entrants = max(.data$entrants),
        last = max(.data$sizes) - entrants,
        .by = c("draft_class", "route", "pos_group")
      ) |>
      dplyr::filter(.data$entrants >= 1) |>
      dplyr::pull(.data$last) |>
      unique(),
    0
  )
  # The classes argument keeps only the classes asked for. A shortlist cannot
  # run past its group's own rows: a group scores each distinct size it can fill.
  rows_per_group <- predictions |>
    dplyr::filter(.data$draft_class %in% 2023:2026) |>
    dplyr::count(.data$draft_class, .data$position_group, name = "rows")
  scored <- function(rows) length(unique(pmin(c(1, 2), rows)))
  expected <- sum(3L * vapply(rows_per_group$rows, scored, integer(1)))
  few <- plot_exit_top_n(predictions, sizes = c(1, 2))
  expect_equal(nrow(few$data), expected)
  expect_lte(max(few$data$sizes), 2)
  expect_equal(few$data$precision, few$data$hits / few$data$sizes)
  expect_error(
    plot_exit_top_n(predictions, classes = 1999:2000),
    "No shortlist size"
  )
  spread <- plot_exit_probabilities(predictions, show = "distribution")
  expect_s3_class(spread, "ggplot")
  average <- plot_exit_probabilities(predictions, show = "average")
  expect_s3_class(average, "ggplot")
  # The average view joins one number per class and state with an arrow; the
  # spread view carries every player-season's own probability instead.
  has_layer <- function(plot, geom) {
    any(vapply(plot$layers, function(l) inherits(l$geom, geom), logical(1)))
  }
  expect_true(has_layer(average, "GeomSegment"))
  expect_false(has_layer(spread, "GeomSegment"))
  expect_true(has_layer(spread, "GeomBoxplot"))
  # A small sample keeps the cloud readable; the caption says the dots are one.
  many <- predictions[rep(seq_len(nrow(predictions)), 8), ]
  thin <- plot_exit_probabilities(
    many,
    show = "distribution",
    sample = 10,
    caption = "caption"
  )
  expect_lte(
    nrow(thin$layers[[1]]$data),
    10 * length(exit_states()) * length(unique(many$draft_class))
  )
  expect_match(thin$labels$caption, "random sample")
  # Sampling everything needs no note.
  full <- plot_exit_probabilities(
    many,
    show = "distribution",
    sample = Inf,
    caption = "caption"
  )
  expect_false(grepl("random sample", full$labels$caption))
  expect_gte(nrow(average$layers[[1]]$data), length(exit_states()))
  # One row per state per class, and each row's five probabilities still sum to
  # one: the figure reads a distribution, not five independent columns.
  expect_equal(
    nrow(spread$data),
    nrow(dplyr::filter(predictions, !is.na(.data$draft_class))) *
      length(exit_states())
  )
  states <- paste0("probability_", exit_states())
  expect_equal(
    rowSums(as.matrix(predictions[states])),
    rep(1, nrow(predictions))
  )
})

test_that("outcome_ledger keeps its columns on zero rows", {
  risk <- eligible_risk_set(outcomes_fixture())
  full <- outcome_ledger(risk)
  empty <- outcome_ledger(risk[0, ])
  # By design one row per outcome, each with no seasons at risk.
  expect_identical(nrow(empty), nrow(full))
  expect_true(all(empty$at_risk == 0L))
  expect_identical(names(empty), names(full))
})

test_that("add_position_group keeps its columns on zero rows", {
  risk <- eligible_risk_set(outcomes_fixture())
  roster <- tibble::tibble(
    playerId = c("a", "a", "a", "b"),
    season = c(2019L, 2020L, 2020L, 2020L),
    position = c("QB", "QB", "QB", "OT")
  )
  full <- add_position_group(risk, roster)
  empty <- add_position_group(risk[0, ], roster[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})

test_that("population_endings keeps each table's columns on zero rows", {
  outcomes <- tibble::tibble(
    playerId = c("V", "V", "V", "W", "W", "X"),
    person_identifier = c("V", "V", "V", "W", "W", "X"),
    player = c("Vaughn", "Vaughn", "Vaughn", "Later", "Later", "Early"),
    season = c(2016L, 2018L, 2019L, 2024L, 2025L, 2015L),
    draft_eligible = c(rep(TRUE, 5), FALSE),
    eligible_season_index = c(1L, 2L, 3L, 1L, 2L, NA),
    high_school_graduation_year_imputed = FALSE,
    status_end_of_season = c(
      "left_data",
      "continuing",
      "drafted",
      "continuing",
      "censored",
      NA
    ),
    outcome_observed_next_draft = c(TRUE, TRUE, TRUE, TRUE, FALSE, TRUE),
    outcome_draft_round_next_draft = c(NA, NA, 3L, NA, NA, NA),
    outcome_national_football_league_entry_next_draft = c(
      FALSE,
      FALSE,
      TRUE,
      FALSE,
      FALSE,
      TRUE
    ),
    outcome_drafted_next_draft = c(FALSE, FALSE, TRUE, FALSE, FALSE, TRUE)
  )
  roster_pos <- tibble::tibble(
    playerId = c("V", "W", "X"),
    season = c(2016L, 2024L, 2015L),
    position = c("RB", "WR", "QB")
  )
  full <- population_endings(outcomes, roster_pos)
  empty <- population_endings(outcomes[0, ], roster_pos[0, ])
  expect_identical(names(empty), names(full))
  for (nm in names(full)) {
    expect_identical(nrow(empty[[nm]]), 0L)
    expect_identical(names(empty[[nm]]), names(full[[nm]]))
  }
})
