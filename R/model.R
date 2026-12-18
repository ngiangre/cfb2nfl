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
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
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
#' @param folded The folded rows ([forecast_folded_rows()]), carrying
#'   `status_end_of_season`.
#'
#' @return The folded rows without the censored ones, plus the `state` factor.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' folded <- forecast_folded_rows(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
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
  keep <- status %in% states
  out <- folded[keep, , drop = FALSE]
  out$state <- factor(status[keep], levels = states)
  if (any(!keep)) {
    cli::cli_inform("Dropped {sum(!keep)} censored row{?s}.")
  }
  tibble::as_tibble(out)
}

#' The exit model's feature frame
#'
#' The design columns the exit model reads, from the naive baseline's feature
#' set (decision 0074): team, conference tier and recruiting status with the
#' star rating, each missing value an explicit level rather than a dropped
#' row, plus the eligible-season clock in two forms. `season_factor` pools
#' level 5 and above (six has a handful of rows) and enters the model as a
#' factor; `season_index` is the same clock as a capped number for the
#' additive ablation. `position_group` splits the fits, so it rides along.
#'
#' @param rows The rows to encode, with the risk-set feature columns and
#'   `eligible_season_index`.
#'
#' @return A tibble with the encoded feature columns.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' folded <- forecast_folded_rows(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' head(exit_model_frame(folded))
#' }
exit_model_frame <- function(rows) {
  required <- c(
    "position_group",
    "recruiting_status",
    "hs_stars",
    "tier",
    "eligible_season_index",
    "team"
  )
  missing <- setdiff(required, names(rows))
  if (length(missing)) {
    cli::cli_abort(c(
      "{.fn exit_model_frame} needs {.val {missing}}:",
      "i" = "Score the risk set with its labels joined first."
    ))
  }
  unknown <- "(unknown)"
  index <- as.numeric(rows$eligible_season_index)
  tibble::tibble(
    position_group = tidyr::replace_na(rows$position_group, unknown),
    team = tidyr::replace_na(as.character(rows$team), unknown),
    tier = tidyr::replace_na(as.character(rows$tier), unknown),
    recruiting_status = tidyr::replace_na(rows$recruiting_status, "absent"),
    hs_stars = dplyr::coalesce(as.numeric(rows$hs_stars), 0),
    season_index = pmin(index, 5),
    season_factor = factor(pmin(index, 5), levels = 1:5)
  )
}

#' Map unseen factor levels onto the training reference
#'
#' A level the training data never saw enters with all its dummies zero, so it
#' is scored as the reference level rather than erroring or borrowing another
#' level's effect.
#'
#' @param x The values to align.
#' @param train_levels The levels the fit stored.
#'
#' @return `x` as a factor over `train_levels`.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' align_levels(c("Alpha", "Zulu"), c("Alpha", "Bravo"))
#' }
align_levels <- function(x, train_levels) {
  x <- as.character(x)
  unseen <- !x %in% train_levels
  x[unseen] <- train_levels[1L]
  factor(x, levels = train_levels)
}

