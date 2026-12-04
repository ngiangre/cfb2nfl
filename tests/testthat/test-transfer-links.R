# link_transfer_ids() folds a transfer's earlier CFBD id into his NFL id
# (issue #187): CFBD gave Bo Nix one id at Auburn and another at Oregon.

# One id per call: name, seasons, NFL entry and hometown.
split_id <- function(id, player, seasons, nfl, city, state = "AL") {
  list(
    outcomes = tibble::tibble(
      playerId = id,
      player = player,
      season = seasons,
      nfl_entry_event = nfl
    ),
    roster = tibble::tibble(
      playerId = id,
      season = seasons,
      home_city = city,
      home_state = state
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
  d$outcomes$nfl_entry_event <- TRUE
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
  d$outcomes$nfl_entry_event <- TRUE
  expect_false(ok(links))
})
