# Modeling stage. The forecast ladder (F17, decisions 0058-0059) lives here:
# the risk set first, then the rungs; out-of-time evaluation only.

#' The forecast risk set
#'
#' The rows any forecast rung trains and scores on (decision 0058): the
#' `draft_eligible` player-seasons whose next-draft outcome is observed. One
#' row per player-season (the per-season hazard's unit), carried forward from
#' `model_table` with its features; `left_data` marks the rows whose player
#' vanished off the roster without an outcome (informative censoring), which
#' count as no entry but feed the censored sensitivity analysis. Players with
#' no recorded position are out (user decision 2026-12-16): the forecast does
#' not predict them, so they leave the risk set entirely rather than entering
#' it as an `(unknown)` position-group level.
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param person_season The model backbone (`person_season`), for
#'   `draft_eligible`.
#' @param outcomes The outcome table, for the observation flag and the
#'   end-of-season status.
#'
#' @return A tibble: the risk-set rows of `model_table` plus `left_data`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' risk <- build_forecast_risk_set(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' )
#' mean(risk$left_data)
#' }
build_forecast_risk_set <- function(model_table, person_season, outcomes) {
  check_columns(model_table, c("playerId", "season", "position_group"))
  check_columns(person_season, c("playerId", "season", "draft_eligible"))
  check_columns(
    outcomes,
    c(
      "playerId",
      "season",
      "outcome_observed_next_draft",
      "status_end_of_season"
    )
  )
  eligible <- person_season |>
    dplyr::select("playerId", "season", "draft_eligible") |>
    dplyr::filter(.data$draft_eligible %in% TRUE)
  observed <- outcomes |>
    dplyr::filter(.data$outcome_observed_next_draft %in% TRUE) |>
    dplyr::select("playerId", "season", "status_end_of_season")
  model_table |>
    dplyr::inner_join(eligible, by = c("playerId", "season")) |>
    dplyr::inner_join(observed, by = c("playerId", "season")) |>
    dplyr::mutate(left_data = .data$status_end_of_season == "left_data") |>
    dplyr::filter(
      !is.na(.data$position_group),
      .data$position_group != "Position not recorded"
    ) |>
    dplyr::select(-"status_end_of_season", -"draft_eligible")
}

#' The rolling-origin folds
#'
#' The out-of-time split (decision 0058, F26 timing rule 3): one fold per draft
#' class Y in `classes`; a fold's test rows are the risk-set rows whose next
#' draft is Y, its train rows the observed rows whose labels settled before Y
#' (`draft_year < Y`). A row never straddles: the split is on `draft_year`, so
#' each row belongs to exactly one class's test and trains every later fold.
#'
#' @param risk_set The risk set ([build_forecast_risk_set()]).
#' @param outcomes The outcome table, for `draft_year` and the observation
#'   flag.
#' @param classes Draft classes to score (default the 2022-2026 window of
#'   decision 0058).
#'
#' @return A tibble: `draft_class`, `role` (`train`/`test`), and the row keys
#'   `playerId`, `season`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' folds <- build_forecast_folds(
#'   load_fixture("forecast_risk_set"),
#'   load_fixture("outcomes")
#' )
#' table(folds$draft_class, folds$role)
#' }
build_forecast_folds <- function(risk_set, outcomes, classes = 2022:2026) {
  check_columns(risk_set, c("playerId", "season"))
  check_columns(
    outcomes,
    c("playerId", "season", "outcome_observed_next_draft", "draft_year")
  )
  stopifnot("`classes` must be numeric." = is.numeric(classes))
  years <- risk_set |>
    dplyr::inner_join(
      outcomes |>
        dplyr::filter(.data$outcome_observed_next_draft %in% TRUE) |>
        dplyr::select("playerId", "season", "draft_year"),
      by = c("playerId", "season")
    )
  dplyr::bind_rows(
    years |>
      dplyr::filter(.data$draft_year %in% .env$classes) |>
      dplyr::transmute(
        draft_class = .data$draft_year,
        role = "test",
        .data$playerId,
        .data$season
      ),
    years |>
      tidyr::crossing(draft_class = .env$classes) |>
      dplyr::filter(.data$draft_year < .data$draft_class) |>
      dplyr::transmute(
        .data$draft_class,
        role = "train",
        .data$playerId,
        .data$season
      )
  )
}

