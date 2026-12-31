# Bundle the cleaned tables into a single queryable DuckDB file (decision 0016).
# Built as the `duckdb_file` pipeline target (see _targets.R) so it is part of
# the DAG and rebuilt whenever an upstream table changes; published alongside
# the parquet on the data-latest release. It carries the CLEANED,
# contract-checked tables — the schemas documented in inst/dict/*.yml — not the
# raw ingest parquet, plus the derived tables that more than one investigation
# relies on (decision 0041), a slimmed `audit_log`, a `_meta` table with
# build/season-completeness metadata, and an auto-generated `_schema_manifest`
# (grain + key read from the dictionaries at build time, so the manifest can
# never silently drift from inst/dict) (decision 0027).

#' Bundle cleaned tables into a queryable DuckDB database
#'
#' Writes each supplied data frame as a table in a single DuckDB database file,
#' so the whole cfb2nfl data model can be explored with SQL from one asset
#' (decision 0016). The database is rebuilt from scratch on each call so a
#' dropped or renamed table never lingers. Intended to run as the `duckdb_file`
#' target: it bundles the cleaned tables whose schemas are documented in
#' `inst/dict/*.yml`.
#'
#' Two generated metadata structures are added on every build (decision 0027):
#' a `_schema_manifest` table — grain, key and dictionary path per table, read
#' from `inst/dict/*.yml` at build time — and a `_meta` table with the refresh
#' timestamp and the last COMPLETE college season / NFL draft (later seasons
#' may be partial; see [last_complete_cfb_season()]).
#'
#' @param tables A named list of data frames. Each name becomes a DuckDB table
#'   (e.g. `conference_tiers = tiers`).
#' @param db_path Output DuckDB file path.
#' @param max_bytes Largest allowed file size; the default is GitHub's 2 GiB
#'   release-asset limit, so an oversized bundle fails the build instead of the
#'   upload.
#' @param views Named list from [semantic_views()]: each element carries
#'   `sql` (a full `SELECT`, wrapped in `CREATE VIEW <name>`) and `requires`
#'   (the base tables it reads, all of which must be in `tables`).
#' @param allow_missing_view_inputs Whether to skip views whose required inputs
#'   are absent. Toy bundles use `TRUE`; the published bundle sets `FALSE` so a
#'   renamed or omitted input cannot silently remove a semantic view.
#'
#' @return `db_path`, invisibly (so the target can track it with
#'   `format = "file"`). The file holds one table per element of `tables`
#'   (same rows and columns), plus `_schema_manifest` (one row per table) and
#'   `_meta` (one row).
#' @seealso [schema_manifest()] and [build_meta()] for the two generated
#'   tables; [format_arrow_lazy()] for the lazy inputs it copies from parquet.
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' # Two toy tables bundled into a throwaway database.
#' tiers <- tibble::tibble(
#'   season = 2024L,
#'   conference = c("SEC", "Sun Belt"),
#'   tier = c(3L, 2L)
#' )
#' teams <- tibble::tibble(
#'   team = c("Georgia", "Troy"),
#'   conference = c("SEC", "Sun Belt")
#' )
#' db <- build_duckdb(
#'   list(conference_tiers = tiers, teams = teams),
#'   db_path = tempfile(fileext = ".duckdb")
#' )
#' con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
#' DBI::dbListTables(con)
#' DBI::dbGetQuery(con, "SELECT table_name, documented FROM _schema_manifest")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
build_duckdb <- function(
  tables,
  db_path = "data/cfb2nfl.duckdb",
  max_bytes = 2 * 1024^3,
  views = list(),
  allow_missing_view_inputs = TRUE
) {
  rlang::check_installed(
    c("DBI", "duckdb", "yaml"),
    reason = "to build the DuckDB data asset."
  )
  if (
    !length(tables) || is.null(names(tables)) || any(!nzchar(names(tables)))
  ) {
    cli::cli_abort("{.arg tables} must be a non-empty {.emph named} list.")
  }

  dir.create(dirname(db_path), showWarnings = FALSE, recursive = TRUE)
  # Rebuild from scratch so a dropped/renamed table never lingers.
  if (file.exists(db_path)) {
    file.remove(db_path)
  }
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir = db_path)
  open <- TRUE
  on.exit(if (open) DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  for (name in names(tables)) {
    write_duckdb_table(con, name, tables[[name]])
  }
  # Semantic-layer views (F26 slice 10): each `sql` is a full SELECT.
  for (name in names(views)) {
    view <- views[[name]]
    if (is.null(view$sql) || !all(view$requires %in% names(tables))) {
      if (!allow_missing_view_inputs || is.null(view$sql)) {
        cli::cli_abort(c(
          "Semantic view {.val {name}} is missing required input tables.",
          "x" = "Absent: {.val {setdiff(view$requires, names(tables))}}."
        ))
      }
      next
    }
    create_semantic_view(con, view)
  }

  # Materialize first: dbWriteTable takes its value argument lazily, and its
  # own `trim` handling collides with format() calls inside the builders.
  manifest <- schema_manifest(names(tables))
  meta <- build_meta()
  DBI::dbWriteTable(con, "_schema_manifest", manifest)
  DBI::dbWriteTable(con, "_meta", meta)
  DBI::dbDisconnect(con, shutdown = TRUE)
  open <- FALSE

  # GitHub release assets must be under 2 GiB; fail here, not at upload.
  size <- file.size(db_path)
  if (size >= max_bytes) {
    cli::cli_abort(c(
      "{.path {db_path}} is {round(size / 1024^3, 2)} GiB, over the {round(max_bytes / 1024^3, 2)} GiB release-asset limit.",
      "i" = "Drop or slim a table before publishing (plans/nfl-pbp.md, release capacity)."
    ))
  }

  cli::cli_alert_success(
    "Built DuckDB {.path {db_path}} with {length(tables)} table{?s}: {.val {names(tables)}}."
  )
  invisible(db_path)
}

