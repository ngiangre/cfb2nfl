test_that("build_duckdb bundles named tables into a queryable database", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")

  tables <- list(
    picks = data.frame(playerId = c("1", "2"), drafted = c(TRUE, TRUE)),
    roster = data.frame(playerId = c("1", "3"), season = c(2015L, 2016L))
  )
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)

  expect_equal(build_duckdb(tables, db), db)
  expect_true(file.exists(db))

  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  # The bundle also carries generated metadata tables (decision 0027).
  expect_setequal(
    DBI::dbListTables(con),
    c("picks", "roster", "_schema_manifest", "_meta")
  )
  expect_equal(DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM picks")$n, 2L)
  # The database is queryable across tables on the shared player key.
  joined <- DBI::dbGetQuery(
    con,
    "SELECT r.season FROM roster r JOIN picks p ON r.playerId = p.playerId"
  )
  expect_equal(joined$season, 2015L)
})

test_that("build_duckdb rejects an unnamed table list", {
  skip_if_not_installed("duckdb")
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  expect_error(build_duckdb(list(data.frame(x = 1)), db), "named")
})

test_that("build_duckdb rebuilds from scratch, dropping stale tables", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")

  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  build_duckdb(list(old = data.frame(x = 1L)), db)
  build_duckdb(list(new = data.frame(y = 2L)), db)

  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  expect_setequal(
    DBI::dbListTables(con),
    c("new", "_schema_manifest", "_meta")
  )
})

test_that("build_player_season_stats pivots long stats to wide player-season grain", {
  ps <- tibble::tibble(
    league = "college_football_data",
    identifier_value = c("1", "1", "1", "2"),
    season = c(2015L, 2015L, 2015L, 2015L),
    recorded_team_name = "Alpha",
    recorded_conference = "SEC",
    statistic_category = c("passing", "passing", "rushing", "rushing"),
    statistic = c("completions", "td", "yds", "td"),
    statistic_value = c(300, 3, 500.5, 8)
  )
  wide <- build_player_season_stats(ps)
  expect_equal(nrow(wide), 2L)
  expect_setequal(
    names(wide),
    c(
      "playerId",
      "season",
      "team",
      "conference",
      "passing_completions",
      "passing_td",
      "rushing_yds",
      "rushing_td"
    )
  )
  expect_equal(wide$passing_completions[wide$playerId == "1"], 300)
  # Duplicate (category, statistic) pairs are summed.
  ps_dup <- ps |>
    dplyr::add_row(ps[3, ] |> dplyr::mutate(statistic_value = 100))
  expect_equal(
    build_player_season_stats(ps_dup)$rushing_yds[1],
    600.5
  )
  # Pairs a player-season never logged are NA.
  expect_true(is.na(wide$passing_completions[wide$playerId == "2"]))
  # NFL rows of the pooled table are not college stat lines.
  nfl <- dplyr::mutate(ps[1, ], league = "national_football_league")
  expect_equal(nrow(build_player_season_stats(dplyr::bind_rows(ps, nfl))), 2L)
})

test_that("build_duckdb adds _schema_manifest and _meta, plus semantic views", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")

  tables <- list(
    player_season_changes = data.frame(
      playerId = "1",
      season = 2015L,
      team = "IU"
    )
  )
  views <- list(
    season_teams = list(
      name = "season_teams",
      sql = "SELECT season, team FROM player_season_changes",
      requires = "player_season_changes"
    )
  )
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  build_duckdb(tables, db, views = views)

  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  # _schema_manifest is generated from the dictionaries; views are not
  # manifest rows (undocumented names are covered by the schema_manifest
  # unit test below).
  manifest <- DBI::dbGetQuery(con, "SELECT * FROM _schema_manifest")
  expect_setequal(manifest$table_name, "player_season_changes")
  expect_true(manifest$documented[
    manifest$table_name == "player_season_changes"
  ])
  # Exactly the views passed in.
  listed <- DBI::dbGetQuery(
    con,
    "SELECT view_name FROM duckdb_views() WHERE NOT internal"
  )$view_name
  expect_setequal(listed, "season_teams")
  expect_equal(nrow(DBI::dbGetQuery(con, "SELECT * FROM season_teams")), 1L)
  # _meta records the completeness boundary.
  meta <- DBI::dbGetQuery(con, "SELECT * FROM _meta")
  expect_equal(nrow(meta), 1L)
  expect_type(meta$last_complete_cfb_season, "integer")
  expect_type(meta$last_complete_nfl_draft, "integer")
  expect_s3_class(meta$refreshed_at, "POSIXct")
})