#' Score the naive baseline on the rolling-origin folds
#'
#' The baseline's out-of-time scores (issue #230, decision 0074): per fold and
#' rung, the logistic regression of the naive features is fitted on every row
#' whose label settled before the fold's class and scored on the class's own
#' risk-set rows — pooled and per position group — with log loss, calibration,
#' top-N precision and the predicted-entrant count against the class's real
#' total. The draft-round rung is scored one-vs-rest so the later rung models
#' reuse the machinery. Each rung also carries an across-folds row
#' (`draft_class` NA): the mean of its fold scores, the counts summed.
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param person_season The model backbone (`person_season`).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param classes Draft classes to score (default 2022-2026).
#'
#' The scored rows of the forecast folds
#'
#' The assembly the exit model shares: the risk set joined to the response and
#' to each fold's train/test role, so every scored row knows which draft class
#' it trains and which it tests (decision 0076).
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param person_season The model backbone (`person_season`).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param classes Draft classes to score.
#'
#' @return One row per risk-set row × fold, with the naive features, the
#'   end-of-season status, `draft_class` and `role`.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' folded <- forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' )
#' table(folded$draft_class, folded$role)
#' }
forecast_folded_rows <- function(
  model_table,
  person_season,
  outcomes,
  classes = 2022:2026
) {
  risk_set <- build_forecast_risk_set(model_table, person_season, outcomes)
  labels <- outcomes |>
    dplyr::semi_join(risk_set, by = c("playerId", "season")) |>
    dplyr::select(
      "playerId",
      "season",
      "person_identifier",
      "draft_year",
      "eligible_season_index",
      "status_end_of_season"
    )
  scored <- risk_set |>
    dplyr::inner_join(labels, by = c("playerId", "season"))
  folds <- build_forecast_folds(risk_set, outcomes, classes)
  # One join, not sixty: each scored row carries its train/test role per fold.
  scored |>
    dplyr::inner_join(folds, by = c("playerId", "season"))
}

#' Contract for the forecast risk set
#'
#' The risk set (F17, decision 0058) is exactly the observed, draft-eligible
#' subset of the model table: its row count matches `outcomes` filtered to
#' `draft_eligible` and `outcome_observed_next_draft`, every row keys into
#' `model_table`, and the `left_data` censoring flag is populated.
#'
#' @param risk_set The risk set ([build_forecast_risk_set()]).
#' @param model_table The feature table ([build_model_table()]).
#' @param person_season The model backbone (`person_season`).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_forecast_risk_set(
#'   load_fixture("forecast_risk_set"),
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_forecast_risk_set <- function(
  risk_set,
  model_table,
  person_season,
  outcomes,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  expected <- dplyr::collect(person_season) |>
    dplyr::filter(.data$draft_eligible %in% TRUE) |>
    dplyr::select("playerId", "season") |>
    dplyr::inner_join(
      dplyr::collect(outcomes) |>
        dplyr::filter(.data$outcome_observed_next_draft %in% TRUE) |>
        dplyr::select("playerId", "season"),
      by = c("playerId", "season")
    ) |>
    # The risk set drops players with no recorded position (decision 0074).
    dplyr::inner_join(
      dplyr::collect(model_table) |>
        dplyr::filter(
          !is.na(.data$position_group),
          .data$position_group != "Position not recorded"
        ) |>
        dplyr::select("playerId", "season"),
      by = c("playerId", "season")
    ) |>
    nrow()
  keyed <- nrow(dplyr::anti_join(
    risk_set,
    model_table,
    by = c("playerId", "season")
  ))
  checked <- tibble::tibble(
    check = c(
      "row_count_matches_outcomes",
      "keys_in_model_table",
      "left_data_populated"
    ),
    ok = c(
      nrow(risk_set) == expected,
      keyed == 0L,
      !any(is.na(risk_set$left_data))
    )
  )
  agent <- pointblank::create_agent(checked, label = "forecast_risk_set") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "forecast_risk_set", stop_on_fail)
}

# ---- the exit model (stage 1, F17, decision 0076) --------------------------
# One joint forecast per draft-eligible season over the five mutually exclusive
# end-of-season states, refit in the same family the baseline is scored in.

