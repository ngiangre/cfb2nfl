# The candidate registry and the stored fold fits (F30 Step 5, decision 0083).

skip_if_not_installed("recipes")
skip_if_not_installed("parsnip")
skip_if_not_installed("workflows")
skip_if_not_installed("butcher")

world_task <- function(classes = 2025:2026) {
  world <- synth_exit_world(900)
  rows <- build_exit_state_rows(forecast_folded_rows(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes
  ))
  exit_task(rows, classes = classes, min_fit_rows = 20L)
}

grid_row <- function(task, class, variant, candidates = read_candidates()) {
  grid <- build_forecast_fold_grid(task, candidates)
  grid[grid$draft_class == class & grid$variant == variant, ]
}

test_that("the registry reads and checks", {
  cands <- read_candidates()
  expect_no_error(check_candidates(cands))
  expect_identical(cands$candidate, c("exit_full", "exit_additive"))
  expect_identical(cands$engine, c("nnet", "nnet"))
  expect_identical(
    deparse(candidate_formula(cands[1, ])),
    "state ~ team + tier + recruiting_status + hs_stars + season_factor"
  )
  expect_s3_class(candidate_interaction(cands[1, ]), "formula")
  expect_null(candidate_interaction(cands[2, ]))
  expect_s3_class(candidate_spec(cands[1, ]), "multinom_reg")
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
    check_candidates(dplyr::mutate(cands, grouping = "conference")),
    "Unknown grouping"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, engine = "glmnet")),
    "Unknown engine"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, formula = "state ~ ((")),
    "does not parse"
  )
  expect_error(check_candidates(dplyr::select(cands, -"formula")), "formula")
  expect_error(
    candidate_spec(dplyr::mutate(cands[1, ], engine = "glmnet")),
    "No specification"
  )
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
  task <- world_task()
  grid <- build_forecast_fold_grid(task, cands)
  expect_identical(nrow(grid), 6L)
  expect_identical(grid$seed_offset, rep(0:2, 2L))
  fits <- suppressMessages(fit_forecast_fold(
    task,
    grid_row(task, 2025L, "stars_only", cands)
  ))
  expect_identical(fits$candidate, "exit_stars_only")
  expect_identical(
    nrow(fits$probs[[1]]),
    nrow(fold_rows(task, 2025L, "test"))
  )
})

test_that("a stored fit names its training rows, all before the assessed class", {
  task <- world_task()
  fits <- suppressMessages(fit_forecast_fold(
    task,
    grid_row(task, 2026L, "full")
  ))
  fit <- fits$fit[[1]]
  expect_s3_class(fit, "cfb_candidate_fit")
  expect_identical(fit$candidate$candidate, "exit_full")
  expect_identical(fit$task, "exit")
  train <- fold_rows(task, 2026L, "train")
  expect_identical(
    nrow(fit$train_rows),
    nrow(dplyr::distinct(train, .data$playerId, .data$season))
  )
  expect_true(all(train$draft_year < 2026L))
  # The stored probabilities are the stored fit's own predictions.
  expect_identical(
    predict_candidate(fit, fold_rows(task, 2026L, "test")),
    fits$probs[[1]]
  )
})

test_that("keep_fit false stores the probabilities but no fit", {
  task <- world_task()
  fits <- suppressMessages(fit_forecast_fold(
    task,
    grid_row(task, 2026L, "additive")
  ))
  expect_false(read_candidates()$keep_fit[2])
  expect_null(fits$fit[[1]])
  expect_identical(nrow(fits$probs[[1]]), nrow(fold_rows(task, 2026L, "test")))
})

test_that("slimming a fit leaves its predictions unchanged", {
  task <- world_task()
  train <- fold_rows(task, 2026L, "train")
  test <- fold_rows(task, 2026L, "test")
  cand <- read_candidates()[2, ]
  slim <- suppressMessages(fit_candidate(train, cand, task))
  # The unslimmed workflow for the same group, fitted directly.
  group <- names(slim$fits)[1]
  rows <- train[unique(all.vars(candidate_formula(cand)))]
  rows$state <- droplevels(rows$state)
  wf <- workflows::workflow() |>
    workflows::add_recipe(
      recipes::recipe(candidate_formula(cand), data = rows) |>
        recipes::step_novel(recipes::all_nominal_predictors()) |>
        recipes::step_dummy(recipes::all_nominal_predictors()) |>
        recipes::step_zv(recipes::all_predictors())
    ) |>
    workflows::add_model(candidate_spec(cand))
  fresh <- suppressWarnings(parsnip::fit(wf, data = rows))
  expect_equal(
    stats::predict(slim$fits[[group]]$fit, test, type = "prob"),
    stats::predict(fresh, test, type = "prob")
  )
  expect_lt(
    as.numeric(utils::object.size(slim$fits[[group]]$fit)),
    as.numeric(utils::object.size(fresh))
  )
})

test_that("a class with no test rows has no fit and no score", {
  task <- world_task()
  fold <- grid_row(task, 2026L, "additive")
  fold$draft_class <- 2031L
  fits <- fit_forecast_fold(task, fold)
  expect_identical(nrow(fits), 0L)
  expect_identical(names(fits), names(fit_forecast_fold(task, fold[0, ])))
  expect_null(score_forecast_fold(task, fits))
})

test_that("read_candidate_fit round-trips a stored fit and names what is missing", {
  skip_if_not_installed("targets")
  task <- world_task(2026L)
  grid <- build_forecast_fold_grid(task, read_candidates())
  fits <- suppressMessages(purrr::map_dfr(
    seq_len(nrow(grid)),
    \(i) fit_forecast_fold(task, grid[i, ])
  ))
  dir <- withr::local_tempdir()
  saveRDS(fits, file.path(dir, "fits.rds"))
  withr::with_dir(dir, {
    targets::tar_script(
      list(targets::tar_target(forecast_fold_fits, readRDS("fits.rds"))),
      ask = FALSE
    )
    targets::tar_make(callr_function = NULL, reporter = "silent")
    got <- read_candidate_fit("exit_full", 2026L, store = "_targets")
    expect_identical(
      predict_candidate(got, fold_rows(task, 2026L, "test")),
      fits$probs[[1]]
    )
    expect_error(read_candidate_fit("exit_full", 2019L, "_targets"), "2019")
    expect_error(read_candidate_fit("nope", 2026L, "_targets"), "nope")
    expect_error(
      read_candidate_fit("exit_additive", 2026L, "_targets"),
      "keep_fit"
    )
  })
})
