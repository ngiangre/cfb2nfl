# The forecast risk set (F17, decision 0058): the observed, draft-eligible
# player-seasons the ladder trains and scores on.

test_that("build_forecast_risk_set keeps observed eligible seasons and flags left_data", {
  model_table <- tibble::tibble(
    playerId = c("1", "1", "2", "3"),
    season = c(2023L, 2024L, 2023L, 2023L),
    position_group = c("Quarterback", "Quarterback", "Line", NA)
  )
  person_season <- tibble::tibble(
    playerId = c("1", "1", "2", "3"),
    season = c(2023L, 2024L, 2023L, 2023L),
    draft_eligible = c(TRUE, TRUE, FALSE, TRUE)
  )
  outcomes <- tibble::tibble(
    playerId = c("1", "1", "2", "3", "4"),
    season = c(2023L, 2024L, 2023L, 2023L, 2023L),
    outcome_observed_next_draft = c(TRUE, FALSE, TRUE, TRUE, TRUE),
    status_end_of_season = c(
      "left_data",
      "continuing",
      "drafted",
      "continuing",
      "drafted"
    )
  )
  risk <- build_forecast_risk_set(model_table, person_season, outcomes)
  # Player 2 is not eligible, player 1's 2024 outcome is unobserved, and
  # player 3's position is not recorded (decision 0074): all out.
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
    position_group = c("Quarterback", NA)
  )
  person_season <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2023L,
    draft_eligible = TRUE
  )
  outcomes <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2023L,
    outcome_observed_next_draft = c(TRUE, FALSE),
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

synth_risk_set <- function(n = 400, seed = 1) {
  set.seed(seed)
  teams <- c("Alpha", "Bravo", "Charlie", "Delta")
  tibble::tibble(
    playerId = as.character(seq_len(n)),
    season = sample(2014:2025, n, TRUE),
    position_group = sample(
      c("Quarterback", "Running Back", "Line"),
      n,
      TRUE
    ),
    recruiting_status = sample(c("rated", "unrated", "absent"), n, TRUE),
    hs_stars = sample(c(NA, 2:5), n, TRUE, prob = c(0.3, rep(0.175, 4))),
    tier = sample(1:3, n, TRUE),
    team = sample(teams, n, TRUE),
    eligible_season_index = sample(1:4, n, TRUE),
    draft_eligible = TRUE,
    left_data = FALSE
  ) |>
    dplyr::arrange(.data$playerId, .data$season)
}

# The observed-outcome table the folds join: draft_year = season + 1, and the
# truth leans on stars and team so the fit has something to find.
synth_outcomes <- function(risk_set, seed = 2) {
  set.seed(seed)
  risk_set |>
    dplyr::mutate(
      draft_year = .data$season + 1L,
      outcome_observed_next_draft = .data$draft_year <= 2026L,
      status_end_of_season = "continuing",
      outcome_drafted_next_draft = dplyr::if_else(
        .data$outcome_observed_next_draft,
        (dplyr::coalesce(.data$hs_stars, 0L) >= 3L &
          .data$team %in% c("Alpha", "Bravo")) &
          runif(dplyr::n()) < 0.5,
        NA
      ),
      outcome_national_football_league_entry_next_draft = .data$outcome_drafted_next_draft,
      outcome_signed_undrafted_free_agent_next_draft = dplyr::if_else(
        .data$outcome_observed_next_draft,
        !(.data$outcome_drafted_next_draft %in% TRUE) &
          .data$team == "Charlie" &
          runif(dplyr::n()) < 0.4,
        NA
      ),
      outcome_draft_round_group_next_draft = dplyr::case_when(
        !.data$outcome_observed_next_draft ~ NA_character_,
        .data$outcome_drafted_next_draft %in% TRUE ~ "round_1",
        TRUE ~ "undrafted"
      )
    ) |>
    dplyr::select(-"left_data")
}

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

