# Modeling stage (placeholder). Wired into the pipeline (decision 0004) so the
# DAG is complete end-to-end, but no real model is fit yet — v1 modeling (Breiman
# two-cultures; out-of-time evaluation) is a later, deliberate piece of work.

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
