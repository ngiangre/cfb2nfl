#' Model candidates
#'
#' A candidate is one row of `inst/models/candidates.yml`: the design formula,
#' the optional interaction, the engine settings and the grouping of one model
#' for a forecast task (decision 0083). Adding a candidate is adding a row; the
#' fit, predict and score functions take the row as an argument.
#'
#' @param path The YAML registry (default the packaged one).
#'
#' @return `read_candidates()`: a tibble with one row per candidate and the
#'   columns `candidate`, `task`, `variant`, `formula`, `interaction`
#'   (`NA` for none), `engine`, `penalty`, `mixture`, `maxit`, `trees`,
#'   `min_n`, `seed` (engine settings, `NA` where the engine has none),
#'   `grouping`, `keep_fit`, `baseline` (the task's published model the
#'   leaderboard compares against, decision 0087), `publish` (the row feeds
#'   the published scores), `expensive` (fitted only on a full leaderboard
#'   build), `label` (the reader-facing name a card prints, default the
#'   `variant`) and `description`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' read_candidates()
#' }
read_candidates <- function(path = app_sys("models/candidates.yml")) {
  raw <- yaml::read_yaml(path)$candidates
  if (!length(raw)) {
    cli::cli_abort("{.path {path}} lists no candidates.")
  }
  field <- function(name, type, default = NA) {
    vapply(
      raw,
      function(x) {
        value <- x[[name]]
        if (is.null(value)) default else value
      },
      type
    )
  }
  tibble::tibble(
    candidate = field("candidate", character(1)),
    task = field("task", character(1)),
    variant = field("variant", character(1)),
    formula = field("formula", character(1)),
    interaction = field("interaction", character(1), NA_character_),
    engine = field("engine", character(1), "nnet"),
    penalty = field("penalty", numeric(1), NA_real_),
    mixture = field("mixture", numeric(1), NA_real_),
    maxit = as.integer(field("maxit", numeric(1), NA_real_)),
    trees = as.integer(field("trees", numeric(1), NA_real_)),
    min_n = as.integer(field("min_n", numeric(1), NA_real_)),
    seed = as.integer(field("seed", numeric(1), NA_real_)),
    grouping = field("grouping", character(1)),
    keep_fit = field("keep_fit", logical(1), FALSE),
    baseline = field("baseline", logical(1), FALSE),
    publish = field("publish", logical(1), FALSE),
    expensive = field("expensive", logical(1), FALSE),
    label = field("label", character(1), NA_character_),
    description = field("description", character(1), "")
  ) |>
    dplyr::mutate(
      label = dplyr::coalesce(.data$label, .data$variant),
      interaction = dplyr::if_else(
        trimws(.data$interaction) %in% c("", "~"),
        NA_character_,
        .data$interaction
      )
    )
}

#' Check the candidate registry
#'
#' The boundary check of the candidate functions: ids are unique, each task,
#' engine and grouping is one this codebase can fit, each row has the settings
#' its engine needs (and no interaction where the engine takes none), each
#' task has exactly one baseline, every formula and interaction parses, and
#' the engine packages are installed. Run once where
#' the registry is read, so a bad row fails before any fit. Whether the
#' formula's variables exist is checked against the task's rows by
#' [fit_candidate()].
#'
#' @param candidates A registry from [read_candidates()].
#' @param tasks Tasks that can be fitted.
#' @param groupings Groupings that can be fitted: a column of the task rows
#'   to fit one model per value of, or `pooled` for one model.
#' @param engines Engines [candidate_spec()] can build.
#'
#' @return `candidates`, invisibly.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' check_candidates(read_candidates())
#' }
check_candidates <- function(
  candidates,
  tasks = "exit",
  groupings = c("position_group", "pooled"),
  engines = c("nnet", "glmnet", "ranger", "null")
) {
  check_columns(
    candidates,
    c(
      "candidate",
      "task",
      "formula",
      "interaction",
      "engine",
      "penalty",
      "mixture",
      "maxit",
      "trees",
      "min_n",
      "seed",
      "grouping",
      "baseline"
    )
  )
  dup <- unique(candidates$candidate[duplicated(candidates$candidate)])
  if (length(dup)) {
    cli::cli_abort("Candidate id{?s} {.val {dup}} {?is/are} listed twice.")
  }
  unknown <- function(values, known, what) {
    bad <- setdiff(values, known)
    if (length(bad)) {
      cli::cli_abort("Unknown {what} {.val {bad}}; known: {.val {known}}.")
    }
  }
  unknown(candidates$task, tasks, "task")
  unknown(candidates$grouping, groupings, "grouping")
  unknown(candidates$engine, engines, "engine")
  baselines <- table(factor(
    candidates$task[candidates$baseline %in% TRUE],
    levels = unique(candidates$task)
  ))
  if (any(baselines != 1L)) {
    bad <- names(baselines)[baselines != 1L]
    cli::cli_abort("Task{?s} {.val {bad}} must have exactly one baseline row.")
  }
  needs <- list(
    nnet = c("penalty", "maxit"),
    glmnet = c("penalty", "mixture"),
    ranger = c("trees", "min_n", "seed"),
    null = character()
  )
  for (i in seq_len(nrow(candidates))) {
    id <- candidates$candidate[i]
    engine <- candidates$engine[i]
    unset <- needs[[engine]][is.na(unlist(candidates[i, needs[[engine]]]))]
    if (length(unset)) {
      cli::cli_abort("Candidate {.val {id}} ({engine}) needs {.field {unset}}.")
    }
    interacts <- !is.na(candidates$interaction[i]) &&
      !trimws(candidates$interaction[i]) %in% c("", "~")
    if (engine %in% c("ranger", "null") && interacts) {
      cli::cli_abort("Candidate {.val {id}} ({engine}) takes no interaction.")
    }
  }
  for (i in seq_len(nrow(candidates))) {
    id <- candidates$candidate[i]
    ok <- tryCatch(
      {
        candidate_formula(candidates[i, ])
        candidate_interaction(candidates[i, ])
        TRUE
      },
      error = function(e) FALSE
    )
    if (!ok) {
      cli::cli_abort("Candidate {.val {id}} has a formula that does not parse.")
    }
  }
  # The null model is parsnip's own; every other engine is its package.
  packages <- setdiff(unique(candidates$engine), "null")
  rlang::check_installed(
    c("recipes", "parsnip", "workflows", "butcher", packages),
    reason = "for the model candidates."
  )
  invisible(candidates)
}

