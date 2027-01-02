# The model leaderboard (F31, decision 0087): paired draws, the table, the
# selection rule and their contracts.

skip_if_not_installed("recipes")
skip_if_not_installed("parsnip")
skip_if_not_installed("workflows")
skip_if_not_installed("butcher")

# Three classes: 2024 and 2025 select, 2026 is the holdout.
board_world <- function() {
  world <- synth_exit_world(900)
  classes <- 2024:2026
  rows <- build_exit_state_rows(forecast_folded_rows(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes
  ))
  task <- exit_task(rows, classes = classes, min_fit_rows = 20L)
  grid <- build_forecast_fold_grid(
    task,
    dplyr::filter(read_candidates(), .data$publish)
  )
  probs <- suppressMessages(purrr::map_dfr(
    seq_len(nrow(grid)),
    \(i) fit_forecast_fold(task, grid[i, ])
  ))
  list(task = task, probs = dplyr::select(probs, -"fit"))
}

world <- board_world()

board_draws <- function(draws = 20L) {
  purrr::map_dfr(
    c("exit_full", "exit_additive"),
    \(id) score_leaderboard_candidate(world$task, world$probs, id, draws)
  )
}

test_that("every candidate is scored on the same draws and rows", {
  a <- score_leaderboard_candidate(world$task, world$probs, "exit_full", 15L)
  b <- withr::with_seed(
    42,
    score_leaderboard_candidate(world$task, world$probs, "exit_additive", 15L)
  )
  expect_identical(unique(a$draw_hash), unique(b$draw_hash))
  expect_length(unique(a$draw_hash), 1L)
  expect_identical(
    dplyr::distinct(a, window, n_rows),
    dplyr::distinct(b, window, n_rows)
  )
  expect_setequal(
    unique(a$window),
    c("class_2024", "class_2025", "class_2026", "selection", "holdout")
  )
  expect_setequal(
    unique(a$metric),
    c("joint_log_loss", "drafted_calibration_slope", "entry_top_n_precision")
  )
  expect_identical(range(a$draw), c(0L, 15L))
  # A rerun, under another outer stream, regenerates the same draws.
  again <- withr::with_seed(
    7,
    score_leaderboard_candidate(world$task, world$probs, "exit_full", 15L)
  )
  expect_identical(a, again)
})

test_that("draw 0 is the observed metric and the windows combine classes", {
  a <- score_leaderboard_candidate(world$task, world$probs, "exit_full", 5L)
  point <- dplyr::filter(a, draw == 0L, metric == "joint_log_loss")
  test <- fold_rows(world$task, 2025L, "test")
  probs <- world$probs$probs[[which(
    world$probs$draft_class == 2025L & world$probs$candidate == "exit_full"
  )]]
  observed <- exit_metrics(probs, test$state)
  expect_equal(
    point$value[point$window == "class_2025"],
    observed$log_loss[observed$event == "joint"]
  )
  expect_equal(
    point$value[point$window == "selection"],
    mean(point$value[point$window %in% c("class_2024", "class_2025")])
  )
  expect_identical(
    point$value[point$window == "holdout"],
    point$value[point$window == "class_2026"]
  )
  expect_identical(
    point$n_rows[point$window == "class_2025"],
    nrow(test)
  )
})

test_that("the leaderboard pairs every candidate with the baseline", {
  draws <- board_draws()
  board <- build_leaderboard(draws, world$probs, read_candidates())
  expect_setequal(unique(board$window), c("selection", "holdout"))
  base <- dplyr::filter(board, baseline)
  expect_identical(unique(base$candidate), "exit_full")
  expect_true(all(base$difference == 0))
  expect_true(all(
    board$lower <= board$estimate & board$estimate <= board$upper
  ))
  primary <- dplyr::filter(board, metric == "joint_log_loss")
  expect_setequal(primary$rank[primary$window == "selection"], 1:2)
  # The paired difference is the gap between the two estimates.
  sel <- dplyr::filter(primary, window == "selection")
  expect_equal(
    sel$difference[sel$candidate == "exit_additive"],
    sel$estimate[sel$candidate == "exit_additive"] -
      sel$estimate[sel$candidate == "exit_full"]
  )
  expect_true(all(board$fit_seconds >= 0))
  by_class <- build_leaderboard(
    draws,
    world$probs,
    read_candidates(),
    grain = "class"
  )
  expect_setequal(
    unique(by_class$window),
    c("class_2024", "class_2025", "class_2026")
  )
})

