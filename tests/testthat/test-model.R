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
      person_identifier = .data$playerId,
      eligible_season_index = .data$eligible_season_index,
      outcome_observed_next_draft = .data$draft_year <= 2026L,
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
    # The exit model's response, set after the labels it reads.
    dplyr::mutate(
      status_end_of_season = dplyr::case_when(
        !.data$outcome_observed_next_draft ~ "censored",
        .data$outcome_drafted_next_draft %in% TRUE ~ "drafted",
        .data$outcome_signed_undrafted_free_agent_next_draft %in% TRUE ~
          "signed_undrafted_free_agent",
        stats::runif(dplyr::n()) < 0.05 ~ "left_data",
        stats::runif(dplyr::n()) < 0.5 ~ "continuing",
        TRUE ~ "final_roster_season_without_national_football_league_entry"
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

# ---- the exit model (stage 1, F17, decision 0076) --------------------------

synth_exit_world <- function(n = 600, seed = 1) {
  risk <- synth_risk_set(n, seed)
  list(risk = risk, outcomes = synth_outcomes(risk, seed + 1L))
}

synth_exit_rows <- function(n = 600, seed = 1) {
  world <- synth_exit_world(n, seed)
  world$risk |>
    dplyr::inner_join(
      dplyr::select(
        world$outcomes,
        "playerId",
        "season",
        "status_end_of_season",
        "draft_year"
      ),
      by = c("playerId", "season")
    ) |>
    build_exit_state_rows()
}

synth_model_table <- function(risk) {
  dplyr::select(risk, -"draft_eligible", -"left_data", -"eligible_season_index")
}

test_that("build_exit_state_rows drops censoring and labels the five states", {
  folded <- tibble::tibble(
    playerId = c("1", "1", "2", "3"),
    season = 2024L,
    status_end_of_season = c("continuing", "censored", "drafted", "left_data")
  )
  rows <- build_exit_state_rows(folded)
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

test_that("the exit model gives every row a distribution that sums to 1", {
  rows <- synth_exit_rows()
  train <- dplyr::filter(rows, .data$draft_year < 2025L)
  test <- dplyr::filter(rows, .data$draft_year == 2025L)
  # Every group is far below the merge threshold here, so the whole fit is one
  # Other group: the merge rule is what carries the fixtures.
  fit <- fit_exit_model(train, min_fit_rows = 20L)
  expect_equal(unique(fit$groups$model_group), "Other")
  probs <- predict_exit_model(fit, test)
  expect_equal(names(probs), exit_states())
  expect_true(all(abs(rowSums(probs) - 1) < 1e-8))
  expect_true(all(as.matrix(probs) >= 0 & as.matrix(probs) <= 1))
})

test_that("predict_exit_model scores unseen levels at the reference", {
  rows <- synth_exit_rows(800)
  train <- dplyr::filter(rows, .data$draft_year < 2025L)
  test <- dplyr::filter(rows, .data$draft_year == 2025L)
  fit <- fit_exit_model(train, min_fit_rows = 20L)
  new <- test[1:4, ]
  new$team <- "Zulu"
  unseen <- predict_exit_model(fit, new)
  expect_true(all(is.finite(as.matrix(unseen))))
  # A position group the fit never met lands on Other, not an error.
  other <- test[1:2, ]
  other$position_group <- "Long snapper"
  expect_true(all(is.finite(as.matrix(predict_exit_model(fit, other)))))
  # An unseen level scores as the fit's reference level, not another team.
  new$team <- fit$fits[["Other"]]$levels$team[1L]
  expect_equal(predict_exit_model(fit, new), unseen)
})

test_that("the additive variant fits and is not identical to the full one", {
  rows <- synth_exit_rows(800)
  train <- dplyr::filter(rows, .data$draft_year < 2025L)
  test <- dplyr::filter(rows, .data$draft_year == 2025L)
  full <- fit_exit_model(train, variant = "full", min_fit_rows = 20L)
  add <- fit_exit_model(train, variant = "additive", min_fit_rows = 20L)
  p_full <- predict_exit_model(full, test)
  p_add <- predict_exit_model(add, test)
  expect_true(all(abs(rowSums(p_add) - 1) < 1e-8))
  expect_false(isTRUE(all.equal(p_full, p_add, tolerance = 1e-6)))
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

test_that("build_exit_model_scores covers folds, variants, scopes and events", {
  world <- synth_exit_world(900)
  scores <- build_exit_model_scores(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes = 2025:2026,
    min_fit_rows = 20L,
    draws = 9L
  )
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
})

test_that("build_exit_model_predictions keys the scored rows", {
  world <- synth_exit_world(600)
  preds <- build_exit_model_predictions(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes = 2025:2026,
    min_fit_rows = 20L
  )
  expect_equal(
    anyDuplicated(preds[c("playerId", "season", "draft_class")]),
    0L
  )
  state_cols <- paste0("probability_", exit_states())
  expect_true(all(state_cols %in% names(preds)))
  expect_true(all(abs(rowSums(preds[state_cols]) - 1) < 1e-6))
  expect_true(all(preds$status_end_of_season %in% exit_states()))
  expect_true("probability_national_football_league_entry" %in% names(preds))
})

test_that("the exit contracts gate coverage, intervals and distributions", {
  skip_if_not_installed("pointblank")
  world <- synth_exit_world(600)
  scores <- build_exit_model_scores(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes = 2025:2026,
    min_fit_rows = 20L,
    draws = 5L
  )
  run <- function(x) {
    pointblank::all_passed(
      contract_exit_scores(x, classes = 2025:2026, stop_on_fail = FALSE)
    )
  }
  expect_true(run(scores))
  expect_false(run(dplyr::filter(scores, .data$variant == "full")))
  bad <- scores
  bad$predicted_exits_ci_low[1] <- bad$predicted_exits[1] + 10
  expect_false(run(bad))
  preds <- build_exit_model_predictions(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes = 2025:2026,
    min_fit_rows = 20L
  )
  run_preds <- function(x) {
    pointblank::all_passed(
      contract_exit_predictions(x, classes = 2025:2026, stop_on_fail = FALSE)
    )
  }
  expect_true(run_preds(preds))
  broken <- preds
  broken$probability_drafted[1] <- 0.9
  expect_false(run_preds(broken))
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
