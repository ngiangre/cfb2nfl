#' One candidate's leaderboard metrics on the paired bootstrap draws
#'
#' Scores one candidate's out-of-time probabilities (decision 0087) on every
#' draw of a person-clustered bootstrap shared by all candidates of the task.
#' Each draw resamples persons (the task's `cluster`) with replacement from
#' the union of the test rows of every class, so a person whose seasons fall
#' in two classes moves as one; a class's value on a draw is the task's
#' metrics on that class's rows of the drawn persons, each repeated as often
#' as drawn. The draws are regenerated from `seed` and the sorted person list,
#' never stored, so every candidate is scored on the same draws whatever order
#' the pipeline runs them in. Draw 0 is the observed rows.
#'
#' Windows: each class on its own (`class_<year>`), `selection` (the mean of
#' the per-class values over every class but the holdout) and `holdout`.
#'
#' @param task A task ([forecast_task()]) with `summary_metrics`.
#' @param fold_probs The fold fits or their probabilities
#'   ([fit_forecast_fold()]): `draft_class`, `candidate` and `probs`.
#' @param candidate The candidate id to score.
#' @param draws Bootstrap draws.
#' @param seed The seed the draws are regenerated from.
#' @param holdout The holdout class (default the task's last).
#'
#' @return A tibble, one row per window, metric and draw: `task`,
#'   `candidate`, `window`, `first_class`, `last_class`, `metric`, `draw`
#'   (0 is the point estimate), `value`, `n_rows` (the window's scored rows)
#'   and `draw_hash` (a fingerprint of the draws, equal for every candidate of
#'   the task).
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' task <- exit_task(
#'   build_exit_state_rows(forecast_folded_rows(
#'     load_fixture("model_table"),
#'     load_fixture("person_season"),
#'     load_fixture("outcomes")
#'   )),
#'   classes = 2024L,
#'   min_group = 1L,
#'   min_fit_rows = 5L
#' )
#' grid <- build_forecast_fold_grid(task, read_candidates()[1, ])
#' probs <- fit_forecast_fold(task, grid)
#' head(score_leaderboard_candidate(task, probs, "exit_full", draws = 5L))
#' }
score_leaderboard_candidate <- function(
  task,
  fold_probs,
  candidate,
  draws = 1000L,
  seed = 20261231L,
  holdout = max(task$classes)
) {
  check_task(task)
  if (!is.function(task$summary_metrics)) {
    cli::cli_abort("Task {.val {task$id}} has no {.arg summary_metrics}.")
  }
  check_columns(fold_probs, c("draft_class", "candidate", "probs"))
  if (length(candidate) != 1L) {
    cli::cli_abort("{.arg candidate} must be one candidate id.")
  }
  empty <- tibble::tibble(
    task = character(),
    candidate = character(),
    window = character(),
    first_class = integer(),
    last_class = integer(),
    metric = character(),
    draw = integer(),
    value = double(),
    n_rows = integer(),
    draw_hash = character()
  )
  folds <- list()
  for (k in task$classes) {
    test <- fold_rows(task, k, "test")
    if (!nrow(test) || !nrow(fold_rows(task, k, "train"))) {
      next
    }
    hit <- fold_probs$draft_class == k & fold_probs$candidate == candidate
    if (sum(hit) != 1L) {
      cli::cli_abort(
        "No single fold of {.val {candidate}} for class {.val {k}}."
      )
    }
    p <- as.matrix(fold_probs$probs[[which(hit)]])
    if (nrow(p) != nrow(test)) {
      cli::cli_abort(
        "{.val {candidate}} class {.val {k}} scored {nrow(p)} rows, not {nrow(test)}."
      )
    }
    folds[[length(folds) + 1L]] <- list(
      class = as.integer(k),
      probs = p,
      observed = test[[task$response]],
      person = as.character(test[[task$cluster]])
    )
  }
  if (!length(folds)) {
    return(empty)
  }
  persons <- sort(unique(unlist(lapply(folds, `[[`, "person"))))
  for (i in seq_along(folds)) {
    folds[[i]]$person_index <- match(folds[[i]]$person, persons)
  }
  classes <- vapply(folds, `[[`, integer(1), "class")
  # One draw: every class's summary metrics on the drawn persons' rows.
  score_draw <- function(counts) {
    vapply(
      folds,
      function(f) {
        idx <- rep.int(seq_along(f$person_index), counts[f$person_index])
        task$summary_metrics(task$metrics(
          f$probs[idx, , drop = FALSE],
          f$observed[idx]
        ))
      },
      numeric(length(task$summary_metrics(task$metrics(
        folds[[1]]$probs[1, , drop = FALSE],
        folds[[1]]$observed[1]
      ))))
    )
  }
  n_persons <- length(persons)
  withr::local_seed(seed)
  per_draw <- vector("list", draws + 1L)
  fingerprint <- numeric(draws)
  per_draw[[1L]] <- score_draw(rep.int(1L, n_persons))
  for (b in seq_len(draws)) {
    counts <- tabulate(sample.int(n_persons, n_persons, TRUE), n_persons)
    fingerprint[b] <- sum(as.numeric(counts) * seq_len(n_persons))
    per_draw[[b + 1L]] <- score_draw(counts)
  }
  metrics <- rownames(per_draw[[1L]])
  if (is.null(metrics)) {
    metrics <- names(task$summary_metrics(task$metrics(
      folds[[1]]$probs[1, , drop = FALSE],
      folds[[1]]$observed[1]
    )))
  }
  n_rows <- vapply(folds, \(f) nrow(f$probs), integer(1))
  mean_or_na <- function(x) {
    if (all(is.na(x))) NA_real_ else mean(x, na.rm = TRUE)
  }
  selection <- classes != holdout
  windows <- list()
  for (j in seq_along(classes)) {
    windows[[paste0("class_", classes[j])]] <- list(
      cols = j,
      first = classes[j],
      last = classes[j],
      combine = identity
    )
  }
  if (any(selection)) {
    windows$selection <- list(
      cols = which(selection),
      first = min(classes[selection]),
      last = max(classes[selection]),
      combine = mean_or_na
    )
  }
  if (holdout %in% classes) {
    windows$holdout <- list(
      cols = which(classes == holdout),
      first = as.integer(holdout),
      last = as.integer(holdout),
      combine = identity
    )
  }
  hash <- rlang::hash(c(n_persons, draws, fingerprint))
  purrr::imap_dfr(windows, function(w, name) {
    values <- vapply(
      per_draw,
      function(m) {
        apply(m[, w$cols, drop = FALSE], 1L, w$combine)
      },
      numeric(length(metrics))
    )
    values <- matrix(values, nrow = length(metrics))
    tibble::tibble(
      task = task$id,
      candidate = candidate,
      window = name,
      first_class = as.integer(w$first),
      last_class = as.integer(w$last),
      metric = rep(metrics, times = draws + 1L),
      draw = rep(0:draws, each = length(metrics)),
      value = as.vector(values),
      n_rows = sum(n_rows[w$cols]),
      draw_hash = hash
    )
  })
}

