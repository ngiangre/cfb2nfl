#' Run the Shiny Application
#'
#' @param ... arguments to pass to golem_opts.
#' See `?golem::get_golem_options` for more details.
#' @inheritParams shiny::shinyApp
#'
#' @return A Shiny app object (printing it runs the app), with the golem
#'   options attached.
#' @family app modules
#' @export
#' @importFrom shiny shinyApp
#' @examples
#' \dontrun{
#' # Opens the app in a browser, on the toy bundle; interactive sessions only.
#' if (interactive()) {
#'   withr::with_envvar(c(CFB2NFL_DB = example_duckdb()), print(run_app()))
#' }
#' }
run_app <- function(
  onStart = NULL,
  options = list(),
  enableBookmarking = NULL,
  uiPattern = "/",
  ...
) {
  disable_autoreload()
  golem::with_golem_options(
    app = shiny::shinyApp(
      ui = app_ui,
      server = app_server,
      onStart = onStart,
      options = options,
      enableBookmarking = enableBookmarking,
      uiPattern = uiPattern
    ),
    golem_opts = list(...)
  )
}