#' Write one table into an open DuckDB connection
#'
#' The per-table step of [build_duckdb()]. A lazy parquet dataset
#' ([format_arrow_lazy()]) is copied by DuckDB straight from its files, never
#' through R. The table is created from a zero-row R copy first, so its
#' column types are the ones the R route gives (DuckDB would read a tz-aware
#' timestamp as TIMESTAMPTZ, R writes TIMESTAMP), and the session is held in
#' UTC so that cast keeps the instant R would store. Anything else goes
#' through a data frame.
#'
#' @param con An open DBI connection to a DuckDB database.
#' @param name Table name to create (an existing table is replaced).
#' @param x A data frame, or a lazy Arrow table ([lazy_arrow]).
#' @return `name`, invisibly. The table has the same rows and columns as `x`.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb())
#' roster <- tibble::tibble(playerId = c("101", "102"), season = 2024L)
#' path <- tempfile(fileext = ".parquet")
#' arrow::write_parquet(roster, path)
#' write_duckdb_table(con, "roster", arrow::open_dataset(path))
#' DBI::dbGetQuery(con, "SELECT * FROM roster")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
write_duckdb_table <- function(con, name, x) {
  if (
    inherits(x, "FileSystemDataset") &&
      inherits(x$format, "ParquetFileFormat")
  ) {
    proto <- as.data.frame(dplyr::collect(utils::head(x, 0L)))
    DBI::dbWriteTable(con, name, proto, overwrite = TRUE)
    tz <- DBI::dbGetQuery(con, "SELECT current_setting('TimeZone') AS tz")$tz
    DBI::dbExecute(con, "SET TimeZone = 'UTC'")
    on.exit(DBI::dbExecute(con, paste0("SET TimeZone = '", tz, "'")))
    files <- paste0("'", gsub("'", "''", x$files), "'", collapse = ", ")
    DBI::dbExecute(
      con,
      paste0(
        "INSERT INTO ",
        DBI::dbQuoteIdentifier(con, name),
        " BY NAME SELECT * FROM read_parquet([",
        files,
        "])"
      )
    )
  } else {
    DBI::dbWriteTable(
      con,
      name,
      as.data.frame(collect_cols(x)),
      overwrite = TRUE
    )
  }
  invisible(name)
}