#' The model leaderboard: every candidate against the baseline
#'
#' Summarises the paired draws ([score_leaderboard_candidate()]) per task,
#' window and candidate (decision 0087): each metric's estimate (draw 0) with
#' a 2.5%/97.5% percentile interval, the paired difference from the task's
#' baseline on the same draws with its interval, the fit seconds of the
#' window's classes, and the rank on the primary metric within the task and
#' window. Tasks are never ranked together. An interval is widened to hold its
#' own estimate, as in [score_candidate()].
#'
#' @param draws Stacked [score_leaderboard_candidate()] results.
#' @param fold_probs The fold fits or probabilities ([fit_forecast_fold()]),
#'   for `fit_seconds`.
#' @param candidates The registry ([read_candidates()]), naming each task's
#'   baseline and each candidate's `variant` and `label`.
#' @param grain `summary` (the `selection` and `holdout` windows) or `class`
#'   (one window per draft class).
#' @param primary The metric candidates are ranked on, lower is better.
#'
#' @return A tibble, one row per task, window, candidate and metric: `task`,
#'   `window`, `first_class`, `last_class`, `rank`, `candidate`, `variant`,
#'   `label`, `baseline`, `metric`, `estimate`, `lower`, `upper`, `difference`,
#'   `difference_lower`, `difference_upper`, `n_rows` and `fit_seconds`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' if (dir.exists("_targets")) { # needs a built pipeline store
#'   board <- build_leaderboard(
#'     targets::tar_read(forecast_leaderboard_draws),
#'     targets::tar_read(forecast_fold_probs),
#'     read_candidates()
#'   )
#'   head(board)
#' }
#' }
build_leaderboard <- function(
  draws,
  fold_probs,
  candidates,
  grain = c("summary", "class"),
  primary = "joint_log_loss"
) {
  grain <- match.arg(grain)
  check_columns(
    draws,
    c(
      "task",
      "candidate",
      "window",
      "first_class",
      "last_class",
      "metric",
      "draw",
      "value",
      "n_rows"
    )
  )
  check_columns(fold_probs, c("draft_class", "candidate", "fit_seconds"))
  check_columns(
    candidates,
    c("candidate", "task", "variant", "label", "baseline")
  )
  kept <- if (identical(grain, "summary")) {
    draws$window %in% c("selection", "holdout")
  } else {
    startsWith(draws$window, "class_")
  }
  draws <- draws[kept, , drop = FALSE]
  baselines <- candidates |>
    dplyr::filter(.data$baseline %in% TRUE) |>
    dplyr::select("task", baseline_candidate = "candidate")
  base_values <- draws |>
    dplyr::inner_join(
      baselines,
      by = c("task", candidate = "baseline_candidate")
    ) |>
    dplyr::select("task", "window", "metric", "draw", base_value = "value")
  quantile_or_na <- function(x, p) {
    x <- x[!is.na(x)]
    if (!length(x)) NA_real_ else unname(stats::quantile(x, p))
  }
  summary <- draws |>
    dplyr::left_join(base_values, by = c("task", "window", "metric", "draw")) |>
    dplyr::mutate(paired = .data$value - .data$base_value) |>
    dplyr::group_by(
      .data$task,
      .data$window,
      .data$first_class,
      .data$last_class,
      .data$candidate,
      .data$metric
    ) |>
    dplyr::summarise(
      estimate = .data$value[.data$draw == 0L][1L],
      lower = quantile_or_na(.data$value[.data$draw > 0L], 0.025),
      upper = quantile_or_na(.data$value[.data$draw > 0L], 0.975),
      difference = .data$paired[.data$draw == 0L][1L],
      difference_lower = quantile_or_na(.data$paired[.data$draw > 0L], 0.025),
      difference_upper = quantile_or_na(.data$paired[.data$draw > 0L], 0.975),
      n_rows = dplyr::first(.data$n_rows),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      lower = pmin(.data$lower, .data$estimate),
      upper = pmax(.data$upper, .data$estimate),
      difference_lower = pmin(.data$difference_lower, .data$difference),
      difference_upper = pmax(.data$difference_upper, .data$difference)
    )
  seconds <- summary |>
    dplyr::distinct(
      .data$task,
      .data$window,
      .data$first_class,
      .data$last_class,
      .data$candidate
    ) |>
    dplyr::left_join(
      dplyr::select(fold_probs, "draft_class", "candidate", "fit_seconds"),
      by = "candidate",
      relationship = "many-to-many"
    ) |>
    dplyr::filter(
      is.na(.data$draft_class) |
        dplyr::between(.data$draft_class, .data$first_class, .data$last_class)
    ) |>
    dplyr::group_by(.data$task, .data$window, .data$candidate) |>
    dplyr::summarise(
      fit_seconds = if (all(is.na(.data$fit_seconds))) {
        NA_real_
      } else {
        sum(.data$fit_seconds, na.rm = TRUE)
      },
      .groups = "drop"
    )
  ranks <- summary |>
    dplyr::filter(.data$metric == .env$primary) |>
    dplyr::group_by(.data$task, .data$window) |>
    dplyr::mutate(
      rank = as.integer(rank(.data$estimate, ties.method = "min"))
    ) |>
    dplyr::ungroup() |>
    dplyr::select("task", "window", "candidate", "rank")
  summary |>
    dplyr::left_join(ranks, by = c("task", "window", "candidate")) |>
    dplyr::left_join(seconds, by = c("task", "window", "candidate")) |>
    dplyr::left_join(
      dplyr::select(
        candidates,
        "task",
        "candidate",
        "variant",
        "label",
        "baseline"
      ),
      by = c("task", "candidate")
    ) |>
    dplyr::mutate(baseline = .data$baseline %in% TRUE) |>
    dplyr::arrange(
      .data$task,
      .data$first_class,
      dplyr::desc(.data$last_class),
      .data$rank,
      .data$candidate,
      .data$metric
    ) |>
    dplyr::select(
      "task",
      "window",
      "first_class",
      "last_class",
      "rank",
      "candidate",
      "variant",
      "label",
      "baseline",
      "metric",
      "estimate",
      "lower",
      "upper",
      "difference",
      "difference_lower",
      "difference_upper",
      "n_rows",
      "fit_seconds"
    )
}

