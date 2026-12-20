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
    DBI::dbExecute(con, sprintf("CREATE VIEW %s AS %s", v$name, v$sql))
  }
  con
}

# The pipeline's builders (_targets.R wiring) on the same inputs.
builder_outputs <- function(tables) {
  org <- tables$dimension_organization
  roster_raw <- membership_roster(tables$fact_membership_season, org)
  reused <- reused_ids(roster_raw)
  ps_pop <- dplyr::filter(
    build_player_season(
      tables$statistic_player_season,
      tables$fact_membership_season
    ),
    !.data$playerId %in% reused
  )
  roster <- drop_pre_enrollment(roster_raw, tables$recruiting, ps_pop, reused)
  # The view reads tiers off the membership fact, which the fixtures hold only
  # for the cast's own conferences; give the builder the same (season, conference)
  # cells from the full tier lookup.
  seen <- tables$fact_organization_membership |>
    dplyr::inner_join(
      dplyr::select(
        org,
        conference_organization_key = "organization_key",
        conference = "organization_name"
      ),
      by = "conference_organization_key"
    ) |>
    dplyr::distinct(.data$season, .data$conference)
  seen_tiers <- dplyr::semi_join(
    load_fixture("tiers"),
    seen,
    by = c("season", "conference")
  )
  team_season <- build_team_season(
    roster,
    games_from_facts(tables$fact_game, tables$fact_team_game),
    seen_tiers,
    build_player_season(
      tables$statistic_player_season,
      tables$fact_membership_season
    ),
    membership_coaches(tables$fact_membership_season, org)
  )
  udfa <- unique(tables$outcomes$playerId[
    tables$outcomes$outcome_signed_undrafted_free_agent_next_draft %in% TRUE
  ])
  exits <- build_exit_cohort(roster, tables$picks, udfa, reused)
  list(
    career_summary = build_career_summary(roster),
    team_season = team_season,
    team_draft = build_team_draft(exits, team_season)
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

test_that("the views match the builders on the fixtures", {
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

test_that("the SQL position map agrees with position_group()", {
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  codes <- c(
    "QB",
    "RB",
    "FB",
    "WR",
    "TE",
    "T",
    "G",
    "C",
    "OL",
    "OT",
    "DL",
    "DE",
    "DT",
    "NT",
    "EDGE",
    "LB",
    "ILB",
    "OLB",
    "DB",
    "S",
    "CB",
    "PK",
    "P",
    "LS",
    "PR",
    "KR",
    "ATH",
    "?",
    NA
  )
  DBI::dbWriteTable(con, "p", data.frame(position = codes))
  got <- DBI::dbGetQuery(
    con,
    paste("SELECT", sql_position_group("position"), "AS g FROM p")
  )$g
  expect_equal(got, position_group(codes))
})

test_that("the SQL name normalizer agrees with normalize_name()", {
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  nm <- c(
    "T.J. Smith",
    "D'Andre  Jones Jr",
    "Al-Hakim Ray III",
    "O\u2019Neil V"
  )
  DBI::dbWriteTable(con, "n", data.frame(x = nm))
  got <- DBI::dbGetQuery(
    con,
    paste("SELECT", sql_normalize_name("x"), "AS g FROM n")
  )$g
  expect_equal(got, normalize_name(nm))
})