#' A candidate's design formula and interaction
#'
#' @param candidate One row of [read_candidates()].
#'
#' @return `candidate_formula()`: a two-sided formula. `candidate_interaction()`:
#'   a one-sided formula, or `NULL` when the candidate has no interaction.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' candidate_formula(read_candidates()[1, ])
#' }
candidate_formula <- function(candidate) {
  check_columns(candidate, "formula")
  stats::as.formula(candidate$formula[[1]], env = globalenv())
}

#' @rdname candidate_formula
#' @export
candidate_interaction <- function(candidate) {
  check_columns(candidate, "interaction")
  text <- candidate$interaction[[1]]
  if (is.na(text)) {
    return(NULL)
  }
  stats::as.formula(text, env = globalenv())
}

#' A candidate's parsnip specification
#'
#' The model the candidate row names, with its settings fixed across folds so
#' the folds are comparable (no tuning, decision 0087):
#'
#' - `nnet`: a multinomial logit whose `penalty` is the weight decay (the
#'   plateau measured in decision 0076) and `maxit` the iteration cap.
#' - `glmnet`: a penalized multinomial logit at `penalty` (lambda) and
#'   `mixture` (1 is the lasso).
#' - `ranger`: a probability random forest of `trees` trees with leaves of at
#'   least `min_n` rows, seeded by `seed`, on one thread (a seeded forest is
#'   reproducible only at a fixed thread count).
#' - `null`: the training shares of the response, whatever the predictors.
#'
#' @param candidate One row of [read_candidates()].
#'
#' @return A parsnip model specification object.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' candidate_spec(read_candidates()[1, ])
#' }
candidate_spec <- function(candidate) {
  check_columns(candidate, "engine")
  engine <- candidate$engine[[1]]
  if (!engine %in% c("nnet", "glmnet", "ranger", "null")) {
    cli::cli_abort("No specification for engine {.val {engine}}.")
  }
  rlang::check_installed("parsnip", reason = "for the model candidates.")
  spec <- switch(
    engine,
    nnet = parsnip::multinom_reg(penalty = candidate$penalty[[1]]) |>
      parsnip::set_engine(
        "nnet",
        MaxNWts = 1e6,
        maxit = candidate$maxit[[1]],
        trace = FALSE
      ),
    glmnet = parsnip::multinom_reg(
      penalty = candidate$penalty[[1]],
      mixture = candidate$mixture[[1]]
    ) |>
      parsnip::set_engine("glmnet"),
    ranger = parsnip::rand_forest(
      trees = candidate$trees[[1]],
      min_n = candidate$min_n[[1]]
    ) |>
      # One thread: a seeded forest is reproducible only at a fixed thread
      # count, and the pipeline already runs a fit per crew worker.
      parsnip::set_engine(
        "ranger",
        seed = candidate$seed[[1]],
        num.threads = 1L
      ),
    null = parsnip::null_model() |>
      parsnip::set_engine("parsnip")
  )
  parsnip::set_mode(spec, "classification")
}

