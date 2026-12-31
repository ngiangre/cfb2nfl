# build_roster_enrolled() removes roster seasons CFBD lists before a player's
# name-matched recruiting class could have enrolled (issue #114).

roster_fx <- function() {
  tibble::tibble(
    playerId = c("1", "1", "1", "2", "2", "3", "3", "4"),
    season = c(2014L, 2015L, 2016L, 2019L, 2020L, 2013L, 2015L, 2018L),
    first_name = c(
      "Joe",
      "Joe",
      "Joe",
      "Cam",
      "Cam",
      "Ke'Shawn",
      "Ke'Shawn",
      "Ann"
    ),
    last_name = c(
      "Prep",
      "Prep",
      "Prep",
      "Ward",
      "Ward",
      "Vaughn",
      "Vaughn",
      "Ex"
    ),
    team = "Ohio State"
  )
}

recruiting_fx <- function() {
  tibble::tibble(
    # 1: class 2015, a 2014 roster row comes before enrollment.
    # 2: the id belongs to a different recruit, so the class is untrusted.
    # 3: no recruiting row (an estimated clock): nothing is dropped.
    playerId = c("1", "2"),
    recruit_name = c("Joe Prep", "Xavier Ward"),
    hs_class = c(2015L, 2021L)
  )
}

enroll <- function(roster, recruiting, stats = NULL) {
  stats <- stats %||% tibble::tibble(playerId = character(), season = integer())
  compute_derived(
    build_roster_enrolled,
    roster = roster,
    recruiting = recruiting,
    college_stat_lines = stats
  )
}

stat_rows <- function(player, season) {
  tibble::tibble(
    playerId = player,
    season = season
  )
}

test_that("only seasons before a name-matched recruiting class are dropped", {
  out <- enroll(roster_fx(), recruiting_fx())
  expect_equal(nrow(out), nrow(roster_fx()) - 1L)
  expect_false(any(out$playerId == "1" & out$season == 2014L))
  # A class on someone else's recruiting record and an unrecruited player
  # keep every season.
  expect_equal(sort(out$season[out$playerId == "2"]), c(2019L, 2020L))
  expect_equal(sort(out$season[out$playerId == "3"]), c(2013L, 2015L))
  expect_named(out, names(roster_fx()))
})

test_that("a roster with no recruiting match is returned unchanged", {
  out <- enroll(roster_fx(), recruiting_fx()[0, ])
  expect_equal(nrow(out), nrow(roster_fx()))
})

test_that("recycled ids are not flagged, so their span still excludes them", {
  # Id 1's 2014 season belongs to an earlier person on the same id (decision
  # 0022), not to a copy of the later record: give it a span past the limit.
  long <- dplyr::bind_rows(
    roster_fx(),
    tibble::tibble(
      playerId = "1",
      season = 2008:2012,
      first_name = "Joe",
      last_name = "Prep",
      team = "Ohio State"
    )
  )
  out <- enroll(long, recruiting_fx())
  expect_equal(nrow(out), nrow(long))
})

test_that("a stat line before the class means the class is wrong, not the roster", {
  out <- enroll(roster_fx(), recruiting_fx(), stat_rows("1", 2014L))
  expect_equal(nrow(out), nrow(roster_fx()))
  # A stat line only from the class on leaves the early season flagged.
  out <- enroll(roster_fx(), recruiting_fx(), stat_rows("1", 2015L))
  expect_false(any(out$playerId == "1" & out$season == 2014L))
})

test_that("build_roster_enrolled keeps its columns on zero rows", {
  roster <- roster_fx()
  recruiting <- recruiting_fx()
  stats <- stat_rows("1", 2015L)
  full <- enroll(roster, recruiting, stats)
  empty <- compute_derived(
    build_roster_enrolled,
    roster = roster[0, ],
    recruiting = recruiting[0, ],
    college_stat_lines = stats[0, ]
  )
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