test_that("published DuckDB builds reject missing view inputs", {
  db <- withr::local_tempfile(fileext = ".duckdb")
  views <- list(
    roster_view = list(
      name = "roster_view",
      sql = "SELECT * FROM fact_membership_season",
      requires = c("fact_membership_season", "dimension_organization")
    )
  )
  tables <- list(fact_membership_season = data.frame(x = 1L))
  expect_error(
    build_duckdb(tables, db, views = views, allow_missing_view_inputs = FALSE),
    "missing required input tables"
  )
  # Toy bundles skip the view instead.
  build_duckdb(tables, db, views = views)
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  expect_false("roster_view" %in% DBI::dbListTables(con))
})

test_that("the fixture bundle carries the three semantic views", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  listed <- DBI::dbGetQuery(
    con,
    "SELECT view_name FROM duckdb_views() WHERE NOT internal"
  )$view_name
  expect_setequal(listed, c("career_summary", "team_season", "team_draft"))
})

test_that("schema_manifest reads grain/key from the dictionaries", {
  skip_if_not_installed("yaml")
  dict_dir <- system.file("dict", package = "cfb2nfl")
  m <- schema_manifest(c("picks", "no_such_table"), dict_dir = dict_dir)
  expect_true(m$documented[1])
  expect_false(m$documented[2])
  expect_match(m$grain_key[1], "key:")
  expect_equal(m$dict_file[1], file.path("inst", "dict", "picks.yml"))
  expect_true(is.na(m$grain_key[2]))
})

test_that("season-completeness helpers use the date cutoffs", {
  # March 1 is the CFB boundary; May 1 the NFL draft boundary.
  expect_equal(last_complete_cfb_season(as.Date("2026-10-17")), 2025L)
  expect_equal(last_complete_cfb_season(as.Date("2026-02-15")), 2024L)
  expect_equal(last_complete_cfb_season(as.Date("2027-03-01")), 2026L)
  # Callers compare it to a draft year: the April 2026 draft is complete
  # after May 1, 2026, not a year later.
  expect_equal(last_complete_nfl_draft(as.Date("2026-10-17")), 2026L)
  expect_equal(last_complete_nfl_draft(as.Date("2026-05-01")), 2026L)
  expect_equal(last_complete_nfl_draft(as.Date("2026-04-15")), 2025L)
})

test_that("slim_audit_log drops the nested NA profile and keeps the scalars", {
  log <- data.frame(
    step = "clean_picks",
    na_by_col = I(list(data.frame(col = "x", n_na = 1L))),
    n_rows_out = 3L
  )
  slim <- slim_audit_log(log)
  expect_false("na_by_col" %in% names(slim))
  expect_equal(nrow(slim), 1L)
  expect_identical(names(slim_audit_log(log[0, ])), names(slim))
})

test_that("build_duckdb fails a bundle over the release-asset limit", {
  skip_if_not_installed("duckdb")
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  expect_error(
    build_duckdb(list(t = data.frame(x = 1:10)), db, max_bytes = 1),
    "release-asset limit"
  )
})

test_that("build_duckdb copies a lazy parquet table without changing it", {
  skip_if_not_installed("arrow")
  skip_if_not_installed("duckdb")
  plays <- tibble::tibble(
    id = c("2", "1"),
    season = c(2025L, 2024L),
    ppa = c(0.5, NA),
    start = as.POSIXct("2025-09-01 12:00:00", tz = "UTC") + 0:1
  )
  db_eager <- withr::local_tempfile(fileext = ".duckdb")
  db_lazy <- withr::local_tempfile(fileext = ".duckdb")
  build_duckdb(list(plays = plays), db_eager)
  build_duckdb(list(plays = as_lazy(plays)), db_lazy)
  read <- function(db) {
    con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
    on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
    list(
      schema = DBI::dbGetQuery(con, "DESCRIBE plays")[1:2],
      rows = DBI::dbGetQuery(con, "SELECT * FROM plays")
    )
  }
  expect_identical(read(db_lazy), read(db_eager))
})
