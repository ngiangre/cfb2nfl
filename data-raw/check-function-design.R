# Mechanical design check for F30 (issue #274, "Design checklist" sections 3-5).
#
# Run from the repo root:  Rscript data-raw/check-function-design.R [--strict]
#
# Rules (a function is a top-level `name <- function` in R/*.R):
#   no_env      compute functions never call Sys.getenv()/Sys.setenv() or read a
#               target (tar_read()/tar_load()): refresh mode, seasons and paths
#               arrive as arguments resolved in _targets.R.
#   no_file_io  compute functions never touch files, databases or the network.
#   validates   a compute function with a required data argument checks its
#               input at the boundary (cli_abort, stopifnot, arg_match, a
#               check_*/contract_* helper, ...).
#   zero_rows   some test of the function passes zero rows.
#
# Boundary functions (the read/write/ingest layer, the Shiny app, the
# refresh/release tooling) may do I/O by design: they are the I/O the rules
# push compute code away from. They are found by name prefix and by file, and
# any other exemption is a row of inst/design-exemptions.csv (function, rule,
# reason). no_env and no_file_io fail the check (exit status 1). validates and
# zero_rows are reported as a backlog. --strict also fails on `validates` for
# exported functions (CI runs it); --strict=validates,zero_rows will gate
# zero_rows once its backlog is cleared.

args <- commandArgs(trailingOnly = TRUE)
# --strict gates `validates` on exported functions; --strict=a,b names the
# rules to gate (validates, zero_rows). Everything else is reported only.
strict_arg <- grep("^--strict", args, value = TRUE)
strict_rules <- if (!length(strict_arg)) {
  character()
} else if (grepl("=", strict_arg[1])) {
  strsplit(sub("^--strict=", "", strict_arg[1]), ",")[[1]]
} else {
  "validates"
}
exports <- sub(
  "^export\\((.*)\\)$",
  "\\1",
  grep("^export\\(", readLines("NAMESPACE"), value = TRUE)
)

boundary_prefixes <- c(
  "read_",
  "write_",
  "load_",
  "save_",
  "ingest_",
  "download_",
  "upload_",
  "publish_",
  "refresh_",
  "pull_",
  "fetch_",
  "scrape_",
  "build_duckdb",
  "parquet_asset",
  "cfbd_",
  "nflverse_",
  "open_",
  "connect_",
  "register_",
  "render_",
  "run_",
  "new_card",
  "card_thumbnail",
  "card_interactive",
  "fixture_",
  "make_fixture",
  "data_repo",
  "data_token",
  "app_",
  "mod_"
)
boundary_files <- c(
  "app_config.R",
  "app_data.R",
  "app_server.R",
  "app_ui.R",
  "run_app.R",
  "disable_autoreload.R",
  "ingest.R",
  "refresh.R",
  "release.R",
  "fixtures.R",
  "lazy.R",
  "duckdb.R",
  "feature_tasks.R",
  "verify_wikipedia_ratings.R"
) |>
  c(list.files("R", pattern = "^(mod_|explorer.*)\\.R$"))

banned <- list(
  no_env = c("Sys.getenv", "Sys.setenv", "tar_read", "tar_load", "tar_target"),
  no_file_io = c(
    "read_parquet",
    "write_parquet",
    "open_dataset",
    "write_dataset",
    "read_csv",
    "write_csv",
    "read.csv",
    "write.csv",
    "readRDS",
    "saveRDS",
    "read_rds",
    "write_rds",
    "readLines",
    "writeLines",
    "read_yaml",
    "write_yaml",
    "yaml.load_file",
    "read_feather",
    "write_feather",
    "file.exists",
    "file.copy",
    "file.remove",
    "file.create",
    "file.rename",
    "dir.create",
    "dir.exists",
    "list.files",
    "unlink",
    "download.file",
    "dbConnect",
    "dbWriteTable",
    "dbReadTable",
    "dbDisconnect",
    "ggsave",
    "httr2::request",
    "req_perform",
    "gh",
    "pb_upload",
    "pb_download",
    "readr::read_file",
    "source",
    "sink",
    "system",
    "system2"
  )
)
validators <- c(
  "cli_abort",
  "abort",
  "stopifnot",
  "stop",
  "arg_match",
  "match.arg",
  "check_installed",
  "assert_that",
  "check_dots_empty",
  "check_dots_used"
)

