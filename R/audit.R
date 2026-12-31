# Lineage / audit layer (decision 0005). A uniform, per-step record of what each
# transform did to the data so any statistic or prediction can be traced back to
# the rows and code that produced it, and silent row loss / schema drift is
# caught the moment it happens.

#' Hash a data frame's schema
#'
#' A stable digest of column names and types, used to detect schema drift across
#' data refreshes (decision 0005).
#'
#' @param data A data frame, or a lazy Arrow table (hashed on the R classes
#'   its columns collect to, so both give the same hash).
#'
#' @return A short character hash.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' roster <- load_fixture("roster")
#' schema_hash(roster)
#' # Same columns and types, different rows: the same hash.
#' identical(schema_hash(roster), schema_hash(roster[1:2, ]))
#' # A retyped column changes it.
#' identical(
#'   schema_hash(roster),
#'   schema_hash(dplyr::mutate(roster, season = as.double(season)))
#' )
#' }
schema_hash <- function(data) {
  check_columns(data)
  if (is_lazy_arrow(data)) {
    data <- dplyr::collect(utils::head(data, 0L))
  }
  spec <- paste(
    names(data),
    vapply(data, \(x) class(x)[1], character(1)),
    sep = ":",
    collapse = "|"
  )
  substr(rlang::hash(spec), 1, 12)
}

#' Best-effort current git SHA
#'
#' @return The short HEAD SHA, or `NA` if unavailable.
#' @family audit
#' @keywords internal
#' @examples
#' \dontrun{
#' current_git_sha() # NA outside a git checkout
#' }
current_git_sha <- function() {
  tryCatch(
    {
      if (requireNamespace("gert", quietly = TRUE)) {
        substr(gert::git_log(max = 1)$commit, 1, 12)
      } else {
        NA_character_
      }
    },
    error = \(e) NA_character_
  )
}

#' Key-combo survival and NA profile for one step
#'
#' Helpers behind [audit_step()]: how many input key combinations survive into
#' the output (join/filter coverage, distinct from fan-out), and a per-column
#' NA profile so sparsity is attributable to columns, not just counted in bulk.
#'
#' @param input,output Data frames; `keys` must exist in both for coverage.
#' @param keys Character vector of key columns.
#'
#' @name audit_metrics
#' @return `key_coverage()`: a list with `pct_keys_matched` (share of the
#'   input's distinct key combinations still in the output, `NA` for an empty
#'   input) and `keys_dropped` (how many are gone). `na_profile()`: a tibble,
#'   one row per column with any `NA`, with `col`, `n_na` and `na_rate`, most
#'   missing first (a lazy table is read one column at a time, counting `NaN`
#'   too).
#' @family audit
#' @keywords internal
#' @examples
#' \dontrun{
#' roster <- load_fixture("roster")
#' # Filtering out Troy drops the Troy player-season-team keys.
#' kept <- roster[roster$team != "Troy", ]
#' key_coverage(roster, kept, c("playerId", "season", "team"))
#' na_profile(roster)
#' }
key_coverage <- function(input, output, keys) {
  in_keys <- dplyr::distinct(collect_cols(input, keys)[keys])
  out_keys <- dplyr::distinct(collect_cols(output, keys)[keys])
  matched <- nrow(dplyr::semi_join(in_keys, out_keys, by = keys))
  list(
    pct_keys_matched = if (nrow(in_keys) > 0) {
      matched / nrow(in_keys)
    } else {
      NA_real_
    },
    # distinct key combinations present in the input but gone from the output
    keys_dropped = nrow(in_keys) - matched
  )
}

#' @rdname audit_metrics
#' @param data A data frame, or a lazy Arrow table ([lazy_arrow]).
na_profile <- function(data) {
  n <- n_rows(data)
  prof <- tibble::tibble(
    col = names(data),
    # NA count per column; a lazy table is read one column at a time.
    n_na = unname(vapply(
      names(data),
      function(col) {
        values <- if (is_lazy_arrow(data)) {
          collect_cols(data, col)[[col]]
        } else {
          data[[col]]
        }
        sum(is.na(values))
      },
      integer(1)
    ))
  ) |>
    dplyr::mutate(na_rate = .data$n_na / .env$n) |>
    dplyr::filter(.data$n_na > 0) |>
    dplyr::arrange(dplyr::desc(.data$n_na))
  prof
}

