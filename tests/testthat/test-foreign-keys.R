# contract_foreign_keys(): every foreign key declared in the semantic model
# holds in the actual DuckDB, and no *_key/_identifier column or example-query
# join escapes declaration.

# A read-only connection to a toy bundle, closed when the test ends.
open_test_db <- function(db, env = parent.frame()) {
  withr::local_db_connection(
    DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE),
    .local_envir = env
  )
}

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
    open_test_db(db),
    read_toy_model(),
    stop_on_fail = FALSE
  )))
})

test_that("an orphan key fails the contract", {
  db <- toy_duckdb(identifier_key = c("p1", "p2", "p3"))
  expect_false(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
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
    open_test_db(db),
    read_toy_model(),
    stop_on_fail = FALSE
  )))
})

test_that("a join in an example query needs a declared foreign key", {
  db <- toy_duckdb()
  on.exit(unlink(db), add = TRUE)
  # No declared query touches the model's tables: pass.
  expect_true(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
    read_toy_model(),
    queries = "SELECT s.playerId FROM player_stats s JOIN picks p ON s.playerId = p.playerId",
    stop_on_fail = FALSE
  )))
  # A join to a declared table without a declared foreign key: fail.
  expect_false(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
    read_toy_model(),
    queries = paste(
      "SELECT i.identifier_value FROM dimension_identifier i",
      "JOIN dimension_person p ON i.identifier_value = p.person_key"
    ),
    stop_on_fail = FALSE
  )))
  # The declared foreign key itself: pass.
  expect_true(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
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
  # A bundle built before slice 4 has no game facts to hold the keys on.
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  has_facts <- "fact_game" %in% DBI::dbListTables(con)
  DBI::dbDisconnect(con, shutdown = TRUE)
  skip_if_not(has_facts, "real DuckDB predates the game facts (slice 4)")
  expect_true(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
    read_semantic_model(),
    stop_on_fail = FALSE
  )))
})

composite_yml <- function(columns, references_columns) {
  paste0(
    sub("foreign_keys:.*", "", toy_fk_yml),
    "foreign_keys:\n",
    "  - table: child\n",
    "    columns: [",
    paste(columns, collapse = ", "),
    "]\n",
    "    references:\n",
    "      table: parent\n",
    "      columns: [",
    paste(references_columns, collapse = ", "),
    "]\n"
  )
}

composite_model <- function(columns, references_columns) {
  yml <- composite_yml(columns, references_columns)
  # Declare the two toy tables the composite key joins.
  yml <- sub(
    "tables:\n",
    paste0(
      "tables:\n",
      "  - name: parent\n    class: person\n    columns:\n",
      "      - name: a\n        property: person_key\n",
      "      - name: b\n        property: person_key\n",
      "  - name: child\n    class: person\n    columns:\n",
      "      - name: p\n        property: person_key\n",
      "      - name: q\n        property: person_key\n"
    ),
    yml,
    fixed = TRUE
  )
  read_toy_model(yml)
}

composite_duckdb <- function(child) {
  db <- tempfile(fileext = ".duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), db)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  DBI::dbWriteTable(
    con,
    "parent",
    data.frame(a = c(1L, 1L, 2L), b = c(1L, 2L, 3L))
  )
  DBI::dbWriteTable(con, "child", child)
  db
}

test_that("a composite key reads as ordered column pairs", {
  model <- composite_model(c("p", "q"), c("a", "b"))
  fk <- model$foreign_keys[model$foreign_keys$table == "child", ]
  expect_equal(fk$column, c("p", "q"))
  expect_equal(fk$references_column, c("a", "b"))
  expect_equal(fk$position, 1:2)
  expect_length(unique(fk$constraint), 1L)
  expect_error(composite_model(c("p", "q"), "a"), "pairs 2 column")
})

