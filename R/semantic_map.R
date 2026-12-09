# The semantic map (F26 slice 1): the hand-edited `inst/ontology/model.yml`
# is the source (decision 0060, D5); this file reads it and turns it into the
# semantic map's nodes and edges for the Data page. Slice 2 adds the
# generated `cfb.ttl` and the completeness test.

# Read the semantic model YAML into flat tibbles, validating as it goes.

#' Resolve a file under inst/ontology
#'
#' @param ... Path segments under `inst/ontology/`.
#'
#' @return A file path that exists, or the `system.file` result (possibly "")
#'   when neither the checkout nor an installed package has it.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' ontology_file("model.yml")
#' }
ontology_file <- function(...) {
  p <- file.path(getwd(), "inst", "ontology", ...)
  if (!file.exists(p)) {
    p <- system.file("ontology", ..., package = "cfb2nfl")
  }
  p
}

#' Read the semantic model
#'
#' Parses `inst/ontology/model.yml` — the hand-edited source of classes,
#' definitions, relationships, table/column mappings and foreign keys
#' (decision 0060, D5) — into flat tibbles, checking that every class carries
#' a definition and every table carries named columns.
#'
#' @param path Path to the model YAML; the shipped `inst/ontology/model.yml`
#'   by default.
#'
#' @return A list: `classes` (`code`, `definition`, `source`, `parent`),
#'   `properties` (`code`, `domain`, `range`, `definition`), `tables`
#'   (`name`, `class`), `columns` (`table`, `name`, `property`) and
#'   `foreign_keys` (`table`, `column`, `references_table`,
#'   `references_column`).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' model <- read_semantic_model()
#' model$tables$name
#' }

read_semantic_model <- function(path = ontology_file("model.yml")) {
  if (!length(path) || !nzchar(path) || !file.exists(path)) {
    stop("no semantic model found; pass `path`", call. = FALSE)
  }
  raw <- yaml::read_yaml(path)
  classes <- tibble::tibble(
    code = vapply(raw$classes, \(x) x$code, character(1)),
    definition = vapply(
      raw$classes,
      \(x) {
        x$definition %||%
          stop(
            "class ",
            x$code,
            " has no definition",
            call. = FALSE
          )
      },
      character(1)
    ),
    source = vapply(
      raw$classes,
      \(x) x$source %||% NA_character_,
      character(1)
    ),
    parent = vapply(
      raw$classes,
      \(x) x$parent %||% NA_character_,
      character(1)
    )
  )
  properties <- tibble::tibble(
    code = vapply(raw$properties, \(x) x$code, character(1)),
    domain = vapply(
      raw$properties,
      \(x) x$domain %||% NA_character_,
      character(1)
    ),
    range = vapply(
      raw$properties,
      \(x) x$range %||% NA_character_,
      character(1)
    ),
    definition = vapply(
      raw$properties,
      \(x) x$definition %||% "",
      character(1)
    )
  )
  if (is.null(raw$tables) || !length(raw$tables)) {
    stop("the semantic model declares no tables", call. = FALSE)
  }
  tables <- tibble::tibble(
    name = vapply(raw$tables, \(x) x$name, character(1)),
    class = vapply(
      raw$tables,
      \(x) x$class %||% NA_character_,
      character(1)
    )
  )
  columns <- dplyr::bind_rows(lapply(seq_along(raw$tables), function(i) {
    x <- raw$tables[[i]]
    cols <- x$columns
    if (is.null(cols) || !length(cols)) {
      stop("table ", x$name, " declares no columns", call. = FALSE)
    }
    tibble::tibble(
      table = x$name,
      name = vapply(cols, \(c) c$name, character(1)),
      property = vapply(
        cols,
        \(c) c$property %||% NA_character_,
        character(1)
      )
    )
  }))
  fks <- raw$foreign_keys %||% list()
  if (length(fks)) {
    foreign_keys <- dplyr::bind_rows(lapply(fks, function(k) {
      missing <- c("table", "column", "references_table", "references_column")[
        !c("table", "column", "references_table", "references_column") %in%
          names(k)
      ]
      if (length(missing)) {
        stop(
          "foreign key lacks: ",
          paste(missing, collapse = ", "),
          call. = FALSE
        )
      }
      tibble::tibble(
        table = k$table,
        column = k$column,
        references_table = k$references_table,
        references_column = k$references_column
      )
    }))
  } else {
    foreign_keys <- dplyr::tibble(
      table = character(),
      column = character(),
      references_table = character(),
      references_column = character()
    )
  }
  list(
    classes = classes,
    properties = properties,
    tables = tables,
    columns = columns,
    foreign_keys = foreign_keys
  )
}