#' Record an audit row for one pipeline step
#'
#' Captures a uniform lineage record (decision 0005): input/output row & column
#' counts, rows dropped, key coverage, join coverage, total and per-column NA
#' cells, a schema hash, the governing contract's pass/fail, timestamp, and git
#' SHA. Row-bind the records from every step into the pipeline's audit target.
#'
#' @param output The step's output data frame.
#' @param step Short step name (e.g. `"link_coaches"`).
#' @param stage Pipeline stage (`"ingest"`, `"clean"`, `"link"`, `"features"`,
#'   `"model"`, `"report"`).
#' @param input Optional input data frame, to compute deltas.
#' @param keys Optional character vector of key columns to summarize coverage
#'   on. When present in both `input` and `output`, `pct_keys_matched` and
#'   `keys_dropped` are computed; otherwise they are `NA`.
#' @param contract_passed Optional logical: did the step's data contract pass?
#' @param linked Optional logical vector, one per output row, flagging rows a
#'   link step matched; reported as `pct_linked` (`NA` when not given).
#'
#' @return A one-row tibble of audit fields. `na_by_col` is a list column
#'   holding a per-column NA profile (`col`, `n_na`, `na_rate`) for columns
#'   with at least one NA, sorted by NA count descending.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' ps <- load_fixture("player_season")
#' ps_coach <- load_fixture("ps_coach")
#' row <- audit_step(
#'   ps_coach,
#'   "link_coaches",
#'   "link",
#'   input = ps,
#'   keys = c("playerId", "season", "team"),
#'   contract_passed = TRUE
#' )
#' row[c(
#'   "step",
#'   "n_rows_in",
#'   "n_rows_out",
#'   "rows_delta",
#'   "pct_keys_matched",
#'   "contract_passed"
#' )]
#' }
audit_step <- function(
  output,
  step,
  stage,
  input = NULL,
  keys = NULL,
  contract_passed = NA,
  linked = NULL
) {
  check_columns(output)
  n_keys_out <- if (!is.null(keys) && all(keys %in% names(output))) {
    dplyr::n_distinct(collect_cols(output, keys)[keys])
  } else {
    NA_integer_
  }
  # join/filter coverage vs fan-out: rows_delta conflates them
  coverage <- if (
    !is.null(input) &&
      !is.null(keys) &&
      all(keys %in% names(input)) &&
      all(keys %in% names(output))
  ) {
    key_coverage(input, output, keys)
  } else {
    list(pct_keys_matched = NA_real_, keys_dropped = NA_integer_)
  }
  na_by_col <- na_profile(output)
  n_out <- n_rows(output)
  tibble::tibble(
    step = step,
    stage = stage,
    n_rows_in = if (is.null(input)) NA_integer_ else n_rows(input),
    n_rows_out = n_out,
    rows_delta = if (is.null(input)) {
      NA_integer_
    } else {
      n_out - n_rows(input)
    },
    # key combos from the input that no longer appear (0 = pure fan-out/addition)
    keys_dropped = coverage$keys_dropped,
    pct_keys_matched = coverage$pct_keys_matched,
    n_cols_out = length(names(output)),
    n_keys_out = n_keys_out,
    pct_linked = if (is.null(linked)) NA_real_ else mean(linked),
    # na_by_col keeps only columns with an NA, so its sum is every NA cell.
    n_na_cells = sum(na_by_col$n_na),
    n_cols_with_na = nrow(na_by_col),
    na_by_col = list(na_by_col),
    schema_hash = schema_hash(output),
    contract_passed = contract_passed,
    timestamp = Sys.time(),
    git_sha = current_git_sha()
  )
}