test_that("two tasks are never ranked together", {
  draws <- board_draws(5L)
  other <- dplyr::mutate(draws, task = "draft_round", value = value + 1)
  cands <- dplyr::bind_rows(
    read_candidates(),
    dplyr::mutate(read_candidates(), task = "draft_round")
  )
  board <- build_leaderboard(dplyr::bind_rows(draws, other), world$probs, cands)
  primary <- dplyr::filter(board, metric == "joint_log_loss")
  ranks <- dplyr::summarise(
    primary,
    first = min(rank),
    n = dplyr::n(),
    .by = c("task", "window")
  )
  expect_true(all(ranks$first == 1L))
  expect_true(all(ranks$n == 2L))
  # Each task's differences are against its own baseline.
  expect_true(all(primary$difference[primary$baseline] == 0))
})

# A hand-made summary leaderboard: selection estimates per candidate, the
# runner-up's holdout difference interval.
toy_board <- function(selection, holdout_interval, base_id = "base") {
  ids <- names(selection)
  base_value <- selection[[base_id]]
  sel <- tibble::tibble(
    task = "exit",
    window = "selection",
    candidate = ids,
    variant = ids,
    baseline = ids == base_id,
    metric = "joint_log_loss",
    estimate = unname(selection),
    difference = unname(selection) - base_value,
    difference_lower = difference - 0.01,
    difference_upper = difference + 0.01
  )
  hold <- dplyr::mutate(
    sel,
    window = "holdout",
    difference_lower = dplyr::if_else(baseline, 0, holdout_interval[1]),
    difference_upper = dplyr::if_else(baseline, 0, holdout_interval[2]),
    difference = (difference_lower + difference_upper) / 2
  )
  dplyr::bind_rows(sel, hold)
}

test_that("the rule keeps the baseline unless the runner-up wins both", {
  wins_both <- toy_board(c(base = 0.50, a = 0.48, b = 0.49), c(-0.03, -0.01))
  expect_identical(
    select_forecast_candidate(wins_both)$verdict,
    "switch_candidate"
  )
  expect_identical(select_forecast_candidate(wins_both)$runner_up, "a")
  # Wins 2024-2025, loses on the holdout.
  loses_holdout <- toy_board(c(base = 0.50, a = 0.48), c(0.01, 0.03))
  expect_identical(
    select_forecast_candidate(loses_holdout)$verdict,
    "keep_baseline"
  )
  # Wins the holdout, but its interval crosses zero.
  crosses <- toy_board(c(base = 0.50, a = 0.48), c(-0.02, 0.01))
  expect_identical(select_forecast_candidate(crosses)$verdict, "keep_baseline")
  # The best rival is worse than the baseline on selection.
  worse <- toy_board(c(base = 0.50, a = 0.52), c(-0.03, -0.01))
  expect_identical(select_forecast_candidate(worse)$verdict, "keep_baseline")
})

test_that("zero rows in give zero rows out with the same columns", {
  draws <- board_draws(3L)
  board <- build_leaderboard(draws[0, ], world$probs, read_candidates())
  full <- build_leaderboard(draws, world$probs, read_candidates())
  expect_identical(nrow(board), 0L)
  expect_identical(names(board), names(full))
  picked <- select_forecast_candidate(board)
  expect_identical(nrow(picked), 0L)
  expect_identical(names(picked), names(select_forecast_candidate(full)))
  empty_task <- world$task
  empty_task$classes <- 2031L
  expect_identical(
    nrow(score_leaderboard_candidate(empty_task, world$probs, "exit_full", 3L)),
    0L
  )
})

