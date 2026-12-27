# Regression oracle for F30 slice 3 (plans/refactor-baseline.md, step 2).
# Reads the `_targets` store of a finished track-mode build and never calls
# CFBD. Records, per published parquet, its sha256, size, rows and schema hash,
# and, per `ok_*` contract target, its pass/fail plus every pointblank check
# the contract ran (assertion, column, values, n, n_failed).
#
#   Rscript data-raw/slice3-oracle.R --out parity/slice3-oracle.rds
#   Rscript data-raw/slice3-oracle.R --diff parity/slice3-oracle.rds parity/slice3-after.rds
#
# Keep snapshots in the gitignored `parity/` directory.

args <- commandArgs(trailingOnly = TRUE)
Sys.setenv(TAR_ASK = "false")
pkgload::load_all(quiet = TRUE)

oracle_parquet <- function(root = ".") {
  files <- sort(list.files(
    file.path(root, "data"),
    pattern = "\\.parquet$",
    full.names = TRUE
  ))
  sha <- vapply(
    files,
    \(f) {
      strsplit(
        system2("shasum", c("-a", "256", shQuote(f)), stdout = TRUE),
        " "
      )[[1]][1]
    },
    character(1)
  )
  meta <- lapply(files, \(f) {
    ds <- arrow::open_dataset(f)
    list(
      rows = as.numeric(nrow(ds)),
      schema_hash = rlang::hash(paste(
        names(ds$schema),
        vapply(ds$schema$fields, \(x) x$type$ToString(), ""),
        collapse = ";"
      ))
    )
  })
  tibble::tibble(
    file = basename(files),
    sha256 = unname(sha),
    bytes = file.size(files),
    rows = vapply(meta, `[[`, numeric(1), "rows"),
    schema_hash = vapply(meta, `[[`, character(1), "schema_hash")
  )
}

# Run each ok_* command with every contract_*() it calls wrapped to keep the
# returned agent(s), so the snapshot holds the checks, not only all_passed().
oracle_contracts <- function() {
  man <- targets::tar_manifest(
    starts_with("ok_"),
    fields = c("name", "command")
  )
  ns <- environment(enforce_contract)
  all_targets <- targets::tar_meta(fields = "name")$name
  agents_of <- \(x) {
    if (inherits(x, "ptblank_agent")) {
      list(x)
    } else if (is.list(x)) {
      unlist(lapply(x, agents_of), recursive = FALSE)
    } else {
      list()
    }
  }

  out <- lapply(seq_len(nrow(man)), \(i) {
    captured <- list()
    expr <- parse(text = man$command[i])[[1]]
    env <- new.env(parent = ns)
    assign("refresh", refresh_config(), env)
    for (d in intersect(all.vars(expr), all_targets)) {
      val <- tryCatch(targets::tar_read_raw(d), error = \(e) e)
      if (inherits(val, "error")) {
        # a branched target whose name also appears as a local variable
        cli::cli_inform("{man$name[i]}: skipped unreadable dependency {d}")
        next
      }
      assign(d, val, env)
    }
    for (fn in grep("^contract_", all.names(expr), value = TRUE)) {
      local({
        real <- get(fn, ns)
        assign(
          fn,
          function(...) {
            res <- real(...)
            captured[[length(captured) + 1L]] <<- agents_of(res)
            res
          },
          env
        )
      })
    }
    res <- tryCatch(eval(expr, env), error = \(e) e)
    agents <- unlist(captured, recursive = FALSE)
    checks <- lapply(agents, \(a) {
      v <- a$validation_set
      tibble::tibble(
        label = a$label %||% NA_character_,
        step = v$i,
        assertion = v$assertion_type,
        column = vapply(v$column, \(x) paste(deparse(x), collapse = ""), ""),
        values = vapply(v$values, \(x) paste(deparse(x), collapse = ""), ""),
        n = v$n,
        n_failed = v$n_failed,
        passed = v$all_passed
      )
    })
    cli::cli_inform(
      "{man$name[i]}: {if (inherits(res, 'error')) 'ERROR' else format(res)} ({sum(vapply(checks, nrow, 1L))} checks, {length(agents)} agents)"
    )
    list(
      name = man$name[i],
      result = if (inherits(res, "error")) {
        paste("error:", conditionMessage(res))
      } else {
        as.character(res)
      },
      checks = dplyr::bind_rows(checks)
    )
  })
  stats::setNames(out, man$name)
}

oracle_diff <- function(a, b) {
  p <- dplyr::full_join(
    a$parquet,
    b$parquet,
    by = "file",
    suffix = c("_a", "_b")
  )
  p <- dplyr::filter(
    p,
    is.na(sha256_a) |
      is.na(sha256_b) |
      sha256_a != sha256_b |
      rows_a != rows_b |
      schema_hash_a != schema_hash_b
  )
  nm <- union(names(a$contracts), names(b$contracts))
  c_diff <- lapply(nm, \(n) {
    x <- a$contracts[[n]]
    y <- b$contracts[[n]]
    if (is.null(x) || is.null(y)) {
      return(tibble::tibble(name = n, issue = "missing on one side"))
    }
    if (!identical(x$result, y$result)) {
      return(tibble::tibble(
        name = n,
        issue = paste("result", x$result, "vs", y$result)
      ))
    }
    if (!isTRUE(all.equal(x$checks, y$checks))) {
      return(tibble::tibble(name = n, issue = "checks differ"))
    }
    NULL
  })
  list(parquet = p, contracts = dplyr::bind_rows(c_diff))
}

if ("--diff" %in% args) {
  files <- args[seq(which(args == "--diff") + 1L, length.out = 2L)]
  d <- oracle_diff(readRDS(files[1]), readRDS(files[2]))
  cli::cli_inform(
    "{nrow(d$parquet)} parquet and {nrow(d$contracts)} contract difference{?s}"
  )
  print(d$contracts, n = Inf, width = Inf)
  print(d$parquet, n = Inf, width = Inf)
  quit(status = 0L)
}

if (!"--out" %in% args) {
  stop("usage: --out <file.rds> or --diff <a.rds> <b.rds>", call. = FALSE)
}
out <- args[which(args == "--out") + 1L]
snap <- list(
  git_sha = system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE),
  made = Sys.time(),
  parquet = oracle_parquet(),
  contracts = oracle_contracts()
)
dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(snap, out)
cli::cli_inform(
  "Wrote {nrow(snap$parquet)} parquet and {length(snap$contracts)} contract records to {.file {out}}"
)
