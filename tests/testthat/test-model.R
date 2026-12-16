# The forecast risk set (F17, decision 0058): the observed, draft-eligible
# player-seasons the ladder trains and scores on.

test_that("build_forecast_risk_set keeps observed eligible seasons and flags left_data", {
  model_table <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2023L, 2024L, 2023L)
  )
  person_season <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2023L, 2024L, 2023L),
    draft_eligible = c(TRUE, TRUE, FALSE)
  )
  outcomes <- tibble::tibble(
    playerId = c("1", "1", "2", "3"),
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
  # Player 2 is not eligible, player 1's 2024 outcome is unobserved.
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
    season = 2023L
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
