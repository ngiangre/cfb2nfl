# The hand-edited semantic model (decision 0060, D5): read_semantic_model()
# parses inst/ontology/model.yml, build_semantic_graph() turns it into the
# semantic map's nodes and edges, contract_semantic_model() checks the three
# slice-1 tables.

toy_model_yml <- '
classes:
  - code: thing
    definition: "Anything that exists."
  - code: person
    definition: "A human being."
    parent: thing
properties:
  - code: person_key
    domain: person
    range: string
    definition: "The person."
tables:
  - name: dimension_person
    class: person
    columns:
      - name: person_key
        property: person_key
foreign_keys: []
'

read_toy <- function(yml = toy_model_yml) {
  f <- tempfile(fileext = ".yml")
  writeLines(yml, f)
  on.exit(unlink(f), add = TRUE)
  read_semantic_model(f)
}

test_that("read_semantic_model parses a hand-edited model", {
  model <- read_toy()
  expect_equal(model$classes$code, c("thing", "person"))
  expect_equal(model$classes$parent[2], "thing")
  expect_equal(model$properties$domain, "person")
  expect_equal(model$tables$name, "dimension_person")
})

test_that("read_semantic_model requires the designed fields", {
  expect_error(read_toy('classes:\n  - code: thing\n'), "definition")
  expect_error(
    read_toy(
      'classes:\n  - code: thing\n    definition: "x"\ntables:\n  - name: t\n'
    ),
    "column"
  )
  expect_error(
    read_toy(
      'tables:\n  - name: t\n    columns:\n      - name: c\nforeign_keys:\n  - table: t\n    column: c\n'
    ),
    "references"
  )
})

test_that("build_semantic_graph produces nodes and edges", {
  model <- read_toy()
  graph <- build_semantic_graph(model)
  expect_named(graph, c("nodes", "edges"))
  expect_setequal(
    graph$nodes$type,
    c("class", "table", "column", "property")
  )
  expect_true("person" %in% graph$nodes$id)
  expect_true("dimension_person" %in% graph$nodes$id)
  expect_true("dimension_person.person_key" %in% graph$nodes$id)
  is_a <- graph$edges[graph$edges$kind == "is-a", ]
  expect_equal(is_a$from, "person")
  expect_equal(is_a$to, "thing")
  fk <- graph$edges[graph$edges$kind == "foreign-key", ]
  expect_equal(nrow(fk), 0L)
  maps <- graph$edges[graph$edges$kind == "maps-to", ]
  expect_true(nrow(maps) > 0L)
  # Every node and edge carries its definition.
  expect_false(any(is.na(graph$nodes$definition)))
  expect_false(any(is.na(graph$edges$definition)))
})

test_that("a table named after its class shares that class's node", {
  model <- read_toy(paste0(
    'classes:\n  - code: thing\n    definition: "x"\n  - code: t\n    definition: "t class."\n',
    'properties:\n  - code: p\n    definition: "p."\n',
    'tables:\n  - name: t\n    class: t\n    columns:\n      - name: c\n        property: p\n',
    'foreign_keys: []'
  ))
  graph <- build_semantic_graph(model)
  expect_equal(sum(graph$nodes$id == "t"), 1L)
  # and no self-loop maps-to edge
  expect_false(any(
    graph$edges$kind == "maps-to" & graph$edges$from == graph$edges$to
  ))
})

test_that("build_semantic_graph renders declared foreign keys as edges", {
  yml <- paste(
    sub(
      "foreign_keys: []",
      paste0(
        "  - name: dimension_identifier\n",
        "    class: identifier\n",
        "    columns:\n",
        "      - name: person_key\n",
        "        property: person_key\n",
        "foreign_keys:\n",
        "  - table: dimension_identifier\n",
        "    column: person_key\n",
        "    references_table: dimension_person\n",
        "    references_column: person_key\n"
      ),
      toy_model_yml,
      fixed = TRUE
    )
  )
  model <- read_toy(yml)
  graph <- build_semantic_graph(model)
  fk <- graph$edges[graph$edges$kind == "foreign-key", ]
  expect_equal(fk$from, "dimension_identifier.person_key")
  expect_equal(fk$to, "dimension_person.person_key")
})

