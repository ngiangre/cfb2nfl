test_that("membership facts round-trip every source column in the toy world", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  fact <- build_fact_membership_season(
    e$roster,
    e$coaches,
    example_nfl_rosters(),
    org
  )
  expect_false("person_key" %in% names(fact))
  expect_equal(membership_roster(fact, org), e$roster)
  expect_equal(membership_coaches(fact, org), e$coaches)
  expect_equal(membership_nfl_roster(fact), example_nfl_rosters())
  expect_true(pointblank::all_passed(contract_fact_membership_season(
    fact,
    org,
    stop_on_fail = FALSE
  )))
})

test_that("unresolved organizations keep their recorded school names", {
  org <- example_target("dimension_organization")
  fact <- build_fact_membership_season(
    example_roster(),
    example_coaches(),
    example_nfl_rosters(),
    org
  )
  expect_true(any(
    is.na(fact$organization_key) & fact$team_name == "Oregon"
  ))
  expect_equal(membership_roster(fact, org), example_roster())
  expect_equal(membership_coaches(fact, org), example_coaches())
  expect_true(pointblank::all_passed(contract_fact_membership_season(
    fact,
    org,
    stop_on_fail = FALSE
  )))
  unresolved_transfer <- fact |>
    dplyr::filter(.data$team_name == "Oregon") |>
    dplyr::slice(1) |>
    dplyr::mutate(team_name = "Unrecorded School")
  expect_true(pointblank::all_passed(contract_fact_membership_season(
    dplyr::bind_rows(fact, unresolved_transfer),
    org,
    stop_on_fail = FALSE
  )))
})

test_that("the season fact builder rejects missing source inputs", {
  e <- example_membership_edge()
  org <- example_target("dimension_organization")
  expect_error(
    build_fact_membership_season(e$roster, NULL, e$nfl_rosters, org),
    "Null inputs.*coaches"
  )
})

test_that("DuckDB membership readers preserve the legacy table shapes", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  fact <- build_fact_membership_season(
    e$roster,
    e$coaches,
    example_nfl_rosters(),
    org
  )
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  DBI::dbWriteTable(con, "fact_membership_season", fact)
  DBI::dbWriteTable(con, "dimension_organization", org)

  expect_invisible(register_membership_readers(con))
  expect_no_error(register_membership_readers(con))
  expect_equal(
    tibble::as_tibble(DBI::dbReadTable(con, "membership_roster")),
    e$roster
  )
  expect_equal(
    tibble::as_tibble(DBI::dbReadTable(con, "membership_coaches")),
    e$coaches
  )
  expect_equal(
    tibble::as_tibble(DBI::dbReadTable(con, "membership_nfl_roster")),
    example_nfl_rosters()
  )
})

test_that("weekly membership round-trips all 17 source columns", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  weekly <- example_nfl_rosters_weekly()
  fact <- build_fact_membership_week(weekly, org)
  expect_false("person_key" %in% names(fact))
  expect_equal(membership_nfl_roster_weekly(fact), weekly)
  expect_true(pointblank::all_passed(contract_fact_membership_week(
    fact,
    org,
    stop_on_fail = FALSE
  )))
})

real_membership_inputs <- function() {
  root <- test_path("..", "..")
  paths <- file.path(
    root,
    "data",
    c("cfb2nfl.duckdb", "teams.parquet", "picks.parquet")
  )
  skip_if_not(all(file.exists(paths)), "published data is not available")
  con <- DBI::dbConnect(duckdb::duckdb(), paths[1], read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  # The published facts and dimensions are the round-trip's truth: the
  # legacy-shaped tables are read back out of the facts (the compatibility
  # views retired in slice 10, decision 0071).
  inputs <- list(
    fact = tibble::as_tibble(DBI::dbReadTable(con, "fact_membership_season")),
    week_fact = tibble::as_tibble(DBI::dbReadTable(
      con,
      "fact_membership_week"
    )),
    org = tibble::as_tibble(DBI::dbReadTable(con, "dimension_organization"))
  )
  inputs$roster <- membership_roster(inputs$fact, inputs$org)
  inputs$coaches <- membership_coaches(inputs$fact, inputs$org)
  inputs$nfl_rosters <- membership_nfl_roster(inputs$fact)
  inputs$nfl_rosters_weekly <- membership_nfl_roster_weekly(inputs$week_fact)
  inputs$teams <- arrow::read_parquet(paths[2])
  inputs$picks <- arrow::read_parquet(paths[3])
  inputs
}

test_that("membership facts round-trip the real published tables", {
  inputs <- real_membership_inputs()
  fact <- build_fact_membership_season(
    inputs$roster,
    inputs$coaches,
    inputs$nfl_rosters,
    inputs$org
  )
  expect_equal(fact, inputs$fact)
})

test_that("weekly membership round-trips the real published table", {
  inputs <- real_membership_inputs()
  expect_equal(
    build_fact_membership_week(inputs$nfl_rosters_weekly, inputs$org),
    inputs$week_fact
  )
})

test_that("season membership refresh scopes college players and rewrites other roles", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  previous_roster <- dplyr::bind_rows(
    e$roster,
    dplyr::mutate(e$roster[1, ], season = 2024L, jersey = 1L)
  )
  fresh_roster <- dplyr::mutate(
    previous_roster,
    jersey = dplyr::if_else(.data$season == 2025L, 99L, 88L)
  )
  fresh_coaches <- dplyr::mutate(e$coaches, wins = .data$wins + 1L)
  fresh_nfl <- dplyr::mutate(e$nfl_rosters, status = "INA")
  path <- file.path(withr::local_tempdir(), "membership.parquet")
  arrow::write_parquet(
    build_fact_membership_season(
      previous_roster,
      e$coaches,
      e$nfl_rosters,
      org
    ),
    path
  )

  out <- splice_fact_membership_season(
    build_fact_membership_season(fresh_roster, fresh_coaches, fresh_nfl, org),
    path,
    seasons = 2025L,
    full = FALSE
  )

  expect_equal(
    membership_roster(out, org) |>
      dplyr::filter(.data$season == 2024L) |>
      dplyr::pull("jersey"),
    1L
  )
  expect_true(all(
    membership_roster(out, org)$jersey[
      membership_roster(out, org)$season == 2025L
    ] ==
      99L
  ))
  expect_equal(membership_coaches(out, org), fresh_coaches)
  expect_equal(membership_nfl_roster(out)$status, rep("INA", 3L))
})

