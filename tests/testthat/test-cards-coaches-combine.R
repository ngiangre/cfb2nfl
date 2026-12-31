# Shared builders for the head-coach and combine cards (feature F25).

coach_fixture <- function() {
  tibble::tibble(
    coach_id = c("c1", "c1", "c1", "c2", "c2", "c3"),
    coach_name = c("A", "A", "A", "B", "B", "C"),
    school = c("X", "X", "X", "Y", "Y", "Z"),
    season = c(2013L, 2014L, 2015L, 2013L, 2014L, 2013L)
  )
}

test_that("coach_tenure counts seasons in the window and flags producers", {
  ten <- coach_tenure(
    coach_fixture(),
    producer_ids = "c1",
    from = 2013L,
    to = 2015L
  )
  expect_setequal(ten$coach_id, c("c1", "c2", "c3"))
  expect_equal(ten$seasons[ten$coach_id == "c1"], 3L)
  expect_true(ten$produced[ten$coach_id == "c1"])
  expect_false(ten$produced[ten$coach_id == "c3"])
  expect_equal(
    as.character(ten$tenure_bin[ten$coach_id == "c2"]),
    "2 to 3 seasons"
  )
})

test_that("coach_tenure leaves seasons outside the window out", {
  ten <- coach_tenure(
    coach_fixture(),
    producer_ids = character(),
    from = 2014L,
    to = 2014L
  )
  expect_true(all(ten$seasons == 1L))
})

test_that("coach_draftee_links keeps the last-school coach and harmonizes positions", {
  picks <- tibble::tibble(
    playerId = c("p1", "p2"),
    year = c(2015L, 2015L),
    overall = c(10L, 11L),
    name = c("Ann", "Ben"),
    position = c("Wide Receiver", "Quarterback")
  )
  roster <- tibble::tibble(
    playerId = c("p1", "p1", "p2"),
    season = c(2013L, 2014L, 2014L),
    team = c("X", "Y", "X"),
    position = c("WR", "WR", "QB")
  )
  coaches <- tibble::tibble(
    coach_id = c("c1", "c2", "c1"),
    coach_name = c("A", "B", "A"),
    school = c("X", "Y", "X"),
    season = c(2013L, 2014L, 2014L)
  )
  links <- coach_draftee_links(
    picks,
    roster,
    coaches,
    rule = "last",
    min_year = 2014L
  )
  expect_equal(sort(links$playerId), c("p1", "p2"))
  expect_equal(links$coach_id[links$playerId == "p1"], "c2")
  expect_equal(links$group[links$playerId == "p1"], "Receiver")
  expect_equal(links$group[links$playerId == "p2"], "Quarterback")
})

test_that("coach_tenure keeps its columns on zero rows", {
  coaches <- coach_fixture()
  full <- coach_tenure(coaches, producer_ids = "c1", from = 2013L, to = 2015L)
  empty <- coach_tenure(
    coaches[0, ],
    producer_ids = "c1",
    from = 2013L,
    to = 2015L
  )
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
