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

# ---- Task 3: organizations -------------------------------------------------

edge_organization <- function(e = example_membership_edge()) {
  build_dimension_organization(
    teams = e$teams,
    conference_tiers = e$conference_tiers,
    place = edge_place(e = e)
  )
}

test_that("nfl_club_crosswalk is a static one-row-per-abbreviation table", {
  x <- nfl_club_crosswalk()
  expect_true(all(
    c(
      "nfl_abbreviation",
      "current_abbreviation",
      "club_name",
      "city",
      "state"
    ) %in%
      names(x)
  ))
  expect_equal(anyDuplicated(x$nfl_abbreviation), 0L)
  expect_true(all(x$current_abbreviation %in% x$nfl_abbreviation))
  expect_equal(sum(x$nfl_abbreviation == x$current_abbreviation), 32L)
  # Relocations keep their own city but share the club's current identity.
  expect_equal(x$current_abbreviation[x$nfl_abbreviation == "OAK"], "LV")
  expect_equal(x$city[x$nfl_abbreviation == "OAK"], "Oakland")
  expect_equal(x$city[x$nfl_abbreviation == "LV"], "Las Vegas")
})

test_that("the crosswalk feeds build_dimension_place as nfl_clubs", {
  e <- example_membership_edge()
  d <- build_dimension_place(
    e$teams,
    e$roster,
    e$picks,
    nfl_clubs = nfl_club_crosswalk()
  )
  expect_true(all(
    c("Oakland", "Las Vegas") %in% d$city[d$place_type == "city"]
  ))
  expect_true(all(pointblank::all_passed(contract_dimension_place(
    d,
    stop_on_fail = FALSE
  ))))
})

test_that("split_school_names splits ';' strings and trims", {
  expect_equal(
    split_school_names(c(
      "Oregon; UTEP",
      "Miami",
      NA,
      "",
      " Old Dominion ;Penn State"
    )),
    list(
      c("Oregon", "UTEP"),
      "Miami",
      character(),
      character(),
      c("Old Dominion", "Penn State")
    )
  )
})

test_that("every teams row is one college program organization", {
  e <- example_membership_edge()
  org <- edge_organization(e)
  programs <- org[org$organization_type == "college_program", ]
  expect_equal(nrow(programs), nrow(e$teams))
  expect_setequal(programs$organization_name, e$teams$team)
  expect_equal(anyDuplicated(org$organization_key), 0L)
  expect_setequal(
    programs$college_football_data_team_identifier,
    as.character(e$teams$team_id)
  )
})

test_that("conferences are organizations, one per name, from tiers and teams", {
  org <- edge_organization()
  conf <- org[org$organization_type == "conference", ]
  expect_true(all(c("Pac-12", "Big Ten") %in% conf$organization_name))
  expect_equal(anyDuplicated(conf$organization_name), 0L)
})

test_that("program venue and home town point at place rows", {
  e <- example_membership_edge()
  org <- edge_organization(e)
  place <- edge_place(e = e)
  utep <- org[org$organization_name == "UTEP", ]
  expect_equal(
    place$place_name[place$place_key == utep$venue_place_key],
    "Sun Bowl"
  )
  expect_equal(
    place$city[place$place_key == utep$home_place_key],
    "El Paso"
  )
})

test_that("organization_key_for resolves exact names, then the crosswalk", {
  org <- edge_organization()
  key <- \(x) organization_key_for(x, org, "college_program")
  expect_equal(
    key("Oregon"),
    org$organization_key[org$organization_name == "Oregon"]
  )
  expect_equal(key("Texas-El Paso"), key("UTEP"))
  expect_equal(key("Miami (FL)"), key("Miami"))
  expect_false(is.na(key("UTEP")))
  expect_false(identical(key("Miami"), key("Oregon")))
})

test_that("organization_key_for returns NA, never a guess", {
  org <- edge_organization()
  key <- \(x) organization_key_for(x, org, "college_program")
  expect_equal(key(c("Prairie College", NA, "", "NA")), rep(NA_character_, 4))
  # A multi-school string is not one organization.
  expect_true(is.na(key("Oregon; UTEP")))
})

test_that("NFL club abbreviations resolve and a relocation is one key", {
  org <- edge_organization()
  key <- \(x) organization_key_for(x, org, "national_football_league_club")
  expect_false(is.na(key("LV")))
  expect_equal(key("OAK"), key("LV"))
  expect_equal(key("SD"), key("LAC"))
  expect_true(is.na(key("XXX")))
  clubs <- org[org$organization_type == "national_football_league_club", ]
  expect_equal(nrow(clubs), 32L)
})

test_that("organization_coverage counts unresolved strings per source", {
  org <- edge_organization()
  e <- example_membership_edge()
  cov <- organization_coverage(
    org,
    list(
      roster = list(strings = e$roster$team, type = "college_program"),
      nfl_rosters = list(
        strings = c("LV", "OAK", "XXX"),
        type = "national_football_league_club"
      ),
      college = list(
        strings = c("Oregon; UTEP", "Prairie College", "Miami (FL)"),
        type = "college_program",
        split = TRUE
      )
    )
  )
  expect_equal(cov$source, c("roster", "nfl_rosters", "college"))
  expect_equal(cov$unresolved_strings, c(0L, 1L, 1L))
  expect_equal(cov$distinct_strings, c(length(unique(e$roster$team)), 3L, 4L))
})

test_that("contract_dimension_organization passes, reports, and catches faults", {
  e <- example_membership_edge()
  org <- edge_organization(e)
  place <- edge_place(e = e)
  passes <- \(x, ...) {
    pointblank::all_passed(contract_dimension_organization(
      x,
      place = place,
      stop_on_fail = FALSE,
      ...
    ))
  }
  expect_true(passes(org))
  bad <- org
  bad$organization_key[2] <- bad$organization_key[1]
  expect_false(passes(bad))
  bad <- org
  bad$venue_place_key[bad$organization_name == "UTEP"] <- "no-such-place"
  expect_false(passes(bad))
  bad <- org
  bad$current_conference_organization_key[
    bad$organization_name == "Oregon"
  ] <- "no-such-org"
  expect_false(passes(bad))
})