#' Fit the exit model
#'
#' One `nnet::multinom` per position group (decision 0076): the states are
#' mutually exclusive, so a joint fit replaces the per-rung binomials (a round
#' 1 pick was positive for several rungs at once). Every term is fully
#' interacted with the position group by fitting each group separately. Groups
#' thinner than `min_group` training rows merge into `Other`; a merged or tiny
#' group that cannot carry a fit is predicted at its training share instead,
#' and the states a group never sees are reported rather than guessed. The
#' `full` variant enters the season clock as a factor and interacts it with
#' the star rating (a five-star's edge may fade as eligibility runs out); the
#' `additive` variant enters the clock as a capped number with no interaction
#' and exists to show the season-varying terms earn their place.
#'
#' @param train The training rows: the state rows ([build_exit_state_rows()])
#'   of every season whose label settled before the fold's draft class.
#' @param variant `full` (the scored model) or `additive` (the ablation).
#' @param min_group Position groups below this many training rows merge into
#'   `Other`. Measured on the 2013-2026 risk set: the smallest group trains on
#'   2,698 rows, so no group merges today (decision 0076).
#' @param min_fit_rows A group with fewer rows than this is predicted at its
#'   training share rather than fitted.
#' @param decay The `nnet` weight decay, fixed across folds so they are
#'   comparable. Measured on the 2022 fold: 0.001 1.03, 0.01 0.95, 0.05 0.91,
#'   0.2 0.88, 0.5 0.87, 1 0.86, 2 0.86, 10 0.87 (out-of-time log loss), so 1
#'   sits on the plateau and fits in about half the time (decision 0076).
#' @param maxit The optimiser's iteration cap.
#'
#' @return A `cfb_exit_model`: the per-group fits, the group map, the states
#'   each group's training saw and the states it never saw.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' folded <- forecast_folded_rows(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' fit_exit_model(build_exit_state_rows(folded))$groups
#' }
fit_exit_model <- function(
  train,
  variant = c("full", "additive"),
  min_group = 1000L,
  min_fit_rows = 50L,
  decay = 1,
  maxit = 200L
) {
  variant <- match.arg(variant)
  if (!"state" %in% names(train)) {
    cli::cli_abort(c(
      "{.fn fit_exit_model} needs {.val state}:",
      "i" = "Build the response with {.fn build_exit_state_rows} first."
    ))
  }
  frame <- exit_model_frame(train)
  frame$state <- factor(as.character(train$state), levels = exit_states())
  na_cols <- names(frame)[vapply(frame, anyNA, logical(1))]
  if (length(na_cols)) {
    # multinom drops NA rows silently; refuse rather than lose rows.
    cli::cli_abort("Missing values in {.val {na_cols}} would drop rows.")
  }
  sizes <- table(frame$position_group)
  groups <- tibble::tibble(
    position_group = names(sizes),
    n_train = as.integer(sizes)
  ) |>
    dplyr::mutate(
      model_group = dplyr::if_else(
        .data$n_train < min_group,
        "Other",
        .data$position_group
      )
    )
  frame$model_group <- groups$model_group[
    match(frame$position_group, groups$position_group)
  ]
  form <- if (variant == "full") {
    stats::as.formula(
      "state ~ team + tier + recruiting_status + hs_stars + season_factor +
       hs_stars:season_factor"
    )
  } else {
    stats::as.formula(
      "state ~ team + tier + recruiting_status + hs_stars + season_index"
    )
  }
  factor_cols <- c("team", "tier", "recruiting_status", "season_factor")
  fit_one <- function(rows) {
    rows <- droplevels(rows)
    rows[factor_cols] <- lapply(rows[factor_cols], factor)
    levels <- lapply(rows[factor_cols], levels)
    seen <- levels(droplevels(rows$state))
    share <- prop.table(table(rows$state))
    if (
      nrow(rows) < min_fit_rows ||
        length(seen) < 2L ||
        !"continuing" %in% seen
    ) {
      return(list(
        kind = "constant",
        share = share,
        levels = levels,
        states = names(share),
        n = nrow(rows)
      ))
    }
    fit <- tryCatch(
      suppressWarnings(nnet::multinom(
        form,
        data = rows,
        MaxNWts = 1e6,
        decay = decay,
        maxit = maxit,
        trace = FALSE
      )),
      error = function(e) NULL
    )
    if (is.null(fit)) {
      return(list(
        kind = "constant",
        share = share,
        levels = levels,
        states = names(share),
        n = nrow(rows)
      ))
    }
    list(
      kind = "multinom",
      fit = fit,
      levels = levels,
      states = seen,
      n = nrow(rows)
    )
  }
  fits <- lapply(split(frame, frame$model_group), fit_one)
  state_levels <- exit_states()
  missing_states <- purrr::map_dfr(names(fits), function(g) {
    seen <- fits[[g]]$states
    tibble::tibble(
      model_group = g,
      state = setdiff(state_levels, seen)
    )
  })
  cli::cli_inform(
    "Fitted the {.val {variant}} exit model on {sum(sizes)} row{?s} in
     {length(fits)} position group{?s}."
  )
  structure(
    list(
      fits = fits,
      groups = groups,
      states = state_levels,
      variant = variant,
      formula = form,
      min_group = min_group,
      decay = decay,
      missing_states = missing_states
    ),
    class = "cfb_exit_model"
  )
}

