# Tests for the movement cards (feature F25, batch movement).

movement_ps_fixture <- function() {
  tibble::tibble(
    playerId = c("a", "b", "c", "d", "e"),
    season = c(2019L, 2019L, 2020L, 2020L, 2020L),
    transferred = c(TRUE, TRUE, FALSE, TRUE, NA),
    transfer_direction = c("up", "down", NA, "lateral", NA),
    tier = c(3L, 1L, 2L, 3L, 1L),
    previous_tier = c(1L, 3L, 2L, 3L, 1L),
    position = c("QB", "?", "RB", "WR", "QB")
  )
}

test_that("transfer_events keeps transferred seasons and labels their direction", {
  ev <- transfer_events(movement_ps_fixture())
  expect_equal(nrow(ev), 3L)
  expect_equal(
    as.character(ev$direction),
    c("To a higher tier", "To a lower tier", "Same tier")
  )
  expect_equal(as.character(ev$from_tier[1]), "FCS and below")
  expect_equal(as.character(ev$to_tier[1]), "Power")
})

test_that("transfer_events groups roster positions and leaves blanks unrecorded", {
  ev <- transfer_events(movement_ps_fixture())
  expect_equal(ev$group, c("Quarterback", "Position not recorded", "Receiver"))
})

test_that("transfer_share_by_season counts only seasons through the cutoff", {
  share <- transfer_share_by_season(movement_ps_fixture(), through = 2019L)
  expect_equal(share$season, 2019L)
  expect_equal(share$seasons, 2L)
  expect_equal(share$transfers, 2L)
  expect_equal(share$share, 1)
})

test_that("transfer_share_by_season reports the share of each season's players", {
  share <- transfer_share_by_season(movement_ps_fixture(), through = 2020L)
  expect_equal(share$seasons, c(2L, 3L))
  expect_equal(share$transfers, c(2L, 1L))
  expect_equal(share$share, c(1, 1 / 3))
})

transfer_risk_fixture <- function() {
  tibble::tibble(
    playerId = c("s1", "s2", "s3", "s4", "t1", "t2", "t3", "t4", "t5"),
    season = 2022L,
    group = c(
      "Quarterback",
      "Quarterback",
      "Receiver",
      "Receiver",
      "Quarterback",
      "Quarterback",
      "Quarterback",
      "Quarterback",
      "Quarterback"
    ),
    eligible_season_index = c(1L, 1L, 1L, 1L, 1L, 2L, 1L, 1L, 1L),
    transferred = c(FALSE, FALSE, FALSE, FALSE, TRUE, TRUE, TRUE, TRUE, NA),
    transfer_direction = c(NA, NA, NA, NA, "up", "down", NA, NA, NA),
    outcome_drafted_next_draft = c(
      TRUE,
      FALSE,
      FALSE,
      FALSE,
      TRUE,
      FALSE,
      FALSE,
      FALSE,
      FALSE
    )
  )
}

test_that("transfer_moves labels each season as stayed or its transfer direction", {
  moves <- transfer_moves(transfer_risk_fixture())
  expect_equal(as.character(moves$move[1:4]), rep("Stayed", 4))
  expect_equal(as.character(moves$move[5]), "To a higher tier")
  expect_equal(as.character(moves$move[6]), "To a lower tier")
  # A transfer with no tier, and a season with no roster reading, are left out.
  expect_equal(nrow(moves), 6L)
  expect_true(all(
    levels(moves$move) == c("Stayed", transfer_direction_levels())
  ))
})

test_that("transfer_draft_rates gives each move's drafted share with a Wilson interval", {
  rates <- transfer_moves(transfer_risk_fixture()) |> transfer_draft_rates()
  stayed <- rates[rates$move == "Stayed", ]
  expect_equal(stayed$seasons, 4L)
  expect_equal(stayed$drafted, 1L)
  expect_equal(stayed$share, 0.25)
  expect_equal(stayed$lo, wilson(1, 4)[["lo"]])
  expect_equal(stayed$hi, wilson(1, 4)[["hi"]])
  up <- rates[rates$move == "To a higher tier", ]
  expect_equal(up$seasons, 1L)
  expect_equal(up$share, 1)
})

test_that("transfer_expected_drafted compares transfers with stayed seasons of the same group and season number", {
  out <- transfer_moves(transfer_risk_fixture()) |> transfer_expected_drafted()
  expect_false("Stayed" %in% as.character(out$move))
  up <- out[out$move == "To a higher tier", ]
  # Stayed quarterbacks in season 1 were drafted half the time, so one
  # transfer season is expected to give 0.5 drafted and gave 1.
  expect_equal(up$expected, 0.5)
  expect_equal(up$drafted, 1L)
  expect_equal(up$ratio, 2)
  # The season-2 quarterback transfer has no stayed reference cell.
  down <- out[out$move == "To a lower tier", ]
  expect_equal(down$matched, 0L)
  expect_equal(down$seasons, 1L)
  expect_true(is.na(down$ratio))
})

