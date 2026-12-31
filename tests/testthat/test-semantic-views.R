# The semantic-layer views must reproduce the R builders exactly (F26 slice 10).

skip_cfbd <- function() {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
}

fixture_tables <- function(fact = load_fixture("fact_membership_season")) {
  list(
    fact_membership_season = fact,
    dimension_organization = load_fixture("dimension_organization"),
    fact_game = load_fixture("fact_game"),
    fact_team_game = load_fixture("fact_team_game"),
    fact_organization_membership = build_fact_organization_membership(
      load_fixture("dimension_organization"),
      load_fixture("tiers"),
      membership_coaches(fact, load_fixture("dimension_organization")),
      load_fixture("statistic_player_season")
    ),
    statistic_player_season = load_fixture("statistic_player_season"),
    recruiting = load_fixture("recruiting"),
    picks = load_fixture("picks"),
    outcomes = load_fixture("outcomes")
  )
}

fixture_con <- function(tables, env = parent.frame()) {
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = env)
  for (nm in names(tables)) {
    write_duckdb_table(con, nm, tables[[nm]])
  }
  views <- semantic_views()
  for (v in views) {
    expect_true(all(v$requires %in% names(tables)))
    create_semantic_view(con, v)
  }
  con
}

# The pipeline path: the same builders on data frames, via compute_derived().
builder_outputs <- function(tables) {
  org <- tables$dimension_organization
  roster <- compute_derived(
    build_roster_enrolled,
    roster = membership_roster(tables$fact_membership_season, org),
    recruiting = tables$recruiting,
    college_stat_lines = college_stat_lines(tables$statistic_player_season)
  )
  team_season <- compute_derived(
    build_team_season,
    roster = roster,
    fact_membership_season = tables$fact_membership_season,
    dimension_organization = org,
    college_stat_lines = college_stat_lines(tables$statistic_player_season),
    fact_game = tables$fact_game,
    fact_team_game = tables$fact_team_game,
    fact_organization_membership = tables$fact_organization_membership
  )
  exits <- compute_derived(
    build_exit_cohort,
    roster = roster,
    picks = tables$picks,
    outcomes = tables$outcomes
  )
  list(
    career_summary = compute_derived(build_career_summary, roster = roster),
    team_season = team_season,
    team_draft = compute_derived(
      build_team_draft,
      exits = exits,
      team_season = team_season
    )
  )
}

same_rows <- function(actual, expected) {
  actual <- tibble::as_tibble(actual)
  expected <- tibble::as_tibble(expected)
  expect_identical(names(actual), names(expected))
  expect_equal(
    dplyr::arrange(actual, dplyr::across(dplyr::everything())),
    dplyr::arrange(expected, dplyr::across(dplyr::everything())),
    ignore_attr = TRUE
  )
}

expect_views_match <- function(tables) {
  con <- fixture_con(tables, env = parent.frame())
  want <- builder_outputs(tables)
  for (nm in names(want)) {
    got <- DBI::dbGetQuery(con, sprintf("SELECT * FROM %s", nm))
    expect_gt(nrow(want[[nm]]), 0L)
    same_rows(got, want[[nm]])
  }
}

test_that("the rendered views match the in-memory builders on the fixtures", {
  skip_cfbd()
  expect_views_match(fixture_tables())
})

test_that("the views match on edge cases: reused id, roster-only team", {
  skip_cfbd()
  fact <- load_fixture("fact_membership_season")
  player <- fact[fact$role == "college_player", ][1L, ]
  old <- player
  old$season <- player$season - 9L
  # A second school the games never mention: a roster-only team-season.
  ghost <- player
  ghost$team_name <- "Ghost State"
  ghost$organization_key <- NA_character_
  ghost$identifier_value <- "999999"
  fact <- dplyr::bind_rows(fact, old, ghost)
  expect_views_match(fixture_tables(fact))
})

test_that("views have the published column order and integer types", {
  skip_cfbd()
  con <- fixture_con(fixture_tables())
  types <- \(nm) {
    d <- DBI::dbGetQuery(con, sprintf("DESCRIBE %s", nm))
    stats::setNames(d$column_type, d$column_name)
  }
  expect_equal(
    types("career_summary"),
    c(
      playerId = "VARCHAR",
      seasons = "INTEGER",
      first_season = "INTEGER",
      last_season = "INTEGER",
      teams = "INTEGER",
      gap_seasons = "INTEGER",
      transfers = "INTEGER"
    )
  )
  ts <- types("team_season")
  expect_length(ts, 17L)
  expect_equal(
    unname(ts[c("season", "tier", "wins", "n_roster", "win_pct", "srs")]),
    c("INTEGER", "INTEGER", "INTEGER", "INTEGER", "DOUBLE", "DOUBLE")
  )
  td <- types("team_draft")
  expect_length(td, 11L)
  expect_true(all(td[c("season", "tier", "n_exits", "n_udfa")] == "INTEGER"))
})

test_that("the lazy position map agrees with position_group()", {
  codes <- c(names(position_group_codes), "?", "ATH", NA)
  got <- compute_derived(
    \(x) dplyr::mutate(x, group = !!position_group_case(position)),
    x = tibble::tibble(position = codes)
  )$group
  expect_equal(got, position_group(codes))
})

test_that("the lazy name normalizer agrees with normalize_name()", {
  nm <- c(
    "T.J. Smith",
    "D'Andre  Jones Jr",
    "Al-Hakim Ray III",
    "O\u2019Neil V"
  )
  got <- compute_derived(
    \(x) dplyr::mutate(x, key = !!normalize_name_expr(name)),
    x = tibble::tibble(name = nm)
  )$key
  expect_equal(got, normalize_name(nm))
})

test_that("open_duckdb closes its connection when the caller exits", {
  skip_if_not_installed("duckdb")
  held <- new.env()
  f <- function() {
    held$con <- open_duckdb()
    DBI::dbIsValid(held$con)
  }
  expect_true(f())
  expect_false(DBI::dbIsValid(held$con))
  db <- withr::local_tempfile(fileext = ".duckdb")
  g <- function() {
    con <- open_duckdb(db)
    DBI::dbWriteTable(con, "t", data.frame(x = 1:2))
  }
  g()
  h <- function() {
    con <- open_duckdb(db, read_only = TRUE)
    DBI::dbGetQuery(con, "SELECT COUNT(*) AS n FROM t")$n
  }
  expect_equal(h(), 2)
})