#' A forecast task
#'
#' What is predicted, apart from how (decision 0083): the rows every fold
#' trains and scores on, the response and its levels, the draft classes with
#' a fold, the metric set and the group rules. A candidate ([read_candidates()])
#' says how; [fit_candidate()], [predict_candidate()] and [score_candidate()]
#' take both, so a new model is a registry row and a new target is a new task.
#'
#' @param id The task id the registry's `task` column names.
#' @param rows The stacked fold rows: the response, `draft_class`, `role`
#'   (`train`/`test`), the scoring scope and the cluster key, with the
#'   features already encoded (no missing value in a model column).
#' @param response The response column, a factor over `levels`.
#' @param levels The response levels; the first is the reference a fitted group
#'   must have seen.
#' @param classes The draft classes the folds cover.
#' @param metrics A function of `(probs, observed)` returning one fold's metric
#'   rows (see [exit_metrics()]).
#' @param interval_metrics The metric columns [score_candidate()] bootstraps.
#' @param score_by The column the scores are split by, besides the pooled scope.
#' @param cluster The column the bootstrap resamples by (a person's seasons
#'   are not independent).
#' @param min_group Groups below this many training rows merge into `Other`.
#' @param min_fit_rows A group with fewer training rows is predicted at its
#'   training share rather than fitted.
#' @param summary_metrics A function of one fold's metric rows returning a
#'   named numeric vector, the leaderboard's metrics (decision 0087), or
#'   `NULL` for a task with no leaderboard.
#' @param primary The name of the `summary_metrics` value candidates are
#'   ranked on (lower is better).
#'
#' @return A `cfb_forecast_task` list carrying the arguments and `folds`, the
#'   training and test row counts per draft class.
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
forecast_task <- function(
  id,
  rows,
  response,
  levels,
  classes,
  metrics,
  interval_metrics,
  score_by,
  cluster,
  min_group = 1000L,
  min_fit_rows = 50L,
  summary_metrics = NULL,
  primary = NULL
) {
  check_columns(rows, c(response, "draft_class", "role", score_by, cluster))
  if (!is.function(metrics)) {
    cli::cli_abort("{.arg metrics} must be a function of (probs, observed).")
  }
  if (!is.null(summary_metrics) && !is.function(summary_metrics)) {
    cli::cli_abort("{.arg summary_metrics} must be a function or NULL.")
  }
  if (!identical(base::levels(rows[[response]]), levels)) {
    cli::cli_abort("{.val {response}} must be a factor over {.arg levels}.")
  }
  count <- function(role) {
    vapply(
      classes,
      \(k) sum(rows$draft_class == k & rows$role == role, na.rm = TRUE),
      integer(1)
    )
  }
  structure(
    list(
      id = id,
      rows = rows,
      response = response,
      levels = levels,
      classes = as.integer(classes),
      metrics = metrics,
      interval_metrics = interval_metrics,
      score_by = score_by,
      cluster = cluster,
      min_group = min_group,
      min_fit_rows = min_fit_rows,
      summary_metrics = summary_metrics,
      primary = primary,
      folds = tibble::tibble(
        draft_class = as.integer(classes),
        n_train = count("train"),
        n_test = count("test")
      )
    ),
    class = "cfb_forecast_task"
  )
}

#' One fold's rows of a forecast task
#'
#' The training (every row whose label settled before the class) or the test
#' rows (the class's own eligible seasons) of one draft class, in the task's
#' row order, with their encoded predictor columns.
#'
#' @param task A task ([forecast_task()]).
#' @param draft_class The fold's draft class.
#' @param role `train` or `test`.
#'
#' @return A tibble of the task rows in that fold and role.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' nrow(fold_rows(exit_task(rows), 2024L, "test"))
#' }
fold_rows <- function(task, draft_class, role = c("train", "test")) {
  check_task(task)
  role <- match.arg(role)
  dplyr::filter(
    task$rows,
    .data$draft_class == .env$draft_class,
    .data$role == .env$role
  )
}

#' The forecast folds as an rsample resampling set
#'
#' One split per draft class, trained on the rows the fold marks `train` and
#' assessed on its `test` rows, so the out-of-time rule of
#' [build_forecast_folds()] carries into `rsample`. A class with no training
#' or no test rows has no split. Built on demand rather than stored with the
#' task: each split holds its own copy of the fold's rows.
#'
#' @param task A task ([forecast_task()]).
#'
#' @return An `rset` with one split per scored draft class, ids `class_<year>`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' forecast_rset(exit_task(rows))
#' }
forecast_rset <- function(task) {
  check_task(task)
  rlang::check_installed("rsample", reason = "for the forecast folds.")
  rows <- task$rows
  classes <- sort(unique(rows$draft_class))
  folds <- lapply(classes, function(cls) rows[rows$draft_class == cls, ])
  keep <- vapply(
    folds,
    function(f) any(f$role == "train") && any(f$role == "test"),
    logical(1)
  )
  splits <- lapply(folds[keep], function(f) {
    rsample::make_splits(
      list(
        analysis = which(f$role == "train"),
        assessment = which(f$role == "test")
      ),
      data = f
    )
  })
  rsample::manual_rset(splits, paste0("class_", classes[keep]))
}

