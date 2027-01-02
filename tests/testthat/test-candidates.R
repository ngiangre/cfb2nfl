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
  expect_identical(cands$candidate[1:2], c("exit_full", "exit_additive"))
  expect_identical(cands$engine[1:2], c("nnet", "nnet"))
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
    check_candidates(dplyr::mutate(cands, engine = "xgboost")),
    "Unknown engine"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, baseline = TRUE)),
    "exactly one baseline"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, baseline = FALSE)),
    "exactly one baseline"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, engine = "glmnet")),
    "needs"
  )
  expect_error(
    check_candidates(dplyr::mutate(
      cands,
      engine = "ranger",
      trees = 10L,
      min_n = 5L,
      seed = 1L
    )),
    "takes no interaction"
  )
  expect_error(
    check_candidates(dplyr::mutate(cands, formula = "state ~ ((")),
    "does not parse"
  )
  expect_error(check_candidates(dplyr::select(cands, -"formula")), "formula")
  expect_error(
    candidate_spec(dplyr::mutate(cands[1, ], engine = "xgboost")),
    "No specification"
  )
})

# One registry row per engine on the pooled design, settings as in decision
# 0087 (fewer trees, for speed).
engine_rows <- function() {
  base <- dplyr::mutate(
    read_candidates()[1, ],
    grouping = "pooled",
    baseline = FALSE,
    publish = FALSE,
    keep_fit = FALSE,
    formula = paste(
      "state ~ position_group + team + tier + recruiting_status + hs_stars +",
      "season_factor"
    )
  )
  dplyr::bind_rows(
    dplyr::mutate(base, candidate = "nnet_pooled", variant = "nnet_pooled"),
    dplyr::mutate(
      base,
      candidate = "lasso",
      variant = "lasso",
      engine = "glmnet",
      penalty = 0.0005,
      mixture = 1
    ),
    dplyr::mutate(
      base,
      candidate = "forest",
      variant = "forest",
      engine = "ranger",
      interaction = NA_character_,
      trees = 50L,
      min_n = 20L,
      seed = 7L
    ),
    dplyr::mutate(
      base,
      candidate = "null",
      variant = "null",
      engine = "null",
      interaction = NA_character_,
      formula = "state ~ hs_stars"
    )
  )
}

test_that("every engine builds its specification", {
  rows <- engine_rows()
  classes <- vapply(
    seq_len(nrow(rows)),
    \(i) class(candidate_spec(rows[i, ]))[1],
    character(1)
  )
  expect_identical(
    classes,
    c("multinom_reg", "multinom_reg", "rand_forest", "null_model")
  )
  expect_identical(candidate_spec(rows[2, ])$engine, "glmnet")
  expect_identical(candidate_spec(rows[3, ])$engine, "ranger")
})

test_that("every engine fits, predicts a distribution and does not fail", {
  skip_if_not_installed("glmnet")
  skip_if_not_installed("ranger")
  task <- world_task()
  train <- fold_rows(task, 2026L, "train")
  test <- fold_rows(task, 2026L, "test")
  rows <- engine_rows()
  for (i in seq_len(nrow(rows))) {
    fit <- suppressMessages(fit_candidate(train, rows[i, ], task))
    # One group: `pooled`, or `Other` on a world below `min_group`.
    expect_length(fit$fits, 1L)
    expect_identical(fit$fits[[1]]$kind, "workflow")
    probs <- predict_candidate(fit, test)
    expect_identical(names(probs), exit_states())
    expect_true(all(abs(rowSums(probs) - 1) < 1e-8))
  }
  # The null model is the training shares, whatever the row.
  null_fit <- suppressMessages(fit_candidate(train, rows[4, ], task))
  shares <- as.numeric(prop.table(table(train$state)))
  null_probs <- as.matrix(predict_candidate(null_fit, test))
  expect_equal(unname(null_probs[1, ]), shares)
  expect_equal(unname(null_probs[nrow(null_probs), ]), shares)
})

test_that("an engine that errors is a failed group, not a silent share", {
  skip_if_not_installed("glmnet")
  task <- world_task()
  bad <- dplyr::mutate(engine_rows()[2, ], penalty = -1)
  fold <- dplyr::mutate(
    build_forecast_fold_grid(task, bad)[2, ],
    seed_offset = 0L
  )
  fits <- suppressMessages(fit_forecast_fold(task, fold))
  expect_identical(fits$failed_groups, 1L)
})