#' The states a draft-eligible season ends in
#'
#' The stage-1 response (decision 0076): what happened to the player at the
#' end of the season, one mutually exclusive state per row. `continuing` is
#' the reference state (he stayed); the other four are exits. `censored` is
#' right-censoring (his next draft has not happened), dropped from the
#' training and scoring rows rather than modelled as a class. `left_data` is
#' an exit state (he vanished off the roster), and the fit is also scored with
#' those rows dropped as a sensitivity.
#'
#' @return A character vector of the five states, `continuing` first.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' exit_states()
#' }
exit_states <- function() {
  c(
    "continuing",
    "drafted",
    "signed_undrafted_free_agent",
    "final_roster_season_without_national_football_league_entry",
    "left_data"
  )
}

#' The exit model's response rows
#'
#' Turns the folded rows into the stage-1 response (decision 0076): a `state`
#' factor over [exit_states()], with the `censored` rows dropped. A row whose
#' next draft has not happened cannot train or be scored, so it leaves rather
#' than entering as a class. Any value outside the five states plus
#' `censored` aborts instead of silently becoming `NA`.
#'
#' The design columns are encoded here, once, from the naive baseline's
#' feature set (decision 0074): team, conference tier, position group and
#' recruiting status with each missing value an explicit level (`(unknown)`,
#' or `absent` for recruiting) rather than a dropped row, a missing star
#' rating as 0, and the eligible-season clock in two forms. `season_factor`
#' pools level 5 and above (six has a handful of rows) and enters a model as
#' a categorical term; `season_index` is the same clock as a capped number.
#'
#' @param folded The folded rows ([forecast_folded_rows()]), carrying
#'   `status_end_of_season` and the risk-set feature columns.
#'
#' @return The folded rows without the censored ones, with the encoded
#'   feature columns, `season_index`, `season_factor` and the `state` factor.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' folded <- forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' )
#' table(build_exit_state_rows(folded)$state)
#' }
build_exit_state_rows <- function(folded) {
  if (!"status_end_of_season" %in% names(folded)) {
    cli::cli_abort(c(
      "{.fn build_exit_state_rows} needs {.val status_end_of_season}:",
      "i" = "Join the end-of-season status to the folded rows first."
    ))
  }
  status <- as.character(folded$status_end_of_season)
  states <- exit_states()
  unknown <- setdiff(unique(stats::na.omit(status)), c(states, "censored"))
  if (length(unknown)) {
    cli::cli_abort(c(
      "Unexpected end-of-season state{?s}: {.val {unknown}}.",
      "i" = "Add it to {.fn exit_states} (decision 0076) before scoring it."
    ))
  }
  check_columns(
    folded,
    c(
      "position_group",
      "recruiting_status",
      "hs_stars",
      "tier",
      "eligible_season_index",
      "team"
    )
  )
  keep <- status %in% states
  out <- folded[keep, , drop = FALSE]
  out$state <- factor(status[keep], levels = states)
  if (any(!keep)) {
    cli::cli_inform("Dropped {sum(!keep)} censored row{?s}.")
  }
  unknown <- "(unknown)"
  index <- pmin(as.numeric(out$eligible_season_index), 5)
  out$position_group <- tidyr::replace_na(out$position_group, unknown)
  out$team <- tidyr::replace_na(as.character(out$team), unknown)
  out$tier <- tidyr::replace_na(as.character(out$tier), unknown)
  out$recruiting_status <- tidyr::replace_na(out$recruiting_status, "absent")
  out$hs_stars <- dplyr::coalesce(as.numeric(out$hs_stars), 0)
  out$season_index <- index
  # Character, not factor, so each group's recipe sees only its own levels.
  out$season_factor <- as.character(factor(index, levels = 1:5))
  tibble::as_tibble(out)
}

