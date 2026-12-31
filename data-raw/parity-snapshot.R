# Snapshot the built pipeline for a parity check (F26 slice 1, Task 1), or
# compare two snapshots. Reads the `_targets` store and never calls CFBD.
#
#   Rscript data-raw/parity-snapshot.R --out parity/before.rds
#   Rscript data-raw/parity-snapshot.R --diff parity/before.rds parity/after.rds
#
# Run the snapshot after `tar_make()` in track mode. Keep snapshots in the
# gitignored `parity/` directory so they survive branch switches.

args <- commandArgs(trailingOnly = TRUE)

pkgload::load_all(quiet = TRUE)

if ("--diff" %in% args) {
  files <- args[seq(which(args == "--diff") + 1L, length.out = 2L)]
  d <- parity_diff(readRDS(files[1]), readRDS(files[2]))
  cli::cli_inform(c(
    "{.val {nrow(d)}} fact{?s} differ: {sum(d$status == 'changed')} changed, {sum(d$status == 'added')} added, {sum(d$status == 'removed')} removed"
  ))
  if (nrow(d)) {
    print(d, n = Inf, width = Inf)
  }
  quit(status = 0L)
}

if (!"--out" %in% args) {
  stop(
    "usage: --out <file.rds> or --diff <before.rds> <after.rds>",
    call. = FALSE
  )
}
out <- args[which(args == "--out") + 1L]

meta <- targets::tar_meta(starts_with("ok_"), fields = "name")
contracts <- stats::setNames(
  lapply(meta$name, targets::tar_read_raw),
  meta$name
)

snapshot <- parity_snapshot(
  contracts = contracts,
  audit_log = targets::tar_read(audit_log),
  outcomes = targets::tar_read(outcomes),
  surfaces = read_parity_surfaces(".")
)

dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(snapshot, out)
cli::cli_inform("Wrote {nrow(snapshot)} parity facts to {.file {out}}")
