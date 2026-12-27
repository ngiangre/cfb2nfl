# Regression oracle for F30 slice 4 (plans/f30-slice4-derived-tables.md, step 2).
# Records a content hash, row count and schema for each derived table twice:
# the R target (`career`, `team_season`, `team_draft`, read from the `_targets`
# store) and the SQL semantic view (`career_summary`, `team_season`,
# `team_draft`, read from data/cfb2nfl.duckdb). Never calls CFBD. Rows are
# sorted on every column before hashing, so row order does not matter.
#
#   Rscript data-raw/slice4-oracle.R --out parity/slice4-oracle.rds
#   Rscript data-raw/slice4-oracle.R --diff parity/slice4-oracle.rds parity/slice4-after.rds
#
# The `--diff` mode also compares, within one snapshot, the R target to the SQL
# view of the same name. The slice 3 oracle (data-raw/slice3-oracle.R) still
# covers the parquet files and contracts.

args <- commandArgs(trailingOnly = TRUE)
Sys.setenv(TAR_ASK = "false")

derived <- c(
  career = "career_summary",
  team_season = "team_season",
  team_draft = "team_draft"
)

# Sorted on all columns, numerics rounded: a stable fingerprint of content.
fingerprint <- function(x) {
  x <- tibble::as_tibble(x)
  x <- x[do.call(order, unname(as.list(x))), , drop = FALSE]
  x[] <- lapply(x, \(col) if (is.double(col)) round(col, 9) else col)
  list(
    rows = nrow(x),
    columns = names(x),
    types = vapply(x, \(col) class(col)[1], ""),
    hash = rlang::hash(x),
    column_hashes = vapply(x, rlang::hash, "")
  )
}

oracle_derived <- function(db = "data/cfb2nfl.duckdb") {
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  lapply(names(derived), \(target) {
    view <- derived[[target]]
    list(
      target = fingerprint(targets::tar_read_raw(target)),
      view = fingerprint(DBI::dbGetQuery(con, paste("SELECT * FROM", view)))
    )
  }) |>
    stats::setNames(names(derived))
}

# Names of columns whose content differs between two fingerprints.
column_gap <- function(a, b) {
  shared <- intersect(a$columns, b$columns)
  c(
    paste("only left:", setdiff(a$columns, b$columns)),
    paste("only right:", setdiff(b$columns, a$columns)),
    shared[a$column_hashes[shared] != b$column_hashes[shared]]
  )
}

if ("--diff" %in% args) {
  files <- args[seq(which(args == "--diff") + 1L, length.out = 2L)]
  a <- readRDS(files[1])$derived
  b <- readRDS(files[2])$derived
  for (n in names(derived)) {
    for (side in c("target", "view")) {
      same <- identical(a[[n]][[side]]$hash, b[[n]][[side]]$hash)
      cat(sprintf(
        "%-12s %-6s %s (rows %d vs %d)\n",
        n,
        side,
        if (same) "same" else "DIFFERS",
        a[[n]][[side]]$rows,
        b[[n]][[side]]$rows
      ))
    }
  }
  cat("\nWithin the first snapshot, R target vs SQL view:\n")
  for (n in names(derived)) {
    t <- a[[n]]$target
    v <- a[[n]]$view
    cat(sprintf(
      "%-12s %s (rows %d vs %d)%s\n",
      n,
      if (identical(t$hash, v$hash)) "same" else "DIFFERS",
      t$rows,
      v$rows,
      if (identical(t$hash, v$hash)) {
        ""
      } else {
        paste("; columns:", paste(column_gap(t, v), collapse = ", "))
      }
    ))
  }
  quit(status = 0L)
}

if (!"--out" %in% args) {
  stop("usage: --out <file.rds> or --diff <a.rds> <b.rds>", call. = FALSE)
}
out <- args[which(args == "--out") + 1L]
snap <- list(
  git_sha = system2("git", c("rev-parse", "--short", "HEAD"), stdout = TRUE),
  made = Sys.time(),
  derived = oracle_derived()
)
dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(snap, out)
cat("Wrote", length(snap$derived), "derived tables to", out, "\n")