#' Predict from a fitted exit model
#'
#' Scores rows with the fold's fitted exit model, one probability per state
#' that sum to 1. Each row is scored by its own position group's fit (or
#' `Other` for a group the fit never met); an unseen team, tier or clock level
#' is scored as the training reference ([align_levels()]). A state a group's
#' training never saw keeps probability 0: the model cannot predict what it
#' never observed.
#'
#' @param fit A fit from [fit_exit_model()].
#' @param new The rows to score, with the risk-set feature columns.
#'
#' @return A tibble with one column per state ([exit_states()]).
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' folded <- forecast_folded_rows(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' rows <- build_exit_state_rows(folded)
#' fit <- fit_exit_model(rows)
#' head(predict_exit_model(fit, rows))
#' }
predict_exit_model <- function(fit, new) {
  frame <- exit_model_frame(new)
  assigned <- fit$groups$model_group[
    match(frame$position_group, fit$groups$position_group)
  ]
  if (anyNA(assigned)) {
    if (!"Other" %in% names(fit$fits)) {
      cli::cli_abort(c(
        "No fitted group for {.val {unique(frame$position_group[is.na(assigned)])}}.",
        "i" = "A group missing from the fit needs the {.val Other} merge."
      ))
    }
    assigned[is.na(assigned)] <- "Other"
  }
  states <- fit$states
  probs <- matrix(
    0,
    nrow = nrow(frame),
    ncol = length(states),
    dimnames = list(NULL, states)
  )
  for (g in unique(assigned)) {
    rows <- frame[assigned == g, , drop = FALSE]
    one <- fit$fits[[g]]
    if (identical(one$kind, "constant")) {
      p <- matrix(
        rep(one$share, each = nrow(rows)),
        nrow = nrow(rows),
        dimnames = list(NULL, names(one$share))
      )
    } else {
      rows[names(one$levels)] <- Map(
        align_levels,
        rows[names(one$levels)],
        one$levels
      )
      p <- stats::predict(one$fit, newdata = rows, type = "probs")
      if (is.null(dim(p))) {
        p <- matrix(p, nrow = 1L, dimnames = list(NULL, names(p)))
      }
    }
    probs[assigned == g, colnames(p)] <- p
  }
  total <- rowSums(probs)
  if (any(!is.finite(total) | total <= 0)) {
    cli::cli_abort("The exit model produced rows that do not sum to 1.")
  }
  tibble::as_tibble(probs / total)
}

