# Fitting and predicting a candidate on the exit task (decisions 0079 and
# 0083); the synthetic worlds come from helper-synth-forecast.R.

skip_if_not_installed("recipes")
skip_if_not_installed("parsnip")
skip_if_not_installed("workflows")
skip_if_not_installed("rsample")
skip_if_not_installed("yardstick")

fit_on <- function(task, candidate) {
  suppressMessages(fit_candidate(
    fold_rows(task, task$classes, "train"),
    candidate,
    task
  ))
}

# The workflow reproduced the decision 0076 nnet fits to 1e-11 on the real
# 2022-2026 folds when it replaced them (decision 0079); these values freeze
# that baseline on the synthetic world, and the registry rows reproduce it.
test_that("the full and additive designs keep their baseline probabilities", {
  task <- synth_exit_task()
  test <- fold_rows(task, 2025L, "test")
  cands <- read_candidates()
  p_full <- predict_candidate(fit_on(task, cands[1, ]), test)
  p_add <- predict_candidate(fit_on(task, cands[2, ]), test)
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
  task <- synth_exit_task()
  test <- fold_rows(task, 2025L, "test")
  probs <- predict_candidate(fit_on(task, read_candidates()[1, ]), test)
  ours <- exit_metrics(probs, test$state)
  ours <- ours$log_loss[ours$event == "joint"]
  theirs <- yardstick::mn_log_loss_vec(
    factor(as.character(test$state), levels = exit_states()),
    as.matrix(probs)
  )
  # exit_metrics clips at 1e-8 and yardstick at 1e-15; the loss only differs
  # where a probability is a hard zero for the observed state.
  expect_equal(theirs, ours, tolerance = 1e-3)
})

test_that("group rules: merge, constant share, and unseen levels", {
  task <- synth_exit_task()
  train <- fold_rows(task, 2025L, "train")
  test <- fold_rows(task, 2025L, "test")
  merged <- fit_on(task, read_candidates()[1, ])
  expect_equal(unique(merged$groups$model_group), "Other")
  # A group under min_fit_rows is predicted at its training share.
  const <- fit_on(synth_exit_task(min_fit_rows = 1e6L), read_candidates()[1, ])
  expect_true(all(vapply(const$fits, \(f) f$kind == "constant", logical(1))))
  p <- predict_candidate(const, test)
  expect_equal(nrow(dplyr::distinct(p)), 1L)
  # An unseen team scores as the reference team, and a new group as Other.
  new <- test[1:4, ]
  new$team <- "Zulu"
  unseen <- predict_candidate(merged, new)
  expect_true(all(abs(rowSums(unseen) - 1) < 1e-8))
  # ...which is the alphabetically first team the group trained on.
  new$team <- min(train$team)
  expect_equal(predict_candidate(merged, new), unseen)
  other <- test[1:2, ]
  other$position_group <- "Long snapper"
  expect_true(all(is.finite(as.matrix(predict_candidate(merged, other)))))
})

test_that("fit_candidate validates its input and predicts zero rows", {
  task <- synth_exit_task(synth_exit_rows())
  train <- fold_rows(task, 2025L, "train")
  cand <- read_candidates()[2, ]
  expect_error(
    fit_candidate(dplyr::select(train, -"team"), cand, task),
    "team"
  )
  expect_error(fit_candidate(train, cand, list()), "forecast task")
  expect_error(fit_candidate(train, rbind(cand, cand), task), "one registry")
  bad <- train
  bad$hs_stars[1] <- NA
  expect_error(fit_candidate(bad, cand, task), "Missing values")
  fit <- suppressMessages(fit_candidate(train, cand, task))
  none <- predict_candidate(fit, train[0, ])
  expect_equal(names(none), exit_states())
  expect_equal(nrow(none), 0L)
  expect_error(predict_candidate(list(), train), "fit_candidate")
})

test_that("the out-of-time guard refuses a row drafted at or after its class", {
  task <- synth_exit_task()
  leaked <- fold_rows(task, 2025L, "train")
  leaked$draft_year[1] <- 2025L
  expect_error(
    fit_candidate(leaked, read_candidates()[2, ], task),
    "at or after"
  )
})

test_that("the rset keeps every split out of time and disjoint", {
  rows <- synth_exit_rows(800)
  rows <- dplyr::bind_rows(
    dplyr::mutate(
      rows,
      draft_class = 2024L,
      role = dplyr::if_else(.data$draft_year < 2024L, "train", "test")
    ),
    dplyr::mutate(
      rows,
      draft_class = 2025L,
      role = dplyr::if_else(.data$draft_year < 2025L, "train", "test")
    )
  ) |>
    dplyr::filter(.data$draft_year <= .data$draft_class)
  task <- exit_task(rows, classes = 2024:2025)
  expect_identical(task$folds$draft_class, 2024:2025)
  folds <- forecast_rset(task)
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
  expect_error(exit_task(dplyr::select(rows, -"role")), "role")
  expect_error(forecast_rset(rows), "forecast task")
})