exemptions <- if (file.exists("inst/design-exemptions.csv")) {
  utils::read.csv(
    "inst/design-exemptions.csv",
    stringsAsFactors = FALSE,
    check.names = FALSE
  )
} else {
  data.frame(
    `function` = character(),
    rule = character(),
    reason = character(),
    check.names = FALSE
  )
}

unambiguous <- setdiff(
  sub(".*::", "", unlist(banned)),
  c("source", "system", "gh", "unlink", "sink")
)

# --- parse every top-level function --------------------------------------
read_functions <- function(path) {
  exprs <- tryCatch(parse(path, keep.source = FALSE), error = \(e) NULL)
  out <- list()
  for (e in exprs) {
    is_def <- is.call(e) &&
      as.character(e[[1]])[1] %in% c("<-", "=") &&
      is.name(e[[2]]) &&
      is.call(e[[3]]) &&
      identical(e[[3]][[1]], as.name("function"))
    if (is_def) out[[as.character(e[[2]])]] <- eval(e[[3]], baseenv())
  }
  tibble::tibble(
    file = basename(path),
    name = names(out),
    fn = unname(out)
  )
}
fns <- purrr::map_dfr(
  list.files("R", pattern = "\\.R$", full.names = TRUE),
  read_functions
)

# Call heads only (`source` as a column name is not a call); a bare function
# name passed as an argument, like lapply(x, readRDS), is caught as a symbol
# only for the unambiguous names.
call_heads <- function(x) {
  if (!is.call(x)) {
    return(character())
  }
  head <- x[[1]]
  here <- if (is.name(head)) {
    as.character(head)
  } else if (
    is.call(head) &&
      is.name(head[[1]]) &&
      as.character(head[[1]]) %in% c("::", ":::")
  ) {
    as.character(head[[3]])
  } else {
    character()
  }
  rest <- unlist(lapply(seq_along(x)[-1], \(i) {
    if (identical(x[[i]], quote(expr = ))) character() else call_heads(x[[i]])
  }))
  if (is.call(head) && !length(here)) {
    rest <- c(rest, call_heads(head))
  }
  c(here, rest)
}
fns$called <- lapply(fns$fn, \(f) {
  unique(c(call_heads(body(f)), intersect(all.names(body(f)), unambiguous)))
})
fns$boundary <- fns$file %in%
  boundary_files |
  vapply(fns$name, \(n) any(startsWith(n, boundary_prefixes)), logical(1))
fns$first_required <- vapply(
  fns$fn,
  \(f) {
    a <- formals(f)
    length(a) > 0 && identical(a[[1]], quote(expr = )) && names(a)[1] != "..."
  },
  logical(1)
)

# --- zero-row tests ----------------------------------------------------------
test_calls <- function(path) {
  exprs <- tryCatch(parse(path, keep.source = FALSE), error = \(e) NULL)
  hits <- list()
  walk <- function(x) {
    if (is.call(x)) {
      if (identical(x[[1]], as.name("test_that")) && length(x) >= 3) {
        txt <- paste(deparse(x), collapse = " ")
        zero <- grepl(
          "\\[0, *\\]|\\[0L, *\\]|slice\\(0\\)|head\\([^)]*, *0L?\\)|zero.row|zero rows|nrow\\([^)]*\\), *0L?\\)",
          txt
        )
        if (zero) hits[[length(hits) + 1]] <<- unique(all.names(x))
      } else {
        for (i in seq_along(x)) {
          if (!identical(x[[i]], quote(expr = ))) walk(x[[i]])
        }
      }
    }
  }
  for (e in exprs) {
    walk(e)
  }
  unique(unlist(hits))
}
zero_tested <- unique(unlist(lapply(
  list.files("tests/testthat", pattern = "\\.R$", full.names = TRUE),
  test_calls
)))
# The registry (inst/design-contract.csv) is replayed by test-zero-rows.R.
if (file.exists("inst/design-contract.csv")) {
  zero_tested <- union(
    zero_tested,
    utils::read.csv("inst/design-contract.csv", check.names = FALSE)[[
      "function"
    ]]
  )
}

