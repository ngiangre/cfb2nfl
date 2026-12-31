# The forecast risk set (F17, decision 0058): the observed, draft-eligible
# player-seasons the ladder trains and scores on.

test_that("build_forecast_risk_set keeps observed eligible seasons and flags left_data", {
  model_table <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2023L, 2024L, 2023L),
    position_group = c(
      "Quarterback",
      "Quarterback",
      "Position not recorded"
    )
  )
  person_season <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2023L, 2024L, 2023L),
    draft_eligible = c(TRUE, TRUE, TRUE)
  )
  outcomes <- tibble::tibble(
    playerId = c("1", "1", "2", "4"),
    season = c(2023L, 2024L, 2023L, 2023L),
    outcome_observed_next_draft = c(TRUE, FALSE, TRUE, TRUE),
    status_end_of_season = c(
      "left_data",
      "continuing",
      "drafted",
      "continuing"
    )
  )
  risk <- build_forecast_risk_set(model_table, person_season, outcomes)
  # Player 1's 2024 outcome is unobserved and player 2's position is not
  # recorded (decision 0074): only player 1's 2023 season remains.
  expect_equal(risk$playerId, "1")
  expect_equal(risk$season, 2023L)
  expect_true(risk$left_data)
  # The status column stays behind on outcomes; only the flag rides along.
  expect_false("status_end_of_season" %in% names(risk))
})

test_that("contract_forecast_risk_set checks the count, keys and flag", {
  skip_if_not_installed("pointblank")
  model_table <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2023L,
    position_group = c("Quarterback", "Position not recorded")
  )
  person_season <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2023L,
    draft_eligible = TRUE
  )
  outcomes <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2023L,
    outcome_observed_next_draft = c(TRUE, TRUE),
    status_end_of_season = c("drafted", "censored")
  )
  good <- build_forecast_risk_set(model_table, person_season, outcomes)
  run <- function(risk) {
    pointblank::all_passed(contract_forecast_risk_set(
      risk,
      model_table,
      person_season,
      outcomes,
      stop_on_fail = FALSE
    ))
  }
  expect_true(run(good))
  # A lost row breaks the count.
  expect_false(run(good[-1, ]))
  # A row off the model table grain breaks the keys.
  expect_false(run(dplyr::bind_rows(
    good,
    tibble::tibble(
      playerId = "9",
      season = 2023L,
      left_data = FALSE
    )
  )))
  # A missing censoring flag breaks the flag check.
  broken <- good
  broken$left_data[1] <- NA
  expect_false(run(broken))
})

# ---- folds, the naive baseline and the scores (issue #230, decision 0074) ----

test_that("build_forecast_folds splits on draft_year and no row straddles", {
  risk <- synth_risk_set(60)
  oc <- synth_outcomes(risk)
  folds <- build_forecast_folds(risk, oc)
  years <- dplyr::distinct(risk, .data$playerId, .data$season) |>
    dplyr::inner_join(
      dplyr::distinct(oc, .data$playerId, .data$season, .data$draft_year),
      by = c("playerId", "season")
    )
  # Every test row's draft class is its own draft_year.
  tests <- dplyr::filter(folds, .data$role == "test")
  check <- tests |>
    dplyr::inner_join(years, by = c("playerId", "season")) |>
    dplyr::filter(.data$draft_year <= 2026L)
  expect_equal(check$draft_class, check$draft_year)
  # A train row of fold Y always has draft_year < Y.
  trains <- dplyr::filter(folds, .data$role == "train") |>
    dplyr::inner_join(years, by = c("playerId", "season"))
  expect_true(all(trains$draft_year < trains$draft_class))
  # The 2026 fold's train set excludes the 2025-season rows (draft_year 2026).
  late <- trains |>
    dplyr::filter(.data$draft_class == 2026L, .data$draft_year >= 2026L)
  expect_equal(nrow(late), 0L)
})

test_that("build_forecast_folds leaves unobserved rows out of both sides", {
  risk <- tibble::tibble(
    playerId = c("1", "2"),
    season = c(2024L, 2025L)
  )
  oc <- tibble::tibble(
    playerId = c("1", "2"),
    season = c(2024L, 2025L),
    draft_year = c(2025L, 2026L),
    outcome_observed_next_draft = c(TRUE, FALSE)
  )
  folds <- build_forecast_folds(risk, oc)
  expect_false(any(folds$playerId == "2"))
})

# ---- the exit model (stage 1, F17, decision 0076) --------------------------

test_that("forecast_folded_rows keeps its columns on zero rows", {
  world <- synth_exit_world(300)
  mt <- synth_model_table(world$risk)
  full <- forecast_folded_rows(mt, world$risk, world$outcomes, 2025:2026)
  empty <- forecast_folded_rows(mt[0, ], world$risk, world$outcomes, 2025:2026)
  expect_gt(nrow(full), 0L)
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})

