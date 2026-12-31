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
#   zero_rows   some test of the function passes zero rows; only for a first
#               argument that is a table (see "what the first argument is").
#
# Boundary functions (the read/write/ingest layer, the Shiny app, the
# refresh/release tooling) may do I/O by design: they are the I/O the rules
# push compute code away from. They are found by name prefix and by file, and
# any other exemption is a row of inst/design-exemptions.csv (function, rule,
# reason). no_env and no_file_io fail the check (exit status 1). validates and
# zero_rows are reported as a backlog unless gated: --strict fails on
# `validates` for exported functions; --strict=validates,zero_rows (what CI
# runs) also fails on any zero_rows violation, exported or not. `validates`
# on non-exported functions stays a backlog.

args <- commandArgs(trailingOnly = TRUE)
# --strict gates `validates` on exported functions; --strict=a,b names the
# rules to gate (validates on exported functions, zero_rows on all).
# Everything else is reported only.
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
  "card_paths",
  "card_thumbnail",
  "card_interactive",
  "fixture_",
  "make_fixture",
  # Environment resolvers: they read where the data or the checkout lives.
  "data_repo",
  "data_token",
  "card_root",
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
  c(list.files("R", pattern = "^(mod_|explorer).*\\.R$"))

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
# Quoted code (quote(), rlang::expr(), bquote()) is not run by the function
# that builds it: a target factory names arrow::read_parquet() in the command
# it returns, and the pipeline, not the factory, runs it.
quoting <- c("quote", "bquote", "expr", "exprs", "quo", "quos")
strip_quoted <- function(x) {
  if (!is.call(x)) {
    return(x)
  }
  head <- x[[1]]
  name <- if (is.name(head)) {
    as.character(head)
  } else if (
    is.call(head) &&
      length(head) == 3L &&
      is.name(head[[1]]) &&
      as.character(head[[1]]) %in% c("::", ":::")
  ) {
    as.character(head[[3]])
  } else {
    ""
  }
  if (name %in% quoting) {
    return(quote(.quoted))
  }
  for (i in seq_along(x)[-1]) {
    if (is.call(x[[i]])) {
      x[[i]] <- strip_quoted(x[[i]])
    }
  }
  x
}
fns$called <- lapply(fns$fn, \(f) {
  b <- strip_quoted(body(f))
  unique(c(call_heads(b), intersect(all.names(b), unambiguous)))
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

# --- what the first argument is ----------------------------------------------
# zero_rows applies only to a function whose first argument is a table (or a
# connection it reads tables from); the rest are exempt by type, not by a row
# in the exemptions file:
#   agent  a contract or contract hook (`contract_*`/`hook_*` calling
#          pointblank): it returns a validation agent, not a table.
#   table  the first argument is documented as a table (its man page @param
#          says data frame, tibble, table, rows, dataset, connection or "output of"), or
#          used as one: the first argument (bare or as `x %||% default`) of a
#          dplyr/tidyr/dbplyr/arrow/DBI/ggplot2 call or a table helper
#          (check_columns(), nrow(), ...), passed as `data = x`, indexed as
#          x[i, j], or passed first to another function in R/ whose first
#          argument is a table (to a fixed point). Either signal counts: a
#          misread table stays in the backlog for review, a misread vector
#          would hide a table.
#   other  anything else: vectors, strings, specs, card code, models.
#   non_table_return  a table argument, but @return documents a plot,
#          widget, scale, R6 object, function, vector, list, scalar or
#          invisible value: there are no zero rows out to compare.
#   one_row_return  a table argument, but @return documents a one-row
#          summary: zero rows in gives one row out by design.
table_pkgs <- c("dplyr", "tidyr", "dbplyr", "arrow", "tibble", "DBI", "ggplot2")
table_helpers <- c(
  "check_columns",
  "check_connection",
  "nrow",
  "NROW",
  "ncol",
  "collect_cols",
  "n_rows",
  "distinct_values",
  "is.data.frame",
  "as.data.frame",
  "merge",
  "split",
  "rbind",
  "cbind",
  "subset",
  "transform"
)
# (head, package, first-argument symbol) for every call in a body; `x |> f()`
# parses as f(x), so pipes are covered.
call_firsts <- function(x) {
  if (!is.call(x)) {
    return(list())
  }
  head <- x[[1]]
  pkg <- ""
  name <- ""
  if (is.name(head)) {
    name <- as.character(head)
  } else if (
    is.call(head) &&
      is.name(head[[1]]) &&
      as.character(head[[1]]) %in% c("::", ":::")
  ) {
    pkg <- as.character(head[[2]])
    name <- as.character(head[[3]])
  }
  a2 <- if (length(x) >= 2 && !identical(x[[2]], quote(expr = ))) x[[2]]
  if (is.call(a2) && identical(a2[[1]], as.name("%||%"))) {
    a2 <- a2[[2]]
  }
  first <- if (is.name(a2)) as.character(a2) else ""
  # x[i, j] indexes a table; x[i] or x[[i]] may be a vector or list.
  if (identical(name, "[") && length(x) >= 4) {
    name <- "[,"
  }
  here <- list(c(name, pkg, first))
  # `data = x` names the table whatever the call.
  if ("data" %in% names(x) && is.name(x[["data"]])) {
    here <- c(here, list(c("data=", "", as.character(x[["data"]]))))
  }
  rest <- unlist(
    lapply(seq_along(x)[-1], \(i) {
      if (identical(x[[i]], quote(expr = ))) list() else call_firsts(x[[i]])
    }),
    recursive = FALSE
  )
  c(here, rest)
}
fns$first_arg <- vapply(
  fns$fn,
  \(f) if (length(formals(f))) names(formals(f))[1] else "",
  ""
)
fns$firsts <- lapply(fns$fn, \(f) {
  m <- call_firsts(body(f))
  if (!length(m)) {
    return(matrix(character(), 0, 3))
  }
  do.call(rbind, m)
})
uses_as_table <- function(i, tables) {
  m <- fns$firsts[[i]]
  m <- m[m[, 3] == fns$first_arg[i], , drop = FALSE]
  any(
    m[, 2] %in% table_pkgs | m[, 1] %in% c(table_helpers, "[,", "data=", tables)
  )
}
# The first argument's @param text, from the Rd files (shared @rdname pages
# document several functions).
rd_value <- character()
rd_first <- local({
  out <- character()
  for (rd in list.files("man", "\\.Rd$", full.names = TRUE)) {
    db <- tools::parse_Rd(rd)
    tags <- vapply(db, \(e) attr(e, "Rd_tag"), "")
    items <- unlist(
      lapply(db[tags == "\\arguments"], \(a) {
        a <- a[vapply(a, \(e) identical(attr(e, "Rd_tag"), "\\item"), NA)]
        stats::setNames(
          vapply(a, \(e) paste(unlist(e[[2]]), collapse = ""), ""),
          vapply(a, \(e) paste(unlist(e[[1]]), collapse = ""), "")
        )
      })
    )
    aliases <- unlist(lapply(db[tags == "\\alias"], unlist))
    value <- gsub(
      "\\s+",
      " ",
      paste(unlist(db[tags == "\\value"]), collapse = "")
    )
    for (al in aliases) {
      out[al] <- paste(names(items), items, sep = "\r", collapse = "\n")
      rd_value[al] <<- value
    }
  }
  out
})
documented_table <- vapply(
  seq_len(nrow(fns)),
  \(i) {
    doc <- rd_first[fns$name[i]]
    if (is.na(doc) || !nzchar(fns$first_arg[i])) {
      return(FALSE)
    }
    lines <- strsplit(doc, "\n", fixed = TRUE)[[1]]
    hit <- lines[startsWith(lines, paste0(fns$first_arg[i], "\r"))]
    length(hit) > 0 &&
      grepl(
        "data ?frame|tibble|table|rows|dataset|connection|output of",
        hit[1],
        ignore.case = TRUE
      )
  },
  NA
)
tables <- fns$name[documented_table]
repeat {
  now <- fns$name[vapply(
    seq_len(nrow(fns)),
    \(i) {
      documented_table[i] ||
        (nzchar(fns$first_arg[i]) && uses_as_table(i, tables))
    },
    NA
  )]
  if (setequal(now, tables)) {
    break
  }
  tables <- now
}
# What the function returns, from its @return: zero rows out has no meaning
# for a plot, widget, scale, R6 object, function, vector, list, scalar,
# formula, expression, recipe, rset, workflow or other object, or a value
# returned invisibly, unless the text also names a table. A page shared by
# several functions (`f(): ...; g(): ...`) is read at the function's own part.
own_value <- function(n, v) {
  marker <- paste0(n, "():")
  at <- regexpr(marker, v, fixed = TRUE)
  if (is.na(v) || at < 0) {
    return(v)
  }
  rest <- substring(v, at + nchar(marker))
  sub("[A-Za-z_.][A-Za-z0-9_.]*\\(\\):.*$", "", rest)
}
returns_table <- vapply(
  fns$name,
  \(n) {
    v <- own_value(n, rd_value[n])
    is.na(v) ||
      grepl(
        "tibble|data ?frame|table|rows|\\brow per\\b",
        v,
        ignore.case = TRUE
      ) ||
      !grepl(
        paste0(
          "ggplot|plotly|girafe|htmlwidget|scale|R6|QueryChat|invisibly|",
          "\\bvector\\b|\\bformula\\b|\\bexpression\\b|recipe\\(\\)|",
          "\\brset\\b|workflow\\b|\\bobject\\b|",
          "^ *((an?|one|the) )?([A-Za-z_-]+ )?",
          "(function|logical|character|numeric|integer|double|list|",
          "number|string|count|proportion|share)\\b"
        ),
        v,
        ignore.case = TRUE
      )
  },
  NA
)
# A one-row summary: zero rows in gives one row out by design.
returns_one_row <- vapply(
  fns$name,
  \(n) {
    v <- own_value(n, rd_value[n])
    !is.na(v) && grepl("\\b(one|single)-row\\b", v, ignore.case = TRUE)
  },
  NA
)
fns$first_input <- dplyr::case_when(
  grepl("^(contract_|hook_)", fns$name) &
    vapply(
      fns$called,
      \(cl) any(grepl("^(create_agent|col_|rows_|specially|interrogate)", cl)),
      NA
    ) ~
    "agent",
  fns$name %in% tables & !returns_table ~ "non_table_return",
  fns$name %in% tables & returns_one_row ~ "one_row_return",
  fns$name %in% tables ~ "table",
  TRUE ~ "other"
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
  if (
    fns$first_required[i] &&
      fns$first_input[i] == "table" &&
      !fns$name[i] %in% zero_tested
  ) {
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
compute_req <- !fns$boundary & fns$first_required
cat(sprintf(
  "zero_rows applies to %d compute functions with a table first argument (exempt by type: %d agents, %d other inputs, %d non-table returns, %d one-row returns)\n",
  sum(compute_req & fns$first_input == "table"),
  sum(compute_req & fns$first_input == "agent"),
  sum(compute_req & fns$first_input == "other"),
  sum(compute_req & fns$first_input == "non_table_return"),
  sum(compute_req & fns$first_input == "one_row_return")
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
  dplyr::filter(
    rule %in% strict_rules,
    rule == "zero_rows" | .data$`function` %in% exports
  )
if (nrow(gated)) {
  cat("\nGated violations (--strict):\n")
  print(gated, n = Inf, width = 120)
}
failed <- nrow(hard) > 0 || nrow(stale) > 0 || nrow(gated) > 0
quit(status = as.integer(failed))
