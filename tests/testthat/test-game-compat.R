# The `games` and `plays` compatibility views (F26 slice 4, decision 0066)
# restore the pre-split tables from the game facts, exactly, for one release.

legacy_columns <- function(name) {
  list(
    games = names(example_games()),
    plays = names(example_target("plays"))
  )[[name]]
}

# The columns of a table or view in DuckDB, with their types, in order.
describe_cols <- function(con, name) {
  DBI::dbGetQuery(con, sprintf("DESCRIBE SELECT * FROM %s", name))[
    c("column_name", "column_type")
  ]
}

# Rows in `a` not in `b`, as a multiset (NULLs equal, duplicates counted).
except_all <- function(con, a, b) {
  DBI::dbGetQuery(
    con,
    sprintf(
      "SELECT COUNT(*) AS n FROM (SELECT * FROM %s EXCEPT ALL SELECT * FROM %s)",
      a,
      b
    )
  )$n
}

test_that("the ledger lists the game and play splits with their sources", {
  views <- compatibility_views()
  expect_true(all(c("games", "plays") %in% names(views)))
  expect_equal(views$games$table, "fact_game")
  expect_equal(views$plays$table, "fact_play")
  expect_equal(views$games$requires, c("fact_game", "fact_team_game"))
  expect_equal(
    views$plays$requires,
    c("fact_play", "fact_game", "fact_team_game")
  )
  ledger <- utils::read.csv(
    ontology_file("renames.csv"),
    colClasses = "character"
  )
  games <- ledger[ledger$old_table == "games" & nzchar(ledger$old_column), ]
  plays <- ledger[ledger$old_table == "plays" & nzchar(ledger$old_column), ]
  # Every old column is mapped exactly once, in the old order.
  expect_equal(games$old_column, legacy_columns("games"))
  expect_equal(plays$old_column, legacy_columns("plays"))
  # Team columns name the side-filtered team-game source.
  home <- games[startsWith(games$old_column, "home"), ]
  expect_true(all(home$new_table == "fact_team_game"))
  expect_true(all(home$filter == "side = 'home'"))
  # Dropped play context names the game / team-game source the view reads.
  expect_equal(plays$new_table[plays$old_column == "week"], "fact_game")
  expect_equal(
    plays$new_table[plays$old_column == "offenseConference"],
    "fact_team_game"
  )
  expect_equal(
    plays$filter[plays$old_column == "defenseConference"],
    "side = fact_play.defense_side"
  )
  # Every mapped new column exists in its dictionary.
  for (tb in unique(c(games$new_table, plays$new_table))) {
    dict <- yaml::read_yaml(file.path(app_sys("dict"), paste0(tb, ".yml")))
    cols <- vapply(dict$columns, \(x) x$name, character(1))
    mapped <- c(
      games$new_column[games$new_table == tb],
      plays$new_column[plays$new_table == tb]
    )
    expect_true(all(mapped %in% cols), label = tb)
  }
})

test_that("the toy bundle holds the game facts as base tables and games/plays as views", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), example_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  base <- DBI::dbGetQuery(
    con,
    "SELECT table_name FROM duckdb_tables() WHERE NOT internal"
  )$table_name
  expect_true(all(c("fact_game", "fact_team_game", "fact_play") %in% base))
  expect_false(any(c("games", "plays") %in% base))
  views <- DBI::dbGetQuery(
    con,
    "SELECT view_name FROM duckdb_views() WHERE NOT internal"
  )$view_name
  expect_true(all(c("games", "plays") %in% views))
  # parquet == DuckDB == dictionary: each fact holds its dictionary's columns.
  for (tb in c("fact_game", "fact_team_game", "fact_play")) {
    dict <- yaml::read_yaml(file.path(app_sys("dict"), paste0(tb, ".yml")))
    expect_equal(
      DBI::dbGetQuery(con, sprintf("SELECT * FROM %s LIMIT 0", tb)) |> names(),
      vapply(dict$columns, \(x) x$name, character(1)),
      label = tb
    )
  }
})