test_that("score_log_loss, fit_calibration and top_n_precision behave", {
  prob <- c(0.1, 0.4, 0.9)
  truth <- c(0, 0, 1)
  # Perfect predictions on a certain case lose nothing.
  expect_equal(score_log_loss(c(0, 0, 1), truth), 0, tolerance = 1e-7)
  expect_equal(score_log_loss(prob, truth), 0.2405, tolerance = 1e-3)
  # Calibration of a perfect forecast: slope 1, intercept 0.
  cal <- fit_calibration(prob, prob)
  expect_equal(cal$slope, 1, tolerance = 1e-6)
  expect_equal(cal$intercept, 0, tolerance = 1e-6)
  # Top-N with N the real events; NA when there is nothing to rank.
  expect_equal(top_n_precision(prob, truth), 1)
  expect_true(is.na(top_n_precision(prob, c(0, 0, 0))))
})

test_that("predict_naive_baseline scores unseen levels with coefficient 0", {
  train <- synth_risk_set(200) |>
    dplyr::mutate(truth = sample(0:1, 200, TRUE))
  fit <- fit_naive_baseline(train, rung = "drafted")
  reference <- attr(fit, "levels")$team[1L]
  # Echo, a team no training row ever named, must still score.
  new <- train[1:2, ]
  new$team <- "Echo"
  prob <- predict_naive_baseline(fit, new)
  expect_true(all(is.finite(prob)))
  expect_true(all(prob >= 0 & prob <= 1))
  # Coefficient 0: Echo scores exactly like the training reference level.
  new$team <- reference
  expect_equal(predict_naive_baseline(fit, new), prob)
  # And unlike a level the training data actually fitted.
  new$team <- attr(fit, "levels")$team[2L]
  expect_false(
    isTRUE(all.equal(predict_naive_baseline(fit, new), prob))
  )
})

test_that("build_naive_baseline_scores fits out of time and covers the rungs", {
  risk <- synth_risk_set(300)
  oc <- synth_outcomes(risk)
  scores <- build_naive_baseline_scores(
    dplyr::select(
      risk,
      -"draft_eligible",
      -"left_data",
      -"eligible_season_index"
    ),
    risk,
    oc,
    classes = 2024:2026
  )
  # Every rung has a row per fold, pooled and per position group.
  pooled <- dplyr::filter(scores, .data$scope == "pooled")
  expect_setequal(unique(scores$rung), forecast_rungs()$rung)
  expect_setequal(
    unique(pooled$draft_class[!is.na(pooled$draft_class)]),
    2024:2026
  )
  # The scored fold's rung label only rides test rows: counts match outcomes.
  one <- dplyr::filter(
    pooled,
    .data$rung == "drafted",
    .data$draft_class == 2025L
  )
  expected_n <- oc |>
    dplyr::filter(
      .data$draft_year == 2025L,
      .data$outcome_observed_next_draft %in% TRUE
    ) |>
    nrow()
  expect_equal(one$n_test, expected_n)
  expect_equal(one$real_entrants, one$n_events)
  # A real fit on synthetic signal beats chance: log loss below the base rate.
  expect_true(one$log_loss < -mean(0.5 * log(0.5) * 2))
  # The across-folds row pools the fold scores with NA draft_class.
  across <- dplyr::filter(pooled, is.na(.data$draft_class))
  expect_equal(nrow(across), length(unique(scores$rung)))
  # The position-group rows carry the groups that appear in the test folds.
  expect_setequal(
    unique(
      dplyr::filter(scores, .data$scope == "position_group")$position_group
    ),
    c("Quarterback", "Running Back", "Line")
  )
})

test_that("contract_forecast_scores checks coverage and metric ranges", {
  skip_if_not_installed("pointblank")
  risk <- synth_risk_set(200)
  oc <- synth_outcomes(risk)
  good <- build_naive_baseline_scores(
    dplyr::select(
      risk,
      -"draft_eligible",
      -"left_data",
      -"eligible_season_index"
    ),
    risk,
    oc,
    classes = 2024:2025
  )
  run <- function(scores) {
    pointblank::all_passed(
      contract_forecast_scores(
        scores,
        classes = 2024:2025,
        stop_on_fail = FALSE
      )
    )
  }
  expect_true(run(good))
  # A missing fold breaks coverage.
  expect_false(run(dplyr::filter(
    good,
    .data$draft_class != 2025L | is.na(.data$draft_class)
  )))
  # A probability out of range breaks precision.
  bad <- good
  bad$top_n_precision[1] <- 1.5
  expect_false(run(bad))
})