#' Build the schema manifest for the DuckDB bundle
#'
#' One row per bundled table, read from the package's `inst/dict/*.yml`
#' dictionaries at build time: grain + key (`grain_key`) and the dictionary
#' file path. Tables without a dictionary get `NA` documentation fields, so the
#' manifest doubles as a drift check visible inside the asset itself: an
#' undocumented bundled table shows up as `documented = FALSE`.
#'
#' @param table_names Names of the tables bundled into the DuckDB file.
#' @param dict_dir Directory holding the `inst/dict` YAML files (defaults to
#'   the installed package's copy; override for tests).
#'
#' @return A tibble, one row per element of `table_names` (in that order),
#'   with `table_name`, `documented` (logical), `grain_key` and `dict_file`.
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' # A documented table and one with no dictionary.
#' schema_manifest(c("roster", "scratch_table"))
#' }
schema_manifest <- function(
  table_names,
  dict_dir = app_sys("dict")
) {
  docs <- vapply(
    table_names,
    \(nm) {
      path <- file.path(dict_dir, paste0(nm, ".yml"))
      if (!file.exists(path)) {
        return(NA_character_)
      }
      y <- yaml::read_yaml(path)
      paste0(y$grain, " | key: ", y$key)
    },
    character(1)
  )
  tibble::tibble(
    table_name = table_names,
    documented = !is.na(docs),
    grain_key = unname(docs),
    dict_file = unname(ifelse(
      is.na(docs),
      NA_character_,
      file.path("inst", "dict", paste0(table_names, ".yml"))
    ))
  )
}

#' Build the `_meta` table for the DuckDB bundle
#'
#' One row of build-time context for SQL users (decision 0027): when the bundle
#' was refreshed, and which college season / NFL draft class are the most recent
#' ones known to be COMPLETE. Later seasons may be partial (an in-progress
#' season, an unsigned draft class) — out-of-time model frames and
#' "career completed" logic must stop at these values.
#'
#' @param as_of Reference date (default today; override for tests).
#'
#' @return A one-row tibble: `refreshed_at` (UTC time of the call), `as_of`
#'   (the date, as text), `last_complete_cfb_season` and
#'   `last_complete_nfl_draft` (integers).
#' @seealso [last_complete_cfb_season()], [last_complete_nfl_draft()].
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' # Mid-December: the 2025 regular season is done, the 2026 draft is not.
#' build_meta(as.Date("2025-12-15"))
#' }
build_meta <- function(as_of = Sys.Date()) {
  # Compute before the tibble() data mask: inside it, `as_of` would resolve to
  # the just-created character column, not the date argument.
  refreshed <- as.POSIXct(format(Sys.time()), tz = "UTC")
  complete_cfb <- last_complete_cfb_season(as_of)
  complete_draft <- last_complete_nfl_draft(as_of)
  tibble::tibble(
    refreshed_at = refreshed,
    as_of = as.character(as_of),
    last_complete_cfb_season = complete_cfb,
    last_complete_nfl_draft = complete_draft
  )
}

#' Lazy tables behind the semantic DuckDB views
#'
#' The connection-level pieces [semantic_views()] composes: the college
#' roster read off the membership fact, the enrolled roster
#' ([build_roster_enrolled()]) and the `team_season` and `team_draft` queries
#' built on it. Each returns a lazy dbplyr table over base tables of `con`
#' (decision 0081).
#'
#' @name semantic_tables
#' @aliases tbl_college_roster tbl_roster_enrolled tbl_team_season tbl_team_draft college_stat_lines
#' @param statistic_player_season Lazy pooled player-season statistics
#'   (`college_stat_lines()` keeps the college rows).
#' @param con An open DBI connection to DuckDB holding the bundle's tables.
#' @return A lazy table.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' dplyr::count(tbl_roster_enrolled(con))
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
NULL

#' Open a DuckDB connection that closes when the calling function exits
#'
#' By default a throwaway in-memory database, so a compute step can run SQL
#' over registered data frames without touching a file; with `dbdir`, a
#' bundle on disk, for the pipeline step that checks it. Either way no
#' connection is left open.
#'
#' @param dbdir The database file, or `":memory:"`.
#' @param read_only Open the file read-only.
#' @param envir The frame whose exit closes the connection (the caller's).
#' @return A DBI connection.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' n_tables <- function() {
#'   con <- open_duckdb()
#'   length(DBI::dbListTables(con))
#' }
#' n_tables()
#' }
open_duckdb <- function(
  dbdir = ":memory:",
  read_only = FALSE,
  envir = parent.frame()
) {
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir = dbdir, read_only = read_only)
  # on.exit() registered in the caller's frame, as withr::defer() does.
  do.call(
    base::on.exit,
    list(
      substitute(DBI::dbDisconnect(con, shutdown = TRUE), list(con = con)),
      add = TRUE
    ),
    envir = envir
  )
  con
}
