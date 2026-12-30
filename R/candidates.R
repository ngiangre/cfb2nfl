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
#'   (`NA` for none), `penalty`, `maxit`, `grouping`, `keep_fit` and
#'   `description`.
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
    penalty = field("penalty", numeric(1)),
    maxit = as.integer(field("maxit", numeric(1))),
    grouping = field("grouping", character(1)),
    keep_fit = field("keep_fit", logical(1), FALSE),
    description = field("description", character(1), "")
  ) |>
    dplyr::mutate(
      interaction = dplyr::if_else(
        trimws(.data$interaction) %in% c("", "~"),
        NA_character_,
        .data$interaction
      )
    )
}

#' Check the candidate registry
#'
#' The boundary check of the candidate functions: ids are unique, each task
#' and grouping is one this codebase can fit, every formula and interaction
#' parses, and the engine packages are installed. Run once where the registry
#' is read, so a bad row fails before any fit.
#'
#' @param candidates A registry from [read_candidates()].
#' @param tasks Tasks that can be fitted.
#' @param groupings Groupings that can be fitted.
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
  groupings = "position_group"
) {
  check_columns(
    candidates,
    c("candidate", "task", "formula", "penalty", "maxit", "grouping")
  )
  dup <- unique(candidates$candidate[duplicated(candidates$candidate)])
  if (length(dup)) {
    cli::cli_abort("Candidate id{?s} {.val {dup}} {?is/are} listed twice.")
  }
  bad_task <- setdiff(candidates$task, tasks)
  if (length(bad_task)) {
    cli::cli_abort("Unknown task {.val {bad_task}}; known: {.val {tasks}}.")
  }
  bad_grouping <- setdiff(candidates$grouping, groupings)
  if (length(bad_grouping)) {
    cli::cli_abort(
      "Unknown grouping {.val {bad_grouping}}; known: {.val {groupings}}."
    )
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
  rlang::check_installed(
    c("recipes", "parsnip", "workflows", "butcher"),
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

#' Fit one candidate on a fold's training rows
#'
#' The one fit function of the model stage: the candidate's formula,
#' interaction and engine settings go to [fit_exit_workflow()], the fitted
#' workflows are slimmed with butcher's `axe_*()` steps (the prepped recipe keeps
#' a copy of the training data otherwise), and the fit records which candidate
#' and which training rows it came from, so a stored fit can be explained
#' later without leaking the assessed class.
#'
#' @param train Training rows ([build_exit_state_rows()]), with `state`,
#'   `playerId` and `season`.
#' @param candidate One row of [read_candidates()].
#' @param min_group,min_fit_rows Group rules ([fit_exit_workflow()]).
#'
#' @return A `cfb_exit_workflow` carrying `candidate` (the registry row) and
#'   `train_rows` (the training `playerId` and `season`).
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' rows <- build_exit_state_rows(forecast_folded_rows(
#'   load_fixture("model_table"),
#'   load_fixture("person_season"),
#'   load_fixture("outcomes")
#' ))
#' fit_candidate(rows, read_candidates()[2, ], min_group = 1L, min_fit_rows = 5L)
#' }
fit_candidate <- function(
  train,
  candidate,
  min_group = 1000L,
  min_fit_rows = 50L
) {
  check_columns(train, c("state", "playerId", "season"))
  check_columns(candidate, c("candidate", "formula", "penalty", "maxit"))
  if (nrow(candidate) != 1L) {
    cli::cli_abort("{.arg candidate} must be one registry row.")
  }
  fit <- fit_exit_workflow(
    train,
    candidate_formula(candidate),
    interact = candidate_interaction(candidate),
    spec = exit_model_spec(candidate$penalty, candidate$maxit),
    min_group = min_group,
    min_fit_rows = min_fit_rows
  )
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
  for (g in names(fit$fits)) {
    if (identical(fit$fits[[g]]$kind, "workflow")) {
      fit$fits[[g]]$fit <- slim(fit$fits[[g]]$fit)
    }
  }
  fit$candidate <- candidate
  fit$train_rows <- dplyr::distinct(train, .data$playerId, .data$season)
  fit
}
