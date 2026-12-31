# Path helpers. `app_sys()` resolves files under `inst/` (the name predates
# the retired Shiny app; it is kept because card thumbnails hash its body).

#' Access files under `inst/`
#'
#' @param ... character vectors, specifying subdirectory and file(s)
#' within `inst/`. The default, none, returns the root.
#' @return A single path: `<working directory>/inst/...` when that exists
#'   (running from the project root), otherwise `system.file(..., package =
#'   "cfb2nfl")`; `""` when neither has the file.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' app_sys("dict", "picks.yml")
#' file.exists(app_sys("extdata", "stat_taxonomy.csv"))
#' }
app_sys <- function(...) {
  # The repo is never installed (decision 0042): read inst/ from the checkout
  # when running from the project root (tar_make(), the site build), so a stale
  # installed copy can never shadow it. Elsewhere (tests, load_all() from a
  # subdirectory) pkgload's system.file() shim points at the checkout too.
  p <- file.path(getwd(), "inst", ...)
  if (!file.exists(p)) {
    p <- system.file(..., package = "cfb2nfl")
  }
  p
}
