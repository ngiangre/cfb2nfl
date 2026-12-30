# The exit model as a tidymodels workflow (decision 0079); the synthetic
# worlds come from helper-synth-forecast.R.

skip_if_not_installed("recipes")
skip_if_not_installed("parsnip")
skip_if_not_installed("workflows")
skip_if_not_installed("rsample")
skip_if_not_installed("yardstick")

wf_split <- function(rows, year = 2025L) {
  list(
    train = dplyr::filter(rows, .data$draft_year < year),
    test = dplyr::filter(rows, .data$draft_year == year)
  )
}

# The workflow reproduced the decision 0076 nnet fits to 1e-11 on the real
# 2022-2026 folds when it replaced them (decision 0079); these values freeze
# that baseline on the synthetic world.
test_that("the full and additive designs keep their baseline probabilities", {
  rows <- synth_exit_rows(800)
  s <- wf_split(rows)
  full <- suppressMessages(fit_exit_workflow(
    s$train,
    exit_formula("full"),
    interact = exit_interaction(),
    min_fit_rows = 20L
  ))
  add <- suppressMessages(fit_exit_workflow(
    s$train,
    exit_formula("additive"),
    min_fit_rows = 20L
  ))
  p_full <- predict_exit_workflow(full, s$test)
  p_add <- predict_exit_workflow(add, s$test)
  expect_snapshot_value(
    round(colMeans(as.matrix(p_full)), 4),
    style = "json2",
    tolerance = 1e-3
  )
  expect_snapshot_value(
    round(colMeans(as.matrix(p_add)), 4),
    style = "json2",
    tolerance = 1e-3
  )
  expect_snapshot_value(
    round(as.matrix(p_full)[1:5, ], 4),
    style = "json2",
    tolerance = 1e-3
  )
  expect_true(all(abs(rowSums(p_full) - 1) < 1e-8))
  expect_false(isTRUE(all.equal(p_full, p_add, tolerance = 1e-6)))
})

test_that("joint log loss from yardstick matches exit_metrics", {
  rows <- synth_exit_rows(800)
  s <- wf_split(rows)
  fit <- suppressMessages(fit_exit_workflow(
    s$train,
    exit_formula("full"),
    interact = exit_interaction(),
    min_fit_rows = 20L
  ))
  probs <- predict_exit_workflow(fit, s$test)
  ours <- exit_metrics(probs, s$test$state)
  ours <- ours$log_loss[ours$event == "joint"]
  truth <- s$test$state
  theirs <- yardstick::mn_log_loss_vec(
    factor(as.character(truth), levels = exit_states()),
    as.matrix(probs)
  )
  # exit_metrics clips at 1e-8 and yardstick at 1e-15; the loss only differs
  # where a probability is a hard zero for the observed state.
  expect_equal(theirs, ours, tolerance = 1e-3)
})

test_that("group rules: merge, constant share, and unseen levels", {
  rows <- synth_exit_rows(800)
  s <- wf_split(rows)
  merged <- suppressMessages(fit_exit_workflow(
    s$train,
    exit_formula("full"),
    interact = exit_interaction(),
    min_fit_rows = 20L
  ))
  expect_equal(unique(merged$groups$model_group), "Other")
  # A group under min_fit_rows is predicted at its training share.
  const <- suppressMessages(fit_exit_workflow(
    s$train,
    exit_formula(),
    min_fit_rows = 1e6L
  ))
  expect_true(all(vapply(const$fits, \(f) f$kind == "constant", logical(1))))
  p <- predict_exit_workflow(const, s$test)
  expect_equal(nrow(dplyr::distinct(p)), 1L)
  # An unseen team scores as the reference team, and a new group as Other.
  new <- s$test[1:4, ]
  new$team <- "Zulu"
  unseen <- predict_exit_workflow(merged, new)
  expect_true(all(abs(rowSums(unseen) - 1) < 1e-8))
  # ...which is the alphabetically first team the group trained on.
  new$team <- min(s$train$team)
  expect_equal(predict_exit_workflow(merged, new), unseen)
  other <- s$test[1:2, ]
  other$position_group <- "Long snapper"
  expect_true(all(is.finite(as.matrix(predict_exit_workflow(merged, other)))))
})

test_that("fit_exit_workflow validates its input and handles zero rows", {
  rows <- synth_exit_rows()
  expect_error(
    fit_exit_workflow(dplyr::select(rows, -"state"), exit_formula()),
    "state"
  )
  bad <- rows
  bad$hs_stars[1] <- NA
  # exit_model_frame fills NA stars with 0, so the guard sees none; a missing
  # required column is what aborts.
  expect_error(
    fit_exit_workflow(dplyr::select(rows, -"team"), exit_formula()),
    "team"
  )
  fit <- suppressMessages(fit_exit_workflow(
    rows,
    exit_formula(),
    min_fit_rows = 20L
  ))
  none <- predict_exit_workflow(fit, rows[0, ])
  expect_equal(names(none), exit_states())
  expect_equal(nrow(none), 0L)
})

