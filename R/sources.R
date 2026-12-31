#' Build a validated source spec
#'
#' A source spec describes one published source table: where it comes from
#' (`provider` plus `endpoint` or `loader`), whether it is keyed by season or
#' lazy, where its parquet lives and which dictionary documents it. The object
#' is a list with class `c("cfb2nfl_source_<provider>", "cfb2nfl_source")`;
#' only [ingest_source()] dispatches on it (decision 0080).
#'
#' @param name Table name, a single string.
#' @param provider `"cfbd"` or `"nflverse"`.
#' @param endpoint CFBD endpoint path (required for `cfbd`).
#' @param loader nflreadr loader name (required for `nflverse`).
#' @param params Named list of extra settings, such as `season_param`.
#' @param season_keyed Whether refresh can be scoped to seasons.
#' @param season_column Column the season splice keys on. Required when
#'   `season_keyed`.
#' @param lazy Whether the table is read as an Arrow dataset (decision 0053).
#' @param path Published parquet path, or `NULL` when the source publishes no
#'   file of its own.
#' @param dict File stem under `inst/dict`. Required when `path` is set.
#' @param ingest_hook Name of a bespoke ingest function (called with no
#'   arguments), or `NULL`. Only for a pull that reshapes the raw response.
#' @param clean_hook Name of a bespoke clean function, or `NULL`.
#' @param contract_hooks Character vector of bespoke contract function names.
#'
#' @return A `cfb2nfl_source` object.
#' @family link stage
#' @examples
#' \dontrun{
#' new_source_spec("picks", "cfbd", endpoint = "/draft/picks")
#' }
#' @export
new_source_spec <- function(
  name,
  provider,
  endpoint = NULL,
  loader = NULL,
  params = list(),
  season_keyed = FALSE,
  season_column = NULL,
  lazy = FALSE,
  path = NULL,
  dict = NULL,
  ingest_hook = NULL,
  clean_hook = NULL,
  contract_hooks = character()
) {
  spec <- list(
    name = name,
    provider = provider,
    endpoint = endpoint,
    loader = loader,
    params = params,
    season_keyed = season_keyed,
    season_column = season_column,
    lazy = lazy,
    path = path,
    dict = dict,
    ingest_hook = ingest_hook,
    clean_hook = clean_hook,
    contract_hooks = contract_hooks
  )
  validate_source_spec(spec)
  structure(
    spec,
    class = c(paste0("cfb2nfl_source_", provider), "cfb2nfl_source")
  )
}

#' Validate a source spec
#'
#' Checks field types and the provider rules, and signals a classed
#' `cfb2nfl_error_spec` error naming the source and the broken field. Called by
#' [new_source_spec()]; it returns its input so it composes in a pipe.
#'
#' `check_spec_provider()`, `check_spec_shape()` and `check_spec_paths()` are
#' the three groups of checks it runs, split to keep each small.
#'
#' @param spec A list with the fields of [new_source_spec()].
#' @param fail A function taking a cli message that aborts with the spec's
#'   label; built by `validate_source_spec()`.
#' @param x Any object, tested by `is_spec_string()` for a single non-empty
#'   string.
#'
#' @return `spec`, invisibly, from `validate_source_spec()`; the checkers
#'   return nothing and abort through `fail`; `is_spec_string()` returns
#'   `TRUE` or `FALSE`.
#' @family link stage
#' @examples
#' \dontrun{
#' validate_source_spec(unclass(read_source_specs()$picks))
#' }
#' @export
validate_source_spec <- function(spec) {
  label <- if (is_spec_string(spec$name)) spec$name else "<unnamed>"
  fail <- function(msg, env = rlang::caller_env()) {
    cli::cli_abort(
      c("Invalid source spec {.val {label}}.", x = msg),
      class = "cfb2nfl_error_spec",
      .envir = rlang::env(env, label = label)
    )
  }
  check_spec_provider(spec, fail)
  check_spec_shape(spec, fail)
  check_spec_paths(spec, fail)
  invisible(spec)
}

#' @rdname validate_source_spec
is_spec_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
}

