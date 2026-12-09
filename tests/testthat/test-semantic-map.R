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

test_that("the shipped model declares the slice tables", {
  model <- read_semantic_model()
  expect_setequal(
    model$tables$name,
    c(
      "dimension_identifier",
      "dimension_person",
      "fact_draft_selection",
      "person_season",
      "player_season_changes",
      "outcomes",
      "coaches"
    )
  )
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