#' The exit forecast task
#'
#' The stage-1 task of decision 0076 as a [forecast_task()]: the five
#' end-of-season states of [exit_states()] (`continuing` the reference), the
#' metrics of [exit_metrics()] with intervals on the log loss, calibration,
#' top-N precision and predicted exits, scored pooled and per position group,
#' resampled by person.
#'
#' @param rows The exit rows ([build_exit_state_rows()]), with `draft_class`
#'   and `role`.
#' @param classes The draft classes the folds cover.
#' @param min_group Position groups below this many training rows merge into
#'   `Other`.
#' @param min_fit_rows A group below this many rows is predicted at its
#'   training share.
#'
#' @return A `cfb_forecast_task` with id `exit`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' exit_task(rows)$folds
#' }
exit_task <- function(
  rows,
  classes = 2022:2026,
  min_group = 1000L,
  min_fit_rows = 50L
) {
  check_columns(rows, c("state", "draft_class", "role"))
  forecast_task(
    "exit",
    rows,
    response = "state",
    levels = exit_states(),
    classes = classes,
    metrics = exit_metrics,
    interval_metrics = c(
      "log_loss",
      "calibration_intercept",
      "calibration_slope",
      "top_n_precision",
      "predicted_exits"
    ),
    score_by = "position_group",
    cluster = "person_identifier",
    min_group = min_group,
    min_fit_rows = min_fit_rows,
    summary_metrics = exit_summary_metrics,
    primary = "joint_log_loss"
  )
}

#' The exit leaderboard's metrics from one fold's metric rows
#'
#' Decision 0087's three numbers, read off [exit_metrics()]: the joint log loss
#' (primary), the calibration slope of the `drafted` state and the top-N
#' precision of the NFL-entry ranking.
#'
#' @param metric_rows One fold's [exit_metrics()] rows.
#'
#' @return A named numeric vector: `joint_log_loss`,
#'   `drafted_calibration_slope` and `entry_top_n_precision`.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' probs <- tibble::tibble(
#'   continuing = c(0.6, 0.2), drafted = c(0.3, 0.1),
#'   signed_undrafted_free_agent = c(0.1, 0.1),
#'   final_roster_season_without_national_football_league_entry = c(0, 0.5),
#'   left_data = c(0, 0.1)
#' )
#' exit_summary_metrics(exit_metrics(probs, c("drafted", "continuing")))
#' }
exit_summary_metrics <- function(metric_rows) {
  pick <- function(column, event) {
    value <- metric_rows[[column]][metric_rows$event == event]
    if (length(value) == 1L) value else NA_real_
  }
  c(
    joint_log_loss = pick("log_loss", "joint"),
    drafted_calibration_slope = pick("calibration_slope", "drafted"),
    entry_top_n_precision = pick(
      "top_n_precision",
      "national_football_league_entry"
    )
  )
}

#' One fold's exit-model metrics, per event
#'
#' The stage-1 metrics of decision 0076 on one fold's scored rows: the joint
#' multinomial log loss (on the `joint` row), each state's predicted exits
#' against the real count and the calibration of its probability, and the
#' entry ranking (`drafted` plus `signed_undrafted_free_agent`) scored top-N
#' with N the real entrant count. Metrics that do not apply to a row are `NA`,
#' never a fabricated number.
#'
#' @param probs The predicted state probabilities ([predict_candidate()]).
#' @param observed The observed `state` factor.
#'
#' @return A tibble, one row per state plus the entry ranking and `joint`.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' probs <- tibble::tibble(
#'   continuing = c(0.6, 0.2), drafted = c(0.3, 0.1),
#'   signed_undrafted_free_agent = c(0.1, 0.1),
#'   final_roster_season_without_national_football_league_entry = c(0, 0.5),
#'   left_data = c(0, 0.1)
#' )
#' exit_metrics(probs, c("drafted", "continuing"))
#' }
exit_metrics <- function(probs, observed) {
  states <- exit_states()
  obs <- as.character(observed)
  n <- nrow(probs)
  p <- as.matrix(probs)
  events <- c(states, "national_football_league_entry", "joint")
  out <- tibble::tibble(
    event = events,
    log_loss = NA_real_,
    calibration_intercept = NA_real_,
    calibration_slope = NA_real_,
    top_n = NA_real_,
    top_n_precision = NA_real_,
    true_positives = NA_real_,
    false_positives = NA_real_,
    false_negatives = NA_real_,
    true_negatives = NA_real_,
    predicted_exits = NA_real_,
    real_exits = NA_real_
  )
  for (i in seq_along(states)) {
    prob <- p[, states[i]]
    truth <- as.numeric(obs == states[i])
    cal <- logit_calibration(prob, truth)
    out$calibration_intercept[i] <- cal[1L]
    out$calibration_slope[i] <- cal[2L]
    out$predicted_exits[i] <- sum(prob)
    out$real_exits[i] <- sum(truth)
  }
  entry <- p[, "drafted"] + p[, "signed_undrafted_free_agent"]
  entry_truth <- as.numeric(
    obs %in% c("drafted", "signed_undrafted_free_agent")
  )
  cut <- order(-entry)[seq_len(min(sum(entry_truth), n))]
  hits <- sum(entry_truth[cut])
  row <- length(states) + 1L
  out$top_n[row] <- sum(entry_truth)
  out$top_n_precision[row] <- if (sum(entry_truth) < 1L) {
    NA_real_
  } else {
    mean(entry_truth[cut])
  }
  out$true_positives[row] <- hits
  out$false_positives[row] <- length(cut) - hits
  out$false_negatives[row] <- sum(entry_truth) - hits
  out$true_negatives[row] <- (n - sum(entry_truth)) - (length(cut) - hits)
  out$predicted_exits[row] <- sum(entry)
  out$real_exits[row] <- sum(entry_truth)
  p_obs <- p[cbind(seq_len(n), match(obs, states))]
  out$log_loss[nrow(out)] <- -mean(log(pmin(pmax(p_obs, 1e-8), 1)))
  out
}

