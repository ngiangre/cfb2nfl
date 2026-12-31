# One count for the F30 criteria (issue #274), so numbers compare across steps.
#
# Run from the repo root:  Rscript data-raw/count-codebase.R [--manifest]
#
#   functions  top-level `name <- function` definitions in R/*.R
#   target_calls  tar_target-family calls in _targets.R (the criterion's count)
#   manifest   rows of targets::tar_manifest() (--manifest; loads the pipeline)
#   lines      lines per file, largest first

count_functions <- function(dir = "R") {
  files <- list.files(dir, "\\.R$", full.names = TRUE)
  rows <- lapply(files, function(f) {
    ex <- as.list(parse(f, keep.source = FALSE))
    nm <- vapply(
      ex,
      function(e) {
        ok <- is.call(e) &&
          length(e) == 3L &&
          (identical(e[[1]], as.name("<-")) ||
            identical(e[[1]], as.name("="))) &&
          is.name(e[[2]]) &&
          is.call(e[[3]]) &&
          identical(e[[3]][[1]], as.name("function"))
        if (ok) as.character(e[[2]]) else NA_character_
      },
      ""
    )
    nm <- nm[!is.na(nm)]
    data.frame(
      file = rep(basename(f), length(nm)),
      name = nm,
      stringsAsFactors = FALSE
    )
  })
  do.call(rbind, rows)
}

count_target_calls <- function(path = "_targets.R") {
  txt <- readLines(path)
  sum(grepl(
    "\\btar_(target|target_raw|map|file|qs|parquet|force|combine)\\(",
    txt
  ))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  fns <- count_functions()
  cat("functions   ", nrow(fns), "\n")
  cat("target_calls", count_target_calls(), "\n")
  if ("--manifest" %in% args) {
    cat("manifest    ", nrow(targets::tar_manifest(fields = "name")), "\n")
  }
  cat("targets_R_lines", length(readLines("_targets.R")), "\n\n")
  per_file <- sort(table(fns$file), decreasing = TRUE)
  cat("functions per file (top 15):\n")
  print(utils::head(per_file, 15))
}