test_that("a composite key matches its columns together, not one by one", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  ok <- function(db, model) {
    pointblank::all_passed(contract_foreign_keys(
      open_test_db(db),
      model,
      stop_on_fail = FALSE
    ))
  }
  model <- composite_model(c("p", "q"), c("a", "b"))
  # (1, 2) and (2, 3) exist as pairs.
  good <- composite_duckdb(data.frame(p = c(1L, 2L), q = c(2L, 3L)))
  expect_true(ok(good, model))
  # (2, 2) has both values in the parent, but never together.
  bad <- composite_duckdb(data.frame(p = c(1L, 2L), q = c(2L, 2L)))
  expect_false(ok(bad, model))
  # A NULL in any column of the key skips the row.
  with_null <- composite_duckdb(data.frame(p = c(1L, 2L), q = c(2L, NA)))
  expect_true(ok(with_null, model))
})

test_that("columns pair by position, not by name order", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  # Same pairs written in reversed order on both sides.
  model <- composite_model(c("q", "p"), c("b", "a"))
  db <- composite_duckdb(data.frame(p = c(1L, 2L), q = c(2L, 3L)))
  expect_true(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
    model,
    stop_on_fail = FALSE
  )))
  # Reversing only one side pairs p with b and q with a: (p=1, q=2) would
  # need a parent row (a=2, b=1), which does not exist.
  crossed <- composite_model(c("p", "q"), c("b", "a"))
  expect_false(pointblank::all_passed(contract_foreign_keys(
    open_test_db(db),
    crossed,
    stop_on_fail = FALSE
  )))
})

test_that("the shipped model declares the game-fact keys", {
  fk <- read_semantic_model()$foreign_keys
  keys <- split(fk, fk$constraint)
  pairs <- function(table, from) {
    k <- fk[fk$table == table & fk$constraint == from, ]
    paste(k$column, k$references_column, sep = ">")
  }
  expect_equal(
    pairs("fact_game", "fact_game(league,season,season_type,week)"),
    paste(
      c("league", "season", "season_type", "week"),
      c("league", "season", "season_type", "week"),
      sep = ">"
    )
  )
  expect_equal(
    pairs("fact_play", "fact_play(game_identifier,offense_side)"),
    c("game_identifier>game_identifier", "offense_side>side")
  )
  expect_equal(
    pairs("fact_play", "fact_play(game_identifier,defense_side)"),
    c("game_identifier>game_identifier", "defense_side>side")
  )
  one <- \(table, column) fk[fk$table == table & fk$column == column, ]
  expect_equal(
    one("fact_team_game", "game_identifier")$references_table,
    "fact_game"
  )
  expect_equal(
    one("fact_team_game", "organization_key")$references_table,
    "dimension_organization"
  )
  expect_equal(
    one("fact_play", "game_identifier")$references_table[1],
    "fact_game"
  )
  # Source literals stay datatype properties, never identifier keys.
  declared <- paste(fk$table, fk$column)
  expect_false(any(
    c(
      "fact_play drive_source_value",
      "fact_game venue_number",
      "fact_play play_type_number"
    ) %in%
      declared
  ))
  expect_length(keys, length(unique(fk$constraint)))
})

test_that("the shipped game-fact keys hold on the fixture bundle", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  model <- read_semantic_model()
  facts <- c("fact_game", "fact_team_game", "fact_play")
  model$foreign_keys <- model$foreign_keys[
    model$foreign_keys$table %in% facts,
  ]
  report <- contract_foreign_keys(
    open_test_db(fixture_duckdb()),
    model,
    stop_on_fail = FALSE
  )
  # The scan rules for tables outside this subset are not under test.
  checked <- report$tbl
  fk_checks <- checked[startsWith(checked$check, "foreign_key:"), ]
  expect_equal(nrow(fk_checks), length(unique(model$foreign_keys$constraint)))
  expect_true(all(fk_checks$ok))
  expect_true(any(grepl(
    "(game_identifier, offense_side)",
    fk_checks$check,
    fixed = TRUE
  )))
})