test_that("the rset keeps every split out of time and disjoint", {
  rows <- synth_exit_rows(800)
  rows <- dplyr::bind_rows(
    dplyr::mutate(
      rows,
      draft_class = 2024L,
      role = dplyr::if_else(
        .data$draft_year < 2024L,
        "train",
        "test"
      )
    ),
    dplyr::mutate(
      rows,
      draft_class = 2025L,
      role = dplyr::if_else(
        .data$draft_year < 2025L,
        "train",
        "test"
      )
    )
  ) |>
    dplyr::filter(.data$draft_year <= .data$draft_class)
  folds <- exit_forecast_rset(rows)
  expect_s3_class(folds, "rset")
  expect_equal(folds$id, c("class_2024", "class_2025"))
  for (i in seq_len(nrow(folds))) {
    split <- folds$splits[[i]]
    train <- rsample::analysis(split)
    test <- rsample::assessment(split)
    expect_lt(max(train$draft_year), min(test$draft_class))
    expect_equal(
      nrow(dplyr::inner_join(
        train,
        test,
        by = c("playerId", "season", "draft_class")
      )),
      0L
    )
  }
  expect_error(exit_forecast_rset(dplyr::select(rows, -"role")), "role")
})

test_that("a group with two observed states scores every row", {
  rows <- synth_exit_rows(800)
  two <- dplyr::filter(
    rows,
    .data$state %in% c("continuing", "drafted")
  )
  s <- wf_split(two)
  new <- suppressMessages(fit_exit_workflow(
    s$train,
    exit_formula("full"),
    interact = exit_interaction(),
    min_fit_rows = 20L
  ))
  expect_equal(new$fits$Other$states, c("continuing", "drafted"))
  for (n in c(1L, 2L, nrow(s$test))) {
    p <- predict_exit_workflow(new, s$test[seq_len(n), ])
    expect_equal(nrow(p), n)
    expect_true(all(abs(rowSums(p) - 1) < 1e-8))
  }
  # The check is against the engine's own probabilities.
  engine <- workflows::extract_fit_engine(new$fits$Other$fit)
  baked <- recipes::bake(
    workflows::extract_recipe(new$fits$Other$fit),
    new_data = exit_workflow_frame(s$test)
  )
  expect_equal(
    predict_exit_workflow(new, s$test)$drafted,
    unname(stats::predict(engine, newdata = baked, type = "probs")),
    tolerance = 1e-8
  )
})

test_that("the formula is an argument, validated against the data", {
  rows <- synth_exit_rows(800)
  s <- wf_split(rows)
  expect_error(
    fit_exit_workflow(s$train, state ~ team + not_a_column),
    "not_a_column"
  )
  expect_error(fit_exit_workflow(s$train, ~team), "two-sided")
  expect_error(fit_exit_workflow(s$train, tier ~ team), "state")
  small <- suppressMessages(fit_exit_workflow(
    s$train,
    state ~ tier + hs_stars,
    min_fit_rows = 20L
  ))
  p <- predict_exit_workflow(small, s$test)
  expect_equal(names(p), exit_states())
  expect_true(all(abs(rowSums(p) - 1) < 1e-8))
  zero <- predict_exit_workflow(small, s$test[0, ])
  expect_equal(names(zero), names(p))
  expect_equal(nrow(zero), 0L)
})

test_that("the exit frames and metrics keep their columns on zero rows", {
  rows <- synth_exit_rows()
  for (f in list(exit_model_frame, exit_workflow_frame)) {
    empty <- f(rows[0, ])
    expect_identical(nrow(empty), 0L)
    expect_identical(names(empty), names(f(rows)))
  }
})

test_that("exit_metrics, exit_metrics_interval and build_exit_fold_scores keep their columns on zero rows", {
  probs <- tibble::tibble(
    continuing = c(0.6, 0.2, 0.1),
    drafted = c(0.3, 0.1, 0.7),
    signed_undrafted_free_agent = c(0.1, 0.1, 0.1),
    final_roster_season_without_national_football_league_entry = c(0, 0.5, 0.1),
    left_data = c(0, 0.1, 0)
  )
  observed <- c("drafted", "continuing", "drafted")
  person <- c("a", "b", "c")
  full <- exit_metrics(probs, observed)
  empty <- suppressWarnings(exit_metrics(probs[0, ], observed[0]))
  expect_identical(nrow(empty), nrow(full))
  expect_identical(names(empty), names(full))

  full_ci <- exit_metrics_interval(probs, observed, person, 9L)
  empty_ci <- suppressWarnings(
    exit_metrics_interval(probs[0, ], observed[0], person[0], 9L)
  )
  expect_identical(names(empty_ci), names(full_ci))

  test <- tibble::tibble(
    state = observed,
    person_identifier = person,
    position_group = c("QB", "QB", "WR")
  )
  full_scores <- build_exit_fold_scores(probs, test, test, 9L)
  empty_scores <- suppressWarnings(
    build_exit_fold_scores(probs[0, ], test[0, ], test[0, ], 9L)
  )
  expect_identical(names(empty_scores), names(full_scores))
})
