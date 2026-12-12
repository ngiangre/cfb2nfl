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

test_that("build_duckdb adds _schema_manifest and _meta, plus compatibility views", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")

  tables <- list(
    player_season_changes = data.frame(
      playerId = "1",
      season = 2015L,
      team = "IU",
      coach_identifier = 10L,
      previous_team = NA_character_,
      previous_tier = NA_integer_,
      previous_coach_identifier = NA_integer_,
      transferred = FALSE,
      transfer_direction = NA_character_,
      head_coach_changed = FALSE,
      followed_coach = FALSE
    )
  )
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  build_duckdb(tables, db, views = compatibility_views())

  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  # _schema_manifest is generated from the dictionaries; the renamed table has
  # one (undocumented names are covered by the schema_manifest unit test below).
  manifest <- DBI::dbGetQuery(con, "SELECT * FROM _schema_manifest")
  expect_setequal(manifest$table_name, "player_season_changes")
  expect_true(manifest$documented[
    manifest$table_name == "player_season_changes"
  ])
  # Exactly the compatibility views (decision 0062): the old table name reads
  # the renamed columns under their old names, for one release.
  views <- DBI::dbGetQuery(
    con,
    "SELECT view_name FROM duckdb_views() WHERE NOT internal"
  )$view_name
  expect_setequal(views, "ps_change")
  old <- DBI::dbGetQuery(
    con,
    "SELECT coach_id, prev_team, hc_changed FROM ps_change"
  )
  expect_equal(nrow(old), 1L)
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
    roster = list(
      table = "fact_membership_season",
      requires = c("fact_membership_season", "dimension_organization"),
      renames = character()
    )
  )
  expect_error(
    build_duckdb(
      list(fact_membership_season = data.frame(x = 1L)),
      db,
      views = views,
      allow_missing_view_inputs = FALSE
    ),
    "missing required input tables"
  )
})

test_that("compatibility views apply a ledger row filter", {
  ledger <- withr::local_tempfile(fileext = ".csv")
  writeLines(
    c(
      "old_table,old_column,new_table,new_column,slice,filter",
      "old,,new,,3b,\"value = 'keep'\""
    ),
    ledger
  )
  views <- compatibility_views(ledger)
  expect_equal(views$old$filter, "value = 'keep'")
  db <- withr::local_tempfile(fileext = ".duckdb")
  build_duckdb(
    list(new = data.frame(value = c("keep", "drop"))),
    db,
    views = views
  )
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  expect_equal(DBI::dbReadTable(con, "old")$value, "keep")
})

test_that("membership compatibility views restore every legacy table", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb(), example_duckdb(), read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  expected <- list(
    roster = example_roster(),
    coaches = example_coaches(),
    nfl_rosters = example_nfl_rosters(),
    nfl_rosters_weekly = example_nfl_rosters_weekly(),
    teams = example_teams(),
    conference_tiers = example_target("tiers")
  )
  for (name in names(expected)) {
    actual <- tibble::as_tibble(DBI::dbReadTable(con, name))
    wanted <- tibble::as_tibble(expected[[name]])
    expect_named(actual, names(wanted), label = name)
    # SQL row order is unspecified without ORDER BY; compare values by sorting.
    expect_equal(
      dplyr::arrange(actual, dplyr::across(dplyr::everything())),
      dplyr::arrange(wanted, dplyr::across(dplyr::everything())),
      label = name
    )
  }
  base_tables <- DBI::dbGetQuery(
    con,
    "SELECT table_name FROM duckdb_tables() WHERE NOT internal"
  )$table_name
  expect_false(any(names(expected) %in% base_tables))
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

test_that("the slice 8 NFL table renames ship compatibility views", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")

  tables <- list(
    national_football_league_play_by_play = data.frame(
      game_id = "2025_01_GB_CHI",
      play_id = 1L,
      season = 2025L
    ),
    national_football_league_participation = data.frame(
      nflverse_game_id = "2025_01_GB_CHI",
      play_id = 1L,
      season = 2025L
    ),
    # ps_change's compatibility view needs its base table to exist.
    player_season_changes = data.frame(playerId = "1", season = 2015L)
  )
  db <- tempfile(fileext = ".duckdb")
  on.exit(unlink(db), add = TRUE)
  build_duckdb(tables, db, views = compatibility_views())

  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  views <- DBI::dbGetQuery(
    con,
    "SELECT view_name FROM duckdb_views() WHERE NOT internal"
  )$view_name
  expect_setequal(
    views,
    c("ps_change", "nfl_pbp", "nfl_participation")
  )
  # The old names read the same rows and columns, unchanged (F23).
  old <- DBI::dbGetQuery(con, "SELECT game_id, play_id, season FROM nfl_pbp")
  expect_identical(names(old), c("game_id", "play_id", "season"))
  expect_equal(nrow(old), 1L)
  part <- DBI::dbGetQuery(
    con,
    "SELECT nflverse_game_id, play_id, season FROM nfl_participation"
  )
  expect_identical(names(part), c("nflverse_game_id", "play_id", "season"))
})