#' Fit one candidate on a fold's training rows
#'
#' The one fit function of the model stage. The candidate's formula is
#' checked against the rows (two-sided, the task's response on the left, every
#' variable a column, none missing) and so is the out-of-time guard (no
#' training row whose draft is at or after the class it trains for). Then one
#' workflow per group of the candidate's `grouping` (or one, `pooled`), so
#' every term interacts with the group. Groups thinner than the task's
#' `min_group` merge into `Other`; a group with fewer than `min_fit_rows` rows,
#' one observed level, no reference level or a failed fit is predicted at its
#' training share instead.
#'
#' The recipe turns categorical terms into treatment dummies with the
#' alphabetically first level as the reference; a level unseen in training
#' lands on that reference (`step_novel()` makes a dummy that `step_zv()` then
#' drops), and the interaction, when given, is added after the dummies exist.
#' The fitted workflows are slimmed with butcher's `axe_*()` steps (the prepped
#' recipe keeps a copy of the training data otherwise), and the fit records its
#' task, candidate and training rows, so a stored fit can be explained later
#' without leaking the assessed class. A group whose engine errored is marked
#' `failed`, so a broken candidate cannot pass for its training shares.
#'
#' @param train Training rows of `task` ([fold_rows()]), with `playerId` and
#'   `season`.
#' @param candidate One row of [read_candidates()].
#' @param task The task ([forecast_task()]) giving the response, its levels
#'   and the group rules.
#'
#' @return A `cfb_candidate_fit`: the per-group fits (a fitted workflow, or a
#'   constant share), the group map, the levels, the levels each group never
#'   saw, and `task`, `candidate` (the registry row) and `train_rows` (the
#'   training `playerId` and `season`).
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' task <- exit_task(rows, min_group = 1L, min_fit_rows = 5L)
#' fit_candidate(fold_rows(task, 2024L), read_candidates()[2, ], task)$groups
#' }
fit_candidate <- function(train, candidate, task) {
  check_task(task)
  rlang::check_installed(
    c("recipes", "parsnip", "workflows", "butcher"),
    reason = "for the model candidates."
  )
  check_columns(
    candidate,
    c("candidate", "formula", "interaction", "grouping")
  )
  if (nrow(candidate) != 1L) {
    cli::cli_abort("{.arg candidate} must be one registry row.")
  }
  response <- task$response
  check_columns(train, c("playerId", "season"))
  formula <- candidate_formula(candidate)
  if (length(formula) != 3L) {
    cli::cli_abort(
      "{.arg formula} must be two-sided, like {.code state ~ team}."
    )
  }
  if (!identical(all.vars(formula[[2L]]), response)) {
    cli::cli_abort("{.arg formula} must have {.val {response}} on the left.")
  }
  absent <- setdiff(all.vars(formula), names(train))
  if (length(absent)) {
    cli::cli_abort(c(
      "{.arg formula} uses {.val {absent}}, not a column of the data.",
      "i" = "Available: {.val {names(train)}}."
    ))
  }
  if (
    all(c("draft_year", "draft_class") %in% names(train)) &&
      any(train$draft_year >= train$draft_class, na.rm = TRUE)
  ) {
    cli::cli_abort(c(
      "Training rows include drafts at or after the class they train for.",
      "i" = "Train on {.code fold_rows(task, class, \"train\")} only."
    ))
  }
  grouping <- candidate$grouping[[1]]
  frame <- train[unique(all.vars(formula))]
  frame[[response]] <- factor(
    as.character(frame[[response]]),
    levels = task$levels
  )
  na_cols <- names(frame)[vapply(frame, anyNA, logical(1))]
  if (length(na_cols)) {
    cli::cli_abort("Missing values in {.val {na_cols}} would drop rows.")
  }
  group <- if (identical(grouping, "pooled")) {
    rep("pooled", nrow(train))
  } else {
    check_columns(train, grouping)
    as.character(train[[grouping]])
  }
  if (anyNA(group)) {
    cli::cli_abort("Missing values in the grouping column {.val {grouping}}.")
  }
  sizes <- table(group)
  groups <- tibble::tibble(group = names(sizes), n_train = as.integer(sizes)) |>
    dplyr::mutate(
      model_group = dplyr::if_else(
        .data$n_train < task$min_group,
        "Other",
        .data$group
      )
    )
  model_group <- groups$model_group[match(group, groups$group)]
  interact <- candidate_interaction(candidate)
  spec <- candidate_spec(candidate)
  reference <- task$levels[[1]]
  constant <- function(share, n, failed = FALSE) {
    list(
      kind = "constant",
      share = share,
      states = names(share),
      n = n,
      failed = failed
    )
  }
  # Not butcher::butcher(): its axe_fitted() step removes what nnet needs to
  # predict. These four keep predictions identical and cut a fit from about
  # 177 MB to 34 MB (the prepped recipe holds the training data).
  slim <- function(x) {
    x |>
      butcher::axe_data() |>
      butcher::axe_env() |>
      butcher::axe_call() |>
      butcher::axe_ctrl()
  }
  fit_one <- function(rows) {
    rows[[response]] <- droplevels(rows[[response]])
    seen <- base::levels(rows[[response]])
    share <- prop.table(table(rows[[response]]))
    if (
      nrow(rows) < task$min_fit_rows ||
        length(seen) < 2L ||
        !reference %in% seen
    ) {
      return(constant(share, nrow(rows)))
    }
    recipe <- recipes::recipe(formula, data = rows) |>
      recipes::step_novel(recipes::all_nominal_predictors()) |>
      recipes::step_dummy(recipes::all_nominal_predictors()) |>
      recipes::step_zv(recipes::all_predictors())
    if (!is.null(interact)) {
      # Inject the formula itself: a bare `interact` would print as a symbol.
      recipe <- rlang::inject(recipes::step_interact(recipe, !!interact))
    }
    wf <- workflows::workflow() |>
      workflows::add_recipe(recipe) |>
      workflows::add_model(spec)
    fit <- tryCatch(
      suppressWarnings(parsnip::fit(wf, data = rows)),
      error = function(e) NULL
    )
    if (is.null(fit)) {
      # Kept apart from a thin group: a failed engine must not pass for a fit.
      return(constant(share, nrow(rows), failed = TRUE))
    }
    list(kind = "workflow", fit = slim(fit), states = seen, n = nrow(rows))
  }
  fits <- lapply(split(frame, model_group), fit_one)
  missing_states <- purrr::map_dfr(names(fits), function(g) {
    tibble::tibble(
      model_group = g,
      state = setdiff(task$levels, fits[[g]]$states)
    )
  })
  cli::cli_inform(
    "Fitted {.val {candidate$candidate}} on {sum(sizes)} row{?s} in
     {length(fits)} group{?s}."
  )
  structure(
    list(
      fits = fits,
      groups = groups,
      grouping = grouping,
      predictors = all.vars(formula[[3L]]),
      states = task$levels,
      missing_states = missing_states,
      task = task$id,
      candidate = candidate,
      train_rows = dplyr::distinct(train, .data$playerId, .data$season)
    ),
    class = "cfb_candidate_fit"
  )
}