#' Apply the leaderboard's selection rule
#'
#' Decision 0087's rule, per task: the runner-up is the best non-baseline
#' candidate on the `selection` window's primary metric; it is tested once, on
#' the `holdout` window, and the verdict is `switch_candidate` only when it
#' beats the baseline on `selection` and its paired holdout difference has an
#' interval wholly below zero. Anything else keeps the baseline. A verdict
#' switches nothing by itself: a switch is its own decision record.
#'
#' @param leaderboard A [build_leaderboard()] table at `summary` grain.
#' @param primary The metric the rule is applied to, lower is better.
#'
#' @return A tibble, one row per task: `task`, `baseline`, `runner_up`,
#'   `runner_up_variant`, `runner_up_label` (its `label`, or its variant
#'   where the table has none), the runner-up's `selection_difference` and
#'   `holdout_difference` from the baseline with their `_lower`/`_upper`
#'   intervals, the two estimates per window (`selection_baseline`,
#'   `selection_runner_up`, `holdout_baseline`, `holdout_runner_up`),
#'   `candidates` (how many were ranked) and `verdict`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' select_forecast_candidate(load_fixture("forecast_leaderboard"))
#' }
select_forecast_candidate <- function(leaderboard, primary = "joint_log_loss") {
  check_columns(
    leaderboard,
    c(
      "task",
      "window",
      "candidate",
      "variant",
      "baseline",
      "metric",
      "estimate",
      "difference",
      "difference_lower",
      "difference_upper"
    )
  )
  empty <- tibble::tibble(
    task = character(),
    baseline = character(),
    runner_up = character(),
    runner_up_variant = character(),
    runner_up_label = character(),
    selection_baseline = double(),
    selection_runner_up = double(),
    selection_difference = double(),
    selection_difference_lower = double(),
    selection_difference_upper = double(),
    holdout_baseline = double(),
    holdout_runner_up = double(),
    holdout_difference = double(),
    holdout_difference_lower = double(),
    holdout_difference_upper = double(),
    candidates = integer(),
    verdict = character()
  )
  rows <- dplyr::filter(leaderboard, .data$metric == .env$primary)
  picked <- purrr::map(split(rows, rows$task), function(t) {
    sel <- dplyr::filter(t, .data$window == "selection")
    base <- dplyr::filter(sel, .data$baseline)
    rivals <- dplyr::filter(sel, !.data$baseline, !is.na(.data$estimate))
    if (nrow(base) != 1L || !nrow(rivals)) {
      return(NULL)
    }
    runner <- rivals[order(rivals$estimate, rivals$candidate)[1L], ]
    hold <- dplyr::filter(t, .data$window == "holdout")
    hold_runner <- dplyr::filter(hold, .data$candidate == runner$candidate)
    hold_base <- dplyr::filter(hold, .data$baseline)
    one <- function(x, col) if (nrow(x) == 1L) x[[col]] else NA_real_
    holdout_upper <- one(hold_runner, "difference_upper")
    wins <- isTRUE(runner$estimate < base$estimate) &&
      isTRUE(holdout_upper < 0)
    tibble::tibble(
      task = t$task[1L],
      baseline = base$candidate,
      runner_up = runner$candidate,
      runner_up_variant = runner$variant,
      runner_up_label = if ("label" %in% names(runner)) {
        runner$label
      } else {
        runner$variant
      },
      selection_baseline = base$estimate,
      selection_runner_up = runner$estimate,
      selection_difference = runner$difference,
      selection_difference_lower = runner$difference_lower,
      selection_difference_upper = runner$difference_upper,
      holdout_baseline = one(hold_base, "estimate"),
      holdout_runner_up = one(hold_runner, "estimate"),
      holdout_difference = one(hold_runner, "difference"),
      holdout_difference_lower = one(hold_runner, "difference_lower"),
      holdout_difference_upper = holdout_upper,
      candidates = nrow(sel),
      verdict = if (wins) "switch_candidate" else "keep_baseline"
    )
  })
  dplyr::bind_rows(empty, purrr::list_rbind(purrr::compact(picked)))
}