#' @rdname validate_source_spec
check_spec_provider <- function(spec, fail) {
  if (!is_spec_string(spec$name)) {
    fail("{.field name} must be a single non-empty string.")
  }
  providers <- c("cfbd", "nflverse")
  if (!is_spec_string(spec$provider) || !spec$provider %in% providers) {
    fail("{.field provider} must be one of {.val {providers}}.")
  }
  if (spec$provider == "cfbd") {
    if (!is_spec_string(spec$endpoint) || !startsWith(spec$endpoint, "/")) {
      fail("A {.val cfbd} source needs an {.field endpoint} starting with `/`.")
    }
    if (!is.null(spec$loader)) {
      fail("A {.val cfbd} source takes no {.field loader}.")
    }
  } else {
    if (!is_spec_string(spec$loader)) {
      fail("An {.val nflverse} source needs a {.field loader}.")
    }
    if (!is.null(spec$endpoint)) {
      fail("An {.val nflverse} source takes no {.field endpoint}.")
    }
  }
}

#' @rdname validate_source_spec
check_spec_shape <- function(spec, fail) {
  if (
    !is.list(spec$params) ||
      (length(spec$params) && is.null(names(spec$params)))
  ) {
    fail("{.field params} must be a named list.")
  }
  for (flag in c("season_keyed", "lazy")) {
    value <- spec[[flag]]
    if (!(is.logical(value) && length(value) == 1L && !is.na(value))) {
      fail("{.field {flag}} must be TRUE or FALSE.")
    }
  }
  if (spec$season_keyed && !is_spec_string(spec$season_column)) {
    fail("A season-keyed source needs a {.field season_column}.")
  }
  if (!is.character(spec$contract_hooks)) {
    fail("{.field contract_hooks} must be a character vector.")
  }
}

#' @rdname validate_source_spec
check_spec_paths <- function(spec, fail) {
  for (field in c(
    "path",
    "dict",
    "ingest_hook",
    "clean_hook",
    "season_column"
  )) {
    if (!(is.null(spec[[field]]) || is_spec_string(spec[[field]]))) {
      fail("{.field {field}} must be a single string or NULL.")
    }
  }
  if (!is.null(spec$path) && !endsWith(spec$path, ".parquet")) {
    fail("{.field path} must end in {.val .parquet}.")
  }
  if (!is.null(spec$path) && is.null(spec$dict)) {
    fail("A source with a {.field path} needs a {.field dict}.")
  }
}

#' Read the source specs
#'
#' Reads `inst/sources.yml` and builds one validated spec per entry. Names must
#' be unique and every `dict` must exist under `inst/dict`.
#'
#' @param path The YAML file. Defaults to the checkout's `inst/sources.yml`.
#' @param dict_dir The dictionary directory. Defaults to `inst/dict`.
#'
#' @return A named list of `cfb2nfl_source` objects, named by table.
#' @family link stage
#' @examples
#' \dontrun{
#' names(read_source_specs())
#' }
#' @export
read_source_specs <- function(
  path = app_sys("sources.yml"),
  dict_dir = app_sys("dict")
) {
  entries <- yaml::read_yaml(path)
  specs <- lapply(entries, \(entry) {
    # Unknown keys are typos: name them rather than let `...` swallow them.
    unknown <- setdiff(names(entry), names(formals(new_source_spec)))
    if (length(unknown)) {
      cli::cli_abort(
        c(
          "Invalid source spec {.val {entry$name %||% '<unnamed>'}}.",
          x = "Unknown field{?s} {.field {unknown}}."
        ),
        class = "cfb2nfl_error_spec"
      )
    }
    entry$contract_hooks <- as.character(entry$contract_hooks)
    do.call(new_source_spec, entry)
  })
  names(specs) <- vapply(specs, \(s) s$name, character(1))
  dup <- unique(names(specs)[duplicated(names(specs))])
  if (length(dup)) {
    cli::cli_abort(
      "Duplicate source name{?s}: {.val {dup}}.",
      class = "cfb2nfl_error_spec"
    )
  }
  for (s in specs) {
    if (
      !is.null(s$dict) &&
        !file.exists(file.path(dict_dir, paste0(s$dict, ".yml")))
    ) {
      cli::cli_abort(
        c(
          "Invalid source spec {.val {s$name}}.",
          x = "Dictionary {.file {s$dict}.yml} not found in {.path {dict_dir}}."
        ),
        class = "cfb2nfl_error_spec"
      )
    }
  }
  specs
}