test_that("the views round-trip the toy world, names, order and types", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), example_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  expected <- list(
    games = example_games(),
    plays = example_target("plays")
  )
  for (name in names(expected)) {
    actual <- tibble::as_tibble(DBI::dbReadTable(con, name))
    wanted <- tibble::as_tibble(expected[[name]])
    expect_named(actual, names(wanted), label = name)
    # No ORDER BY is promised: compare as multisets.
    expect_equal(
      dplyr::arrange(actual, dplyr::across(dplyr::everything())),
      dplyr::arrange(wanted, dplyr::across(dplyr::everything())),
      label = name
    )
  }
})

test_that("the views match the legacy tables with EXCEPT ALL both ways", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  games <- example_games()
  plays <- example_target("plays")
  suppressMessages(build_duckdb(
    list(
      fact_game = example_target("fact_game"),
      fact_team_game = example_target("fact_team_game"),
      fact_play = example_target("fact_play"),
      legacy_games = games,
      legacy_plays = plays
    ),
    db_path = db,
    views = compatibility_views()
  ))
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  for (name in c("games", "plays")) {
    legacy <- paste0("legacy_", name)
    expect_equal(except_all(con, name, legacy), 0, label = name)
    expect_equal(except_all(con, legacy, name), 0, label = name)
    expect_equal(describe_cols(con, name), describe_cols(con, legacy))
  }
})

test_that("the views match the real published parquet with EXCEPT ALL", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  skip_without_checkout()
  root <- pkgload::pkg_path()
  games_path <- file.path(root, "data", "games.parquet")
  plays_path <- file.path(root, "data", "plays.parquet")
  skip_if_not(
    file.exists(games_path) && file.exists(plays_path),
    "published games/plays parquet not present"
  )
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  games <- arrow::open_dataset(games_path)
  plays <- arrow::open_dataset(plays_path)
  fact_game <- build_fact_game(games)
  fact_team_game <- build_fact_team_game(games)
  fact_play <- build_fact_play(plays, fact_game, fact_team_game)
  suppressMessages(build_duckdb(
    list(
      fact_game = fact_game,
      fact_team_game = fact_team_game,
      fact_play = fact_play,
      legacy_games = games,
      legacy_plays = plays
    ),
    db_path = db,
    views = compatibility_views()
  ))
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  for (name in c("games", "plays")) {
    legacy <- paste0("legacy_", name)
    n <- DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) n FROM %s", legacy))$n
    expect_gt(n, 0)
    expect_equal(
      DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) n FROM %s", name))$n,
      n
    )
    expect_equal(except_all(con, name, legacy), 0, label = name)
    expect_equal(except_all(con, legacy, name), 0, label = name)
    expect_equal(describe_cols(con, name), describe_cols(con, legacy))
  }
})

test_that("old-style example queries over games and plays run on the views", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), example_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  by_conference <- DBI::dbGetQuery(
    con,
    "SELECT g.season, g.homeConference, COUNT(*) AS plays
     FROM plays p JOIN games g ON p.gameId = g.id
     GROUP BY g.season, g.homeConference ORDER BY g.season, g.homeConference"
  )
  expect_gt(nrow(by_conference), 0L)
  expect_equal(sum(by_conference$plays), nrow(example_target("plays")))
  stats <- DBI::dbGetQuery(
    con,
    "SELECT COUNT(*) AS n FROM play_stats s JOIN plays p ON s.playId = p.id"
  )
  expect_gt(stats$n, 0)
})

test_that("a bundle missing a view's fact inputs fails when strict", {
  skip_if_not_installed("duckdb")
  expect_error(
    build_duckdb(
      list(fact_game = example_target("fact_game")),
      db_path = tempfile(fileext = ".duckdb"),
      views = compatibility_views()[c("games")],
      allow_missing_view_inputs = FALSE
    ),
    "missing required input"
  )
})
