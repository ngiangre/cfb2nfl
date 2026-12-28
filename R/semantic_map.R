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

#' Read one declared foreign key
#'
#' A single-column key is `column` + `references_table` +
#' `references_column`; a composite key is an ordered `columns:` list and
#' `references: {table:, columns:}`, paired by position (decision 0066).
#'
#' @param k One element of the YAML `foreign_keys:` list.
#' @return A tibble, one row per column pair: `table`, `column`,
#'   `references_table`, `references_column`, `property`, `constraint` (the key
#'   the pair belongs to) and `position` within it.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' read_foreign_key(list(
#'   table = "fact_play",
#'   columns = list("game_identifier", "offense_side"),
#'   references = list(
#'     table = "fact_team_game",
#'     columns = list("game_identifier", "side")
#'   )
#' ))
#' }
read_foreign_key <- function(k) {
  composite <- !is.null(k$columns) || !is.null(k$references)
  if (composite) {
    missing <- c(
      "table"[is.null(k$table)],
      "columns"[is.null(k$columns)],
      "references$table"[is.null(k$references$table)],
      "references$columns"[is.null(k$references$columns)]
    )
  } else {
    needed <- c("table", "column", "references_table", "references_column")
    missing <- needed[!needed %in% names(k)]
  }
  if (length(missing)) {
    stop("foreign key lacks: ", paste(missing, collapse = ", "), call. = FALSE)
  }
  from <- as.character(unlist(if (composite) k$columns else k$column))
  to <- as.character(unlist(
    if (composite) k$references$columns else k$references_column
  ))
  if (length(from) != length(to)) {
    stop(
      "foreign key on ",
      k$table,
      " pairs ",
      length(from),
      " column(s) with ",
      length(to),
      call. = FALSE
    )
  }
  tibble::tibble(
    table = k$table,
    column = from,
    references_table = (if (composite) {
      k$references$table
    } else {
      k$references_table
    }),
    references_column = to,
    property = k$property %||% NA_character_,
    constraint = paste0(k$table, "(", paste(from, collapse = ","), ")"),
    position = seq_along(from)
  )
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
#' @return A list: `classes` (`code`, `definition`, `source`, `parent`,
#'   `iri`), `class_alignments` (`class`, `relation`, `term`), `properties`
#'   (`code`, `domain`, `range`, `definition`, `kind`, `sub_property_of`),
#'   `tables` (`name`, `class`, `source_named`), `columns` (`table`, `name`, `property`),
#'   `foreign_keys` (one row per column pair: `table`, `column`,
#'   `references_table`, `references_column`, `property`, `constraint`, the
#'   key the pair belongs to, and `position` within it), `unreferenced_keys`
#'   (`table`, `column`, `reason` — keys with no resolvable foreign table),
#'   `prefixes` (a named character vector),
#'   `external_terms` (`curie`, `label`, `kind`, `ontology`) and `concepts`
#'   (`code`, `notation`, `scheme`, `definition`, `source`). The last three are
#'   empty when the YAML declares none.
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
    ),
    iri = vapply(
      raw$classes,
      \(x) x$iri %||% NA_character_,
      character(1)
    )
  )
  aligned <- dplyr::bind_rows(lapply(raw$classes, function(x) {
    if (!length(x$aligned_to)) {
      return(NULL)
    }
    tibble::tibble(
      class = x$code,
      relation = vapply(x$aligned_to, \(a) a$relation, character(1)),
      term = vapply(x$aligned_to, \(a) a$term, character(1))
    )
  }))
  if (!nrow(aligned)) {
    aligned <- tibble::tibble(
      class = character(),
      relation = character(),
      term = character()
    )
  }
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
    ),
    kind = vapply(
      raw$properties,
      \(x) x$kind %||% "datatype",
      character(1)
    ),
    sub_property_of = vapply(
      raw$properties,
      \(x) x$sub_property_of %||% NA_character_,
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
    ),
    source_named = vapply(
      raw$tables,
      \(x) isTRUE(x$source_named),
      logical(1)
    )
  )
  columns <- dplyr::bind_rows(lapply(seq_along(raw$tables), function(i) {
    x <- raw$tables[[i]]
    cols <- x$columns
    grouped <- dplyr::bind_rows(lapply(x$column_groups, function(g) {
      tibble::tibble(
        table = x$name,
        name = as.character(unlist(g$columns)),
        property = g$property
      )
    }))
    if ((is.null(cols) || !length(cols)) && !nrow(grouped)) {
      stop("table ", x$name, " declares no columns", call. = FALSE)
    }
    named <- tibble::tibble(
      table = character(),
      name = character(),
      property = character()
    )
    if (length(cols)) {
      named <- tibble::tibble(
        table = x$name,
        name = vapply(cols, \(c) c$name, character(1)),
        property = vapply(
          cols,
          \(c) c$property %||% NA_character_,
          character(1)
        )
      )
    }
    dplyr::bind_rows(named, grouped)
  }))
  fks <- raw$foreign_keys %||% list()
  empty_fk <- dplyr::tibble(
    table = character(),
    column = character(),
    references_table = character(),
    references_column = character(),
    property = character(),
    constraint = character(),
    position = integer()
  )
  if (length(fks)) {
    foreign_keys <- dplyr::bind_rows(lapply(fks, read_foreign_key))
  } else {
    foreign_keys <- empty_fk
  }
  # Keys a table carries that cannot reference a single foreign table (a
  # mixed-league grain whose game ids come from two sources); declared so the
  # key scan knows they are accounted for without a false foreign key.
  unref <- raw$unreferenced_keys %||% list()
  unreferenced_keys <- tibble::tibble(
    table = vapply(unref, \(x) x$table, character(1)),
    column = vapply(unref, \(x) x$column, character(1)),
    reason = vapply(unref, \(x) x$reason %||% "", character(1))
  )
  prefixes <- unlist(raw$prefixes) %||% character()
  external_terms <- tibble::tibble(
    curie = vapply(raw$external_terms, \(x) x$curie, character(1)),
    label = vapply(raw$external_terms, \(x) x$label, character(1)),
    kind = vapply(raw$external_terms, \(x) x$kind, character(1)),
    ontology = vapply(raw$external_terms, \(x) x$ontology, character(1))
  )
  concepts <- tibble::tibble(
    code = vapply(raw$concepts, \(x) x$code, character(1)),
    notation = lapply(raw$concepts, \(x) as.character(unlist(x$notation))),
    scheme = vapply(raw$concepts, \(x) x$scheme, character(1)),
    definition = vapply(raw$concepts, \(x) x$definition, character(1)),
    source = vapply(raw$concepts, \(x) x$source, character(1))
  )
  list(
    classes = classes,
    class_alignments = aligned,
    properties = properties,
    tables = tables,
    columns = columns,
    foreign_keys = foreign_keys,
    unreferenced_keys = unreferenced_keys,
    prefixes = prefixes,
    external_terms = external_terms,
    concepts = concepts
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
  stopifnot(
    "`model` must be a list from read_semantic_model()." = is.list(model),
    "`model` lacks classes, properties, tables, columns or foreign_keys." = all(
      c("classes", "properties", "tables", "columns", "foreign_keys") %in%
        names(model)
    )
  )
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

#' Summarise the semantic map for the Data page
#'
#' Reduces a model to the overview the Data page draws: a node per class and
#' per published table (the 900-odd columns would bury it), `is-a` edges
#' between classes, a `maps-to` edge from each table to its class, and each
#' foreign key lifted to a `foreign-key` edge between tables. A table's
#' tooltip lists its mapped columns, so column-level detail stays one hover
#' away; the full column graph is still [build_semantic_graph()].
#'
#' @param model A model from [read_semantic_model()].
#' @param max_columns Columns named in a table's tooltip before it truncates.
#'
#' @return A list: `nodes` (`id`, `type`, `label`, `title`) and `edges`
#'   (`from`, `to`, `kind`, `title`).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' semantic_map_overview(read_semantic_model())$edges
#' }
semantic_map_overview <- function(model, max_columns = 12L) {
  stopifnot(
    "`model` must be a list from read_semantic_model()." = is.list(model),
    "`model` lacks classes, properties, tables, columns or foreign_keys." = all(
      c("classes", "properties", "tables", "columns", "foreign_keys") %in%
        names(model)
    )
  )
  graph <- build_semantic_graph(model)
  tooltip <- function(id, definition, extra = NULL) {
    paste0(
      "<b>",
      id,
      "</b><br>",
      definition,
      if (!is.null(extra)) paste0("<br><i>", extra, "</i>")
    )
  }
  class_nodes <- graph$nodes[graph$nodes$type == "class", ]
  by_table <- split(model$columns$name, model$columns$table)
  table_nodes <- model$tables |>
    dplyr::left_join(
      dplyr::select(model$classes, class = "code", class_def = "definition"),
      by = "class"
    )
  table_nodes <- dplyr::filter(table_nodes, !.data$name %in% class_nodes$id)
  table_cols <- vapply(
    table_nodes$name,
    function(t) {
      cols <- by_table[[t]]
      shown <- utils::head(cols, max_columns)
      paste0(
        length(cols),
        " columns: ",
        paste(shown, collapse = ", "),
        if (length(cols) > max_columns) ", ..."
      )
    },
    character(1)
  )
  nodes <- dplyr::bind_rows(
    tibble::tibble(
      id = class_nodes$id,
      type = "class",
      label = class_nodes$label,
      title = tooltip(class_nodes$id, class_nodes$definition)
    ),
    tibble::tibble(
      id = table_nodes$name,
      type = "table",
      label = table_nodes$name,
      title = tooltip(table_nodes$name, table_nodes$class_def, table_cols)
    )
  )
  keep <- graph$edges$kind == "is-a" |
    (graph$edges$kind == "maps-to" &
      graph$edges$from %in% table_nodes$name &
      graph$edges$to %in% class_nodes$id)
  edges <- graph$edges[keep, ] |>
    dplyr::transmute(
      .data$from,
      .data$to,
      .data$kind,
      title = .data$definition
    )
  fks <- model$foreign_keys |>
    dplyr::filter(
      .data$table %in% nodes$id,
      .data$references_table %in% nodes$id
    ) |>
    dplyr::distinct(.data$table, .data$references_table, .keep_all = TRUE) |>
    dplyr::transmute(
      from = .data$table,
      to = .data$references_table,
      kind = "foreign-key",
      title = paste0("Joins ", .data$column, " to ", .data$references_column)
    )
  list(nodes = nodes, edges = dplyr::bind_rows(edges, fks))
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
    fk_checks,
    alignment_checks(model)
  )

  agent <- pointblank::create_agent(checked, label = "semantic_model") |>
    pointblank::col_exists("ok") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "semantic_model", stop_on_fail)
}