#' Contract for the leaderboard's pairing
#'
#' Every candidate of a task was scored on the same rows, folds and draws
#' (decision 0087, F31): each has a window for every scored class, each class
#' window has the task's test rows for that class, every candidate's windows
#' have the same row counts, and the draws carry the same fingerprint and
#' count. A candidate missing a fold or scored on other rows fails.
#'
#' @param draws Stacked [score_leaderboard_candidate()] results.
#' @param folds The task's `folds` ([forecast_task()]): `draft_class`,
#'   `n_train` and `n_test`.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' if (dir.exists("_targets")) { # needs a built pipeline store
#'   pointblank::all_passed(contract_leaderboard_pairing(
#'     targets::tar_read(forecast_leaderboard_draws),
#'     targets::tar_read(exit_forecast_task)$folds,
#'     stop_on_fail = FALSE
#'   ))
#' }
#' }
contract_leaderboard_pairing <- function(draws, folds, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  scored <- folds[folds$n_train > 0L & folds$n_test > 0L, , drop = FALSE]
  expected <- paste0("class_", scored$draft_class)
  windows <- dplyr::distinct(
    draws,
    .data$task,
    .data$candidate,
    .data$window,
    .data$n_rows,
    .data$draw_hash
  )
  class_windows <- dplyr::filter(windows, startsWith(.data$window, "class_"))
  per_candidate <- split(class_windows$window, class_windows$candidate)
  rows_expected <- stats::setNames(scored$n_test, expected)
  checked <- tibble::tibble(
    check = c(
      "has_draws",
      "every_class_per_candidate",
      "class_rows_match_folds",
      "same_rows_across_candidates",
      "same_draws_across_candidates",
      "same_draw_count"
    ),
    ok = c(
      nrow(draws) > 0L,
      all(vapply(per_candidate, \(w) setequal(w, expected), logical(1))),
      all(
        class_windows$n_rows == rows_expected[class_windows$window],
        na.rm = FALSE
      ),
      all(
        dplyr::count(
          dplyr::distinct(windows, .data$task, .data$window, .data$n_rows),
          .data$task,
          .data$window
        )$n ==
          1L
      ),
      all(
        dplyr::count(
          dplyr::distinct(windows, .data$task, .data$draw_hash),
          .data$task
        )$n ==
          1L
      ),
      nrow(dplyr::distinct(
        dplyr::summarise(
          draws,
          draws = max(.data$draw),
          .by = c("task", "candidate")
        ),
        .data$task,
        .data$draws
      )) ==
        length(unique(draws$task))
    )
  )
  agent <- pointblank::create_agent(checked, label = "leaderboard_pairing") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "leaderboard_pairing", stop_on_fail)
}