#' Build the semantic map's nodes and edges
#'
#' Turns a model from [read_semantic_model()] into the node and edge tables
#' the Data page renders: a node per class, property, table and column; an
#' edge per parent link (`is-a`), per table→class and column→property
#' mapping (`maps-to`) and per foreign key (`foreign-key`). Every node and
#' edge carries the definition a reader sees on hover or in the side panel.
#'
#' @param model A model from [read_semantic_model()].
#'
#' @return A list: `nodes` (`id`, `type`, `label`, `definition`, `source`)
#'   and `edges` (`from`, `to`, `kind`, `definition`).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' build_semantic_graph(read_semantic_model())$edges
#' }
build_semantic_graph <- function(model) {
  class_nodes <- model$classes |>
    dplyr::transmute(
      id = .data$code,
      type = "class",
      label = .data$code,
      definition = .data$definition,
      source = .data$source
    )
  property_nodes <- model$properties |>
    dplyr::transmute(
      id = .data$code,
      type = "property",
      label = .data$code,
      definition = .data$definition,
      source = NA_character_
    )
  table_nodes <- model$tables |>
    dplyr::left_join(
      dplyr::select(model$classes, class = "code", class_def = "definition"),
      by = "class"
    ) |>
    dplyr::transmute(
      id = .data$name,
      type = "table",
      label = .data$name,
      definition = .data$class_def,
      source = NA_character_
    )
  column_nodes <- model$columns |>
    dplyr::left_join(
      dplyr::select(
        model$properties,
        property = "code",
        prop_def = "definition"
      ),
      by = "property"
    ) |>
    dplyr::transmute(
      id = paste(.data$table, .data$name, sep = "."),
      type = "column",
      label = .data$name,
      definition = .data$prop_def,
      source = NA_character_
    )
  nodes <- dplyr::bind_rows(
    class_nodes,
    property_nodes,
    table_nodes,
    column_nodes
  ) |>
    # a table named after its class is that class's node; class_nodes win
    dplyr::distinct(.data$id, .keep_all = TRUE)

  is_a <- model$classes |>
    dplyr::filter(!is.na(.data$parent)) |>
    dplyr::transmute(
      from = .data$code,
      to = .data$parent,
      kind = "is-a",
      definition = paste0(
        .data$code,
        " is a ",
        .data$parent,
        "."
      )
    )
  table_maps <- model$tables |>
    dplyr::filter(!is.na(.data$class), .data$name != .data$class) |>
    dplyr::transmute(
      from = .data$name,
      to = .data$class,
      kind = "maps-to",
      definition = paste0(
        "Rows of ",
        .data$name,
        " are ",
        .data$class,
        "s."
      )
    )
  prop_def <- rlang::set_names(
    model$properties$definition,
    model$properties$code
  )
  column_maps <- model$columns |>
    dplyr::filter(!is.na(.data$property)) |>
    dplyr::transmute(
      from = paste(.data$table, .data$name, sep = "."),
      to = .data$property,
      kind = "maps-to",
      definition = unname(prop_def[.data$property])
    )
  fk <- model$foreign_keys |>
    dplyr::transmute(
      from = paste(.data$table, .data$column, sep = "."),
      to = paste(
        .data$references_table,
        .data$references_column,
        sep = "."
      ),
      kind = "foreign-key",
      definition = paste0(
        "Foreign key to ",
        .data$references_table,
        ".",
        .data$references_column,
        "."
      )
    )
  list(
    nodes = nodes,
    edges = dplyr::bind_rows(is_a, table_maps, column_maps, fk)
  )
}

