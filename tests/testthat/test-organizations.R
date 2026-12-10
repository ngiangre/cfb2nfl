edge_place <- function(..., e = example_membership_edge()) {
  build_dimension_place(
    teams = e$teams,
    roster = e$roster,
    picks = e$picks,
    nfl_clubs = tibble::tibble(
      nfl_team = c("LV", "OAK"),
      city = c("Las Vegas", "Oakland"),
      state = c("NV", "CA")
    ),
    ...
  )
}

place_row <- function(d, type, city, state) {
  d[
    d$place_type == type & d$city == city & d$state == state & !is.na(d$city),
  ]
}

test_that("place_key is unique and non-null, one row per D7 key", {
  d <- edge_place()
  expect_false(anyNA(d$place_key))
  expect_equal(anyDuplicated(d$place_key), 0L)
  key <- paste(d$place_type, d$country, d$state, d$city, d$place_name)
  expect_equal(anyDuplicated(key), 0L)
})

test_that("the same hometown from roster and picks is one row", {
  d <- edge_place()
  expect_equal(nrow(place_row(d, "hometown", "Eugene", "OR")), 1L)
  expect_equal(nrow(place_row(d, "hometown", "Springfield", "MO")), 1L)
})

test_that("a city name in two states is two rows", {
  d <- edge_place()
  sp <- d[d$place_type == "hometown" & d$city == "Springfield", ]
  expect_setequal(sp$state, c("IL", "MO"))
})

test_that("a stadium and its town are two rows linked by located_in_place_key", {
  d <- edge_place()
  sun_bowl <- d[d$place_type == "stadium" & d$place_name == "Sun Bowl", ]
  expect_equal(nrow(sun_bowl), 1L)
  town <- d[d$place_key == sun_bowl$located_in_place_key, ]
  expect_equal(nrow(town), 1L)
  expect_equal(town$city, "El Paso")
  expect_equal(town$place_type, "city")
  expect_true(all(
    d$located_in_place_key[!is.na(d$located_in_place_key)] %in% d$place_key
  ))
})

test_that("conflicting coordinates flag ambiguous_place and are not averaged", {
  d <- edge_place()
  il <- place_row(d, "hometown", "Springfield", "IL")
  mo <- place_row(d, "hometown", "Springfield", "MO")
  expect_true(il$ambiguous_place)
  expect_false(mo$ambiguous_place)
  expect_equal(mo$latitude, 37.2, tolerance = 0.5)
  expect_equal(mo$coordinate_source, "picks")
})

test_that("a hometown with no coordinates keeps NA, never a guess", {
  d <- edge_place()
  eu <- place_row(d, "hometown", "Eugene", "OR")
  expect_true(is.na(eu$latitude))
  expect_true(is.na(eu$coordinate_source))
  expect_false(eu$ambiguous_place)
})

test_that("string coordinates in picks are parsed to numbers", {
  e <- example_membership_edge()
  e$picks$hometownInfo_latitude <- as.character(e$picks$hometownInfo_latitude)
  e$picks$hometownInfo_longitude <- as.character(e$picks$hometownInfo_longitude)
  d <- edge_place(e = e)
  expect_type(d$latitude, "double")
  expect_type(d$longitude, "double")
  expect_false(is.na(place_row(d, "hometown", "Springfield", "MO")$latitude))
})

test_that("NFL club cities are included, one key per city", {
  d <- edge_place()
  expect_equal(nrow(place_row(d, "city", "Las Vegas", "NV")), 1L)
  expect_equal(nrow(place_row(d, "city", "Oakland", "CA")), 1L)
})

test_that("empty and 'NA' strings are null, not a place", {
  e <- example_membership_edge()
  e$roster$home_city[1] <- ""
  e$roster$home_city[2] <- "NA"
  e$picks$hometownInfo_city[4] <- " "
  d <- edge_place(e = e)
  expect_false(any(d$city %in% c("", "NA", " "), na.rm = TRUE))
  expect_false(any(d$place_name %in% c("", "NA", " "), na.rm = TRUE))
})

test_that("contract_dimension_place passes on the edge world and catches faults", {
  passes <- \(x) {
    pointblank::all_passed(contract_dimension_place(x, stop_on_fail = FALSE))
  }
  d <- edge_place()
  expect_true(passes(d))
  bad <- d
  bad$place_key[2] <- bad$place_key[1]
  expect_false(passes(bad))
  bad <- d
  bad$latitude[1] <- 123
  expect_false(passes(bad))
  bad <- d
  bad$located_in_place_key[1] <- "no-such-key"
  expect_false(passes(bad))
  expect_error(contract_dimension_place(bad), "data contract failed")
})
