test_that("clean_coaches builds a tidy head-coach-season schema", {
  raw <- tibble::tibble(
    id = 7L,
    firstName = "Nick",
    lastName = "Saban",
    seasons_school = "Alabama",
    seasons_conference = "SEC",
    seasons_year = 2015L,
    seasons_games = 15L,
    seasons_wins = 14L,
    seasons_losses = 1L,
    seasons_srs = 20,
    seasons_spOverall = 30,
    seasons_spOffense = 25,
    seasons_spDefense = 5
  )
  out <- clean_coaches(raw)
  empty <- clean_coaches(raw[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(out))
  expect_equal(out$coach_name, "Nick Saban")
  expect_equal(out$school, "Alabama")
  expect_type(out$season, "integer")
  expect_true(all(c("srs", "sp_offense", "sp_defense") %in% names(out)))
})

test_that("clean_teams dedupes duplicate school names, keeping the real program", {
  # A duplicated school name: the real program (has classification + logo) plus
  # a phantom row (NA classification, no logo). Dedupe must keep the real one.
  raw <- tibble::tibble(
    id = c(3237L, 2653L),
    school = c("Troy", "Troy"),
    mascot = c(NA, "Trojans"),
    abbreviation = c(NA, "TROY"),
    conference = c(NA, "Sun Belt"),
    classification = c(NA, "fbs"),
    color = c(NA, "#8A2432"),
    alternateColor = c(NA, "#FFFFFF"),
    logo_light = c(NA, "https://cdn/logos/500/2653.png"),
    logo_dark = c(NA, "https://cdn/logos-dark/500/2653.png"),
    venue = c(NA, "Veterans Memorial Stadium"),
    city = c(NA, "Troy"),
    state = c(NA, "AL"),
    latitude = c(NA, 31.8),
    longitude = c(NA, -85.95)
  )
  out <- clean_teams(raw)
  empty <- clean_teams(raw[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(out))
  expect_equal(nrow(out), 1L)
  expect_equal(out$team, "Troy")
  expect_equal(out$classification, "fbs")
  expect_false(is.na(out$logo_light))
  # The home venue location rides along with the kept row.
  expect_equal(out$venue, "Veterans Memorial Stadium")
  expect_equal(c(out$city, out$state), c("Troy", "AL"))
  expect_equal(c(out$latitude, out$longitude), c(31.8, -85.95))
})

test_that("clean_roster keys on a string playerId", {
  # Post-ingest roster: season is stamped from the query year; the endpoint's
  # own `year` (eligibility class) has been renamed to class_year.
  raw <- tibble::tibble(
    id = 55L,
    season = 2018L,
    class_year = 3L,
    team = "USC",
    position = "QB",
    height = 74L,
    weight = 220L,
    homeState = "CA"
  )
  out <- clean_roster(raw)
  expect_identical(names(clean_roster(raw[0, ])), names(out))
  expect_equal(out$playerId, "55")
  expect_type(out$season, "integer")
  expect_equal(out$season, 2018L)
  expect_true("weight" %in% names(out))
})

test_that("clean_roster keeps the CFBD first and last names", {
  raw <- tibble::tibble(
    id = 55L,
    season = 2018L,
    firstName = "Kenyon",
    lastName = "Green",
    team = "Texas A&M"
  )
  out <- clean_roster(raw)
  expect_equal(out$first_name, "Kenyon")
  expect_equal(out$last_name, "Green")
})

test_that("clean_roster coerces out-of-range class_year values to NA", {
  # Older CFBD seasons return the queried YEAR in the eligibility-class field
  # instead of a class (1-5); anything outside 1-5 is unmeasurable.
  raw <- tibble::tibble(
    id = c(1L, 2L, 3L, 4L),
    season = c(2011L, 2011L, 2021L, 2021L),
    # A year, a true class 3, an implausible 0, and a true class 5
    class_year = c(2011L, 3L, 0L, 5L)
  )
  out <- clean_roster(raw)
  expect_true(is.na(out$class_year[out$playerId == "1"]))
  expect_equal(out$class_year[out$playerId == "2"], 3L)
  expect_true(is.na(out$class_year[out$playerId == "3"]))
  expect_equal(out$class_year[out$playerId == "4"], 5L)
})

test_that("clean_roster coerces out-of-range placeholder weights to NA", {
  raw <- tibble::tibble(
    id = c(1L, 2L, 3L),
    season = c(2019L, 2019L, 2019L),
    # 0 is the /roster placeholder; 23 is a data-entry error (decision 0009)
    weight = c(0L, 240L, 23L)
  )
  out <- clean_roster(raw)
  expect_true(is.na(out$weight[out$playerId == "1"]))
  expect_equal(out$weight[out$playerId == "2"], 240L)
  expect_true(is.na(out$weight[out$playerId == "3"]))
})

test_that("clean_roster coerces out-of-range jerseys to NA", {
  raw <- tibble::tibble(
    id = c(1L, 2L, 3L),
    season = c(2019L, 2019L, 2019L),
    jersey = c(7, 99, 137)
  )
  out <- clean_roster(raw)
  expect_equal(out$jersey[out$playerId == "1"], 7L)
  expect_equal(out$jersey[out$playerId == "2"], 99L)
  expect_true(is.na(out$jersey[out$playerId == "3"]))
})

test_that("with_cols keeps its columns on zero rows", {
  x <- tibble::tibble(id = 1:2, name = c("a", "b"))
  cols <- c("id", "wallclock")
  full <- with_cols(x, cols)
  empty <- with_cols(x[0, ], cols)
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