test_that("a group with two observed states scores every row", {
  two <- dplyr::filter(
    synth_exit_rows(800),
    .data$state %in% c("continuing", "drafted")
  )
  task <- synth_exit_task(two)
  test <- fold_rows(task, 2025L, "test")
  new <- fit_on(task, read_candidates()[1, ])
  expect_equal(new$fits$Other$states, c("continuing", "drafted"))
  for (n in c(1L, 2L, nrow(test))) {
    p <- predict_candidate(new, test[seq_len(n), ])
    expect_equal(nrow(p), n)
    expect_true(all(abs(rowSums(p) - 1) < 1e-8))
  }
  # The check is against the engine's own probabilities.
  engine <- workflows::extract_fit_engine(new$fits$Other$fit)
  baked <- recipes::bake(
    workflows::extract_recipe(new$fits$Other$fit),
    new_data = test
  )
  expect_equal(
    predict_candidate(new, test)$drafted,
    unname(stats::predict(engine, newdata = baked, type = "probs")),
    tolerance = 1e-8
  )
})

test_that("the formula is a registry field, validated against the data", {
  task <- synth_exit_task()
  train <- fold_rows(task, 2025L, "train")
  test <- fold_rows(task, 2025L, "test")
  expect_error(
    fit_candidate(train, synth_candidate("state ~ team + not_a_column"), task),
    "not_a_column"
  )
  expect_error(
    fit_candidate(train, synth_candidate("~ team"), task),
    "two-sided"
  )
  expect_error(
    fit_candidate(train, synth_candidate("tier ~ team"), task),
    "state"
  )
  small <- fit_on(task, synth_candidate("state ~ tier + hs_stars"))
  p <- predict_candidate(small, test)
  expect_equal(names(p), exit_states())
  expect_true(all(abs(rowSums(p) - 1) < 1e-8))
  zero <- predict_candidate(small, test[0, ])
  expect_equal(names(zero), names(p))
  expect_equal(nrow(zero), 0L)
})

test_that("two candidates through the same functions give comparable fits", {
  task <- synth_exit_task()
  test <- fold_rows(task, 2025L, "test")
  train <- fold_rows(task, 2025L, "train")
  a <- fit_on(task, read_candidates()[1, ])
  b <- fit_on(task, synth_candidate("state ~ team + hs_stars", id = "small"))
  expect_identical(class(a), class(b))
  sa <- score_candidate(predict_candidate(a, test), test, train, task, 0L)
  sb <- score_candidate(predict_candidate(b, test), test, train, task, 0L)
  expect_identical(names(sa), names(sb))
  expect_identical(b$candidate$candidate, "small")
  # The same candidate on another slice returns the same class.
  other <- synth_exit_task(synth_exit_rows(800, seed = 5))
  expect_s3_class(fit_on(other, read_candidates()[1, ]), "cfb_candidate_fit")
})

test_that("a pooled and a grouped candidate both score", {
  task <- synth_exit_task(min_group = 1L)
  test <- fold_rows(task, 2025L, "test")
  train <- fold_rows(task, 2025L, "train")
  grouped <- fit_on(task, read_candidates()[2, ])
  pooled <- fit_on(
    task,
    synth_candidate(read_candidates()$formula[2], grouping = "pooled")
  )
  expect_gt(length(grouped$fits), 1L)
  expect_identical(names(pooled$fits), "pooled")
  for (fit in list(grouped, pooled)) {
    scores <- score_candidate(
      predict_candidate(fit, test),
      test,
      train,
      task,
      0L
    )
    expect_true(all(c("pooled", "position_group") %in% scores$scope))
    joint <- scores$log_loss[scores$scope == "pooled" & scores$event == "joint"]
    expect_true(is.finite(joint))
  }
})

test_that("exit_metrics and score_candidate keep their columns on zero rows", {
  probs <- tibble::tibble(
    continuing = c(0.6, 0.2, 0.1),
    drafted = c(0.3, 0.1, 0.7),
    signed_undrafted_free_agent = c(0.1, 0.1, 0.1),
    final_roster_season_without_national_football_league_entry = c(0, 0.5, 0.1),
    left_data = c(0, 0.1, 0)
  )
  observed <- c("drafted", "continuing", "drafted")
  full <- exit_metrics(probs, observed)
  empty <- suppressWarnings(exit_metrics(probs[0, ], observed[0]))
  expect_identical(nrow(empty), nrow(full))
  expect_identical(names(empty), names(full))

  task <- synth_exit_task(synth_exit_rows())
  test <- tibble::tibble(
    state = factor(observed, levels = exit_states()),
    person_identifier = c("a", "b", "c"),
    position_group = c("QB", "QB", "WR")
  )
  full_scores <- score_candidate(probs, test, test, task, 9L)
  empty_scores <- suppressWarnings(
    score_candidate(probs[0, ], test[0, ], test[0, ], task, 9L)
  )
  expect_identical(names(empty_scores), names(full_scores))
  expect_error(score_candidate(probs[1, ], test, test, task), "same rows")
})

test_that("build_exit_state_rows encodes the design columns", {
  rows <- synth_exit_rows()
  expect_false(anyNA(rows$hs_stars))
  expect_true(all(rows$season_factor %in% as.character(1:5)))
  expect_identical(
    rows$season_index,
    pmin(as.numeric(rows$eligible_season_index), 5)
  )
  expect_type(rows$team, "character")
})