#' The exit model's row-level predictions
#'
#' The scored test-fold rows of the shipped candidate (`exit_full`), one row
#' per player-season and draft class, carrying the observed state and the
#' probability of every state plus the combined NFL-entry probability. The
#' page derives its threshold curves and finer-grain views from these rows
#' rather than from a stored curve table (decision 0076); the censored rows of
#' an unfinished class are not published.
#'
#' @param task The exit task ([exit_task()]).
#' @param fold_fits The stacked fold fits ([fit_forecast_fold()]), carrying
#'   the probabilities.
#' @param candidate The candidate whose probabilities are published.
#'
#' @return A tibble, one row per `(playerId, season, draft_class)`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' task <- exit_task(rows, classes = 2024L, min_group = 1L, min_fit_rows = 5L)
#' grid <- build_forecast_fold_grid(task, read_candidates())
#' fits <- fit_forecast_fold(task, grid[1, ])
#' build_exit_model_predictions(task, fits)[1, c("playerId", "probability_drafted")]
#' }
build_exit_model_predictions <- function(
  task,
  fold_fits,
  candidate = "exit_full"
) {
  check_task(task)
  check_columns(fold_fits, c("draft_class", "candidate", "probs"))
  # The columns when no class has a fold to score (zero rows in).
  none <- tibble::tibble(
    playerId = character(),
    season = integer(),
    person_identifier = character(),
    draft_class = integer(),
    position_group = character(),
    status_end_of_season = character(),
    !!!stats::setNames(
      rep(list(double()), length(exit_states()) + 1L),
      paste0(
        "probability_",
        c(exit_states(), "national_football_league_entry")
      )
    )
  )
  scored <- purrr::map_dfr(task$classes, function(draft_class) {
    train <- fold_rows(task, draft_class, "train")
    test <- fold_rows(task, draft_class, "test")
    if (!nrow(train) || !nrow(test)) {
      return(NULL)
    }
    hit <- fold_fits$draft_class == draft_class &
      fold_fits$candidate == candidate
    if (sum(hit) != 1L) {
      cli::cli_abort(
        "No single fold fit for class {.val {draft_class}}, candidate {.val {candidate}}."
      )
    }
    probs <- fold_fits$probs[[which(hit)]]
    names(probs) <- paste0("probability_", names(probs))
    probs$probability_national_football_league_entry <-
      probs$probability_drafted + probs$probability_signed_undrafted_free_agent
    tibble::tibble(
      playerId = test$playerId,
      season = as.integer(test$season),
      person_identifier = test$person_identifier,
      draft_class = as.integer(draft_class),
      position_group = test$position_group,
      status_end_of_season = as.character(test$state)
    ) |>
      dplyr::bind_cols(probs)
  })
  if (nrow(scored)) scored else none
}

