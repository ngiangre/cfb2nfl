# The five statistic compatibility views (F26 slice 5, decision 0067) restore
# the legacy statistic tables from the new long tables, for one release. The
# snake-cased statistic names and the split compound values are declared
# losses; `nfl_snap_counts` keeps its legacy base table because its PFR game
# context exists nowhere else.

legacy_columns <- list(
  play_stats = quote(names(example_target("play_stats"))),
  game_player_stats = quote(names(example_target("game_player_stats"))),
  game_team_stats = quote(names(example_target("game_team_stats"))),
  player_stats = quote(names(example_player_stats())),
  nfl_player_stats = quote(names(example_nfl_player_stats()))
)

describe_cols <- function(con, name) {
  DBI::dbGetQuery(con, sprintf("DESCRIBE SELECT * FROM %s", name))[
    c("column_name", "column_type")
  ]
}

# Rows in `a` not in `b`, as a multiset (NULLs equal, duplicates counted).
# Each side may be a table name (bare identifier) or a full SELECT (wrapped
# in parentheses).
except_all <- function(con, a, b) {
  wrap <- function(x) {
    if (grepl("^SELECT", x, ignore.case = TRUE)) {
      paste0("(", x, ")")
    } else {
      x
    }
  }
  DBI::dbGetQuery(
    con,
    sprintf(
      "SELECT COUNT(*) AS n FROM (SELECT * FROM %s EXCEPT ALL SELECT * FROM %s)",
      wrap(a),
      wrap(b)
    )
  )$n
}

test_that("the ledger lists the statistic splits with their sources", {
  views <- compatibility_views()
  for (name in names(legacy_columns)) {
    expect_true(name %in% names(views), label = name)
  }
  expect_equal(views$play_stats$table, "statistic_player_play")
  expect_equal(views$game_player_stats$table, "statistic_player_game")
  expect_equal(views$game_team_stats$table, "statistic_team_game")
  expect_equal(views$player_stats$table, "statistic_player_season")
  expect_equal(views$nfl_player_stats$table, "statistic_player_season")
  ledger <- utils::read.csv(
    ontology_file("renames.csv"),
    colClasses = "character"
  )
  for (name in names(legacy_columns)) {
    rows <- ledger[
      ledger$old_table == name & nzchar(ledger$old_column),
    ]
    # Every old column is mapped exactly once, in the old order.
    expect_equal(rows$old_column, eval(legacy_columns[[name]]), label = name)
    # Every mapped new column exists in its dictionary.
    for (tb in unique(rows$new_table)) {
      dict <- yaml::read_yaml(file.path(app_sys("dict"), paste0(tb, ".yml")))
      cols <- vapply(dict$columns, \(x) x$name, character(1))
      expect_true(
        all(rows$new_column[rows$new_table == tb] %in% cols),
        label = tb
      )
    }
  }
})

test_that("the views round-trip the toy world", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  # The legacy tables enter under `legacy_` names: the view claims the old
  # name, so the comparison target cannot share it.
  suppressMessages(build_duckdb(
    list(
      statistic_player_play = example_target("statistic_player_play"),
      statistic_player_game = example_target("statistic_player_game"),
      statistic_team_game = example_target("statistic_team_game"),
      statistic_player_season = example_target("statistic_player_season"),
      fact_play = example_target("fact_play"),
      fact_game = example_target("fact_game"),
      fact_team_game = example_target("fact_team_game"),
      play_stat_types = example_target("play_stat_types"),
      dimension_identifier = example_target("dimension_identifier"),
      dimension_person = example_target("dimension_person"),
      fact_membership_season = example_target("fact_membership_season"),
      dimension_organization = example_target("dimension_organization"),
      legacy_play_stats = example_target("play_stats"),
      legacy_game_player_stats = example_target("game_player_stats"),
      legacy_game_team_stats = example_target("game_team_stats"),
      legacy_player_stats = example_player_stats(),
      legacy_nfl_player_stats = example_nfl_player_stats()
    ),
    db_path = db,
    views = compatibility_views()
  ))
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  # Exact round-trips: the play log and the NFL wide table. The season sheet
  # is compared with its category/statType spellings lower-cased and its stat
  # cast to double: the statistic table stores snake-cased names (decision
  # 0067) and doubles.
  for (name in c("play_stats", "nfl_player_stats")) {
    expect_equal(
      except_all(con, name, paste0("legacy_", name)),
      0,
      label = paste(name, "view -> legacy")
    )
    expect_equal(
      except_all(con, paste0("legacy_", name), name),
      0,
      label = paste("legacy ->", name, "view")
    )
  }
  normalized <- function(table) {
    sprintf(
      "SELECT season, playerId, player, position, team, conference,
              lower(category) AS category, lower(statType) AS statType,
              CAST(stat AS DOUBLE) AS stat
       FROM %s",
      table
    )
  }
  expect_equal(
    except_all(
      con,
      normalized("player_stats"),
      normalized("legacy_player_stats")
    ),
    0,
    label = "player_stats view -> legacy (names and values normalised)"
  )
  expect_equal(
    except_all(
      con,
      normalized("legacy_player_stats"),
      normalized("player_stats")
    ),
    0,
    label = "player_stats legacy -> view (names and values normalised)"
  )
  # The game tables lose their compound and placeholder rows by design: the
  # comparison excludes the compound stat types (their measures are split)
  # and, for the team table, the possession-time pair (now seconds).
  compound <- names(compound_player_statistics)
  # The compound measures the builder split appear as their own rows, so the
  # view side excludes them too. On the legacy side a compound statType is a
  # compound only when its value is "m/a" (a defensive TOT row is a plain
  # number, and the builder routed on the value).
  measures <- unique(unlist(compound_player_statistics))
  expect_equal(
    DBI::dbGetQuery(
      con,
      sprintf(
        "SELECT COUNT(*) AS n FROM legacy_game_player_stats
         WHERE NOT (statType IN ('%s') AND stat LIKE '%%/%%')
           AND stat <> '--'",
        paste(compound, collapse = "', '")
      )
    )$n,
    DBI::dbGetQuery(
      con,
      sprintf(
        "SELECT COUNT(*) AS n FROM game_player_stats
         WHERE statType NOT IN ('%s')",
        paste(measures, collapse = "', '")
      )
    )$n,
    label = "game_player_stats row counts (compound and placeholder rows lost)"
  )
})