# --- rules -------------------------------------------------------------------
exempt <- function(fun, rule) {
  any(exemptions[["function"]] == fun & exemptions$rule == rule)
}
violations <- list()
matched <- character()
add <- function(i, rule, detail = "") {
  if (exempt(fns$name[i], rule)) {
    matched <<- c(matched, paste(fns$name[i], rule))
  } else {
    violations[[length(violations) + 1]] <<- tibble::tibble(
      file = fns$file[i],
      `function` = fns$name[i],
      rule = rule,
      detail = detail
    )
  }
}
for (i in seq_len(nrow(fns))) {
  if (fns$boundary[i]) {
    next
  }
  called <- fns$called[[i]]
  for (rule in names(banned)) {
    hit <- intersect(called, sub(".*::", "", banned[[rule]]))
    if (length(hit)) add(i, rule, paste(hit, collapse = ", "))
  }
  if (
    fns$first_required[i] &&
      !any(called %in% validators) &&
      !any(grepl("^(check_|contract_|validate_|assert_|require_)", called))
  ) {
    add(i, "validates", names(formals(fns$fn[[i]]))[1])
  }
  if (fns$first_required[i] && !fns$name[i] %in% zero_tested) {
    add(i, "zero_rows")
  }
}
violations <- dplyr::bind_rows(violations)
if (!nrow(violations)) {
  violations <- tibble::tibble(
    file = character(),
    `function` = character(),
    rule = character(),
    detail = character()
  )
}

summary <- fns |>
  dplyr::summarise(
    functions = dplyr::n(),
    compute = sum(!boundary),
    boundary = sum(boundary)
  )
cat(sprintf(
  "%d functions in R/: %d compute, %d boundary (I/O allowed)\n",
  summary$functions,
  summary$compute,
  summary$boundary
))
counts <- dplyr::count(violations, rule)
for (rule in c("no_env", "no_file_io", "validates", "zero_rows")) {
  n <- counts$n[counts$rule == rule]
  cat(sprintf("  %-10s %d\n", rule, if (length(n)) n else 0L))
}
hard <- violations |> dplyr::filter(rule %in% c("no_env", "no_file_io"))
if (nrow(hard)) {
  cat("\nViolations (fail):\n")
  print(hard, n = Inf, width = 120)
}
if (nzchar(Sys.getenv("DESIGN_CHECK_OUT"))) {
  utils::write.csv(
    violations,
    Sys.getenv("DESIGN_CHECK_OUT"),
    row.names = FALSE
  )
}
# An exemption whose violation is gone must be deleted, so the list only shrinks.
stale <- exemptions[
  !paste(exemptions[["function"]], exemptions$rule) %in% matched,
  ,
  drop = FALSE
]
if (nrow(stale)) {
  cat("\nStale exemptions (delete these rows):\n")
  print(stale[c("function", "rule")], row.names = FALSE)
}
backlog <- violations |> dplyr::filter(!rule %in% c("no_env", "no_file_io"))
gated <- backlog |>
  dplyr::filter(rule %in% strict_rules, .data$`function` %in% exports)
if (nrow(gated)) {
  cat("\nGated violations (exported, --strict):\n")
  print(gated, n = Inf, width = 120)
}
failed <- nrow(hard) > 0 || nrow(stale) > 0 || nrow(gated) > 0
quit(status = as.integer(failed))
