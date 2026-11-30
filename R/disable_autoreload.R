# Disable Shiny's autoreload for this app. Autoreload re-runs the whole app
# (including expensive QueryChat setup) on every file save, which is slow and
# can drop the chat state. Call once before shinyApp() starts.

#' Turn off Shiny's autoreload for this app
#'
#' Autoreload re-runs the whole app, including the QueryChat setup, on every
#' file save, which is slow and can drop the chat state. [run_app()] calls
#' this once before the app starts.
#' @return `NULL`, invisibly. Sets the `shiny.autoreload` option and Shiny
#'   option to `FALSE`.
#' @family app modules
#' @keywords internal
#' @examples
#' \dontrun{
#' old <- options(shiny.autoreload = TRUE)
#' disable_autoreload()
#' getOption("shiny.autoreload")
#' options(old)
#' }
disable_autoreload <- function() {
  options(shiny.autoreload = FALSE)
  shiny::shinyOptions(autoreload = FALSE)
  invisible(NULL)
}