#' Contract for the semantic model
#'
#' Validates a model from [read_semantic_model()]: the three slice-1 tables
#' are declared, each table's class and each column's property is a declared
#' concept, and every foreign key names real columns on both sides. The
#' completeness test (every published table declared) starts in slice 2.
#'
#' @param model A model from [read_semantic_model()].
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_semantic_model(read_semantic_model(), stop_on_fail = FALSE))
#' }
contract_semantic_model <- function(model, stop_on_fail = TRUE) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the semantic-model contract."
  )
  slice1_tables <- c(
    "dimension_identifier",
    "dimension_person",
    "fact_draft_selection"
  )
  col_key <- function(t, c) paste(t, c, sep = ".")
  declared_cols <- col_key(model$columns$table, model$columns$name)
  class_codes <- model$classes$code
  property_codes <- model$properties$code
  table_checks <- tibble::tibble(
    check = paste("table_declared:", slice1_tables),
    ok = slice1_tables %in% model$tables$name
  )
  class_checks <- tibble::tibble(
    check = paste("class_declared:", model$tables$name),
    ok = model$tables$class %in% class_codes
  )
  property_checks <- tibble::tibble(
    check = paste("property_declared:", model$columns$name),
    ok = model$columns$property %in% property_codes
  )
  fk_checks <- model$foreign_keys |>
    dplyr::transmute(
      check = paste(
        "foreign_key:",
        col_key(.data$table, .data$column),
        "->",
        col_key(.data$references_table, .data$references_column)
      ),
      ok = col_key(.data$table, .data$column) %in%
        declared_cols &
        col_key(.data$references_table, .data$references_column) %in%
          declared_cols
    )
  checked <- dplyr::bind_rows(
    table_checks,
    class_checks,
    property_checks,
    fk_checks
  )

  agent <- pointblank::create_agent(checked, label = "semantic_model") |>
    pointblank::col_exists("ok") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "semantic_model", stop_on_fail)
}