test_that("transfer_draft_rates counts the outcome it is given", {
  risk <- transfer_risk_fixture() |>
    dplyr::mutate(
      outcome_national_football_league_entry_next_draft = c(
        TRUE,
        TRUE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE,
        FALSE
      )
    )
  rates <- transfer_moves(risk) |>
    transfer_draft_rates(
      outcome = "outcome_national_football_league_entry_next_draft"
    )
  expect_equal(rates$drafted[rates$move == "Stayed"], 2L)
  expect_equal(rates$drafted[rates$move == "To a higher tier"], 0L)
})

test_that("join_transfers reads a split transfer on the second id's first season", {
  # One person on two ids: Auburn under A1, Oregon under A2 (decision 0057).
  outcomes <- tibble::tibble(
    playerId = c("A1", "A1", "A2", "A2"),
    person_identifier = "P",
    season = c(2019L, 2020L, 2021L, 2022L),
    draft_eligible = TRUE,
    outcome_observed_next_draft = TRUE,
    outcome_drafted_next_draft = FALSE,
    outcome_signed_undrafted_free_agent_next_draft = FALSE,
    outcome_national_football_league_entry_next_draft = FALSE
  )
  roster <- tibble::tibble(
    playerId = c("A1", "A1", "A2", "A2"),
    season = c(2019L, 2020L, 2021L, 2022L),
    team = c("Auburn", "Auburn", "Oregon", "Oregon")
  )
  team_season <- tidyr::expand_grid(
    team = c("Auburn", "Oregon"),
    season = 2019:2022
  ) |>
    dplyr::mutate(tier = 3L)
  transfers <- roster_transfers(
    roster,
    team_season,
    person = tibble::tibble(playerId = c("A1", "A2"), person_identifier = "P")
  )

  risk <- eligible_risk_set(outcomes) |> join_transfers(transfers)
  expect_equal(nrow(risk), 4L)
  moved <- risk[risk$playerId == "A2" & risk$season == 2021L, ]
  expect_true(moved$transferred)
  expect_equal(moved$transfer_direction, "lateral")
  expect_false(risk$transferred[risk$playerId == "A2" & risk$season == 2022L])
  expect_true(is.na(risk$transferred[
    risk$playerId == "A1" & risk$season == 2019L
  ]))
})

test_that("join_transfers keeps its columns on zero rows", {
  outcomes <- tibble::tibble(
    playerId = c("A1", "A1", "A2", "A2"),
    person_identifier = "P",
    season = c(2019L, 2020L, 2021L, 2022L),
    draft_eligible = TRUE,
    outcome_observed_next_draft = TRUE,
    outcome_drafted_next_draft = FALSE,
    outcome_signed_undrafted_free_agent_next_draft = FALSE,
    outcome_national_football_league_entry_next_draft = FALSE
  )
  roster <- tibble::tibble(
    playerId = c("A1", "A1", "A2", "A2"),
    season = c(2019L, 2020L, 2021L, 2022L),
    team = c("Auburn", "Auburn", "Oregon", "Oregon")
  )
  team_season <- tidyr::expand_grid(
    team = c("Auburn", "Oregon"),
    season = 2019:2022
  ) |>
    dplyr::mutate(tier = 3L)
  transfers <- roster_transfers(
    roster,
    team_season,
    person = tibble::tibble(playerId = c("A1", "A2"), person_identifier = "P")
  )
  risk <- eligible_risk_set(outcomes)
  full <- join_transfers(risk, transfers)
  empty <- join_transfers(risk[0, ], transfers[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})

test_that("transfer_draft_rates and transfer_expected_drafted keep their columns on zero rows", {
  moves <- transfer_moves(transfer_risk_fixture())
  rates <- transfer_draft_rates(moves)
  rates0 <- transfer_draft_rates(moves[0, ])
  # By design every move level keeps its row, with no seasons.
  expect_identical(nrow(rates0), nrow(rates))
  expect_true(all(rates0$seasons == 0L))
  expect_identical(names(rates0), names(rates))
  expected <- transfer_expected_drafted(moves)
  expected0 <- transfer_expected_drafted(moves[0, ])
  expect_identical(nrow(expected0), 0L)
  expect_identical(names(expected0), names(expected))
})