#' Contract for the exit model scores
#'
#' The stage-1 scores (decision 0076) cover every scored fold of both variants
#' and of the across-classes row, for every state plus the entry ranking and
#' the joint row. Intervals bracket their estimate, log losses are
#' non-negative, precisions stay between 0 and 1, the exits are non-negative,
#' and each scope's five state probabilities add up to the rows it scored.
#'
#' @param scores The scores ([summarise_candidate_scores()]).
#' @param classes The draft classes the folds cover.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_exit_scores(
#'   load_fixture("exit_model_scores"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_exit_scores <- function(
  scores,
  classes = 2022:2026,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  events <- c(exit_states(), "national_football_league_entry", "joint")
  variants <- c("full", "additive")
  fold_rows <- dplyr::filter(scores, !is.na(.data$draft_class))
  across_rows <- dplyr::filter(scores, is.na(.data$draft_class))
  expected <- length(classes) * length(variants) * length(events)
  # The state probabilities add up to the rows scored, which only holds per
  # fold: the across-classes row reports means and sums, not one class's size.
  state_rows <- scores |>
    dplyr::filter(.data$event %in% exit_states(), !is.na(.data$draft_class))
  blocked <- function(est, low, high) {
    ok <- !is.na(est) & !is.na(low) & !is.na(high)
    all(low[ok] <= est[ok] & est[ok] <= high[ok])
  }
  exit_sums <- state_rows |>
    dplyr::group_by(
      .data$draft_class,
      .data$variant,
      .data$scope,
      .data$position_group
    ) |>
    dplyr::summarise(
      exits = sum(.data$predicted_exits),
      n = dplyr::first(.data$n_test),
      .groups = "drop"
    )
  checked <- tibble::tibble(
    check = c(
      "fold_coverage",
      "across_coverage",
      "intervals_bracket_log_loss",
      "intervals_bracket_precision",
      "intervals_bracket_exits",
      "log_loss_nonnegative",
      "precision_in_unit",
      "exits_nonnegative",
      "states_sum_to_class"
    ),
    ok = c(
      nrow(dplyr::distinct(
        fold_rows,
        .data$draft_class,
        .data$variant,
        .data$event
      )) ==
        expected,
      nrow(dplyr::distinct(across_rows, .data$variant, .data$event)) ==
        length(variants) * length(events),
      blocked(
        scores$log_loss,
        scores$log_loss_ci_low,
        scores$log_loss_ci_high
      ),
      blocked(
        scores$top_n_precision,
        scores$top_n_precision_ci_low,
        scores$top_n_precision_ci_high
      ),
      blocked(
        scores$predicted_exits,
        scores$predicted_exits_ci_low,
        scores$predicted_exits_ci_high
      ),
      all(is.na(scores$log_loss) | scores$log_loss >= 0),
      all(
        is.na(scores$top_n_precision) |
          dplyr::between(scores$top_n_precision, 0, 1)
      ),
      all(is.na(scores$predicted_exits) | scores$predicted_exits >= 0),
      all(abs(exit_sums$exits - exit_sums$n) < 1e-6)
    )
  )
  agent <- pointblank::create_agent(checked, label = "exit_model_scores") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "exit_model_scores", stop_on_fail)
}

#' Contract for the exit model predictions
#'
#' The published row-level probabilities (decision 0076) are a distribution
#' per scored row: every probability is a number between 0 and 1, the five
#' states plus the entry probability are non-missing, the five states sum to
#' 1, one row exists per `(playerId, season, draft_class)`, every scored class
#' has rows and the observed state is one of the five (the censored rows of an
#' unfinished class are never published).
#'
#' @param predictions The predictions ([build_exit_model_predictions()]).
#' @param classes The draft classes the folds cover.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_exit_predictions(
#'   load_fixture("exit_model_predictions"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_exit_predictions <- function(
  predictions,
  classes = 2022:2026,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  states <- exit_states()
  columns <- paste0("probability_", states)
  probability <- as.matrix(predictions[columns])
  checked <- tibble::tibble(
    check = c(
      "columns_present",
      "probabilities_in_unit",
      "no_missing_probabilities",
      "states_sum_to_one",
      "keys_unique",
      "fold_coverage",
      "observed_state_in_set"
    ),
    ok = c(
      all(columns %in% names(predictions)),
      all(probability >= 0 & probability <= 1, na.rm = TRUE),
      !anyNA(probability),
      all(abs(rowSums(probability) - 1) < 1e-6),
      !anyDuplicated(predictions[c("playerId", "season", "draft_class")]),
      setequal(unique(predictions$draft_class), classes),
      all(predictions$status_end_of_season %in% states)
    )
  )
  agent <- pointblank::create_agent(
    checked,
    label = "exit_model_predictions"
  ) |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "exit_model_predictions", stop_on_fail)
}
