# Alpha 2020: coach 1 (6 games) then coach 2 (7 games), a midseason change.
# Alpha 2021: coach 3. Delta 2021: coach 1, who left Alpha. Beta 2020: coach 4.
# Gamma 2021: coach 5.
toy_coaches <- function() {
  tibble::tibble(
    coach_id = c(1L, 2L, 3L, 4L, 5L, 1L),
    coach_name = c("A", "B", "C", "D", "E", "A"),
    school = c("Alpha", "Alpha", "Alpha", "Beta", "Gamma", "Delta"),
    season = c(2020L, 2020L, 2021L, 2020L, 2021L, 2021L),
    games = c(6L, 7L, 12L, 12L, 12L, 12L)
  )
}

test_that("a stayed season with the same head coach is not a coach change", {
  ps <- tibble::tibble(
    person_id = c("p", "p"),
    season = c(2021L, 2022L),
    team = c("Gamma", "Gamma")
  )
  co <- tibble::tibble(
    coach_id = c(5L, 5L),
    coach_name = "E",
    school = "Gamma",
    season = c(2021L, 2022L),
    games = 12L
  )
  out <- coach_change_reading(ps, co)
  row <- out[out$season == 2022L, ]
  expect_true(row$stayed)
  expect_false(row$coach_change)
  expect_equal(row$route, "stayed, same coach")
})

test_that("a stayed season with a new head coach is a coach change", {
  ps <- tibble::tibble(
    person_id = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Alpha")
  )
  out <- coach_change_reading(ps, toy_coaches())
  row <- out[out$season == 2021L, ]
  expect_true(row$coach_change)
  expect_equal(row$route, "stayed, coach changed")
  expect_true(is.na(out$route[out$season == 2020L]))
})

test_that("a transfer that keeps the previous school's coach is followed", {
  # Coach 1 (A) is at Delta in 2021 and was at Alpha in 2020: followed him.
  ps <- tibble::tibble(
    person_id = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Delta")
  )
  out <- coach_change_reading(ps, toy_coaches())
  row <- out[out$season == 2021L, ]
  expect_true(row$transferred)
  expect_true(row$followed_coach)
  expect_equal(row$route, "transferred, followed coach")
  # A transfer is not a coaching change at the old school.
  expect_true(is.na(row$coach_change))
})

test_that("a transfer to a school with a different coach is not followed", {
  ps <- tibble::tibble(
    person_id = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Beta", "Gamma")
  )
  out <- coach_change_reading(ps, toy_coaches())
  row <- out[out$season == 2021L, ]
  expect_true(row$transferred)
  expect_false(row$followed_coach)
  expect_equal(row$route, "transferred, other coach")
})

test_that("a midseason change counts, and a school with two coaches in both seasons does too", {
  # Alpha 2020 had A then B (two head coaches); 2021 has C alone. A player who
  # stayed at Alpha sees a change in 2021 (B's set to C's), and the midseason
  # flag is set in 2020, the season the two coaches shared.
  ps <- tibble::tibble(
    person_id = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Alpha")
  )
  out <- coach_change_reading(ps, toy_coaches())
  expect_true(out$mid_season_change[out$season == 2020L])
  expect_true(out$coach_change[out$season == 2021L])

  # Same two coaches in both seasons, one of them still changing midseason
  # in the second season: a change in that season.
  co <- tibble::tibble(
    coach_id = c(1L, 2L, 1L, 2L),
    coach_name = c("A", "B", "A", "B"),
    school = "Omega",
    season = c(2020L, 2020L, 2021L, 2021L),
    games = c(6L, 6L, 6L, 6L)
  )
  ps2 <- tibble::tibble(
    person_id = c("q", "q"),
    season = c(2020L, 2021L),
    team = "Omega"
  )
  out2 <- coach_change_reading(ps2, co)
  expect_true(out2$coach_change[out2$season == 2021L])
})

test_that("a season with no prior roster season, or a gap, has no reading", {
  ps <- tibble::tibble(
    person_id = c("p", "p", "q"),
    season = c(2020L, 2022L, 2021L),
    team = c("Alpha", "Alpha", "Gamma")
  )
  out <- coach_change_reading(ps, toy_coaches())
  expect_true(all(is.na(out$route[out$person_id == "p"])))
  expect_true(is.na(out$route[out$person_id == "q"]))
  expect_false(any(out$stayed[out$person_id == "p"], na.rm = TRUE))
})

test_that("missing coach records leave the reading NA, and rows are kept", {
  ps <- tibble::tibble(
    person_id = c("p", "p", "p"),
    season = c(2020L, 2021L, 2022L),
    team = c("Nowhere", "Nowhere", "Alpha")
  )
  out <- coach_change_reading(ps, toy_coaches())
  expect_equal(nrow(out), nrow(ps))
  expect_true(is.na(out$route[out$season == 2021L]))
  expect_true(is.na(out$route[out$season == 2022L]))
  expect_false(anyDuplicated(out[c("person_id", "season")]) > 0)
})

test_that("the key column is configurable", {
  ps <- tibble::tibble(
    playerId = c("1", "1"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Alpha")
  )
  out <- coach_change_reading(ps, toy_coaches(), key = "playerId")
  expect_equal(out$route[out$season == 2021L], "stayed, coach changed")
})

test_that("coach_change_rates counts seasons and flags thin cells", {
  risk <- tibble::tibble(
    route = c(rep("stayed, same coach", 40), rep("stayed, coach changed", 5)),
    tier = 3L,
    outcome_drafted_d = c(
      rep(TRUE, 4),
      rep(FALSE, 36),
      rep(TRUE, 1),
      rep(FALSE, 4)
    ),
    outcome_nfl_entry_d = c(rep(TRUE, 6), rep(FALSE, 34), rep(FALSE, 5)),
    outcome_signed_udfa_d = FALSE
  )
  out <- coach_change_rates(risk, by = "tier")
  same <- out[out$route == "stayed, same coach" & out$outcome == "drafted", ]
  expect_equal(same$events, 4)
  expect_equal(same$at_risk, 40)
  expect_equal(same$share, 0.1)
  expect_equal(c(same$lo, same$hi), unname(wilson(4, 40)))
  expect_false(same$thin)
  changed <- out[
    out$route == "stayed, coach changed" & out$outcome == "drafted",
  ]
  expect_true(changed$thin)
  expect_equal(changed$events, 1)
  # A route with no reading is not counted.
  risk$route[1] <- NA
  expect_equal(
    sum(coach_change_rates(risk, by = "tier")$at_risk[
      coach_change_rates(risk, by = "tier")$outcome == "drafted"
    ]),
    44
  )
})