#' Check the model's ontology alignment
#'
#' Slice 2's alignment checks: every CURIE the model cites uses a declared
#' prefix and is a verified external term, every class chains through
#' `parent` to a BFO class, every object property is a sub-property of an
#' external one, and every concept is sourced. Models that declare no
#' prefixes (toy models) are not checked.
#'
#' @param model A model from [read_semantic_model()].
#'
#' @return A tibble with one row per check: `check` and `ok`.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' alignment_checks(read_semantic_model())
#' }
alignment_checks <- function(model) {
  empty <- tibble::tibble(check = character(), ok = logical())
  if (!length(model$prefixes)) {
    return(empty)
  }
  registered <- model$external_terms$curie
  cited <- c(
    stats::na.omit(model$classes$iri),
    model$class_alignments$term,
    stats::na.omit(model$properties$sub_property_of)
  )
  prefix_ok <- sub(":.*$", "", cited) %in% names(model$prefixes)
  anchored <- function(code) {
    seen <- character()
    while (!is.na(code) && !code %in% seen) {
      row <- model$classes[model$classes$code == code, ]
      if (!nrow(row)) {
        return(FALSE)
      }
      if (!is.na(row$iri) && grepl("^obo:BFO_", row$iri)) {
        return(TRUE)
      }
      seen <- c(seen, code)
      code <- row$parent
    }
    FALSE
  }
  objects <- model$properties[model$properties$kind == "object", ]
  dplyr::bind_rows(
    tibble::tibble(
      check = paste("prefix_declared:", cited),
      ok = prefix_ok
    ),
    tibble::tibble(
      check = paste("external_term_verified:", cited),
      ok = cited %in% registered
    ),
    tibble::tibble(
      check = paste("class_chains_to_bfo:", model$classes$code),
      ok = vapply(model$classes$code, anchored, logical(1))
    ),
    tibble::tibble(
      check = paste("object_property_aligned:", objects$code),
      ok = !is.na(objects$sub_property_of)
    ),
    tibble::tibble(
      check = paste("concept_sourced:", model$concepts$code),
      ok = nzchar(model$concepts$definition) & nzchar(model$concepts$source)
    )
  )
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

  # One rule per declared key; a composite key is one rule over its column
  # pairs (matched together, skipped when any of its columns is NULL).
  fk_rules <- dplyr::bind_rows(lapply(
    split(
      model$foreign_keys,
      factor(
        model$foreign_keys$constraint,
        unique(model$foreign_keys$constraint)
      )
    ),
    function(k) {
      k <- k[order(k$position), ]
      from <- paste(k$column, collapse = ", ")
      to <- paste(k$references_column, collapse = ", ")
      on <- paste(
        sprintf("r.%s = t.%s", k$references_column, k$column),
        collapse = " AND "
      )
      present <- paste(
        sprintf("t.%s IS NOT NULL", k$column),
        collapse = " AND "
      )
      orphans <- DBI::dbGetQuery(
        con,
        sprintf(
          "SELECT COUNT(*) AS n FROM %s t WHERE %s AND NOT EXISTS
          (SELECT 1 FROM %s r WHERE %s)",
          k$table[1],
          present,
          k$references_table[1],
          on
        )
      )$n
      tibble::tibble(
        check = paste0(
          "foreign_key: ",
          k$table[1],
          ".",
          if (nrow(k) > 1L) paste0("(", from, ")") else from,
          " -> ",
          k$references_table[1],
          ".",
          if (nrow(k) > 1L) paste0("(", to, ")") else to
        ),
        orphans = orphans,
        ok = orphans == 0
      )
    }
  ))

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
    declared_unreferenced <- paste(
      model$unreferenced_keys$table %||% character(),
      model$unreferenced_keys$column %||% character(),
      sep = "."
    )
    known <- c(declared_sources, declared_targets, declared_unreferenced)
    tibble::tibble(
      check = paste("declared_column:", paste(tbl, hits, sep = ".")),
      ok = paste(tbl, hits, sep = ".") %in% known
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
      aliases <- utils::modifyList(aliases, sql_line_aliases(line))
      if (!active) {
        next
      }
      pairs[[length(pairs) + 1]] <- sql_line_join_pair(line, aliases)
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

#' Table aliases declared on one SQL line
#'
#' Reads `FROM|JOIN <table> [AS] [alias]`, so a join pair's alias resolves to
#' its table.
#'
#' @param line One line of SQL.
#' @return A named list: alias -> table name (empty when none).
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' sql_line_aliases("FROM plays p JOIN games AS g")
#' }
sql_line_aliases <- function(line) {
  hits <- regmatches(
    line,
    gregexec(
      "(?i)\\b(?:FROM|JOIN)\\s+([A-Za-z_][A-Za-z0-9_]*)(?:\\s+(?:AS\\s+)?([A-Za-z_][A-Za-z0-9_]*))?",
      line,
      perl = TRUE
    )
  )[[1]]
  if (!is.matrix(hits) || nrow(hits) < 3) {
    return(list())
  }
  keywords <- c("ON", "WHERE", "GROUP", "ORDER", "LEFT", "INNER", "SET", "AS")
  keep <- nzchar(hits[3, ]) & !toupper(hits[3, ]) %in% keywords
  as.list(stats::setNames(hits[2, keep], hits[3, keep]))
}

#' The join pair on one SQL line
#'
#' @param line One line of SQL.
#' @param aliases Named list of alias -> table ([sql_line_aliases()]).
#' @return A one-row tibble (`a_table`, `a_col`, `b_table`, `b_col`), or
#'   `NULL` when the line has no `<a>.<x> = <b>.<y>` comparison.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' sql_line_join_pair("ON p.gameId = g.id", list(p = "plays", g = "games"))
#' }
sql_line_join_pair <- function(line, aliases) {
  m <- regmatches(
    line,
    regexec(
      "([A-Za-z_][A-Za-z0-9_]*)\\.([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*([A-Za-z_][A-Za-z0-9_]*)\\.([A-Za-z_][A-Za-z0-9_]*)",
      line
    )
  )[[1]]
  if (length(m) != 5) {
    return(NULL)
  }
  tibble::tibble(
    a_table = aliases[[m[2]]] %||% m[2],
    a_col = m[3],
    b_table = aliases[[m[4]]] %||% m[4],
    b_col = m[5]
  )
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
#'   `inputs` (list column), `epoch`, `window`, `builder` and — for features —
#'   `feature_tier` and `training_classes` (the decision 0058 forecast tier
#'   and the draft classes its training window covers).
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
  to_tibble <- function(rows, tiers = FALSE) {
    out <- tibble::tibble(
      code = vapply(rows, \(.r) .r$code, character(1)),
      inputs = lapply(rows, \(.r) as.character(unlist(.r$inputs))),
      epoch = vapply(rows, \(.r) .r$epoch, character(1)),
      window = vapply(rows, \(.r) .r$window, character(1)),
      builder = vapply(rows, \(.r) .r$builder, character(1))
    )
    # Feature-only fields (F17, issue #229): the forecast tier and the draft
    # classes the tier trains on. Labels carry neither.
    if (tiers) {
      out$feature_tier <- vapply(
        rows,
        \(.r) if (is.null(.r$feature_tier)) NA_character_ else .r$feature_tier,
        character(1)
      )
      out$training_classes <- vapply(
        rows,
        \(.r) {
          if (is.null(.r$training_classes)) {
            NA_character_
          } else {
            .r$training_classes
          }
        },
        character(1)
      )
    }
    out
  }
  # The exit model's terms (decision 0076), optional so an older ledger still
  # reads: which columns each term combines and the form it takes.
  column_rows <- if (is.null(raw$model_columns)) list() else raw$model_columns
  term_rows <- if (is.null(raw$model_terms)) list() else raw$model_terms
  model_columns <- tibble::tibble(
    code = vapply(column_rows, \(.r) .r$code, character(1)),
    source = vapply(column_rows, \(.r) .r$source, character(1)),
    epoch = vapply(column_rows, \(.r) .r$epoch, character(1))
  )
  model_terms <- tibble::tibble(
    term = vapply(term_rows, \(.r) .r$term, character(1)),
    components = lapply(term_rows, \(.r) as.character(unlist(.r$components))),
    form = vapply(
      term_rows,
      \(.r) if (is.null(.r$form)) "linear" else .r$form,
      character(1)
    )
  )
  list(
    features = to_tibble(raw$features, tiers = TRUE),
    labels = to_tibble(raw$labels),
    model_columns = model_columns,
    model_terms = model_terms
  )
}

#' Write the semantic model as OWL Turtle
#'
#' Generates `cfb.ttl` from a model from [read_semantic_model()] (decision
#' 0060, D5: nobody hand-edits Turtle). External terms are referenced by IRI,
#' not imported: each cited class or property is declared locally, and each
#' local class carries an `rdfs:subClassOf` to its BFO parent plus a
#' `skos:exactMatch` or `skos:closeMatch` to the external term it aligns to.
#' Tables and columns are individuals tied to their class or property;
#' concepts are SKOS concepts with their notation, definition and source
#' (`dcterms:source` carries the source as text). Output order follows the
#' model, so the same model always writes the same file.
#'
#' @param model A model from [read_semantic_model()].
#' @param path File to write; `NULL` returns the lines without writing.
#'
#' @return The lines of Turtle, invisibly when `path` is given, else visibly.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' write_ontology_ttl(read_semantic_model(), tempfile(fileext = ".ttl"))
#' }
write_ontology_ttl <- function(model, path = NULL) {
  base <- unname(model$prefixes["cfb"])
  q <- function(x) {
    x <- gsub("\\", "\\\\", x, fixed = TRUE)
    x <- gsub("\"", "\\\"", x, fixed = TRUE)
    x <- gsub("\n", "\\n", x, fixed = TRUE)
    paste0("\"", x, "\"")
  }
  label <- function(x) gsub("_", " ", x)
  cls_iri <- stats::setNames(
    ifelse(
      is.na(model$classes$iri),
      paste0("cfb:", model$classes$code),
      model$classes$iri
    ),
    model$classes$code
  )
  prop_iri <- stats::setNames(
    paste0("cfb:", model$properties$code),
    model$properties$code
  )
  xsd <- c(
    string = "xsd:string",
    integer = "xsd:integer",
    boolean = "xsd:boolean",
    double = "xsd:double",
    numeric = "xsd:double"
  )
  # SKOS match links relate classes here, so they are annotations (no punning)
  annotation_kinds <- c("skos:exactMatch", "skos:closeMatch")

  block <- function(subject, type, ...) {
    parts <- c(...)
    parts <- parts[!is.na(parts) & nzchar(parts)]
    paste0(
      subject,
      "\n    a ",
      type,
      " ;\n    ",
      paste(parts, collapse = " ;\n    "),
      " .\n"
    )
  }

  header <- c(
    paste0("@prefix ", names(model$prefixes), ": <", model$prefixes, "> ."),
    paste0("@prefix : <", base, "> ."),
    "",
    paste0("<", sub("#$", "", base), "> a owl:Ontology ;"),
    paste0("    rdfs:label ", q("cfb2nfl ontology"), " ;"),
    paste0(
      "    skos:definition ",
      q(
        "The classes, properties, tables and sourced vocabulary of the cfb2nfl data model, generated from inst/ontology/model.yml."
      ),
      " ."
    ),
    ""
  )

  ext <- model$external_terms
  ext_decl <- vapply(
    seq_len(nrow(ext)),
    function(i) {
      kind <- ext$kind[i]
      if (ext$curie[i] %in% annotation_kinds) {
        kind <- "annotation_property"
      }
      type <- switch(
        kind,
        class = "owl:Class",
        object_property = "owl:ObjectProperty",
        datatype_property = "owl:DatatypeProperty",
        annotation_property = "owl:AnnotationProperty"
      )
      block(
        ext$curie[i],
        type,
        paste0("rdfs:label ", q(ext$label[i])),
        paste0(
          "rdfs:comment ",
          q(paste("Referenced, not imported:", ext$ontology[i]))
        )
      )
    },
    character(1)
  )

  local_classes <- model$classes
  class_decl <- vapply(
    seq_len(nrow(local_classes)),
    function(i) {
      code <- local_classes$code[i]
      parent <- local_classes$parent[i]
      al <- model$class_alignments[model$class_alignments$class == code, ]
      sub <- al$term[al$relation == "subclass_of"]
      if (!is.na(parent)) {
        sub <- c(cls_iri[[parent]], sub)
      }
      matches <- vapply(
        seq_len(nrow(al)),
        function(j) {
          switch(
            al$relation[j],
            exact_match = paste0("skos:exactMatch ", al$term[j]),
            close_match = paste0("skos:closeMatch ", al$term[j]),
            NA_character_
          )
        },
        character(1)
      )
      block(
        cls_iri[[code]],
        "owl:Class",
        paste0("rdfs:label ", q(label(code))),
        paste0("skos:definition ", q(local_classes$definition[i])),
        paste0("dcterms:source ", q(local_classes$source[i])),
        if (length(sub)) {
          paste0("rdfs:subClassOf ", paste(unique(sub), collapse = ", "))
        },
        if (any(!is.na(matches))) {
          paste(matches[!is.na(matches)], collapse = " ;\n    ")
        }
      )
    },
    character(1)
  )

  props <- model$properties
  prop_decl <- vapply(
    seq_len(nrow(props)),
    function(i) {
      p <- props[i, ]
      is_obj <- p$kind == "object"
      range <- if (is.na(p$range)) {
        NA_character_
      } else if (is_obj) {
        cls_iri[[p$range]]
      } else {
        xsd[[p$range]]
      }
      block(
        prop_iri[[p$code]],
        if (is_obj) "owl:ObjectProperty" else "owl:DatatypeProperty",
        paste0("rdfs:label ", q(label(p$code))),
        paste0("skos:definition ", q(p$definition)),
        if (!is.na(p$domain)) paste0("rdfs:domain ", cls_iri[[p$domain]]),
        if (!is.na(range)) paste0("rdfs:range ", range),
        if (!is.na(p$sub_property_of)) {
          paste0("rdfs:subPropertyOf ", p$sub_property_of)
        }
      )
    },
    character(1)
  )

  table_class <- c(
    block(
      ":Table",
      "owl:Class",
      paste0("rdfs:label ", q("published table")),
      "rdfs:subClassOf obo:IAO_0000030"
    ),
    block(
      ":Column",
      "owl:Class",
      paste0("rdfs:label ", q("published column")),
      "rdfs:subClassOf obo:IAO_0000030"
    ),
    block(
      ":describes",
      "owl:AnnotationProperty",
      paste0("rdfs:label ", q("describes class"))
    ),
    block(
      ":represents",
      "owl:AnnotationProperty",
      paste0("rdfs:label ", q("represents property"))
    ),
    block(
      ":referencesColumn",
      "owl:AnnotationProperty",
      paste0("rdfs:label ", q("references column"))
    ),
    block(
      ":foreignKey",
      "owl:AnnotationProperty",
      paste0("rdfs:label ", q("foreign key"))
    )
  )
  fk <- model$foreign_keys
  table_decl <- vapply(
    seq_len(nrow(model$tables)),
    function(i) {
      tb <- model$tables$name[i]
      block(
        paste0(":table_", tb),
        "owl:NamedIndividual, :Table",
        paste0("rdfs:label ", q(tb)),
        paste0(":describes ", cls_iri[[model$tables$class[i]]])
      )
    },
    character(1)
  )
  col_decl <- vapply(
    seq_len(nrow(model$columns)),
    function(i) {
      cl <- model$columns[i, ]
      k <- fk[fk$table == cl$table & fk$column == cl$name, ]
      k <- k[!duplicated(paste(k$references_table, k$references_column)), ]
      multi <- fk$constraint[duplicated(fk$constraint)]
      composite <- fk[
        fk$constraint %in%
          intersect(
            multi,
            fk$constraint[fk$table == cl$table & fk$column == cl$name]
          ),
      ]
      block(
        paste0(":column_", cl$table, "_", cl$name),
        "owl:NamedIndividual, :Column",
        paste0("rdfs:label ", q(paste0(cl$table, ".", cl$name))),
        paste0("obo:BFO_0000050 :table_", cl$table),
        if (!is.na(cl$property)) {
          paste0(":represents ", prop_iri[[cl$property]])
        },
        if (nrow(k)) {
          paste0(
            ":referencesColumn ",
            paste0(
              ":column_",
              k$references_table,
              "_",
              k$references_column,
              collapse = ", "
            )
          )
        },
        if (nrow(composite)) {
          keys <- unique(composite$constraint)
          paste0(
            ":foreignKey ",
            paste(
              q(vapply(
                keys,
                function(key) {
                  p <- composite[composite$constraint == key, ]
                  p <- p[order(p$position), ]
                  paste0(
                    p$table[1],
                    "(",
                    paste(p$column, collapse = ", "),
                    ") -> ",
                    p$references_table[1],
                    "(",
                    paste(p$references_column, collapse = ", "),
                    ")"
                  )
                },
                character(1)
              )),
              collapse = ", "
            )
          )
        }
      )
    },
    character(1)
  )

  schemes <- unique(model$concepts$scheme)
  scheme_decl <- vapply(
    schemes,
    \(s) {
      block(
        paste0(":scheme_", s),
        "owl:NamedIndividual, skos:ConceptScheme",
        paste0("rdfs:label ", q(label(s)))
      )
    },
    character(1)
  )
  concept_decl <- vapply(
    seq_len(nrow(model$concepts)),
    function(i) {
      cn <- model$concepts[i, ]
      block(
        paste0(":concept_", cn$code),
        "owl:NamedIndividual, skos:Concept",
        paste0("skos:prefLabel ", q(label(cn$code))),
        paste0("skos:notation ", paste(q(cn$notation[[1]]), collapse = ", ")),
        paste0("skos:definition ", q(cn$definition)),
        paste0("dcterms:source ", q(cn$source)),
        paste0("skos:inScheme :scheme_", cn$scheme)
      )
    },
    character(1)
  )

  out <- c(
    header,
    unname(ext_decl),
    unname(class_decl),
    unname(prop_decl),
    table_class,
    unname(table_decl),
    unname(col_decl),
    unname(scheme_decl),
    unname(concept_decl)
  )
  lines <- unlist(strsplit(paste(out, collapse = "\n"), "\n", fixed = TRUE))
  if (is.null(path)) {
    return(lines)
  }
  writeLines(lines, path)
  invisible(lines)
}