#' Append the current audit log to a schema-history CSV on disk
#'
#' Keeps one row per (step, run) across refreshes so `schema_hash` drift is
#' detectable between runs (audit-hygiene workstream D). The CSV lives in
#' `data/` (gitignored) and is carried across CI refreshes as a `data-latest`
#' release asset, since refresh checkouts start empty.
#'
#' @param audit_log A tibble of [audit_step()] rows (the `audit_log` target).
#' @param path History CSV path; created if absent, appended to otherwise.
#'
#' @return The full history tibble (one row per step per run), invisibly.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' log <- audit_step(load_fixture("roster"), "clean_roster", "clean")
#' path <- tempfile(fileext = ".csv")
#' write_schema_history(log, path)
#' # Writing the same run again adds nothing; the next day's run appends.
#' nrow(write_schema_history(log, path))
#' tomorrow <- dplyr::mutate(log, timestamp = timestamp + 86400)
#' write_schema_history(tomorrow, path)[c("step", "schema_hash", "timestamp")]
#' }
write_schema_history <- function(audit_log, path) {
  check_columns(
    audit_log,
    c("step", "n_cols_out", "schema_hash", "timestamp", "git_sha")
  )
  stopifnot(
    "`path` must be a single string." = is.character(path) && length(path) == 1L
  )
  keep <- c("step", "n_cols_out", "schema_hash", "timestamp", "git_sha")
  new <- audit_log[keep]
  # timestamps round-trip through CSV as character; compare on one type
  new$timestamp <- as.character(new$timestamp)
  old <- if (file.exists(path)) {
    tibble::as_tibble(utils::read.csv(path))
  } else {
    NULL
  }
  history <- if (is.null(old)) {
    new
  } else {
    dplyr::bind_rows(
      old,
      dplyr::anti_join(new, old, by = c("step", "timestamp"))
    )
  }
  utils::write.csv(history, path, row.names = FALSE, na = "")
  invisible(history)
}

#' Slim the audit log for the DuckDB bundle
#'
#' Drops the per-column NA profile (a nested list column DuckDB users don't
#' need) so the lineage log can be bundled as a flat SQL-queryable table
#' (decision 0027). Keeps everything else: rows in/out, deltas, key coverage,
#' schema hash, contract outcome, timestamp, git SHA.
#'
#' @param audit_log The `audit_log` target (rows from [audit_step()]).
#'
#' @return A tibble, one row per audited step.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' log <- audit_step(load_fixture("roster"), "clean_roster", "clean")
#' names(log)
#' names(slim_audit_log(log))
#' }
slim_audit_log <- function(audit_log) {
  check_columns(audit_log)
  dplyr::select(audit_log, -dplyr::any_of("na_by_col"))
}

#' Snapshot every published surface for a parity check
#'
#' Records one fact per item as a `(section, id, value)` row, so two builds can
#' be compared row by row (F26 slice 1, Task 1). Sections: `contract` (each
#' `ok_*` result), `audit` (per audited step: rows out, schema hash, NA cells,
#' contract outcome), `outcomes` (row count), and the file surfaces read by
#' [read_parity_surfaces()]: `explorer` and `card`. A missing surface is
#' skipped.
#'
#' @param contracts Named list or logical vector of `ok_*` contract results.
#' @param audit_log The `audit_log` target, or `NULL`.
#' @param outcomes The `outcomes` table, or `NULL`.
#' @param surfaces The file surfaces from [read_parity_surfaces()], or `NULL`.
#'
#' @return A tibble with character columns `section`, `id` and `value`.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' parity_snapshot(
#'   contracts = list(ok_roster = TRUE),
#'   audit_log = audit_step(load_fixture("roster"), "clean_roster", "clean")
#' )
#' }
parity_snapshot <- function(
  contracts = NULL,
  audit_log = NULL,
  outcomes = NULL,
  surfaces = NULL
) {
  facts <- list()
  if (length(contracts)) {
    facts$contract <- tibble::tibble(
      section = "contract",
      id = names(contracts),
      value = as.character(unlist(contracts, use.names = FALSE))
    )
  }
  if (!is.null(audit_log)) {
    check_columns(
      audit_log,
      c("step", "n_rows_out", "schema_hash", "n_na_cells", "contract_passed")
    )
    facts$audit <- tibble::tibble(
      section = "audit",
      id = audit_log$step,
      value = paste(
        audit_log$n_rows_out,
        audit_log$schema_hash,
        audit_log$n_na_cells,
        audit_log$contract_passed,
        sep = "|"
      )
    )
  }
  if (!is.null(outcomes)) {
    facts$outcomes <- tibble::tibble(
      section = "outcomes",
      id = "rows",
      value = as.character(n_rows(outcomes))
    )
  }
  facts$surfaces <- surfaces
  dplyr::bind_rows(facts) |>
    dplyr::mutate(section = as.character(section))
}

