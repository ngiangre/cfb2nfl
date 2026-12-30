# The candidate registry and the stored fold fits (F30 Step 5, decision 0083).

skip_if_not_installed("recipes")
skip_if_not_installed("parsnip")
skip_if_not_installed("workflows")
skip_if_not_installed("butcher")

fold_rows <- function(classes = 2025:2026) {
  world <- synth_exit_world(900)
  mt <- synth_model_table(world$risk)
  build_exit_state_rows(forecast_folded_rows(
    mt,
    world$risk,
    world$outcomes,
    classes
  ))
}

test_that("the registry reads and its formulas are the exit designs", {
  cands <- read_candidates()
  expect_no_error(check_candidates(cands))
  expect_identical(cands$candidate, c("exit_full", "exit_additive"))
  expect_identical(
    deparse(candidate_formula(cands[1, ])),
    deparse(exit_formula("full"))
  )
  expect_identical(
    deparse(candidate_interaction(cands[1, ])),
    deparse(exit_interaction())
  )
  expect_null(candidate_interaction(cands[2, ]))
})

test_that("a bad registry row fails before any fit", {
  cands <- read_candidates()
  dup <- rbind(cands, cands[1, ])
  expect_error(check_candidates(dup), "twice")
  expect_error(
    check_candidates(dplyr::mutate(cands, task = "draft_round")),
    "Unknown task"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, grouping = "pooled")),
    "Unknown grouping"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, formula = "state ~ ((")),
    "does not parse"
  )
  expect_error(check_candidates(dplyr::select(cands, -"formula")), "formula")
})

test_that("a candidate added to a registry copy fits with no code change", {
  path <- withr::local_tempfile(fileext = ".yml")
  reg <- yaml::read_yaml(app_sys("models/candidates.yml"))
  extra <- reg$candidates[[2]]
  extra$candidate <- "exit_stars_only"
  extra$variant <- "stars_only"
  extra$formula <- "state ~ hs_stars + season_index"
  reg$candidates[[3]] <- extra
  yaml::write_yaml(reg, path)
  cands <- check_candidates(read_candidates(path))
  expect_identical(nrow(cands), 3L)
  rows <- fold_rows()
  fits <- suppressMessages(build_exit_fold_fit(
    rows,
    2025L,
    variants = c("additive", "stars_only"),
    min_fit_rows = 20L,
    candidates = cands
  ))
  expect_identical(fits$candidate, c("exit_additive", "exit_stars_only"))
  probs <- predict_exit_fold(rows, fits)
  expect_identical(
    nrow(probs$probs[[2]]),
    sum(rows$draft_class == 2025L & rows$role == "test")
  )
})

test_that("a stored fit names its training rows, all before the assessed class", {
  rows <- fold_rows()
  fits <- suppressMessages(build_exit_fold_fit(
    rows,
    2026L,
    variants = "additive",
    min_fit_rows = 20L
  ))
  fit <- fits$fit[[1]]
  expect_s3_class(fit, "cfb_exit_workflow")
  expect_identical(fit$candidate$candidate, "exit_additive")
  train <- dplyr::filter(
    rows,
    .data$draft_class == 2026L,
    .data$role == "train"
  )
  expect_identical(
    nrow(fit$train_rows),
    nrow(dplyr::distinct(train, .data$playerId, .data$season))
  )
  expect_true(all(train$draft_year < 2026L))
})

test_that("slimming a fit leaves its predictions unchanged", {
  rows <- fold_rows()
  train <- dplyr::filter(
    rows,
    .data$draft_class == 2026L,
    .data$role == "train"
  )
  test <- dplyr::filter(rows, .data$draft_class == 2026L, .data$role == "test")
  cand <- read_candidates()[2, ]
  fresh <- suppressMessages(fit_exit_workflow(
    train,
    candidate_formula(cand),
    spec = exit_model_spec(cand$penalty, cand$maxit),
    min_fit_rows = 20L
  ))
  slim <- suppressMessages(fit_candidate(train, cand, min_fit_rows = 20L))
  expect_identical(
    predict_exit_workflow(slim, test),
    predict_exit_workflow(fresh, test)
  )
  expect_lt(
    as.numeric(utils::object.size(slim)),
    as.numeric(utils::object.size(fresh))
  )
})

test_that("a class with no test rows has no fit", {
  rows <- fold_rows()
  fits <- build_exit_fold_fit(rows, 2031L, variants = "additive")
  expect_identical(nrow(fits), 0L)
  expect_identical(nrow(predict_exit_fold(rows, fits)), 0L)
})