#' Predict from a fitted candidate
#'
#' Scores rows with [fit_candidate()]'s per-group fits: one probability column
#' per response level, summing to 1, identical columns whether a group was
#' fitted or predicted at its training share. A group the fit never met scores
#' with `Other`; a level a group never saw keeps probability 0.
#'
#' @param fit A fit from [fit_candidate()].
#' @param new The rows to score, with the fit's predictor and grouping columns.
#'
#' @return A tibble with one column per response level, one row per row of
#'   `new`, in order.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' task <- exit_task(rows, min_group = 1L, min_fit_rows = 5L)
#' fit <- fit_candidate(fold_rows(task, 2024L), read_candidates()[2, ], task)
#' head(predict_candidate(fit, fold_rows(task, 2024L, "test")))
#' }
predict_candidate <- function(fit, new) {
  if (!inherits(fit, "cfb_candidate_fit")) {
    cli::cli_abort("{.arg fit} must come from {.fn fit_candidate}.")
  }
  grouped <- !identical(fit$grouping, "pooled")
  check_columns(new, c(fit$predictors, if (grouped) fit$grouping))
  states <- fit$states
  probs <- matrix(
    0,
    nrow = nrow(new),
    ncol = length(states),
    dimnames = list(NULL, states)
  )
  if (!nrow(new)) {
    return(tibble::as_tibble(probs))
  }
  group <- if (grouped) as.character(new[[fit$grouping]]) else "pooled"
  group <- rep_len(group, nrow(new))
  assigned <- fit$groups$model_group[match(group, fit$groups$group)]
  if (anyNA(assigned)) {
    if (!"Other" %in% names(fit$fits)) {
      cli::cli_abort(c(
        "No fitted group for {.val {unique(group[is.na(assigned)])}}.",
        "i" = "A group missing from the fit needs the {.val Other} merge."
      ))
    }
    assigned[is.na(assigned)] <- "Other"
  }
  frame <- new[fit$predictors]
  for (g in unique(assigned)) {
    at <- assigned == g
    one <- fit$fits[[g]]
    if (identical(one$kind, "constant")) {
      p <- matrix(
        rep(one$share, each = sum(at)),
        nrow = sum(at),
        dimnames = list(NULL, names(one$share))
      )
    } else {
      pred <- stats::predict(one$fit, new_data = frame[at, ], type = "prob")
      p <- as.matrix(pred)
      named <- paste0(".pred_", one$states)
      if (!all(colnames(p) %in% named)) {
        # With two observed levels parsnip returns the engine's single
        # probability vector (the second level's) as one wide row.
        second <- as.numeric(p)
        p <- cbind(1 - second, second)
        colnames(p) <- one$states
      } else {
        colnames(p) <- sub("^\\.pred_", "", colnames(p))
      }
    }
    probs[at, colnames(p)] <- p
  }
  total <- rowSums(probs)
  if (any(!is.finite(total) | total <= 0)) {
    cli::cli_abort("The candidate produced rows that do not sum to 1.")
  }
  tibble::as_tibble(probs / total)
}

