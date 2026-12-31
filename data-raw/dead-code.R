# Dead-code sweep (F30, plans/dead-code-sweep.md rules).
#
# Run from the repo root:  Rscript data-raw/dead-code.R
#
# Roots: every word in the top-level non-function code of R/, and every word
# in _targets.R, app.R, targets/, vignettes/, data-raw/, inst/ (not
# fixtures), site/, .github/, .claude/ (the edit hook) and parity/. Edges: a function references every word in its body
# (symbols and string constants). Candidate = unreachable from the roots.
# Tests are not roots. Loose word matching errs toward keeping.

source("data-raw/count-codebase.R")

words <- function(x) {
  unique(unlist(regmatches(x, gregexpr("[A-Za-z._][A-Za-z0-9._]*", x))))
}

fns <- count_functions()
files <- list.files("R", "\\.R$", full.names = TRUE)

bodies <- list()
root_text <- character()
for (f in files) {
  ex <- as.list(parse(f, keep.source = TRUE))
  for (e in ex) {
    is_fn <- is.call(e) &&
      length(e) == 3L &&
      (identical(e[[1]], as.name("<-")) || identical(e[[1]], as.name("="))) &&
      is.name(e[[2]]) &&
      is.call(e[[3]]) &&
      identical(e[[3]][[1]], as.name("function"))
    txt <- paste(deparse(e), collapse = "\n")
    if (is_fn) {
      bodies[[as.character(e[[2]])]] <- words(txt)
    } else {
      root_text <- c(root_text, txt)
    }
  }
}

ext <- c(
  "_targets.R",
  "app.R",
  list.files(
    c(
      "targets",
      "vignettes",
      "data-raw",
      "inst",
      "site",
      ".github",
      ".claude",
      "parity"
    ),
    recursive = TRUE,
    full.names = TRUE,
    all.files = TRUE
  )
)
# Source files only: vignettes/ holds gigabytes of rendered HTML and JS libs.
ext <- ext[
  file.exists(ext) &
    !dir.exists(ext) &
    grepl("\\.(R|r|qmd|Rmd|yml|yaml|md|ejs|scss|ojs|sh)$", ext) &
    !grepl("fixtures|_files/|_freeze|thumb[.]json|explorer-data|\\.html$", ext)
]
# Data-ish text (csv, json) only if small enough to be a registry
ext <- ext[file.size(ext) < 300e3]
ext <- setdiff(ext, c("data-raw/dead-code.R", "data-raw/count-codebase.R"))
for (f in ext) {
  root_text <- c(
    root_text,
    tryCatch(readLines(f, warn = FALSE), error = \(e) "")
  )
}
roots <- words(root_text)

names_all <- names(bodies)
live <- intersect(names_all, roots)
repeat {
  refs <- unique(unlist(bodies[live]))
  new <- setdiff(intersect(names_all, refs), live)
  if (!length(new)) {
    break
  }
  live <- c(live, new)
}
dead <- setdiff(names_all, live)
# S3 methods are reached by dispatch, not by name
dead <- dead[!grepl("^(print|format|summary|plot|as\\.[a-z]+)\\.", dead)]
out <- fns[fns$name %in% dead, ]
out <- out[order(out$file, out$name), ]
print(out, row.names = FALSE)
cat("\ncandidates:", nrow(out), "of", nrow(fns), "\n")
