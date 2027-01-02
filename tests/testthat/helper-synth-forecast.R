# Synthetic forecast worlds shared by the model tests.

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
        "draft_year",
        "person_identifier"
      ),
      by = c("playerId", "season")
    ) |>
    build_exit_state_rows()
}

synth_model_table <- function(risk) {
  dplyr::select(risk, -"draft_eligible", -"left_data", -"eligible_season_index")
}

# A one-class exit task over synthetic exit rows: train on drafts before
# `year`, test on the class itself (the out-of-time split of one fold).
synth_exit_task <- function(
  rows = synth_exit_rows(800),
  year = 2025L,
  min_fit_rows = 20L,
  min_group = 1000L
) {
  rows <- rows |>
    dplyr::filter(.data$draft_year <= year) |>
    dplyr::mutate(
      draft_class = year,
      role = dplyr::if_else(.data$draft_year < year, "train", "test")
    )
  exit_task(
    rows,
    classes = year,
    min_group = min_group,
    min_fit_rows = min_fit_rows
  )
}

# A registry row with its design replaced, as a new candidate would be.
synth_candidate <- function(
  formula,
  interaction = NA_character_,
  grouping = "position_group",
  id = "exit_test"
) {
  dplyr::mutate(
    read_candidates()[1, ],
    candidate = .env$id,
    variant = .env$id,
    formula = .env$formula,
    interaction = .env$interaction,
    grouping = .env$grouping
  )
}

# The pipeline's fold chain on a synthetic world: task, grid, one fit and one
# score per branch, then the published scores and predictions.
synth_forecast <- function(
  n = 900,
  classes = 2025:2026,
  draws = 9L,
  candidates = dplyr::filter(read_candidates(), .data$publish)
) {
  world <- synth_exit_world(n)
  rows <- build_exit_state_rows(forecast_folded_rows(
    synth_model_table(world$risk),
    world$risk,
    world$outcomes,
    classes
  ))
  task <- exit_task(rows, classes = classes, min_fit_rows = 20L)
  grid <- build_forecast_fold_grid(task, candidates)
  fits <- suppressMessages(purrr::map_dfr(
    seq_len(nrow(grid)),
    \(i) fit_forecast_fold(task, grid[i, ])
  ))
  fold_scores <- purrr::map_dfr(
    seq_len(nrow(fits)),
    \(i) score_forecast_fold(task, fits[i, ], draws = draws)
  )
  list(
    task = task,
    grid = grid,
    fits = fits,
    fold_scores = fold_scores,
    scores = summarise_candidate_scores(fold_scores),
    predictions = build_exit_model_predictions(task, fits)
  )
}