#' Read the file surfaces of a parity snapshot
#'
#' The `explorer` section (a hash of each file under
#' `vignettes/explorer-data`) and the `card` section (a hash of each frozen
#' card's rendered markdown, so figure text and tables both count), as rows
#' for [parity_snapshot()]. A missing surface is skipped.
#'
#' @param root Project root holding `vignettes/` and `_quarto/`.
#'
#' @return A tibble with character columns `section`, `id` and `value`.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' surfaces <- read_parity_surfaces(card_root())
#' dplyr::count(surfaces, section)
#' }
read_parity_surfaces <- function(root = ".") {
  facts <- list()
  explorer_dir <- file.path(root, "vignettes", "explorer-data")
  if (dir.exists(explorer_dir)) {
    files <- sort(list.files(explorer_dir, recursive = TRUE, full.names = TRUE))
    facts$explorer <- tibble::tibble(
      section = "explorer",
      id = sub(paste0("^", root, "/?"), "", files),
      value = vapply(files, rlang::hash_file, character(1), USE.NAMES = FALSE)
    )
  }
  freeze <- file.path(root, "_quarto", "_freeze", "vignettes")
  cards <- list.files(
    freeze,
    pattern = "^html\\.json$",
    recursive = TRUE,
    full.names = TRUE
  )
  cards <- cards[grepl(
    "^cards/[^/]+/index/execute-results/html\\.json$",
    sub(paste0("^", freeze, "/"), "", cards)
  )]
  if (length(cards)) {
    facts$card <- tibble::tibble(
      section = "card",
      id = basename(dirname(dirname(dirname(cards)))),
      value = vapply(
        cards,
        \(f) rlang::hash(jsonlite::read_json(f)$result$markdown),
        character(1),
        USE.NAMES = FALSE
      )
    )
  }
  empty <- tibble::tibble(
    section = character(),
    id = character(),
    value = character()
  )
  dplyr::bind_rows(c(list(empty), facts))
}

#' Compare two parity snapshots
#'
#' Matches facts on `(section, id)` (a repeated id, such as two audit rows for
#' one step, is matched by its order). Returns only the facts that differ:
#' `changed` for an existing fact whose value moved, `added` for one only in
#' `after`, `removed` for one only in `before`.
#'
#' @param before,after Snapshots from [parity_snapshot()].
#'
#' @return A tibble with `section`, `id`, `status`, `before` and `after`; zero
#'   rows when the two snapshots agree.
#' @family audit
#' @export
#' @examples
#' \dontrun{
#' a <- tibble::tibble(section = "contract", id = "ok_a", value = "TRUE")
#' b <- tibble::tibble(section = "contract", id = "ok_a", value = "FALSE")
#' parity_diff(a, b)
#' }
parity_diff <- function(before, after) {
  check_columns(before, c("section", "id", "value"))
  check_columns(after, c("section", "id", "value"))
  key <- function(x) {
    x <- dplyr::mutate(
      x,
      occurrence = stats::ave(seq_along(id), id, section, FUN = seq_along)
    )
    dplyr::mutate(x, key = paste(section, id, occurrence, sep = "\r"))
  }
  b <- key(before)
  a <- key(after)
  both <- dplyr::full_join(
    dplyr::select(b, key, section, id, before = value),
    dplyr::select(a, key, section_a = section, id_a = id, after = value),
    by = "key"
  )
  out <- dplyr::mutate(
    both,
    section = dplyr::coalesce(section, section_a),
    id = dplyr::coalesce(id, id_a),
    status = dplyr::case_when(
      is.na(before) ~ "added",
      is.na(after) ~ "removed",
      before != after ~ "changed",
      .default = "same"
    )
  )
  dplyr::filter(out, status != "same") |>
    dplyr::select(section, id, status, before, after)
}