test_that("roster-only refresh preserves coach and NFL roles", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  path <- file.path(withr::local_tempdir(), "membership.parquet")
  arrow::write_parquet(
    build_fact_membership_season(e$roster, e$coaches, e$nfl_rosters, org),
    path
  )
  fresh_roster <- dplyr::mutate(e$roster, jersey = 99L)
  out <- splice_fact_membership_roster(
    build_college_player_membership(fresh_roster, org),
    path,
    seasons = 2025L
  )
  expect_equal(membership_roster(out, org), fresh_roster)
  expect_equal(membership_coaches(out, org), e$coaches)
  expect_equal(membership_nfl_roster(out), e$nfl_rosters)
})

test_that("roster-only refresh accepts new roster columns", {
  e <- example_membership_edge()
  org <- example_target("dimension_organization")
  path <- file.path(withr::local_tempdir(), "membership.parquet")
  arrow::write_parquet(
    build_fact_membership_season(e$roster, e$coaches, e$nfl_rosters, org),
    path
  )
  fresh <- build_college_player_membership(e$roster, org) |>
    dplyr::mutate(new_roster_field = 42L)
  out <- splice_fact_membership_roster(fresh, path, seasons = 2025L)

  expect_true(all(out$new_roster_field[out$role == "college_player"] == 42L))
  expect_true(all(is.na(out$new_roster_field[out$role != "college_player"])))
  expect_equal(membership_coaches(out, org), e$coaches)
  expect_equal(membership_nfl_roster(out), e$nfl_rosters)

  dropped <- dplyr::select(fresh, -"first_name")
  expect_error(
    splice_fact_membership_roster(dropped, path, seasons = 2025L),
    "dropped published college columns.*first_name"
  )
})

test_that("an empty roster pull aborts without changing the parquet", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  path <- file.path(withr::local_tempdir(), "membership.parquet")
  arrow::write_parquet(
    build_fact_membership_season(e$roster, e$coaches, e$nfl_rosters, org),
    path
  )
  before <- unname(tools::md5sum(path))
  withr::local_envvar(CFB2NFL_REFRESH = "true")
  expect_error(
    parquet_asset(path, function() {
      build_college_player_membership(e$roster[0, ], org) |>
        splice_fact_membership_roster(path, seasons = 2025L)
    }),
    "shrank"
  )
  expect_identical(unname(tools::md5sum(path)), before)
})

test_that("season membership full refresh needs no published parquet", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  fresh <- build_fact_membership_season(
    e$roster,
    e$coaches,
    e$nfl_rosters,
    org
  )
  expect_identical(
    splice_fact_membership_season(
      fresh,
      tempfile(fileext = ".parquet"),
      seasons = 2025L,
      full = TRUE
    ),
    fresh
  )
})

test_that("weekly membership refresh replaces only selected NFL seasons", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  weekly <- example_nfl_rosters_weekly()
  old_weekly <- dplyr::bind_rows(
    dplyr::mutate(weekly, season = 2025L),
    weekly
  )
  fresh_weekly <- dplyr::mutate(weekly, status = "INA")
  path <- file.path(withr::local_tempdir(), "membership-week.parquet")
  arrow::write_parquet(build_fact_membership_week(old_weekly, org), path)

  out <- splice_fact_membership_week(
    build_fact_membership_week(fresh_weekly, org),
    path,
    seasons = 2026L,
    full = FALSE
  )

  expect_equal(nrow(out), 8L)
  expect_equal(
    membership_nfl_roster_weekly(dplyr::filter(out, .data$season == 2025L)),
    dplyr::mutate(weekly, season = 2025L)
  )
  expect_true(all(out$status_code[out$season == 2026L] == "INA"))
})

test_that("weekly membership refresh honors no-op and full selectors", {
  e <- example_membership_edge()
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  org <- build_dimension_organization(e$teams, e$conference_tiers, place)
  fresh <- build_fact_membership_week(e$nfl_rosters_weekly, org)
  path <- tempfile(fileext = ".parquet")
  expect_null(splice_fact_membership_week(fresh, path, seasons = integer()))
  expect_identical(
    splice_fact_membership_week(fresh, path, seasons = 2020L, full = TRUE),
    fresh
  )
})