#' Contract for the leaderboard and its verdict
#'
#' The leaderboard (decision 0087) has one baseline per task and window, whose
#' difference from itself is 0; intervals bracket their estimates; log losses
#' are non-negative and precisions between 0 and 1; ranks run from 1 within
#' each task and window; and the verdict is one of the two values and agrees
#' with the rule recomputed from the table.
#'
#' @param leaderboard A [build_leaderboard()] table at `summary` grain.
#' @param selection Its [select_forecast_candidate()] result.
#' @param primary The metric the rule is applied to.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' board <- load_fixture("forecast_leaderboard")
#' pointblank::all_passed(contract_forecast_leaderboard(
#'   board,
#'   select_forecast_candidate(board),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_forecast_leaderboard <- function(
  leaderboard,
  selection,
  primary = "joint_log_loss",
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  bracketed <- function(est, low, high) {
    ok <- !is.na(est) & !is.na(low) & !is.na(high)
    all(low[ok] <= est[ok] & est[ok] <= high[ok])
  }
  baselines <- dplyr::count(
    dplyr::distinct(
      dplyr::filter(leaderboard, .data$baseline),
      .data$task,
      .data$window,
      .data$candidate
    ),
    .data$task,
    .data$window
  )
  windows <- dplyr::distinct(leaderboard, .data$task, .data$window)
  base_rows <- dplyr::filter(leaderboard, .data$baseline)
  log_loss <- leaderboard$estimate[endsWith(leaderboard$metric, "log_loss")]
  precision <- leaderboard$estimate[endsWith(leaderboard$metric, "precision")]
  ranks <- leaderboard |>
    dplyr::filter(.data$metric == .env$primary) |>
    dplyr::summarise(
      ok = min(.data$rank) == 1L && max(.data$rank) <= dplyr::n(),
      .by = c("task", "window")
    )
  recomputed <- select_forecast_candidate(leaderboard, primary)
  checked <- tibble::tibble(
    check = c(
      "one_baseline_per_window",
      "baseline_difference_zero",
      "intervals_bracket_estimates",
      "intervals_bracket_differences",
      "log_loss_nonnegative",
      "precision_in_unit",
      "ranks_from_one",
      "verdict_valid",
      "verdict_matches_rule"
    ),
    ok = c(
      nrow(baselines) == nrow(windows) && all(baselines$n == 1L),
      all(abs(base_rows$difference) < 1e-12, na.rm = TRUE),
      bracketed(leaderboard$estimate, leaderboard$lower, leaderboard$upper),
      bracketed(
        leaderboard$difference,
        leaderboard$difference_lower,
        leaderboard$difference_upper
      ),
      all(is.na(log_loss) | log_loss >= 0),
      all(is.na(precision) | dplyr::between(precision, 0, 1)),
      all(ranks$ok),
      all(selection$verdict %in% c("keep_baseline", "switch_candidate")),
      identical(
        dplyr::arrange(selection, .data$task)$verdict,
        dplyr::arrange(recomputed, .data$task)$verdict
      )
    )
  )
  agent <- pointblank::create_agent(checked, label = "forecast_leaderboard") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "forecast_leaderboard", stop_on_fail)
}

