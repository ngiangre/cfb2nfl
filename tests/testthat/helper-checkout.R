# Tests that read repo files (inst/, vignettes/, data/) need the source
# checkout: present under `devtools::test()` and in CI, absent inside an
# R CMD check tree (no DESCRIPTION to find).

checkout_path <- function(...) {
  root <- tryCatch(pkgload::pkg_path(), error = function(e) NULL)
  if (is.null(root)) {
    return(NULL)
  }
  file.path(root, ...)
}

skip_without_checkout <- function() {
  testthat::skip_if(
    is.null(checkout_path()),
    "no source checkout (R CMD check)"
  )
}