test_that("a fold's fit is seeded by its row, not by the caller's stream", {
  task <- world_task()
  fold <- grid_row(task, 2026L, "additive")
  a <- withr::with_seed(1, suppressMessages(fit_forecast_fold(task, fold)))
  b <- withr::with_seed(99, suppressMessages(fit_forecast_fold(task, fold)))
  expect_identical(a$probs, b$probs)
  # The caller's stream is left where it was.
  withr::with_seed(5, {
    before <- .Random.seed
    suppressMessages(fit_forecast_fold(task, fold))
    expect_identical(.Random.seed, before)
  })
  expect_true(a$publish)
  expect_identical(a$failed_groups, 0L)
  expect_gte(a$fit_seconds, 0)
})

test_that("a description edit does not change a grid row", {
  task <- world_task()
  cands <- read_candidates()
  edited <- dplyr::mutate(cands, description = "reworded")
  expect_identical(
    build_forecast_fold_grid(task, cands),
    build_forecast_fold_grid(task, edited)
  )
  expect_false("description" %in% names(build_forecast_fold_grid(task, cands)))
})

test_that("an unpublished candidate is fitted but not given published scores", {
  task <- world_task()
  fold <- dplyr::mutate(grid_row(task, 2026L, "additive"), publish = FALSE)
  fits <- suppressMessages(fit_forecast_fold(task, fold))
  expect_false(fits$publish)
  expect_identical(nrow(fits$probs[[1]]), nrow(fold_rows(task, 2026L, "test")))
  expect_null(score_forecast_fold(task, fits, draws = 3L))
})

test_that("a candidate added to a registry copy fits with no code change", {
  skip_if_not_installed("glmnet")
  path <- withr::local_tempfile(fileext = ".yml")
  reg <- yaml::read_yaml(app_sys("models/candidates.yml"))
  n <- length(reg$candidates)
  lasso <- Filter(\(x) identical(x$engine, "glmnet"), reg$candidates)[[1]]
  extra <- utils::modifyList(
    lasso,
    list(
      candidate = "exit_lasso_wider",
      variant = "lasso_wider",
      label = "Lasso, more penalty",
      penalty = 0.005,
      formula = "state ~ position_group + hs_stars + season_index",
      interaction = "~"
    )
  )
  reg$candidates[[n + 1L]] <- extra
  yaml::write_yaml(reg, path)
  cands <- check_candidates(read_candidates(path))
  expect_identical(nrow(cands), n + 1L)
  task <- world_task()
  grid <- build_forecast_fold_grid(task, cands)
  expect_identical(nrow(grid), 2L * (n + 1L))
  expect_identical(grid$seed_offset, rep(seq_len(n + 1L) - 1L, 2L))
  fits <- suppressMessages(fit_forecast_fold(
    task,
    grid_row(task, 2025L, "lasso_wider", cands)
  ))
  expect_identical(fits$candidate, "exit_lasso_wider")
  expect_identical(fits$failed_groups, 0L)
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
  grid <- build_forecast_fold_grid(
    task,
    dplyr::filter(read_candidates(), .data$publish)
  )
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

test_that("an expensive row leaves the grid unless asked, and keeps the offsets", {
  task <- world_task()
  cands <- dplyr::mutate(
    read_candidates(),
    expensive = candidate == "exit_full"
  )
  full <- build_forecast_fold_grid(task, cands)
  cheap <- build_forecast_fold_grid(task, cands, expensive = FALSE)
  expect_setequal(unique(full$candidate), cands$candidate)
  expect_false("exit_full" %in% cheap$candidate)
  # A flagged-off row does not move the next one's seed.
  expect_identical(
    unique(cheap$seed_offset[cheap$candidate == "exit_additive"]),
    1L
  )
})

test_that("the registry's rows are append-only: the published two lead", {
  cands <- read_candidates()
  expect_identical(cands$candidate[1:2], c("exit_full", "exit_additive"))
  expect_identical(cands$candidate[cands$baseline], "exit_full")
  expect_identical(cands$variant[cands$publish], c("full", "additive"))
  expect_true(all(c("glmnet", "ranger", "null") %in% cands$engine))
  expect_false(anyNA(cands$label))
})