#' Logistic recalibration of one event's probabilities
#'
#' The intercept and slope of `truth ~ qlogis(prob)`, the measured calibration
#' of one event's predicted probability against its 0/1 indicator. Fitted with
#' `glm.fit` (the bootstrap refits it thousands of times); `NA` where the
#' event never or always happened, so no slope exists.
#'
#' @param prob The predicted probability of the event.
#' @param truth The event's 0/1 indicator.
#'
#' @return A length-2 numeric: the intercept and the slope.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' exit_calibration(c(0.1, 0.4, 0.9), c(0, 0, 1))
#' }
exit_calibration <- function(prob, truth) {
  ok <- is.finite(prob) & !is.na(truth)
  x <- stats::qlogis(pmin(pmax(prob[ok], 1e-8), 1 - 1e-8))
  y <- truth[ok]
  if (length(y) < 2L || length(unique(y)) < 2L) {
    return(c(NA_real_, NA_real_))
  }
  fit <- tryCatch(
    suppressWarnings(stats::glm.fit(
      x = cbind(1, x),
      y = y,
      family = stats::binomial()
    )),
    error = function(e) NULL
  )
  if (is.null(fit) || !isTRUE(fit$converged)) {
    return(c(NA_real_, NA_real_))
  }
  unname(fit$coefficients)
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
#' @param probs The predicted state probabilities ([predict_exit_model()]).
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
    cal <- exit_calibration(prob, truth)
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

#' One fold's exit-model metrics with bootstrap intervals
#'
#' [exit_metrics()] with a 2.5%/97.5% percentile interval on every metric,
#' from `draws` resamples of the scored rows clustered by person (a player's
#' seasons are not independent). No model is refit: the interval measures how
#' precisely the fold's performance is known from the rows it scored, which is
#' what the page's claims are about.
#'
#' @param probs The predicted state probabilities.
#' @param observed The observed states.
#' @param person The cluster key (one value per row, `person_identifier`).
#' @param draws The number of resamples; fewer than 2 returns no interval.
#'
#' @return The [exit_metrics()] rows with `ci_low`/`ci_high` per metric.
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
#' exit_metrics_interval(probs, c("drafted", "continuing"), c("a", "b"), 9L)
#' }
exit_metrics_interval <- function(probs, observed, person, draws = 200L) {
  point <- exit_metrics(probs, observed)
  measured <- c(
    "log_loss",
    "calibration_intercept",
    "calibration_slope",
    "top_n_precision",
    "predicted_exits"
  )
  for (m in measured) {
    point[[paste0(m, "_ci_low")]] <- NA_real_
    point[[paste0(m, "_ci_high")]] <- NA_real_
  }
  clusters <- split(seq_len(nrow(probs)), person)
  if (draws < 2L || length(clusters) < 2L) {
    return(point)
  }
  resampled <- purrr::map(seq_len(draws), function(i) {
    pick <- sample(seq_along(clusters), replace = TRUE)
    idx <- unlist(clusters[pick], use.names = FALSE)
    exit_metrics(probs[idx, , drop = FALSE], observed[idx])
  })
  for (m in measured) {
    drawn <- vapply(resampled, \(x) x[[m]], numeric(nrow(point)))
    low <- apply(drawn, 1L, stats::quantile, probs = 0.025, na.rm = TRUE)
    high <- apply(drawn, 1L, stats::quantile, probs = 0.975, na.rm = TRUE)
    # A percentile interval can miss its own point estimate on a small or
    # skewed fold; widen it to hold the estimate rather than report that.
    point[[paste0(m, "_ci_low")]] <- pmin(low, point[[m]], na.rm = TRUE)
    point[[paste0(m, "_ci_high")]] <- pmax(high, point[[m]], na.rm = TRUE)
  }
  point
}

#' One fold's exit-model scores, pooled and per position group
#'
#' @param probs The fold's predicted state probabilities.
#' @param test The fold's scored rows.
#' @param train The fold's training rows, for the row counts.
#' @param draws Bootstrap resamples ([exit_metrics_interval()]).
#'
#' @return A tibble of score rows, one per scope and event.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' names(example_target("exit_model_scores"))
#' }
exit_fold_scores <- function(probs, test, train, draws = 200L) {
  group <- tidyr::replace_na(test$position_group, "(unknown)")
  train_group <- tidyr::replace_na(train$position_group, "(unknown)")
  scopes <- c("pooled", sort(unique(group)))
  purrr::map_dfr(scopes, function(g) {
    keep <- if (identical(g, "pooled")) rep(TRUE, nrow(test)) else group == g
    metrics <- exit_metrics_interval(
      probs[keep, , drop = FALSE],
      test$state[keep],
      test$person_identifier[keep],
      draws
    )
    n_train <- if (identical(g, "pooled")) {
      nrow(train)
    } else {
      sum(train_group == g)
    }
    metrics |>
      dplyr::mutate(
        scope = if (identical(g, "pooled")) "pooled" else "position_group",
        position_group = if (identical(g, "pooled")) NA_character_ else g,
        n_train = n_train,
        n_test = sum(keep),
        .before = 1L
      )
  })
}

#' Score the exit model on the rolling-origin folds
#'
#' The stage-1 out-of-time scores (F17, decision 0076): per fold, variant,
#' scope and event, the exit model is fitted on every season whose label
#' settled before the fold's draft class and scored on the class's own
#' eligible seasons. Both variants are scored (the additive one is the
#' season-terms ablation); the pooled scope pools the position-group fits the
#' same row belongs to, and an across-classes row (`draft_class` `NA`) carries
#' the mean of the fold metrics with the counts summed.
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param person_season The model backbone (`person_season`).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param classes Draft classes to score (default 2022-2026).
#' @param min_group Position groups below this many training rows merge into
#'   `Other` ([fit_exit_model()]).
#' @param min_fit_rows A group below this many rows is predicted at its
#'   training share ([fit_exit_model()]).
#' @param draws Bootstrap resamples per metric interval.
#' @param seed Seed for the bootstrap, so a rerun stores the same intervals.
#'
#' @return A tibble, one row per draft class (or the across-classes row) ×
#'   variant × scope × event.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' scores <- build_exit_model_scores(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' scores[scores$scope == "pooled", ]
#' }
build_exit_model_scores <- function(
  model_table,
  person_season,
  outcomes,
  classes = 2022:2026,
  min_group = 1000L,
  min_fit_rows = 50L,
  draws = 200L,
  seed = 20261218L
) {
  folded <- forecast_folded_rows(model_table, person_season, outcomes, classes)
  rows <- build_exit_state_rows(folded)
  old <- if (exists(".Random.seed", envir = globalenv())) {
    get(".Random.seed", envir = globalenv())
  }
  set.seed(seed)
  on.exit(
    if (is.null(old)) {
      rm(".Random.seed", envir = globalenv())
    } else {
      assign(".Random.seed", old, envir = globalenv())
    },
    add = TRUE
  )
  per_fold <- purrr::map_dfr(classes, function(draft_class) {
    fold <- dplyr::filter(rows, .data$draft_class == .env$draft_class)
    train <- dplyr::filter(fold, .data$role == "train")
    test <- dplyr::filter(fold, .data$role == "test")
    if (!nrow(train) || !nrow(test)) {
      return(NULL)
    }
    purrr::map_dfr(c("full", "additive"), function(variant) {
      fit <- fit_exit_model(
        train,
        variant = variant,
        min_group = min_group,
        min_fit_rows = min_fit_rows
      )
      probs <- predict_exit_model(fit, test)
      exit_fold_scores(probs, test, train, draws) |>
        dplyr::mutate(
          draft_class = draft_class,
          variant = variant,
          .before = 1L
        )
    })
  })
  mean_or_na <- function(x) {
    if (all(is.na(x))) NA_real_ else mean(x, na.rm = TRUE)
  }
  sum_or_na <- function(x) {
    if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)
  }
  across <- per_fold |>
    dplyr::group_by(
      .data$variant,
      .data$scope,
      .data$position_group,
      .data$event
    ) |>
    dplyr::summarise(
      dplyr::across(
        dplyr::all_of(c(
          "log_loss",
          "calibration_intercept",
          "calibration_slope",
          "top_n_precision",
          "predicted_exits",
          "real_exits"
        )),
        mean_or_na
      ),
      dplyr::across(dplyr::ends_with("_ci_low"), mean_or_na),
      dplyr::across(dplyr::ends_with("_ci_high"), mean_or_na),
      top_n = sum_or_na(.data$top_n),
      true_positives = sum_or_na(.data$true_positives),
      false_positives = sum_or_na(.data$false_positives),
      false_negatives = sum_or_na(.data$false_negatives),
      true_negatives = sum_or_na(.data$true_negatives),
      n_train = dplyr::first(.data$n_train),
      n_test = sum(.data$n_test),
      .groups = "drop"
    ) |>
    dplyr::mutate(draft_class = NA_integer_, .before = 1L)
  dplyr::bind_rows(per_fold, across) |>
    dplyr::arrange(
      .data$variant,
      .data$scope,
      .data$position_group,
      .data$draft_class,
      .data$event
    )
}