test_that("the shipped model maps every published table and column", {
  model <- read_semantic_model()
  files <- list.files(
    system.file("dict", package = "cfb2nfl"),
    pattern = "[.]yml$",
    full.names = TRUE
  )
  skip_if(length(files) == 0L, "no dictionaries")
  dicts <- lapply(files, yaml::read_yaml)
  names(dicts) <- vapply(dicts, \(x) x$dataset, character(1))
  expect_setequal(model$tables$name, names(dicts))
  for (table in names(dicts)) {
    expected <- vapply(dicts[[table]]$columns, \(x) x$name, character(1))
    mapped <- model$columns$name[model$columns$table == table]
    expect_setequal(mapped, expected)
  }
  # Every mapped column points at a declared property.
  expect_true(all(model$columns$property %in% model$properties$code))
})

test_that("contract_semantic_model passes the shipped model", {
  skip_if_not_installed("pointblank")
  model <- read_semantic_model()
  expect_true(pointblank::all_passed(contract_semantic_model(
    model,
    stop_on_fail = FALSE
  )))
})

test_that("contract_semantic_model catches a bad model", {
  skip_if_not_installed("pointblank")
  model <- read_semantic_model()
  ok <- function(m) {
    pointblank::all_passed(contract_semantic_model(m, stop_on_fail = FALSE))
  }
  # A table renamed away.
  missing <- model
  missing$tables <- missing$tables[missing$tables$name != "dimension_person", ]
  expect_false(ok(missing))
  # A foreign key that names a column nobody declares.
  bad_fk <- model
  bad_fk$foreign_keys$column[1] <- "no_such_column"
  expect_false(ok(bad_fk))
})

test_that("the shipped model carries the ontology alignment", {
  model <- read_semantic_model()
  expect_true(all(c("cfb", "obo", "cco", "skos") %in% names(model$prefixes)))
  expect_gt(nrow(model$external_terms), 0L)
  expect_gt(nrow(model$concepts), 0L)
  # Every cited external term is registered with its verified release.
  cited <- c(
    stats::na.omit(model$classes$iri),
    model$class_alignments$term,
    stats::na.omit(model$properties$sub_property_of)
  )
  expect_true(all(cited %in% model$external_terms$curie))
  # Every object property names an RO, BFO or IAO property.
  objects <- model$properties[model$properties$kind == "object", ]
  expect_true(nrow(objects) > 0L)
  expect_true(all(grepl("^obo:", objects$sub_property_of)))
  # Foreign-key properties are declared object properties.
  fk_props <- stats::na.omit(model$foreign_keys$property)
  expect_true(all(fk_props %in% objects$code))
  # Each concept is sourced and has at least one notation.
  expect_true(all(lengths(model$concepts$notation) >= 1L))
  expect_false(anyDuplicated(model$concepts$code) > 0L)
})

test_that("contract_semantic_model catches a broken alignment", {
  skip_if_not_installed("pointblank")
  model <- read_semantic_model()
  ok <- function(m) {
    pointblank::all_passed(contract_semantic_model(m, stop_on_fail = FALSE))
  }
  # A term cited but never verified.
  unverified <- model
  unverified$class_alignments$term[1] <- "obo:BFO_9999999"
  expect_false(ok(unverified))
  # A prefix nobody declared.
  no_prefix <- model
  no_prefix$class_alignments$term[1] <- "zzz:Thing"
  expect_false(ok(no_prefix))
  # A class cut off from BFO.
  orphan <- model
  orphan$classes$parent[orphan$classes$code == "person"] <- NA_character_
  expect_false(ok(orphan))
  # An object property with no RO/BFO/IAO parent.
  loose <- model
  loose$properties$sub_property_of[loose$properties$code == "denotes"] <-
    NA_character_
  expect_false(ok(loose))
})

test_that("the overview keeps classes and tables and lifts foreign keys", {
  model <- read_semantic_model()
  overview <- semantic_map_overview(model)
  expect_setequal(
    overview$nodes$id[overview$nodes$type == "class"],
    model$classes$code
  )
  # A table named after its class is that class's node.
  expect_setequal(
    c(overview$nodes$id[overview$nodes$type == "table"], "person_season"),
    union(model$tables$name, "person_season")
  )
  expect_false(anyNA(overview$edges$to))
  expect_true(all(
    c(overview$edges$from, overview$edges$to) %in% overview$nodes$id
  ))
  fk <- overview$edges[overview$edges$kind == "foreign-key", ]
  expect_true(
    any(fk$from == "dimension_identifier" & fk$to == "dimension_person")
  )
})