# One rule per declared foreign key: no orphan rows. One scan rule per
# *_key/_identifier column in the DuckDB: declared somewhere. One rule per
# join in the example queries that touches a declared table: declared.
#' Contract for foreign keys
#'
#' Validates that the foreign keys declared in the semantic model
#' ([read_semantic_model()]) hold in the actual DuckDB bundle, and that
#' nothing escapes the model: a column ending in `_key` or `_identifier` in
#' any bundled table, or a join in a `data-model.md` example query that
#' touches a declared table, must be covered by a declared foreign key.
#'
#' @param duckdb Path to the DuckDB bundle.
#' @param model A model from [read_semantic_model()].
#' @param queries Optional character vector of SQL statements (the frozen
#'   example queries) whose joins to declared tables must be declared.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' # Guarded: the contract reads the built DuckDB, which only exists after a
#' # track-mode build at the project root.
#' if (file.exists("data/cfb2nfl.duckdb")) {
#'   pointblank::all_passed(
#'     contract_foreign_keys(
#'       "data/cfb2nfl.duckdb",
#'       read_semantic_model(),
#'       stop_on_fail = FALSE
#'     )
#'   )
#' }
#' }
contract_foreign_keys <- function(
  duckdb,
  model,
  queries = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  rlang::check_installed("DBI")
  con <- DBI::dbConnect(duckdb::duckdb(), duckdb, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  fk_rules <- model$foreign_keys |>
    dplyr::transmute(
      check = paste(
        "foreign_key:",
        paste(.data$table, .data$column, sep = "."),
        "->",
        paste(
          .data$references_table,
          .data$references_column,
          sep = "."
        )
      ),
      orphans = vapply(
        dplyr::row_number(),
        function(i) {
          DBI::dbGetQuery(
            con,
            sprintf(
              "SELECT COUNT(*) AS n FROM %s t WHERE t.%s IS NOT NULL AND NOT EXISTS
              (SELECT 1 FROM %s r WHERE r.%s = t.%s)",
              .data$table[i],
              .data$column[i],
              .data$references_table[i],
              .data$references_column[i],
              .data$column[i]
            )
          )$n
        },
        numeric(1)
      ),
      ok = .data$orphans == 0
    )

  scan_rules <- purrr::map_dfr(DBI::dbListTables(con), function(tbl) {
    # Generated metadata tables carry no people keys; a flag column ending
    # in `_identifier` (e.g. reused_identifier) is not an identifier.
    if (startsWith(tbl, "_")) {
      return(dplyr::tibble(check = character(), ok = logical()))
    }
    types <- vapply(
      DBI::dbGetQuery(con, sprintf("SELECT * FROM %s LIMIT 1", tbl)),
      \(x) typeof(x),
      character(1)
    )
    cols <- names(types)
    hits <- cols[
      grepl("(_key|_identifier)$", cols) & types %in% c("character", "list")
    ]
    if (!length(hits)) {
      return(dplyr::tibble(check = character(), ok = logical()))
    }
    declared_sources <- paste(
      model$foreign_keys$table,
      model$foreign_keys$column,
      sep = "."
    )
    declared_targets <- paste(
      model$foreign_keys$references_table,
      model$foreign_keys$references_column,
      sep = "."
    )
    tibble::tibble(
      check = paste("declared_column:", paste(tbl, hits, sep = ".")),
      ok = paste(tbl, hits, sep = ".") %in%
        c(declared_sources, declared_targets)
    )
  })

  query_rules <- dplyr::tibble(check = character(), ok = logical())
  if (length(queries)) {
    joins <- parse_query_joins(queries)
    if (nrow(joins)) {
      declared <- model$foreign_keys
      declared_pairs <- unique(dplyr::bind_rows(
        dplyr::transmute(
          declared,
          a = paste(.data$table, .data$column, sep = "."),
          b = paste(
            .data$references_table,
            .data$references_column,
            sep = "."
          )
        ),
        dplyr::transmute(
          declared,
          a = paste(
            .data$references_table,
            .data$references_column,
            sep = "."
          ),
          b = paste(.data$table, .data$column, sep = ".")
        )
      ))
      declared_tables <- model$tables$name
      query_rules <- joins |>
        dplyr::filter(
          .data$a_table %in%
            declared_tables |
            .data$b_table %in% declared_tables
        ) |>
        dplyr::transmute(
          check = paste(
            "query_join:",
            paste(.data$a_table, .data$a_col, sep = "."),
            "=",
            paste(.data$b_table, .data$b_col, sep = ".")
          ),
          pair_a = paste(.data$a_table, .data$a_col, sep = "."),
          pair_b = paste(.data$b_table, .data$b_col, sep = "."),
          ok = purrr::map2_lgl(
            .data$pair_a,
            .data$pair_b,
            \(x, y) any(declared_pairs$a == x & declared_pairs$b == y)
          )
        ) |>
        dplyr::select("check", "ok")
    }
  }

  checked <- dplyr::bind_rows(fk_rules, scan_rules, query_rules)
  agent <- pointblank::create_agent(checked, label = "foreign_keys") |>
    pointblank::col_exists("ok") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "foreign_keys", stop_on_fail)
}

# Join pairs in SQL text: one row per `<a>.<x> = <b>.<y>` on or after a JOIN.