test_that("build_exit_state_rows drops censoring and labels the five states", {
  folded <- tibble::tibble(
    playerId = c("1", "1", "2", "3"),
    season = 2024L,
    status_end_of_season = c("continuing", "censored", "drafted", "left_data"),
    position_group = c("Quarterback", "Quarterback", NA, "Line"),
    recruiting_status = c("rated", "rated", NA, "absent"),
    hs_stars = c(3, 3, NA, 2),
    tier = c(1L, 1L, NA, 2L),
    eligible_season_index = c(1L, 2L, 7L, 3L),
    team = c("Alpha", "Alpha", NA, "Bravo")
  )
  rows <- build_exit_state_rows(folded)
  # Missing values become explicit levels; the clock caps at 5.
  expect_identical(rows$team, c("Alpha", "(unknown)", "Bravo"))
  expect_identical(rows$recruiting_status, c("rated", "absent", "absent"))
  expect_identical(rows$hs_stars, c(3, 0, 2))
  expect_identical(rows$season_factor, c("1", "5", "3"))
  expect_identical(rows$season_index, c(1, 5, 3))
  expect_error(
    build_exit_state_rows(dplyr::select(folded, -"team")),
    "team"
  )
  empty <- build_exit_state_rows(folded[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(rows))
  expect_identical(levels(empty$state), levels(rows$state))
  expect_equal(nrow(rows), 3L)
  expect_s3_class(rows$state, "factor")
  expect_equal(levels(rows$state), exit_states())
  expect_equal(
    as.character(rows$state),
    c("continuing", "drafted", "left_data")
  )
  # Every state in the data is one the model knows.
  expect_setequal(
    as.character(synth_exit_rows()$state),
    setdiff(exit_states(), "censored")
  )
  bad <- folded
  bad$status_end_of_season[1] <- "graduated"
  expect_error(build_exit_state_rows(bad), "Unexpected")
  expect_error(build_exit_state_rows(dplyr::select(
    folded,
    -status_end_of_season
  )))
})

test_that("exit_metrics reads the joint loss, the exits and the ranking", {
  probs <- tibble::tibble(
    continuing = c(0.6, 0.2, 0.1),
    drafted = c(0.3, 0.1, 0.7),
    signed_undrafted_free_agent = c(0.1, 0.1, 0.1),
    final_roster_season_without_national_football_league_entry = c(0, 0.5, 0.1),
    left_data = c(0, 0.1, 0)
  )
  observed <- c("drafted", "continuing", "drafted")
  out <- exit_metrics(probs, observed)
  expect_setequal(
    out$event,
    c(exit_states(), "national_football_league_entry", "joint")
  )
  # The joint loss is the mean of the observed states' own probabilities.
  expect_equal(
    out$log_loss[out$event == "joint"],
    -mean(log(c(0.3, 0.2, 0.7)))
  )
  # The five states' predicted exits add up to the rows scored.
  expect_equal(sum(out$predicted_exits[out$event %in% exit_states()]), 3)
  expect_equal(sum(out$real_exits[out$event %in% exit_states()]), 3)
  # The ranking puts the highest entry probability first.
  entry <- out[out$event == "national_football_league_entry", ]
  expect_equal(entry$top_n, 2)
  expect_equal(entry$top_n_precision, 1)
  expect_equal(entry$true_positives, 2)
})

test_that("the fold chain covers folds, variants, scopes and events", {
  run <- synth_forecast()
  scores <- run$scores
  expect_setequal(unique(scores$variant), c("full", "additive"))
  expect_setequal(
    unique(scores$event),
    c(exit_states(), "national_football_league_entry", "joint")
  )
  expect_setequal(
    unique(scores$draft_class[!is.na(scores$draft_class)]),
    2025:2026
  )
  # The across-classes row pools the folds.
  expect_equal(
    nrow(dplyr::filter(scores, is.na(.data$draft_class))),
    length(unique(scores$variant)) *
      length(unique(scores$scope)) *
      2L *
      length(unique(scores$event))
  )
  # Intervals bracket their estimate.
  ok <- !is.na(scores$log_loss_ci_low)
  expect_true(all(
    scores$log_loss_ci_low[ok] <= scores$log_loss[ok] &
      scores$log_loss[ok] <= scores$log_loss_ci_high[ok]
  ))
  # Scoring is seeded per fold: a rerun stores the same intervals.
  again <- purrr::map_dfr(
    seq_len(nrow(run$fits)),
    \(i) score_forecast_fold(run$task, run$fits[i, ], draws = 9L)
  )
  expect_identical(again, run$fold_scores)
  empty <- summarise_candidate_scores(run$fold_scores[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(scores))
})

test_that("build_exit_model_predictions keys the scored rows", {
  run <- synth_forecast(600)
  preds <- run$predictions
  expect_equal(
    anyDuplicated(preds[c("playerId", "season", "draft_class")]),
    0L
  )
  state_cols <- paste0("probability_", exit_states())
  expect_true(all(state_cols %in% names(preds)))
  expect_true(all(abs(rowSums(preds[state_cols]) - 1) < 1e-6))
  expect_true(all(preds$status_end_of_season %in% exit_states()))
  expect_true("probability_national_football_league_entry" %in% names(preds))
  # The published probabilities are the shipped candidate's fold probabilities.
  full <- run$fits[run$fits$candidate == "exit_full", ]
  expect_equal(
    preds$probability_drafted,
    unlist(lapply(full$probs, \(p) p$drafted))
  )
  none <- build_exit_model_predictions(
    exit_task(run$task$rows[0, ], classes = 2025:2026),
    run$fits[0, ]
  )
  expect_identical(nrow(none), 0L)
  expect_identical(names(none), names(preds))
  expect_error(
    build_exit_model_predictions(run$task, run$fits, candidate = "nope"),
    "No single fold fit"
  )
})

test_that("the exit contracts gate coverage, intervals and distributions", {
  skip_if_not_installed("pointblank")
  run <- synth_forecast(600, draws = 5L)
  scores <- run$scores
  check <- function(x) {
    pointblank::all_passed(
      contract_exit_scores(x, classes = 2025:2026, stop_on_fail = FALSE)
    )
  }
  expect_true(check(scores))
  expect_false(check(dplyr::filter(scores, .data$variant == "full")))
  bad <- scores
  bad$predicted_exits_ci_low[1] <- bad$predicted_exits[1] + 10
  expect_false(check(bad))
  preds <- run$predictions
  check_preds <- function(x) {
    pointblank::all_passed(
      contract_exit_predictions(x, classes = 2025:2026, stop_on_fail = FALSE)
    )
  }
  expect_true(check_preds(preds))
  broken <- preds
  broken$probability_drafted[1] <- 0.9
  expect_false(check_preds(broken))
})

test_that("contract_timing gates model terms on labels and accepts features", {
  skip_if_not_installed("pointblank")
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  ledger <- read_features()
  model_table <- load_fixture("model_table")
  outcomes <- load_fixture("outcomes")
  run <- function(features) {
    pointblank::all_passed(
      contract_timing(model_table, features, outcomes, stop_on_fail = FALSE)
    )
  }
  expect_true(run(ledger))
  # A term on a declared feature passes.
  accepted <- ledger
  accepted$model_terms <- tibble::tibble(
    term = "hs_rating",
    components = list("hs_rating"),
    form = "linear"
  )
  expect_true(run(accepted))
  # A term that reads a label fails: the forecast would read its own answer.
  leaked <- ledger
  leaked$model_terms <- tibble::tibble(
    term = "leak",
    components = list(c("hs_stars", "outcome_drafted_next_draft")),
    form = "interaction"
  )
  expect_false(run(leaked))
  # A term on a column nothing declares fails too.
  typo <- ledger
  typo$model_terms <- tibble::tibble(
    term = "typo",
    components = list("not_a_column"),
    form = "linear"
  )
  expect_false(run(typo))
})

test_that("logit_fit matches glm.fit, including where it falls back", {
  glm_coef <- function(x, y) {
    unname(suppressWarnings(
      stats::glm.fit(cbind(1, x), y, family = stats::binomial())$coefficients
    ))
  }
  set.seed(7)
  for (n in c(30, 500, 5000)) {
    x <- stats::rnorm(n, -2, 1.5)
    y <- stats::rbinom(n, 1, stats::plogis(0.3 + 0.8 * x))
    expect_equal(logit_fit(x, y), glm_coef(x, y), tolerance = 1e-8)
  }
  # Separable data and a fitted probability at the boundary use glm.fit.
  x <- c(-3, -2, -1, 1, 2, 3)
  y <- c(0, 0, 0, 1, 1, 1)
  expect_equal(logit_fit(x, y), glm_coef(x, y), tolerance = 1e-8)
  expect_equal(
    logit_fit(c(-18, -18, 18, 18, 0), c(0, 1, 0, 1, 1)),
    glm_coef(c(-18, -18, 18, 18, 0), c(0, 1, 0, 1, 1)),
    tolerance = 1e-8
  )
  expect_equal(logit_calibration(c(0.1, 0.2), c(0, 0)), c(NA_real_, NA_real_))
})