#' Read a table's data dictionary
#'
#' Reads `inst/dict/<name>.yml`. Besides `name`, `type`, `description` and
#' `provenance`, a column may carry the contract fields [contract_schema()]
#' reads: `not_null`, `range` (`[lo, hi]`) and `na_pass`. The table may list
#' its key as `key_columns`; the prose `key` is documentation only.
#'
#' @param name File stem under `inst/dict`.
#' @param dict_dir The dictionary directory. Defaults to `inst/dict`.
#'
#' @return The parsed dictionary, a list.
#' @family link stage
#' @examples
#' \dontrun{
#' read_dict("picks")$key_columns
#' }
#' @export
read_dict <- function(name, dict_dir = app_sys("dict")) {
  path <- file.path(dict_dir, paste0(name, ".yml"))
  if (!file.exists(path)) {
    cli::cli_abort(
      "No dictionary {.file {name}.yml} in {.path {dict_dir}}.",
      class = "cfb2nfl_error_spec"
    )
  }
  yaml::read_yaml(path)
}

#' The names of the data dictionaries
#'
#' @param dict_dir The dictionary directory.
#' @return A sorted character vector, one name per `<name>.yml`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' head(read_dict_names())
#' }
read_dict_names <- function(dict_dir = app_sys("dict")) {
  sub("\\.yml$", "", sort(list.files(dict_dir, "\\.yml$")))
}

#' Build the ingest, file and table targets for one source
#'
#' The target factory of decision 0080. For a source spec it returns the three
#' targets every plain published table has, plus its audit record:
#' `raw_<name>` (the pull by
#' [ingest_source()], refresh mode only), `<name>_file` (the cleaned parquet
#' through [parquet_asset()], spliced by season when the spec is season-keyed)
#' `<name>` (the table read back, an Arrow dataset when the spec is lazy) and
#' `audit_<name>` (one [audit_step()] row, keyed on the dictionary's
#' `key_columns` (or the spec's `params$audit_keys`, for a long table whose
#' dictionary has no unique key) and carrying the `ok_<name>` contract result). The
#' `audit_log` target binds those rows.
#' Names are explicit, not suffixed, so downstream targets and the audit keep
#' their stable names; that is why the factory is mapped with `lapply()` rather
#' than `tarchetypes::tar_map()`, which always suffixes.
#'
#' The commands reference `source_spec_list`, so editing a spec invalidates the
#' targets built from it. Sources that link or splice in their own way
#' (recruiting's duplicate rule, the nflverse play tables, combine, the
#' membership sources, the `/games` family) keep hand-written targets.
#'
#' @param spec A `cfb2nfl_source` from [read_source_specs()], with a `path`.
#'
#' @return A list of four targets.
#' @family link stage
#' @examples
#' \dontrun{
#' tar_source_table(read_source_specs()$picks)
#' }
#' @export
tar_source_table <- function(spec) {
  name <- spec$name
  if (is.null(spec$path)) {
    cli::cli_abort(
      "Source {.val {name}} publishes no file, so it has no table targets."
    )
  }
  raw <- as.name(paste0("raw_", name))
  spec_expr <- rlang::expr(source_spec_list[[!!name]])
  seasons <- if (spec$season_keyed) {
    rlang::expr(refresh_seasons(refresh$seasons, !!name))
  } else {
    rlang::expr(2010:2026)
  }
  clean <- rlang::expr(clean_source(!!raw, !!spec_expr))
  build <- if (spec$season_keyed) {
    rlang::expr(
      splice_seasons(
        !!clean,
        !!spec$path,
        !!spec$season_column,
        !!seasons,
        full = refresh_is_full(refresh$seasons, !!name)
      )
    )
  } else {
    clean
  }
  file_name <- paste0(name, "_file")
  file_sym <- as.name(file_name)
  audit <- targets::tar_target_raw(
    paste0("audit_", name),
    rlang::expr(
      audit_step(
        !!as.name(name),
        !!(spec$clean_hook %||% "clean_source"),
        "clean",
        !!raw,
        keys = !!(unlist(spec$params$audit_keys) %||%
          unlist(read_dict(spec$dict)$key_columns)),
        contract_passed = !!as.name(paste0("ok_", name))
      )
    )
  )
  list(
    targets::tar_target_raw(
      paste0("raw_", name),
      rlang::expr(
        if (refresh$enabled) ingest_source(!!spec_expr, !!seasons)
      )
    ),
    targets::tar_target_raw(
      file_name,
      rlang::expr(parquet_asset(refresh$enabled, !!spec$path, function() {
        !!build
      })),
      format = "file"
    ),
    if (isTRUE(spec$lazy)) {
      targets::tar_target_raw(
        name,
        rlang::expr(arrow::open_dataset(!!file_sym)),
        format = format_arrow_lazy()
      )
    } else {
      targets::tar_target_raw(
        name,
        rlang::expr(arrow::read_parquet(!!file_sym))
      )
    },
    audit
  )
}