#' Join pairs in SQL text
#'
#' @param queries Character vector of SQL statements.
#'
#' @return A tibble: `a_table`, `a_col`, `b_table`, `b_col`, one row per
#'   comparison, with aliases resolved to their table names.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' sql <- "SELECT * FROM plays p JOIN games g ON p.gameId = g.id"
#' parse_query_joins(sql)
#' }
parse_query_joins <- function(queries) {
  pairs <- list()
  for (q in queries) {
    lines <- unlist(strsplit(q, "\n"))
    aliases <- list()
    active <- FALSE
    for (line in lines) {
      if (grepl("\\bJOIN\\b", line, ignore.case = TRUE)) {
        active <- TRUE
      }
      # FROM/JOIN <table> [AS] [alias], so a pair's alias resolves to a table
      alias_matches <- regmatches(
        line,
        gregexec(
          "(?i)\\b(?:FROM|JOIN)\\s+([A-Za-z_][A-Za-z0-9_]*)(?:\\s+(?:AS\\s+)?([A-Za-z_][A-Za-z0-9_]*))?",
          line,
          perl = TRUE
        )
      )
      if (length(alias_matches) && is.matrix(alias_matches[[1]])) {
        for (j in seq_len(ncol(alias_matches[[1]]))) {
          m <- alias_matches[[1]][, j]
          if (
            length(m) >= 3 &&
              nzchar(m[3]) &&
              !toupper(m[3]) %in%
                c("ON", "WHERE", "GROUP", "ORDER", "LEFT", "INNER", "SET", "AS")
          ) {
            aliases[[m[3]]] <- m[2]
          }
        }
      }
      if (!active) {
        next
      }
      m <- regmatches(
        line,
        regexec(
          "([A-Za-z_][A-Za-z0-9_]*)\\.([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*([A-Za-z_][A-Za-z0-9_]*)\\.([A-Za-z_][A-Za-z0-9_]*)",
          line
        )
      )[[1]]
      if (length(m) == 5) {
        pairs[[length(pairs) + 1]] <- tibble::tibble(
          a_table = aliases[[m[2]]] %||% m[2],
          a_col = m[3],
          b_table = aliases[[m[4]]] %||% m[4],
          b_col = m[5]
        )
      }
      if (grepl(";", line)) {
        active <- FALSE
      }
    }
  }
  if (!length(pairs)) {
    return(dplyr::tibble(
      a_table = character(),
      a_col = character(),
      b_table = character(),
      b_col = character()
    ))
  }
  dplyr::bind_rows(pairs)
}

#' Read the feature and label definitions
#'
#' `inst/ontology/features.yml` (F26 slice 9, decision 0062) declares every
#' column the modeling path carries: `features` (epoch `pre_enrollment` or
#' `in_career`, the source tables, the window and the builder) and `labels`
#' (epoch `label`, built only from data dated after the season). The wide
#' schema is checked by [contract_timing()] and the dictionary tests.
#'
#' @return A list with two tibbles, `features` and `labels`, each with `code`,
#'   `inputs` (list column), `epoch`, `window` and `builder`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' f <- read_features()
#' f$features$code
#' f$labels$epoch
#' }
read_features <- function() {
  path <- ontology_file("features.yml")
  if (!length(path) || !nzchar(path) || !file.exists(path)) {
    stop("no feature ledger found; pass `path`", call. = FALSE)
  }
  raw <- yaml::read_yaml(path)
  to_tibble <- function(rows) {
    tibble::tibble(
      code = vapply(rows, \(.r) .r$code, character(1)),
      inputs = lapply(rows, \(.r) as.character(unlist(.r$inputs))),
      epoch = vapply(rows, \(.r) .r$epoch, character(1)),
      window = vapply(rows, \(.r) .r$window, character(1)),
      builder = vapply(rows, \(.r) .r$builder, character(1))
    )
  }
  list(features = to_tibble(raw$features), labels = to_tibble(raw$labels))
}