#' Logistic recalibration of one event's probabilities
#'
#' The intercept and slope of `truth ~ qlogis(prob)`, the measured calibration
#' of one event's predicted probability against its 0/1 indicator; `NA` where
#' the event never or always happened, so no slope exists.
#' `logit_calibration()` clips the probabilities and calls `logit_fit()`, the
#' iteratively reweighted least squares of `glm.fit` (same start, same deviance
#' stopping rule, so the same iterates) with the two-parameter normal
#' equations solved directly: the bootstrap refits it thousands of times. Any
#' case the shortcut does not cover (a fitted probability at the boundary, a
#' singular system, no convergence in 25 steps) is handed to `glm.fit`, so the
#' answer never differs by design.
#'
#' @param prob The predicted probability of the event.
#' @param truth The event's 0/1 indicator.
#' @param x The predictor (the logit of the predicted probability).
#' @param y The 0/1 response, with both values present.
#'
#' @return A length-2 numeric: the intercept and the slope, `NA` where no fit
#'   exists or `glm.fit` does not converge.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' logit_calibration(c(0.1, 0.4, 0.9), c(0, 0, 1))
#' }
logit_calibration <- function(prob, truth) {
  ok <- is.finite(prob) & !is.na(truth)
  x <- stats::qlogis(pmin(pmax(prob[ok], 1e-8), 1 - 1e-8))
  y <- truth[ok]
  if (length(y) < 2L || length(unique(y)) < 2L) {
    return(c(NA_real_, NA_real_))
  }
  logit_fit(x, y)
}