#' Read the leaderboard for chosen candidates
#'
#' The boundary reader a follow-up card uses (F31): the `forecast_leaderboard`
#' (or `forecast_leaderboard_by_class`) target, cut to the candidates it
#' compares. The task's baseline is always kept, so every paired difference
#' keeps its reference row; ranks stay the full round's, since the rule of
#' decision 0087 ranks every candidate at once.
#'
#' @param candidates Candidate ids, or `NULL` for all.
#' @param grain `summary` (selection and holdout windows) or `class`.
#' @param store The `targets` data store.
#'
#' @return A [build_leaderboard()] table.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' if (dir.exists("_targets")) { # needs a built pipeline store
#'   read_forecast_leaderboard(c("exit_pooled", "exit_lasso"))
#' }
#' }
read_forecast_leaderboard <- function(
  candidates = NULL,
  grain = c("summary", "class"),
  store = targets::tar_config_get("store")
) {
  grain <- match.arg(grain)
  name <- if (identical(grain, "summary")) {
    "forecast_leaderboard"
  } else {
    "forecast_leaderboard_by_class"
  }
  board <- targets::tar_read_raw(name, store = store)
  if (is.null(candidates)) {
    return(board)
  }
  unknown <- setdiff(candidates, board$candidate)
  if (length(unknown)) {
    cli::cli_abort(c(
      "No leaderboard rows for {.val {unknown}}.",
      "i" = "Candidates: {.val {unique(board$candidate)}}."
    ))
  }
  board[board$candidate %in% candidates | board$baseline, , drop = FALSE]
}

#' Read chosen candidates' fold probabilities
#'
#' The other boundary reader for follow-up cards (F31): the out-of-time
#' probabilities of the named candidates, read branch by branch from the
#' `forecast_fold_probs` target, so a card comparing two models never loads
#' the other candidates' folds. Pass the result with the task to
#' [build_exit_model_predictions()] for the row-level predictions in the
#' published shape, which the exit-model figures take.
#'
#' @param candidates Candidate ids.
#' @param draft_classes Draft classes to read, or `NULL` for every fold.
#' @param store The `targets` data store.
#'
#' @return The [fit_forecast_fold()] rows of those candidates, without `fit`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' if (dir.exists("_targets")) { # needs a built pipeline store
#'   probs <- read_candidate_probs("exit_pooled")
#'   task <- targets::tar_read(exit_forecast_task)
#'   head(build_exit_model_predictions(task, probs, candidate = "exit_pooled"))
#' }
#' }
read_candidate_probs <- function(
  candidates,
  draft_classes = NULL,
  store = targets::tar_config_get("store")
) {
  # forecast_fold_probs maps over forecast_fold_fits, which maps over the
  # grid, so a grid row's position is its branch index.
  grid <- targets::tar_read_raw("forecast_fold_grid", store = store)
  unknown <- setdiff(candidates, grid$candidate)
  if (length(unknown)) {
    cli::cli_abort(c(
      "No fold of {.val {unknown}} in the pipeline's grid.",
      "i" = "Candidates: {.val {unique(grid$candidate)}}."
    ))
  }
  keep <- grid$candidate %in%
    candidates &
    (is.null(draft_classes) | grid$draft_class %in% draft_classes)
  if (!any(keep)) {
    cli::cli_abort("No fold of those candidates in {.val {draft_classes}}.")
  }
  targets::tar_read_raw(
    "forecast_fold_probs",
    branches = which(keep),
    store = store
  )
}
