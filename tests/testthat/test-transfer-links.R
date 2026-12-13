# link_transfer_ids() folds a transfer's earlier CFBD id into his NFL id
# (issue #187): CFBD gave Bo Nix one id at Auburn and another at Oregon.

# One id per call: name, seasons, NFL entry and hometown.
split_id <- function(
  id,
  player,
  seasons,
  nfl,
  city,
  state = "AL",
  team = "Auburn"
) {
  list(
    outcomes = tibble::tibble(
      playerId = id,
      player = player,
      season = seasons,
      national_football_league_entry_event = nfl
    ),
    roster = tibble::tibble(
      playerId = id,
      season = seasons,
      home_city = city,
      home_state = state,
      team = team,
      first_name = sub(" .*", "", player),
      last_name = sub(".* ", "", player)
    )
  )
}

bind_ids <- function(...) {
  ids <- list(...)
  list(
    outcomes = dplyr::bind_rows(lapply(ids, `[[`, "outcomes")),
    roster = dplyr::bind_rows(lapply(ids, `[[`, "roster"))
  )
}

nix <- function() {
  bind_ids(
    split_id("60", "Bo Nix", 2019:2021, FALSE, "Pinson"),
    split_id("61", "Bo Nix", 2022:2023, TRUE, "Pinson")
  )
}

test_that("a transfer's earlier id links to his NFL id (Bo Nix at Auburn)", {
  d <- nix()
  links <- link_transfer_ids(d$outcomes, d$roster)
  expect_equal(links$playerId, "60")
  expect_equal(links$linked_id, "61")
  expect_equal(links$gap_seasons, 0L)
  expect_equal(links$span_seasons, 5L)
})

test_that("a second id at the same school links too (a duplicate record)", {
  # Barrett Jones's shape: Alabama 2011 on one id, 2012 on another.
  d <- bind_ids(
    split_id("65", "Barrett Jones", 2011L, FALSE, "Memphis", "TN"),
    split_id("66", "Barrett Jones", 2012L, TRUE, "Memphis", "TN")
  )
  links <- link_transfer_ids(d$outcomes, d$roster)
  expect_equal(links$linked_id, "66")
})

test_that("a namesake from another hometown is left alone", {
  d <- bind_ids(
    split_id("70", "Chris Bell", 2017:2021, FALSE, "Phoenix", "AZ"),
    split_id("71", "Chris Bell", 2022:2025, TRUE, "Atlanta", "GA")
  )
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
  # No hometown on either side is no evidence either.
  d$roster$home_city[d$roster$playerId == "70"] <- NA
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
  d <- nix()
  d$roster$home_city <- " "
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
  d$roster$home_city <- NA_character_
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
})

test_that("an ambiguous namesake pair is left alone", {
  # Two earlier ids with the same name and hometown for one NFL id.
  d <- bind_ids(
    split_id("80", "Robert Nelson", 2010L, FALSE, "Suwanee", "GA"),
    split_id("81", "Robert Nelson", 2011L, FALSE, "Suwanee", "GA"),
    split_id("82", "Robert Nelson", 2012:2013, TRUE, "Suwanee", "GA")
  )
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
  # One earlier id that two NFL ids could claim.
  d <- bind_ids(
    split_id("83", "Sam Lane", 2018:2019, FALSE, "Mobile"),
    split_id("84", "Sam Lane", 2020:2021, TRUE, "Mobile"),
    split_id("85", "Sam Lane", 2021:2022, TRUE, "Mobile")
  )
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
})

test_that("the gap, overlap and span guards hold", {
  link <- function(old, new) {
    d <- bind_ids(
      split_id("90", "Al Gap", old, FALSE, "Mobile"),
      split_id("91", "Al Gap", new, TRUE, "Mobile")
    )
    link_transfer_ids(d$outcomes, d$roster)
  }
  # A junior-college detour of one or two seasons (Alvin Kamara's shape).
  expect_equal(link(2013L, 2015:2016)$gap_seasons, 1L)
  expect_equal(link(2013L, 2016:2017)$gap_seasons, 2L)
  expect_equal(nrow(link(2013L, 2017:2018)), 0L)
  # Seasons on both ids at once are two people.
  expect_equal(nrow(link(2019:2022, 2022:2023)), 0L)
  # More than seven seasons from first to last is no single career.
  expect_equal(nrow(link(2010:2013, 2015:2018)), 0L)
})