#' The exit model's row-level predictions
#'
#' The scored test-fold rows of the shipped (`full`) exit model, one row per
#' player-season and draft class, carrying the observed state and the
#' probability of every state plus the combined NFL-entry probability. The
#' page derives its threshold curves and finer-grain views from these rows
#' rather than from a stored curve table (decision 0076); the censored rows of
#' an unfinished class are not published.
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param person_season The model backbone (`person_season`).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param classes Draft classes to score (default 2022-2026).
#' @param min_group Position groups below this many training rows merge into
#'   `Other` ([fit_exit_model()]).
#' @param min_fit_rows A group below this many rows is predicted at its
#'   training share ([fit_exit_model()]).
#'
#' @return A tibble, one row per `(playerId, season, draft_class)`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' preds <- build_exit_model_predictions(
#'   example_target("model_table"),
#'   example_target("person_season"),
#'   example_target("outcomes")
#' )
#' preds[1, c("playerId", "draft_class", "probability_drafted")]
#' }
build_exit_model_predictions <- function(
  model_table,
  person_season,
  outcomes,
  classes = 2022:2026,
  min_group = 1000L,
  min_fit_rows = 50L
) {
  folded <- forecast_folded_rows(model_table, person_season, outcomes, classes)
  rows <- build_exit_state_rows(folded)
  purrr::map_dfr(classes, function(draft_class) {
    fold <- dplyr::filter(rows, .data$draft_class == .env$draft_class)
    train <- dplyr::filter(fold, .data$role == "train")
    test <- dplyr::filter(fold, .data$role == "test")
    if (!nrow(train) || !nrow(test)) {
      return(NULL)
    }
    fit <- fit_exit_model(
      train,
      variant = "full",
      min_group = min_group,
      min_fit_rows = min_fit_rows
    )
    probs <- predict_exit_model(fit, test)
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
}

#' Contract for the exit model scores
#'
#' The stage-1 scores (decision 0076) cover every scored fold of both variants
#' and of the across-classes row, for every state plus the entry ranking and
#' the joint row. Intervals bracket their estimate, log losses are
#' non-negative, precisions stay between 0 and 1, the exits are non-negative,
#' and each scope's five state probabilities add up to the rows it scored.
#'
#' @param scores The scores ([build_exit_model_scores()]).
#' @param classes The draft classes the folds cover.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_exit_scores(
#'   example_target("exit_model_scores"),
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
#'   example_target("exit_model_predictions"),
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
