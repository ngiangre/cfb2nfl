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

# Gap years in the coach record: Alpha is coached by 3 in 2022, Gamma by 5 in
# 2023.
toy_coaches_gap <- function() {
  dplyr::bind_rows(
    toy_coaches(),
    tibble::tibble(
      coach_id = c(3L, 5L),
      coach_name = c("C", "E"),
      school = c("Alpha", "Gamma"),
      season = c(2022L, 2023L),
      games = 12L
    )
  )
}

# The roster rows (playerId, season, team) read as moves, then the coach
# columns added: the same two steps the transfer card runs.
read_moves <- function(roster, coaches, person = NULL) {
  team_season <- roster |>
    dplyr::distinct(.data$team, .data$season) |>
    dplyr::mutate(tier = 3L)
  roster_transfers(roster, team_season, person = person) |>
    coach_change_reading(coaches)
}

test_that("a stayed season with the same head coach is not a coach change", {
  roster <- tibble::tibble(
    playerId = c("p", "p"),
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
  out <- read_moves(roster, co)
  row <- out[out$season == 2022L, ]
  expect_false(row$transferred)
  expect_false(row$coach_change)
  expect_equal(row$route, "stayed, same coach")
})

test_that("a stayed season with a new head coach is a coach change", {
  roster <- tibble::tibble(
    playerId = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Alpha")
  )
  out <- read_moves(roster, toy_coaches())
  row <- out[out$season == 2021L, ]
  expect_true(row$coach_change)
  expect_equal(row$route, "stayed, coach changed")
  expect_true(is.na(out$route[out$season == 2020L]))
})

test_that("a transfer that keeps the previous school's coach is followed", {
  # Coach 1 (A) is at Delta in 2021 and was at Alpha in 2020: followed him.
  roster <- tibble::tibble(
    playerId = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Delta")
  )
  out <- read_moves(roster, toy_coaches())
  row <- out[out$season == 2021L, ]
  expect_true(row$transferred)
  expect_true(row$followed_coach)
  expect_equal(row$route, "transferred, followed coach")
  # A transfer is not a coaching change at the old school.
  expect_true(is.na(row$coach_change))
})

test_that("a split transfer (two athlete ids) reads as one person's move", {
  # Decision 0057: the same player on ids 1 (Alpha) and 2 (Delta). With the
  # person map the move is seen between the two ids' seasons.
  roster <- tibble::tibble(
    playerId = c("1", "2"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Delta")
  )
  person <- tibble::tibble(playerId = c("1", "2"), person_identifier = "p")
  out <- read_moves(roster, toy_coaches(), person = person)
  row <- out[out$playerId == "2", ]
  expect_equal(row$person_identifier, "p")
  expect_true(row$followed_coach)
  expect_equal(row$route, "transferred, followed coach")
})

test_that("a transfer to a school with a different coach is not followed", {
  roster <- tibble::tibble(
    playerId = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Beta", "Gamma")
  )
  out <- read_moves(roster, toy_coaches())
  row <- out[out$season == 2021L, ]
  expect_true(row$transferred)
  expect_false(row$followed_coach)
  expect_equal(row$route, "transferred, other coach")
})

test_that("a midseason change counts, and a school with two coaches in both seasons does too", {
  # Alpha 2020 had A then B (two head coaches); 2021 has C alone. A player who
  # stayed at Alpha sees a change in 2021 (B's set to C's), and the midseason
  # flag is set in 2020, the season the two coaches shared.
  roster <- tibble::tibble(
    playerId = c("p", "p"),
    season = c(2020L, 2021L),
    team = c("Alpha", "Alpha")
  )
  out <- read_moves(roster, toy_coaches())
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
  roster2 <- tibble::tibble(
    playerId = c("q", "q"),
    season = c(2020L, 2021L),
    team = "Omega"
  )
  out2 <- read_moves(roster2, co)
  expect_true(out2$coach_change[out2$season == 2021L])
})

test_that("a gap year is read against the last observed roster season", {
  # p was at Alpha in 2020 and again in 2022 (2021 is a skipped roster season):
  # the 2022 coach (3) is not the 2020 coach set (1 and 2), so a change.
  # q was at Gamma in 2021 and 2023 with the same coach: stayed, same coach.
  roster <- tibble::tibble(
    playerId = c("p", "p", "q", "q"),
    season = c(2020L, 2022L, 2021L, 2023L),
    team = c("Alpha", "Alpha", "Gamma", "Gamma")
  )
  out <- read_moves(roster, toy_coaches_gap())
  p22 <- out[out$playerId == "p" & out$season == 2022L, ]
  expect_true(p22$gap)
  expect_equal(p22$prev_season, 2020L)
  expect_equal(p22$route, "stayed, coach changed")
  q23 <- out[out$playerId == "q" & out$season == 2023L, ]
  expect_true(q23$gap)
  expect_equal(q23$route, "stayed, same coach")
})

test_that("a first roster season has no reading, and rows are kept", {
  roster <- tibble::tibble(
    playerId = c("p", "p", "q"),
    season = c(2020L, 2022L, 2021L),
    team = c("Alpha", "Alpha", "Gamma")
  )
  out <- read_moves(roster, toy_coaches())
  expect_equal(nrow(out), nrow(roster))
  expect_true(is.na(out$route[out$playerId == "q"]))
  expect_true(is.na(out$route[out$playerId == "p" & out$season == 2020L]))
})

test_that("missing coach records leave the reading NA, and rows are kept", {
  roster <- tibble::tibble(
    playerId = c("p", "p", "p"),
    season = c(2020L, 2021L, 2022L),
    team = c("Nowhere", "Nowhere", "Alpha")
  )
  out <- read_moves(roster, toy_coaches())
  expect_equal(nrow(out), nrow(roster))
  expect_true(is.na(out$route[out$season == 2021L]))
  expect_true(is.na(out$route[out$season == 2022L]))
  expect_false(anyDuplicated(out[c("person_identifier", "season")]) > 0)
})

test_that("coach_change_rates counts seasons and flags thin cells", {
  risk <- tibble::tibble(
    route = c(rep("stayed, same coach", 40), rep("stayed, coach changed", 5)),
    tier = 3L,
    outcome_drafted_next_draft = c(
      rep(TRUE, 4),
      rep(FALSE, 36),
      rep(TRUE, 1),
      rep(FALSE, 4)
    ),
    outcome_national_football_league_entry_next_draft = c(
      rep(TRUE, 6),
      rep(FALSE, 34),
      rep(FALSE, 5)
    ),
    outcome_signed_undrafted_free_agent_next_draft = FALSE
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

test_that("coach_change_rates keeps its columns on zero rows", {
  risk <- tibble::tibble(
    route = c(rep("stayed, same coach", 40), rep("stayed, coach changed", 5)),
    tier = 3L,
    outcome_drafted_next_draft = c(rep(TRUE, 4), rep(FALSE, 41)),
    outcome_national_football_league_entry_next_draft = c(
      rep(TRUE, 6),
      rep(FALSE, 39)
    ),
    outcome_signed_undrafted_free_agent_next_draft = FALSE
  )
  full <- coach_change_rates(risk, by = "tier")
  empty <- coach_change_rates(risk[0, ], by = "tier")
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})

test_that("coach_change_reading keeps its columns on zero rows", {
  roster <- tibble::tibble(
    playerId = c("p", "p"),
    season = c(2021L, 2022L),
    team = c("Gamma", "Gamma")
  )
  team_season <- roster |>
    dplyr::distinct(.data$team, .data$season) |>
    dplyr::mutate(tier = 3L)
  transfers <- roster_transfers(roster, team_season)
  co <- tibble::tibble(
    coach_id = c(5L, 5L),
    coach_name = "E",
    school = "Gamma",
    season = c(2021L, 2022L),
    games = 12L
  )
  full <- coach_change_reading(transfers, co)
  empty <- coach_change_reading(transfers[0, ], co[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
