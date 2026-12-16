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
#' count as no entry but feed the censored sensitivity analysis.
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
    dplyr::select(-"status_end_of_season", -"draft_eligible")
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
