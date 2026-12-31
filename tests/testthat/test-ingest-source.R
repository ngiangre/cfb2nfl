specs <- read_source_specs()

test_that("a plain cfbd source makes one call and unnests", {
  seen <- new.env()
  seen$calls <- list()
  local_mocked_bindings(
    cfbd_get = function(endpoint, query = list(), ...) {
      seen$calls <- c(seen$calls, list(list(endpoint, query)))
      tibble::tibble(
        id = 1L,
        hometownInfo = tibble::tibble(city = "A", state = "B")
      )
    }
  )
  out <- ingest_source(specs$picks)
  expect_length(seen$calls, 1L)
  expect_identical(seen$calls[[1]][[1]], "/draft/picks")
  expect_named(out, c("id", "hometownInfo_city", "hometownInfo_state"))
})

test_that("a season-keyed cfbd source makes one call per season", {
  seen <- new.env()
  seen$years <- integer()
  local_mocked_bindings(
    cfbd_get = function(endpoint, query = list(), ...) {
      seen$years <- c(seen$years, query$year)
      tibble::tibble(id = query$year, year = 2L)
    }
  )
  out <- ingest_source(specs$roster, 2023:2025)
  expect_identical(seen$years, 2023:2025)
  expect_identical(out$season, 2023:2025)
  expect_true("class_year" %in% names(out))
})

test_that("an ingest hook replaces the generic pull", {
  local_mocked_bindings(cfbd_get = function(...) {
    tibble::tibble(
      id = 1L,
      school = "X",
      mascot = "m",
      abbreviation = "x",
      conference = "c",
      classification = "fbs",
      color = "#000",
      alternateColor = "#fff",
      logos = list("a/logos/1.png"),
      location = tibble::tibble(name = "V", city = "C", state = "S")
    )
  })
  expect_true("logo_light" %in% names(ingest_source(specs$teams)))
})

test_that("nflverse sources clamp, split and filter seasons", {
  skip_if_not_installed("nflreadr")
  local_mocked_bindings(
    most_recent_season = \(...) 2024L,
    .package = "nflreadr"
  )
  seen <- new.env()
  local_mocked_bindings(
    load_snap_counts = function(seasons) {
      seen$snap <- seasons
      tibble::tibble(season = seasons)
    },
    load_participation = function(seasons) {
      seen$part <- c(seen$part, seasons)
      tibble::tibble(season = seasons[seasons < 2024])
    },
    load_combine = function() tibble::tibble(season = 2020:2026),
    .package = "nflreadr"
  )
  expect_identical(
    ingest_source(specs$nfl_snap_counts, 2023:2026)$season,
    2023:2024
  )
  expect_message(
    out <- ingest_source(specs$nfl_participation, 2023:2025),
    "not published"
  )
  expect_identical(seen$part, 2023:2024)
  expect_identical(out$season, 2023L)
  expect_identical(ingest_source(specs$combine, 2021:2022)$season, 2021:2022)
})
