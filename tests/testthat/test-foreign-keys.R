# contract_foreign_keys(): every foreign key declared in the semantic model
# holds in the actual DuckDB, and no *_key/_identifier column or example-query
# join escapes declaration.

toy_fk_yml <- '
classes:
  - code: person
    definition: "A human being."
  - code: identifier
    definition: "A symbol for one person."
properties:
  - code: person_key
    domain: identifier
    range: string
    definition: "The person."
  - code: identifier_value
    domain: identifier
    range: string
    definition: "The id as text."
tables:
  - name: dimension_person
    class: person
    columns:
      - name: person_key
        property: person_key
  - name: dimension_identifier
    class: identifier
    columns:
      - name: person_key
        property: person_key
      - name: identifier_value
        property: identifier_value
foreign_keys:
  - table: dimension_identifier
    column: person_key
    references_table: dimension_person
    references_column: person_key
'

toy_duckdb <- function(identifier_key = c("p1", "p1", "p2")) {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  db <- tempfile(fileext = ".duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), db)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  DBI::dbWriteTable(
    con,
    "dimension_person",
    data.frame(person_key = c("p1", "p2"))
  )
  DBI::dbWriteTable(
    con,
    "dimension_identifier",
    data.frame(
      person_key = identifier_key,
      identifier_value = c("a", "b", "c")
    )
  )
  db
}

read_toy_model <- function(yml = toy_fk_yml) {
  f <- tempfile(fileext = ".yml")
  writeLines(yml, f)
  on.exit(unlink(f), add = TRUE)
  read_semantic_model(f)
}

test_that("a declared foreign key with no orphans passes", {
  db <- toy_duckdb()
  on.exit(unlink(db), add = TRUE)
  expect_true(pointblank::all_passed(contract_foreign_keys(
    db,
    read_toy_model(),
    stop_on_fail = FALSE
  )))
})

test_that("an orphan key fails the contract", {
  db <- toy_duckdb(identifier_key = c("p1", "p2", "p3"))
  expect_false(pointblank::all_passed(contract_foreign_keys(
    db,
    read_toy_model(),
    stop_on_fail = FALSE
  )))
})

test_that("a *_key column outside the model fails the scan", {
  db <- toy_duckdb()
  on.exit(unlink(db), add = TRUE)
  con <- DBI::dbConnect(duckdb::duckdb(), db)
  DBI::dbExecute(
    con,
    "ALTER TABLE dimension_identifier ADD COLUMN team_key VARCHAR"
  )
  DBI::dbDisconnect(con, shutdown = TRUE)
  expect_false(pointblank::all_passed(contract_foreign_keys(
    db,
    read_toy_model(),
    stop_on_fail = FALSE
  )))
})

test_that("a join in an example query needs a declared foreign key", {
  db <- toy_duckdb()
  on.exit(unlink(db), add = TRUE)
  # No declared query touches the model's tables: pass.
  expect_true(pointblank::all_passed(contract_foreign_keys(
    db,
    read_toy_model(),
    queries = "SELECT s.playerId FROM player_stats s JOIN picks p ON s.playerId = p.playerId",
    stop_on_fail = FALSE
  )))
  # A join to a declared table without a declared foreign key: fail.
  expect_false(pointblank::all_passed(contract_foreign_keys(
    db,
    read_toy_model(),
    queries = paste(
      "SELECT i.identifier_value FROM dimension_identifier i",
      "JOIN dimension_person p ON i.identifier_value = p.person_key"
    ),
    stop_on_fail = FALSE
  )))
  # The declared foreign key itself: pass.
  expect_true(pointblank::all_passed(contract_foreign_keys(
    db,
    read_toy_model(),
    queries = paste(
      "SELECT i.identifier_value FROM dimension_identifier i",
      "JOIN dimension_person p ON i.person_key = p.person_key"
    ),
    stop_on_fail = FALSE
  )))
})

test_that("the shipped model holds on the real DuckDB", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  skip_without_checkout()
  db <- checkout_path("data", "cfb2nfl.duckdb")
  skip_if_not(file.exists(db), "real DuckDB not present")
  expect_true(pointblank::all_passed(contract_foreign_keys(
    db,
    read_semantic_model(),
    stop_on_fail = FALSE
  )))
})