#' @rdname logit_calibration
logit_fit <- function(x, y) {
  slow <- function() {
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
  eps <- 10 * .Machine$double.eps
  deviance <- function(mu) {
    -2 * sum(ifelse(y == 1, log(mu), log1p(-mu)))
  }
  mu <- (y + 0.5) / 2
  eta <- log(mu / (1 - mu))
  dev_old <- deviance(mu)
  for (iter in 1:25) {
    w <- mu * (1 - mu)
    z <- eta + (y - mu) / w
    sw <- sum(w)
    swx <- sum(w * x)
    swxx <- sum(w * x * x)
    det <- sw * swxx - swx^2
    if (!is.finite(det) || det <= 1e-12 * sw * swxx) {
      return(slow())
    }
    swz <- sum(w * z)
    swxz <- sum(w * x * z)
    beta <- c(swxx * swz - swx * swxz, sw * swxz - swx * swz) / det
    eta <- beta[1L] + beta[2L] * x
    mu <- 1 / (1 + exp(-eta))
    if (!all(is.finite(mu)) || any(mu < eps | mu > 1 - eps)) {
      return(slow())
    }
    dev <- deviance(mu)
    if (abs(dev - dev_old) / (abs(dev) + 0.1) < 1e-8) {
      return(beta)
    }
    dev_old <- dev
  }
  slow()
}

#' One fold's scores of a candidate, pooled and per scope
#'
#' The task's metric set ([forecast_task()]) on the fold's test rows, pooled
#' and per value of the task's `score_by` column, with a 2.5%/97.5% percentile
#' interval on every interval metric from `draws` resamples of the scored rows
#' clustered by the task's `cluster` key. No model is refit: the interval
#' measures how precisely the fold's performance is known from the rows it
#' scored, which is what the page's claims are about.
#'
#' @param probs The fold's predicted probabilities ([predict_candidate()]).
#' @param test The fold's scored rows.
#' @param train The fold's training rows, for the row counts.
#' @param task The task ([forecast_task()]).
#' @param draws Bootstrap resamples; fewer than 2 returns no interval.
#'
#' @return A tibble of score rows, one per scope and metric row, with
#'   `scope`, the `score_by` value, `n_train`, `n_test`, the metrics and a
#'   `_ci_low`/`_ci_high` pair per interval metric.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' task <- exit_task(rows, min_group = 1L, min_fit_rows = 5L)
#' test <- fold_rows(task, 2024L, "test")
#' fit <- fit_candidate(fold_rows(task, 2024L), read_candidates()[2, ], task)
#' score_candidate(predict_candidate(fit, test), test, fold_rows(task, 2024L), task, 9L)
#' }
score_candidate <- function(probs, test, train, task, draws = 200L) {
  check_task(task)
  check_columns(test, c(task$response, task$score_by, task$cluster))
  check_columns(train, task$score_by)
  if (nrow(probs) != nrow(test)) {
    cli::cli_abort("{.arg probs} and {.arg test} must have the same rows.")
  }
  measured <- task$interval_metrics
  with_interval <- function(p, observed, person) {
    point <- task$metrics(p, observed)
    for (m in measured) {
      point[[paste0(m, "_ci_low")]] <- NA_real_
      point[[paste0(m, "_ci_high")]] <- NA_real_
    }
    clusters <- split(seq_len(nrow(p)), person)
    if (draws < 2L || length(clusters) < 2L) {
      return(point)
    }
    resampled <- purrr::map(seq_len(draws), function(i) {
      pick <- sample(seq_along(clusters), replace = TRUE)
      idx <- unlist(clusters[pick], use.names = FALSE)
      task$metrics(p[idx, , drop = FALSE], observed[idx])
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
  by <- task$score_by
  group <- tidyr::replace_na(as.character(test[[by]]), "(unknown)")
  train_group <- tidyr::replace_na(as.character(train[[by]]), "(unknown)")
  scopes <- c("pooled", sort(unique(group)))
  purrr::map_dfr(scopes, function(g) {
    pooled <- identical(g, "pooled")
    keep <- if (pooled) rep(TRUE, nrow(test)) else group == g
    metrics <- with_interval(
      probs[keep, , drop = FALSE],
      test[[task$response]][keep],
      test[[task$cluster]][keep]
    )
    metrics |>
      dplyr::mutate(
        scope = if (pooled) "pooled" else by,
        !!by := if (pooled) NA_character_ else g,
        n_train = if (pooled) nrow(train) else sum(train_group == g),
        n_test = sum(keep),
        .before = 1L
      )
  })
}

#' The fold grid of a task: one row per draft class and candidate
#'
#' The branch grid of the pipeline's fit and score targets, in the order the
#' scores stack them (class, then registry order). Each row carries its
#' candidate's registry columns and `seed_offset`, the candidate's position
#' among the task's candidates (0 for the first), which offsets the bootstrap
#' seed ([score_forecast_fold()]).
#'
#' @param task A task ([forecast_task()]).
#' @param candidates The registry ([read_candidates()]); rows for other tasks
#'   are ignored.
#' @param expensive Keep the rows marked `expensive`? The pipeline passes
#'   `CFB2NFL_LEADERBOARD_FULL` (decision 0087).
#'
#' @return A tibble with `draft_class`, the registry columns but `label` and
#'   `description`, and `seed_offset`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' build_forecast_fold_grid(exit_task(rows), read_candidates())
#' }
build_forecast_fold_grid <- function(task, candidates, expensive = TRUE) {
  check_task(task)
  check_columns(candidates, c("candidate", "task"))
  chosen <- candidates[candidates$task == task$id, , drop = FALSE]
  # The offset is the registry position, counted before any row is left out,
  # so a flagged-off candidate never moves another one's seed.
  chosen$seed_offset <- seq_len(nrow(chosen)) - 1L
  if (!isTRUE(expensive) && "expensive" %in% names(chosen)) {
    chosen <- chosen[!chosen$expensive %in% TRUE, , drop = FALSE]
  }
  # A branch is named by a hash of its row: rewording a label or description
  # must not refit the candidate.
  chosen$description <- NULL
  chosen$label <- NULL
  tidyr::expand_grid(draft_class = task$classes, chosen)
}

#' Fit and predict one fold of a candidate
#'
#' The expensive step the scores and the predictions share (decisions 0082 and
#' 0083): one [fit_candidate()] per fold and candidate on the class's training
#' rows, kept with the predicted probabilities of the class's test rows. The
#' fit itself is kept only when the registry row says `keep_fit` (a stored fit
#' is about 34 MB; F32 explains the kept ones), so a candidate that is only
#' scored costs the store its probabilities. The fit is seeded here (the `nnet`
#' start draws from the global stream) with the row's `seed`, or
#' `seed + 10 * draft_class + seed_offset` when it has none, and the caller's
#' stream is restored (decision 0087): a fold's probabilities do not depend on
#' the branch name, so adding a registry row never moves another candidate.
#'
#' @param task A task ([forecast_task()]).
#' @param fold One row of [build_forecast_fold_grid()].
#' @param seed Base seed for rows without their own `seed`.
#'
#' @return A tibble with `draft_class`, `candidate`, `variant`, `seed_offset`,
#'   `publish`, `fit_seconds` (elapsed seconds of the fit), `failed_groups`
#'   (groups whose engine errored and fell back to training shares) and the
#'   list columns `fit` (the [fit_candidate()] result, or `NULL` when not
#'   kept) and `probs` (a tibble per [predict_candidate()]). Zero rows when
#'   the class has no training or no test rows.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' task <- exit_task(rows, min_group = 1L, min_fit_rows = 5L)
#' grid <- build_forecast_fold_grid(task, read_candidates())
#' fit_forecast_fold(task, grid[grid$variant == "additive", ][1, ])
#' }
fit_forecast_fold <- function(task, fold, seed = 20261218L) {
  check_task(task)
  check_columns(
    fold,
    c(
      "draft_class",
      "candidate",
      "variant",
      "seed_offset",
      "keep_fit",
      "publish",
      "seed"
    )
  )
  empty <- tibble::tibble(
    draft_class = integer(),
    candidate = character(),
    variant = character(),
    seed_offset = integer(),
    publish = logical(),
    fit_seconds = double(),
    failed_groups = integer(),
    fit = list(),
    probs = list()
  )
  if (!nrow(fold)) {
    return(empty)
  }
  if (nrow(fold) != 1L) {
    cli::cli_abort("{.arg fold} must be one row of the fold grid.")
  }
  train <- fold_rows(task, fold$draft_class, "train")
  test <- fold_rows(task, fold$draft_class, "test")
  if (!nrow(train) || !nrow(test)) {
    return(empty)
  }
  fit_seed <- if (is.na(fold$seed)) {
    seed + 10L * as.integer(fold$draft_class) + as.integer(fold$seed_offset)
  } else {
    fold$seed
  }
  withr::local_seed(fit_seed)
  started <- proc.time()[["elapsed"]]
  fitted <- fit_candidate(train, fold, task)
  elapsed <- proc.time()[["elapsed"]] - started
  # Predict before building the tibble: inside tibble() a `fit` column would
  # mask the fit.
  probs <- predict_candidate(fitted, test)
  failed <- sum(vapply(fitted$fits, \(f) isTRUE(f$failed), logical(1)))
  tibble::tibble(
    draft_class = as.integer(fold$draft_class),
    candidate = fold$candidate,
    variant = fold$variant,
    seed_offset = as.integer(fold$seed_offset),
    publish = isTRUE(fold$publish),
    fit_seconds = elapsed,
    failed_groups = as.integer(failed),
    fit = list(if (isTRUE(fold$keep_fit)) fitted),
    probs = list(probs)
  )
}

#' Score one fold of a candidate
#'
#' The bootstrap half of the published scores for a single draft class and
#' candidate, so the pipeline can run each as its own target. A candidate the
#' registry does not `publish` is skipped: the leaderboard scores it with its
#' own paired draws ([score_leaderboard_candidate()]). The stream is seeded here,
#' after any fit (the `nnet` start draws from the global stream), as
#' `seed + 10 * draft_class + seed_offset`, so the intervals do not depend on
#' where the fit ran or in which order folds are scored; the caller's own
#' stream is restored.
#'
#' @param task A task ([forecast_task()]).
#' @param fold One row of [fit_forecast_fold()]'s result.
#' @param draws Bootstrap resamples per metric interval.
#' @param seed Base seed, so a rerun stores the same intervals.
#'
#' @return A tibble of score rows ([score_candidate()]) with `draft_class` and
#'   `variant` first; `NULL` where the class has no training or no test rows,
#'   or the candidate is not published.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' task <- exit_task(rows, min_group = 1L, min_fit_rows = 5L)
#' grid <- build_forecast_fold_grid(task, read_candidates())
#' score_forecast_fold(task, fit_forecast_fold(task, grid[2, ]), draws = 9L)
#' }
score_forecast_fold <- function(task, fold, draws = 200L, seed = 20261218L) {
  check_task(task)
  check_columns(
    fold,
    c("draft_class", "variant", "seed_offset", "publish", "probs")
  )
  if (!nrow(fold) || !isTRUE(fold$publish)) {
    return(NULL)
  }
  train <- fold_rows(task, fold$draft_class, "train")
  test <- fold_rows(task, fold$draft_class, "test")
  if (!nrow(train) || !nrow(test)) {
    return(NULL)
  }
  withr::local_seed(
    seed + 10L * as.integer(fold$draft_class) + fold$seed_offset
  )
  score_candidate(fold$probs[[1L]], test, train, task, draws) |>
    dplyr::mutate(
      draft_class = fold$draft_class,
      variant = fold$variant,
      .before = 1L
    )
}

#' Add the across-classes rows to the per-fold scores
#'
#' The published score table: the per-fold scores plus an across-classes row
#' (`draft_class` `NA`) carrying the mean of the fold metrics with the counts
#' summed, ordered by variant, scope, position group, class and event.
#'
#' @param per_fold The stacked per-fold scores ([score_forecast_fold()]).
#'
#' @return The published score table.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' head(summarise_candidate_scores(load_fixture("exit_model_scores")))
#' }
summarise_candidate_scores <- function(per_fold) {
  check_columns(
    per_fold,
    c("variant", "scope", "position_group", "event", "draft_class")
  )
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

#' Read a stored candidate fit
#'
#' The boundary reader for interactive use (SHAP explanations, F32): one fold's
#' [fit_candidate()] result from the pipeline's `forecast_fold_fits` target.
#' Only candidates marked `keep_fit` in the registry have a stored fit.
#'
#' @param candidate The candidate id.
#' @param draft_class The fold's draft class.
#' @param store The `targets` data store.
#'
#' @return A `cfb_candidate_fit`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' if (dir.exists("_targets")) { # needs a built pipeline store
#'   read_candidate_fit("exit_full", 2024L)$groups
#' }
#' }
read_candidate_fit <- function(
  candidate,
  draft_class,
  store = targets::tar_config_get("store")
) {
  fits <- targets::tar_read_raw("forecast_fold_fits", store = store)
  hit <- fits$candidate == candidate & fits$draft_class == draft_class
  if (!any(hit)) {
    cli::cli_abort(c(
      "No fold of {.val {candidate}} for draft class {.val {draft_class}}.",
      "i" = "Candidates: {.val {unique(fits$candidate)}};
             classes: {.val {sort(unique(fits$draft_class))}}."
    ))
  }
  fit <- fits$fit[[which(hit)[1L]]]
  if (is.null(fit)) {
    cli::cli_abort(
      "{.val {candidate}} keeps no fit; set {.code keep_fit: true} in the registry."
    )
  }
  fit
}

#' Check a forecast task argument
#'
#' @param task The object to check.
#' @param arg,call The argument name and environment the error reports.
#'
#' @return `task`, invisibly.
#' @family model stage
#' @keywords internal
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' class(check_task(exit_task(rows)))
#' }
check_task <- function(
  task,
  arg = rlang::caller_arg(task),
  call = rlang::caller_env()
) {
  if (!inherits(task, "cfb_forecast_task")) {
    cli::cli_abort(
      "{.arg {arg}} must be a forecast task ({.fn forecast_task}).",
      call = call
    )
  }
  invisible(task)
}