test_that("the pairing contract fails on a missing fold or other rows", {
  skip_if_not_installed("pointblank")
  draws <- board_draws(5L)
  folds <- world$task$folds
  passes <- \(d) {
    pointblank::all_passed(
      contract_leaderboard_pairing(d, folds, stop_on_fail = FALSE)
    )
  }
  expect_true(passes(draws))
  missing <- dplyr::filter(
    draws,
    !(candidate == "exit_additive" & window == "class_2025")
  )
  expect_false(passes(missing))
  other_rows <- dplyr::mutate(
    draws,
    n_rows = dplyr::if_else(candidate == "exit_additive", n_rows + 1L, n_rows)
  )
  expect_false(passes(other_rows))
  other_draws <- dplyr::mutate(
    draws,
    draw_hash = dplyr::if_else(candidate == "exit_additive", "x", draw_hash)
  )
  expect_false(passes(other_draws))
})

test_that("the leaderboard contract checks the table and the verdict", {
  skip_if_not_installed("pointblank")
  board <- build_leaderboard(board_draws(), world$probs, read_candidates())
  picked <- select_forecast_candidate(board)
  passes <- \(b, s) {
    pointblank::all_passed(
      contract_forecast_leaderboard(b, s, stop_on_fail = FALSE)
    )
  }
  expect_true(passes(board, picked))
  flipped <- dplyr::mutate(
    picked,
    verdict = dplyr::if_else(
      verdict == "keep_baseline",
      "switch_candidate",
      "keep_baseline"
    )
  )
  expect_false(passes(board, flipped))
  two_baselines <- dplyr::mutate(board, baseline = TRUE)
  expect_false(passes(two_baselines, picked))
})

test_that("the exit task names the leaderboard metrics", {
  expect_identical(world$task$primary, "joint_log_loss")
  probs <- world$probs$probs[[1]]
  test <- fold_rows(world$task, world$probs$draft_class[1], "test")
  got <- exit_summary_metrics(exit_metrics(probs, test$state))
  expect_named(
    got,
    c("joint_log_loss", "drafted_calibration_slope", "entry_top_n_precision")
  )
  bare <- world$task
  bare$summary_metrics <- NULL
  expect_error(
    score_leaderboard_candidate(bare, world$probs, "exit_full"),
    "summary_metrics"
  )
})

test_that("the verdict text follows the rule and computes its numbers", {
  base <- tibble::tibble(
    runner_up_label = "Random forest",
    selection_baseline = 0.8,
    selection_difference = -0.008,
    holdout_baseline = 0.7,
    holdout_difference = 0.007,
    holdout_difference_upper = 0.01,
    verdict = "keep_baseline"
  )
  led <- leaderboard_verdict(base)
  expect_match(led$title, "No alternative beat the published model")
  expect_match(led$title, "1.0% higher log loss on 2026", fixed = TRUE)
  expect_match(led$rule, "random forest, 1.0% lower log loss", fixed = TRUE)
  expect_match(led$rule, "keeps the published model")
  counted <- leaderboard_verdict(base, better = 4L)
  expect_match(
    counted$title,
    "^4 alternatives beat the published model on 2022 to 2025, but the best"
  )
  expect_match(counted$title, "so the published model stays$")
  expect_match(
    leaderboard_verdict(base, better = 1L)$title,
    "^One alternative beat"
  )
  behind <- leaderboard_verdict(dplyr::mutate(
    base,
    selection_difference = 0.016
  ))
  expect_match(
    behind$title,
    "the best, random forest, had 2.0% higher log loss on 2022 to 2025"
  )
  switched <- leaderboard_verdict(dplyr::mutate(
    base,
    holdout_difference = -0.014,
    holdout_difference_upper = -0.002,
    verdict = "switch_candidate"
  ))
  expect_match(switched$title, "^Random forest beat the published model")
  expect_match(switched$title, "2.0% on 2026", fixed = TRUE)
  expect_match(switched$rule, "its own decision record")
  expect_error(leaderboard_verdict(dplyr::bind_rows(base, base)), "one task")
})