test_that("an id that entered the NFL is never folded into another", {
  d <- nix()
  d$outcomes$national_football_league_entry_event <- TRUE
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
})

test_that("hometowns compare without case or stray spaces", {
  d <- nix()
  d$roster$home_city[d$roster$playerId == "60"] <- "pinson "
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 1L)
})

test_that("contract_transfer_links passes the links and catches a bad one", {
  skip_if_not_installed("pointblank")
  d <- nix()
  links <- link_transfer_ids(d$outcomes, d$roster)
  ok <- function(x) {
    pointblank::all_passed(contract_transfer_links(
      x,
      d$outcomes,
      stop_on_fail = FALSE
    ))
  }
  expect_true(ok(links))
  expect_true(ok(links[0, ]))
  # One earlier id folded into two NFL ids.
  expect_false(ok(dplyr::bind_rows(
    links,
    dplyr::mutate(links, linked_id = "62")
  )))
  # A chain: the NFL id is itself folded away.
  expect_false(ok(dplyr::bind_rows(
    links,
    tibble::tibble(
      playerId = "61",
      linked_id = "63",
      gap_seasons = 0L,
      span_seasons = 3L
    )
  )))
  # Longer than one career.
  expect_false(ok(dplyr::mutate(links, span_seasons = 8L)))
  # The earlier id entered the NFL itself.
  d$outcomes$national_football_league_entry_event <- TRUE
  expect_false(ok(links))
})

# A draft record's id (CFBD's picks table), with no roster seasons.
draft_id <- function(id, name, school, year, city = "Folsom", state = "CA") {
  tibble::tibble(
    collegeAthleteId = as.integer(id),
    name = name,
    collegeTeam = school,
    year = as.integer(year),
    hometownInfo_city = city,
    hometownInfo_state = state
  )
}

# Jonah Williams at Alabama: roster id 110 for 2016-2018, and the 2019 draft
# record carries id 4040726 (issue #114 shape, same school).
williams <- function(team = "Alabama", nfl = TRUE) {
  split_id("110", "Jonah Williams", 2016:2018, nfl, "Folsom", "CA", team = team)
}

test_that("a same-school split links a draft-only id (Jonah Williams)", {
  d <- williams()
  links <- link_transfer_ids(
    d$outcomes,
    d$roster,
    picks = draft_id(4040726, "Jonah Williams", "Alabama", 2019)
  )
  expect_equal(links$playerId, "110")
  expect_equal(links$linked_id, "4040726")
  expect_equal(links$gap_seasons, 0L)
  expect_equal(links$span_seasons, 3L)
  expect_true(is.na(links$linked_first_season))
})

test_that("a same-school split needs the picks table and the same school", {
  d <- williams()
  draft <- draft_id(4040726, "Jonah Williams", "Alabama", 2019)
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
  other <- draft_id(4040726, "Jonah Williams", "Georgia", 2019)
  expect_equal(
    nrow(link_transfer_ids(d$outcomes, d$roster, picks = other)),
    0L
  )
  # Drafted three seasons after his last roster season: a gap, not a split.
  late <- draft_id(4040726, "Jonah Williams", "Alabama", 2022)
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster, picks = late)), 0L)
})

test_that("a same-school split compares hometowns only when both have one", {
  d <- williams()
  elsewhere <- draft_id(
    4040726,
    "Jonah Williams",
    "Alabama",
    2019,
    "Mobile",
    "AL"
  )
  expect_equal(
    nrow(link_transfer_ids(d$outcomes, d$roster, picks = elsewhere)),
    0L
  )
  unknown <- draft_id(4040726, "Jonah Williams", "Alabama", 2019, NA, NA)
  expect_equal(
    nrow(link_transfer_ids(d$outcomes, d$roster, picks = unknown)),
    1L
  )
})

