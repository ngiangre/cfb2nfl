# Modeling stage. The forecast ladder (F17, decisions 0058-0059) lives here:
# the risk set first, then the rungs; out-of-time evaluation only.

#' Placeholder draft model
#'
#' A stand-in for the modeling stage: records the shape of the modeling table so
#' the pipeline runs end-to-end and the report/site have something to display.
#' Replace with the real explanatory + predictive models (VISION §5).
#'
#' @param model_table The feature table (draft-eligible player-seasons).
#' @param outcomes The outcome table; `model_table` carries no labels, so the
#'   placeholder's draft rate reads `outcome_drafted_next_draft` here.
#'
#' @return A `cfb_model_stub` list with `n_rows`, `n_features`, `features`
#'   (the column names) and `draft_rate` (the mean of
#'   `outcome_drafted_next_draft`); no model is fit yet.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' fit <- fit_draft_model(
#'   example_target("model_table"),
#'   example_target("outcomes")
#' )
#' fit$n_rows
#' fit$draft_rate
#' }
fit_draft_model <- function(model_table, outcomes) {
  cli::cli_inform(
    "Model stage is a placeholder (decision 0004); no model is fit yet."
  )
  structure(
    list(
      n_rows = nrow(model_table),
      n_features = ncol(model_table),
      features = names(model_table),
      draft_rate = mean(outcomes$outcome_drafted_next_draft, na.rm = TRUE)
    ),
    class = "cfb_model_stub"
  )
}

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
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' mean(risk$left_data)
#' }
build_forecast_risk_set <- function(model_table, person_season, outcomes) {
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

#' The forecast rungs
#'
#' The ladder's outcomes (decision 0058) as one row per scored rung: the label
#' column on `outcomes` and, for the draft-round rung's strata, the round group
#' scored one-vs-rest. The round groups are `round_1`, `rounds_2_to_3`,
#' `rounds_4_to_7` and `undrafted`; the entry rungs are binary.
#'
#' @return A tibble with `rung`, `label` and `positive`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' forecast_rungs()
#' }
forecast_rungs <- function() {
  tibble::tibble(
    rung = c(
      "drafted",
      "national_football_league_entry",
      "signed_undrafted_free_agent",
      "draft_round_1",
      "draft_round_rounds_2_to_3",
      "draft_round_rounds_4_to_7"
    ),
    label = c(
      "outcome_drafted_next_draft",
      "outcome_national_football_league_entry_next_draft",
      "outcome_signed_undrafted_free_agent_next_draft",
      rep("outcome_draft_round_group_next_draft", 3L)
    ),
    positive = c(
      NA_character_,
      NA_character_,
      NA_character_,
      "round_1",
      "rounds_2_to_3",
      "rounds_4_to_7"
    )
  )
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
#'   example_target("forecast_risk_set"),
#'   example_target("outcomes")
#' )
#' table(folds$draft_class, folds$role)
#' }
build_forecast_folds <- function(risk_set, outcomes, classes = 2022:2026) {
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

#' The naive baseline's feature frame
#'
#' The fan-heuristic features of decision 0058 plus the team (user decision
#' 2026-12-16, issue #230): position group, recruiting stars with the
#' recruiting status (`rated`/`unrated`/`absent`) as a category, the season's
#' conference tier, the eligible-season index and the team as a plain
#' categorical. Stars are 0 when no rating exists, so the status factor carries
#' the unrated distinction; missing tiers become an explicit `(unknown)` level,
#' never silently dropped rows (position-less players never reach the frame —
#' the risk set drops them, decision 0074). Tier stays beside team even
#' though team nests it: the tier is the reader-facing form of the same fact.
#'
#' @param risk_set The scored risk-set rows to encode: the risk set with the
#'   labels joined, so `eligible_season_index` rides along.
#'
#' @return A tibble with the encoded feature columns.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' scored <- dplyr::left_join(
#'   example_target("forecast_risk_set"),
#'   example_target("outcomes")[c("playerId", "season", "eligible_season_index")],
#'   by = c("playerId", "season")
#' )
#' naive_baseline_frame(scored)
#' }
naive_baseline_frame <- function(risk_set) {
  required <- c(
    "position_group",
    "recruiting_status",
    "hs_stars",
    "tier",
    "eligible_season_index",
    "team"
  )
  missing <- setdiff(required, names(risk_set))
  if (length(missing)) {
    cli::cli_abort(c(
      "{.fn naive_baseline_frame} needs {.val {missing}}:",
      "i" = "Score the risk set with its labels joined first."
    ))
  }
  unknown <- "(unknown)"
  tibble::tibble(
    position_group = tidyr::replace_na(risk_set$position_group, unknown),
    recruiting_status = tidyr::replace_na(
      risk_set$recruiting_status,
      "absent"
    ),
    hs_stars = dplyr::coalesce(as.numeric(risk_set$hs_stars), 0),
    tier = tidyr::replace_na(as.character(risk_set$tier), unknown),
    eligible_season_index = as.numeric(risk_set$eligible_season_index),
    team = tidyr::replace_na(risk_set$team, unknown)
  )
}

#' Fit the naive baseline
#'
#' One logistic regression of a rung's label on the naive features, fitted on
#' one fold's train rows. Every naive feature is categorical or a small
#' integer, so the fit collapses onto unique feature combinations — the same
#' coefficients as the row-wise fit at a fraction of the cost. The training
#' factor levels are stored so prediction can treat a later level as absent
#' (coefficient 0) rather than error.
#'
#' @param train The train rows, with the naive feature columns and the rung's
#'   `label` column already encoded as 0/1 (`truth`).
#' @param rung The rung name, for messages only.
#'
#' @return The fitted `glm` with `levels` (the training factor levels per
#'   feature) attached.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' scored <- dplyr::left_join(
#'   example_target("forecast_risk_set"),
#'   example_target("outcomes")[c(
#'     "playerId",
#'     "season",
#'     "eligible_season_index",
#'     "outcome_drafted_next_draft"
#'   )],
#'   by = c("playerId", "season")
#' )
#' fit <- fit_naive_baseline(
#'   dplyr::mutate(scored, truth = as.numeric(outcome_drafted_next_draft)),
#'   rung = "drafted"
#' )
#' names(fit$levels)
#' }
fit_naive_baseline <- function(train, rung = "drafted") {
  frame <- naive_baseline_frame(train)
  truth <- as.numeric(train$truth)
  factors <- vapply(frame, is.factor, logical(1)) |
    vapply(frame, is.character, logical(1))
  frame[] <- lapply(frame, function(x) if (is.character(x)) as.factor(x) else x)
  levels <- lapply(frame[factors], levels)
  # Every feature is categorical or a small integer, so the binomial
  # likelihood collapses onto unique feature combinations: the same
  # coefficients as the row-wise fit, at a fraction of the cost.
  agg <- frame |>
    dplyr::mutate(.events = truth, .trials = 1) |>
    dplyr::group_by(dplyr::across(-dplyr::all_of(c(".events", ".trials")))) |>
    dplyr::summarise(
      .events = sum(.data$.events),
      .trials = sum(.data$.trials),
      .groups = "drop"
    )
  fit <- suppressWarnings(
    stats::glm(
      stats::reformulate(
        names(frame),
        response = "cbind(.events, .trials - .events)"
      ),
      data = agg,
      family = stats::binomial()
    )
  )
  cli::cli_inform(
    "Fitted the {.val {rung}} naive baseline on {nrow(train)} row{?s}."
  )
  structure(fit, levels = levels, class = c("cfb_naive_baseline", class(fit)))
}

#' Predict from a fitted naive baseline
#'
#' Scores new rows with the fold's fitted baseline. A factor level the training
#' data never saw (a team that produced no entrants before the fold, a position
#' group that vanished) enters with coefficient 0: it is assigned to the
#' reference level, whose dummies are all zero, rather than erroring or
#' imputing another team's effect.
#'
#' @param fit The fitted baseline ([fit_naive_baseline()]).
#' @param new The rows to score, with the same feature columns as `train`.
#'
#' @return A numeric vector of entry probabilities.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' scored <- dplyr::left_join(
#'   example_target("forecast_risk_set"),
#'   example_target("outcomes")[c(
#'     "playerId",
#'     "season",
#'     "eligible_season_index",
#'     "outcome_drafted_next_draft"
#'   )],
#'   by = c("playerId", "season")
#' )
#' fit <- fit_naive_baseline(
#'   dplyr::mutate(scored, truth = as.numeric(outcome_drafted_next_draft)),
#'   rung = "drafted"
#' )
#' head(predict_naive_baseline(fit, scored))
#' }
predict_naive_baseline <- function(fit, new) {
  frame <- naive_baseline_frame(new)
  stored <- attr(fit, "levels")
  frame[names(stored)] <- Map(
    function(x, train_levels) {
      if (is.null(train_levels)) {
        return(x)
      }
      x <- as.character(x)
      seen <- x %in% train_levels
      x[!seen] <- train_levels[1L]
      factor(x, levels = train_levels)
    },
    frame[names(stored)],
    stored
  )
  as.numeric(stats::predict(fit, newdata = frame, type = "response"))
}

#' Forecast scoring metrics
#'
#' The three metrics of decision 0058's evaluation bar, on one fold's
#' probabilities: log loss, the logistic recalibration of a reliability curve
#' (intercept and slope of `logit(truth) ~ logit(prob)`) and top-N precision
#' with N the class's real entrants. A fold with no positive rows scores `NA`
#' precision and an unusable calibration.
#'
#' @param prob Predicted probabilities between 0 and 1.
#' @param truth The 0/1 truth.
#' @param n N for top-N precision (default the number of true events, the
#'   class's real entrants).
#'
#' @return `score_log_loss()` a number; `fit_calibration()` a list with
#'   `intercept` and `slope`; `top_n_precision()` a number.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' prob <- c(0.1, 0.4, 0.9)
#' truth <- c(0, 0, 1)
#' score_log_loss(prob, truth)
#' fit_calibration(prob, truth)$slope
#' top_n_precision(prob, truth)
#' }
score_log_loss <- function(prob, truth) {
  p <- pmin(pmax(prob, .Machine$double.eps), 1 - .Machine$double.eps)
  -mean(truth * log(p) + (1 - truth) * log(1 - p))
}

#' @rdname score_log_loss
#' @export
fit_calibration <- function(prob, truth) {
  eps <- .Machine$double.eps
  clip <- function(x) pmin(pmax(x, eps), 1 - eps)
  fit <- suppressWarnings(stats::glm(
    truth ~ stats::qlogis(clip(prob)),
    family = stats::binomial()
  ))
  list(
    intercept = unname(stats::coef(fit)[1L]),
    slope = unname(stats::coef(fit)[2L])
  )
}

#' @rdname score_log_loss
#' @export
top_n_precision <- function(prob, truth, n = sum(truth)) {
  if (n < 1L) {
    return(NA_real_)
  }
  chosen <- order(-prob)[seq_len(min(n, length(prob)))]
  mean(truth[chosen])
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
#' @return A tibble, one row per fold × rung × scope, with `n_train`, `n_test`,
#'   `n_events`, `log_loss`, `calibration_intercept`, `calibration_slope`,
#'   `top_n`, `top_n_precision`, `predicted_entrants` and `real_entrants`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' scores <- build_naive_baseline_scores(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' scores[scores$scope == "pooled", ]
#' }
build_naive_baseline_scores <- function(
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
      "draft_year",
      "eligible_season_index",
      dplyr::all_of(forecast_rungs()$label)
    )
  scored <- risk_set |>
    dplyr::inner_join(labels, by = c("playerId", "season"))
  folds <- build_forecast_folds(risk_set, outcomes, classes)
  # One join, not sixty: each scored row carries its train/test role per fold.
  folded <- scored |>
    dplyr::inner_join(folds, by = c("playerId", "season"))
  rungs <- forecast_rungs()
  one <- function(draft_class, rung_row) {
    fold <- folded |>
      dplyr::filter(.data$draft_class == .env$draft_class) |>
      dplyr::mutate(truth = rung_truth(.data, rung_row))
    train <- dplyr::filter(fold, .data$role == "train")
    test <- dplyr::filter(fold, .data$role == "test")
    fold_scores(train, test, draft_class, rung_row$rung)
  }
  grid <- tidyr::expand_grid(
    draft_class = classes,
    rung_row = seq_len(nrow(rungs))
  )
  per_fold <- purrr::pmap_dfr(grid, function(draft_class, rung_row) {
    one(draft_class, rungs[rung_row, ])
  })
  pooled <- per_fold |>
    dplyr::group_by(.data$rung, .data$scope, .data$position_group) |>
    dplyr::summarise(
      n_train = dplyr::first(.data$n_train),
      n_test = sum(.data$n_test),
      n_events = sum(.data$n_events),
      log_loss = mean(.data$log_loss),
      calibration_intercept = mean(.data$calibration_intercept),
      calibration_slope = mean(.data$calibration_slope),
      top_n = sum(.data$top_n),
      top_n_precision = mean(.data$top_n_precision),
      predicted_entrants = sum(.data$predicted_entrants),
      real_entrants = sum(.data$real_entrants),
      .groups = "drop"
    ) |>
    dplyr::mutate(draft_class = NA_integer_, .before = 1L)
  dplyr::bind_rows(per_fold, pooled) |>
    dplyr::arrange(.data$rung, .data$scope, .data$draft_class)
}

#' The rung's 0/1 truth per row of `scored`
#'
#' The label column as 0/1, one-vs-rest for the draft-round strata, NA where
#' the label is NA (censored).
#'
#' @param scored The scored risk-set rows, with the rung labels joined.
#' @param rung_row One row of [forecast_rungs()].
#'
#' @return A numeric 0/1 vector, one entry per row of `scored`.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' rows <- dplyr::tibble(outcome_drafted_next_draft = c(1, 0, NA))
#' rung_truth(rows, forecast_rungs()[1, ])
#' }
rung_truth <- function(scored, rung_row) {
  raw <- scored[[rung_row$label]]
  if (is.na(rung_row$positive)) {
    as.numeric(raw)
  } else {
    as.numeric(raw == rung_row$positive)
  }
}

#' One fold × rung's naive-baseline scores
#'
#' Fits the fold's baseline on `train` and scores `test` pooled and per
#' position group; NA metrics when the fold has too little data to fit.
#'
#' @param train The fold's train rows, with the naive features and `truth`.
#' @param test The fold's test rows, with the naive features and `truth`.
#' @param draft_class The fold's draft class.
#' @param rung The rung name.
#'
#' @return A tibble of scores, one row per scope.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' rows <- dplyr::tibble(
#'   position_group = "Quarterback",
#'   recruiting_status = "rated",
#'   hs_stars = 3,
#'   tier = 3,
#'   eligible_season_index = 2,
#'   team = "Alpha",
#'   truth = c(1, 0)
#' )
#' fold_scores(rows, rows, 2025L, "drafted")
#' }
fold_scores <- function(train, test, draft_class, rung) {
  fit <- tryCatch(fit_naive_baseline(train, rung = rung), error = function(e) {
    NULL
  })
  score_one <- function(rows) {
    if (is.null(fit) || !nrow(rows)) {
      return(empty_score(nrow(rows)))
    }
    prob <- predict_naive_baseline(fit, rows)
    truth <- rows$truth
    n <- sum(truth)
    cal <- tryCatch(fit_calibration(prob, truth), error = function(e) NULL)
    tibble::tibble(
      n_train = nrow(train),
      n_test = nrow(rows),
      n_events = n,
      log_loss = if (all(is.na(truth))) {
        NA_real_
      } else {
        score_log_loss(prob, truth)
      },
      calibration_intercept = if (is.null(cal)) NA_real_ else cal$intercept,
      calibration_slope = if (is.null(cal)) NA_real_ else cal$slope,
      top_n = n,
      top_n_precision = top_n_precision(prob, truth),
      predicted_entrants = sum(prob),
      real_entrants = n
    )
  }
  pooled <- score_one(test) |>
    dplyr::mutate(scope = "pooled", position_group = NA_character_)
  grouped <- test |>
    dplyr::mutate(
      position_group = tidyr::replace_na(.data$position_group, "(unknown)")
    )
  by_group <- purrr::imap_dfr(
    split(grouped, grouped$position_group),
    function(rows, group) {
      score_one(rows) |>
        dplyr::mutate(position_group = group, scope = "position_group")
    }
  )
  dplyr::bind_rows(pooled, by_group) |>
    dplyr::mutate(draft_class = draft_class, rung = rung, .before = 1L)
}

#' The score row of a fold that could not be scored
#'
#' @param n_test The scored row count to report.
#'
#' @return One row of NA metrics.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' empty_score(0L)
#' }
empty_score <- function(n_test) {
  tibble::tibble(
    n_train = NA_integer_,
    n_test = n_test,
    n_events = NA_real_,
    log_loss = NA_real_,
    calibration_intercept = NA_real_,
    calibration_slope = NA_real_,
    top_n = NA_real_,
    top_n_precision = NA_real_,
    predicted_entrants = NA_real_,
    real_entrants = NA_real_
  )
}

#' Contract for the naive baseline scores
#'
#' The baseline's out-of-time scores (issue #230, decision 0074) cover every
#' expected fold of each scored rung, with probabilities only ever entering as
#' the metrics they produce: log losses are non-negative (or `NA` where a fold
#' was too small to score), calibration slopes are finite, top-N precision
#' stays between 0 and 1 and the predicted-entrant counts are non-negative.
#'
#' @param scores The scores ([build_naive_baseline_scores()]).
#' @param classes The draft classes the folds cover.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_forecast_scores(
#'   example_target("naive_baseline_scores"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_forecast_scores <- function(
  scores,
  classes = 2022:2026,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  rungs <- forecast_rungs()$rung
  fold_rows <- dplyr::filter(scores, !is.na(.data$draft_class))
  pooled_rows <- dplyr::filter(scores, is.na(.data$draft_class))
  checked <- tibble::tibble(
    check = c(
      "fold_coverage",
      "pooled_coverage",
      "top_n_precision_in_unit",
      "log_loss_nonnegative",
      "calibration_slope_finite",
      "entrants_nonnegative"
    ),
    ok = c(
      nrow(dplyr::distinct(fold_rows, .data$rung, .data$draft_class)) ==
        length(rungs) * length(classes),
      nrow(dplyr::distinct(pooled_rows, .data$rung)) == length(rungs),
      all(
        is.na(scores$top_n_precision) |
          dplyr::between(scores$top_n_precision, 0, 1)
      ),
      all(is.na(scores$log_loss) | scores$log_loss >= 0),
      all(
        is.na(scores$calibration_slope) |
          is.finite(scores$calibration_slope)
      ),
      all(is.na(scores$predicted_entrants) | scores$predicted_entrants >= 0)
    )
  )
  agent <- pointblank::create_agent(checked, label = "naive_baseline_scores") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "naive_baseline_scores", stop_on_fail)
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
#'   example_target("forecast_risk_set"),
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes"),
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