test_that("the leaderboard figures build from the tables", {
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ggiraph")
  skip_if_not_installed("forcats")
  draws <- board_draws(10L)
  cands <- read_candidates()
  board <- build_leaderboard(draws, world$probs, cands)
  by_class <- build_leaderboard(draws, world$probs, cands, grain = "class")
  p <- plot_leaderboard(board, select_forecast_candidate(board), "Data: test")
  expect_s3_class(p, "ggplot")
  expect_no_error(ggplot2::ggplot_build(p))
  expect_match(p$labels$title, "published model")
  # A candidate far behind leaves the axis and is named in the subtitle.
  far <- dplyr::mutate(
    board,
    difference = dplyr::if_else(
      candidate == "exit_additive",
      difference + 1,
      difference
    ),
    difference_upper = dplyr::if_else(
      candidate == "exit_additive",
      difference_upper + 1,
      difference_upper
    )
  )
  p_far <- plot_leaderboard(far, select_forecast_candidate(far), "Data: test")
  additive <- cands$label[cands$candidate == "exit_additive"]
  expect_false(additive %in% as.character(p_far$data$label))
  expect_match(
    p_far$labels$subtitle,
    paste0("Left off the scale: ", tolower(additive), ", "),
    fixed = TRUE
  )
  q <- plot_leaderboard_by_class(by_class, caption = "Data: test")
  expect_no_error(ggplot2::ggplot_build(q))
  expect_match(q$labels$title, "draft class|every class")
  expect_named(
    leaderboard_palette(),
    c("Published model", "Other candidate")
  )
})

test_that("the readers pull chosen candidates from a store, branch by branch", {
  skip_if_not_installed("targets")
  cands <- dplyr::filter(read_candidates(), .data$publish)
  grid <- build_forecast_fold_grid(world$task, cands)
  draws <- board_draws(5L)
  board <- build_leaderboard(draws, world$probs, cands)
  dir <- withr::local_tempdir()
  saveRDS(
    list(grid = grid, probs = world$probs, board = board),
    file.path(dir, "parts.rds")
  )
  withr::with_dir(dir, {
    targets::tar_script(
      {
        parts <- readRDS("parts.rds")
        list(
          targets::tar_target(forecast_fold_grid, parts$grid),
          targets::tar_target(
            forecast_fold_probs,
            parts$probs[
              parts$probs$draft_class == forecast_fold_grid$draft_class &
                parts$probs$candidate == forecast_fold_grid$candidate,
            ],
            pattern = map(forecast_fold_grid)
          ),
          targets::tar_target(forecast_leaderboard, parts$board)
        )
      },
      ask = FALSE
    )
    targets::tar_make(callr_function = NULL, reporter = "silent")
    got <- read_candidate_probs("exit_additive", store = "_targets")
    expect_setequal(unique(got$candidate), "exit_additive")
    expect_setequal(got$draft_class, world$task$classes)
    one <- read_candidate_probs("exit_additive", 2025L, store = "_targets")
    expect_identical(one$draft_class, 2025L)
    expect_identical(
      one$probs[[1]],
      world$probs$probs[[which(
        world$probs$candidate == "exit_additive" &
          world$probs$draft_class == 2025L
      )]]
    )
    # The published shape, for the exit-model figures.
    preds <- build_exit_model_predictions(
      world$task,
      got,
      candidate = "exit_additive"
    )
    expect_true("probability_drafted" %in% names(preds))
    expect_error(read_candidate_probs("nope", store = "_targets"), "nope")
    cut <- read_forecast_leaderboard("exit_additive", store = "_targets")
    expect_setequal(unique(cut$candidate), c("exit_additive", "exit_full"))
    expect_identical(
      nrow(read_forecast_leaderboard(store = "_targets")),
      nrow(board)
    )
    expect_error(read_forecast_leaderboard("nope", store = "_targets"), "nope")
  })
})