test_that("a duplicate record does not take the pick from the real career", {
  # Matt Wells, Mississippi State: the real career 2010-2014 on one id, a
  # duplicate 2012 record on a second, and the draft record carries a third
  # (issue #190). Linking the pick to the duplicate would re-route his draft
  # label away from the real career.
  d <- bind_ids(
    split_id(
      "100",
      "Matthew Wells",
      2010:2014,
      FALSE,
      "Folsom",
      "CA",
      team = "Mississippi State"
    ),
    split_id(
      "101",
      "Matt Wells",
      2012L,
      FALSE,
      "Folsom",
      "CA",
      team = "Mississippi State"
    )
  )
  draft <- draft_id(102, "Matt Wells", "Mississippi State", 2015)
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster, picks = draft)), 0L)
  # A same-school overlapping id with a different first name is a teammate,
  # not a duplicate: the link forms.
  d$roster$first_name[d$roster$playerId == "100"] <- "Jonathan"
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster, picks = draft)), 1L)
})

test_that("a variant-name split folds the draft-only id (issue #244)", {
  d <- williams()
  # The pick's source spells the first name differently ("Jon" for "Jonah");
  # the relaxed guard (name_agrees, #243) still folds it.
  variant <- draft_id(4040726, "Jon Williams", "Alabama", 2019)
  links <- link_transfer_ids(d$outcomes, d$roster, picks = variant)
  expect_equal(links$playerId, "110")
  expect_equal(links$linked_id, "4040726")
  # A namesake with the same surname and school but a different first name
  # stays apart.
  stranger <- draft_id(4040726, "Trevor Williams", "Alabama", 2019)
  expect_equal(
    nrow(link_transfer_ids(d$outcomes, d$roster, picks = stranger)),
    0L
  )
})

test_that("a variant-name roster split folds too (issue #244)", {
  d <- bind_ids(
    split_id(
      "130",
      "Trenton Robinson",
      2013:2015,
      FALSE,
      "Pinson",
      team = "Troy"
    ),
    split_id("131", "Trent Robinson", 2016:2017, TRUE, "Pinson", team = "Troy")
  )
  links <- link_transfer_ids(d$outcomes, d$roster)
  expect_equal(links$playerId, "130")
  expect_equal(links$linked_id, "131")
  # Same surname and hometown but names that are not variants: two people.
  d <- bind_ids(
    split_id("140", "Darren Waller", 2012:2014, FALSE, "Pinson"),
    split_id("141", "Ambrose Waller", 2015:2016, TRUE, "Pinson")
  )
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster)), 0L)
})

test_that("a same-school split is left alone when the match is ambiguous", {
  d <- williams()
  two <- dplyr::bind_rows(
    draft_id(4040726, "Jonah Williams", "Alabama", 2019),
    draft_id(4040727, "Jonah Williams", "Alabama", 2019)
  )
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster, picks = two)), 0L)
})

test_that("a draft record's own id is never the earlier id", {
  d <- williams()
  # The roster id is itself on the draft table, so it is an NFL id.
  own <- draft_id(110, "Jonah Williams", "Alabama", 2019)
  expect_equal(nrow(link_transfer_ids(d$outcomes, d$roster, picks = own)), 0L)
})

test_that("contract_transfer_links admits a draft-only NFL id", {
  skip_if_not_installed("pointblank")
  d <- williams()
  draft <- draft_id(4040726, "Jonah Williams", "Alabama", 2019)
  links <- link_transfer_ids(d$outcomes, d$roster, picks = draft)
  expect_true(pointblank::all_passed(contract_transfer_links(
    links,
    d$outcomes,
    picks = draft,
    stop_on_fail = FALSE
  )))
  # Without the picks table the linked id is no known NFL entrant.
  expect_false(pointblank::all_passed(contract_transfer_links(
    links,
    d$outcomes,
    stop_on_fail = FALSE
  )))
})
