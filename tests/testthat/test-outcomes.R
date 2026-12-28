# build_outcomes() assembles the person-period dependent-variable table
# (decision 0032): eligibility clock, drafted / NFL-entry labels, and survival
# bookkeeping. Fixtures are small enough to verify every derived column by hand.

ps <- function(...) {
  tibble::tibble(...)
}

make_inputs <- function() {
  ps_pop <- ps(
    playerId = c("10", "10", "10", "20", "20", "30"),
    player = c(
      "Cam Ward",
      "Cam Ward",
      "Cam Ward",
      "Kyle Allen",
      "Kyle Allen",
      "Ann Ex"
    ),
    season = c(2022L, 2023L, 2024L, 2016L, 2017L, 2020L)
  )
  career <- ps(
    playerId = c("10", "20", "30"),
    seasons = c(3L, 2L, 1L),
    first_season = c(2022L, 2016L, 2020L),
    last_season = c(2024L, 2017L, 2020L),
    teams = c(1L, 1L, 1L),
    gap_seasons = c(0L, 0L, 0L),
    transfers = c(0L, 0L, 0L)
  )
  # Ann Ex: no recruiting row -> high_school_graduation_year imputed.
  recruiting <- ps(
    playerId = c("10", "20"),
    recruit_name = c("Cam Ward", "Kyle Allen"),
    hs_class = c(2021L, 2014L),
    stars = c(5L, 3L),
    rating = c(0.95, 0.8),
    national_rank = c(10L, 500L),
    recruit_position = c("QB", "QB"),
    committed_to = c("Miami", "Texas A&M")
  )
  picks_nfl <- ps(
    playerId = c("10"),
    year = 2025L,
    round = 1L,
    overall = 1L,
    gsis_id = "00-1"
  )
  nfl_rosters <- ps(
    gsis_id = c("00-1", "00-2", "00-2"),
    player_name = c("Cam Ward", "Kyle Allen", "Kyle Allen"),
    season = c(2025L, 2018L, 2019L),
    rookie_year = c(2025L, 2018L, 2018L)
  )
  statistic_player_season <- ps(
    league = "national_football_league",
    identifier_value = "00-2",
    season = 2018L,
    statistic = "games",
    statistic_value = 3
  )
  list(
    ps_pop = ps_pop,
    career = career,
    recruiting = recruiting,
    picks_nfl = picks_nfl,
    nfl_rosters = nfl_rosters,
    statistic_player_season = statistic_player_season
  )
}

test_that("rows match the population and the eligibility clock is right", {
  d <- make_inputs()
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  expect_equal(nrow(out), 6L)
  expect_setequal(out$playerId, c("10", "20", "30"))
  # Known hs_class: 2021 -> first eligible draft 2024 (years_since_high_school_graduation >= 3),
  # i.e. first eligible season 2023.
  ward <- out[out$playerId == "10", ]
  expect_false(ward$draft_eligible[ward$season == 2022L])
  expect_true(ward$draft_eligible[ward$season == 2023L])
  expect_true(ward$draft_eligible[ward$season == 2024L])
  expect_equal(ward$eligible_season_index[ward$season == 2023L], 1L)
  expect_equal(ward$eligible_season_index[ward$season == 2024L], 2L)
  expect_true(all(is.na(ward$eligible_season_index[ward$season == 2022L])))
  expect_false(any(ward$high_school_graduation_year_imputed))
  # Imputed clock: the first college season (2020) is the high-school class,
  # as for a direct enrollee -> draft 2021 is years_since_high_school_graduation 1, so the single
  # 2020 row is not yet eligible.
  ann <- out[out$playerId == "30", ]
  expect_true(ann$high_school_graduation_year_imputed)
  expect_equal(ann$high_school_graduation_year, 2020L)
  expect_false(ann$draft_eligible)
})

test_that("an imputed clock starts at the first roster season, not the first stat line", {
  d <- make_inputs()
  # Ann Ex was on the roster from 2018 but recorded her only stat line in 2020
  # (a lineman's shape): the clock starts at 2018, so 2020 (draft 2021, three
  # years out of high school) is eligible.
  d$career$first_season[d$career$playerId == "30"] <- 2018L
  d$career$seasons[d$career$playerId == "30"] <- 3L
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  ann <- out[out$playerId == "30", ]
  expect_true(ann$high_school_graduation_year_imputed)
  expect_equal(ann$high_school_graduation_year, 2018L)
  expect_true(ann$draft_eligible)
  # A recruiting hs_class still wins over the roster.
  ward <- out[out$playerId == "10", ]
  expect_equal(unique(ward$high_school_graduation_year), 2021L)
})

test_that("an imputed clock makes a player eligible after his third season, like a direct enrollee", {
  d <- make_inputs()
  # Ann Ex: on the roster 2018-2020 with no recruiting row. The NFL rule is
  # three years out of high school, so her second season (2019, draft 2020)
  # is not eligible and her third (2020, draft 2021) is.
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "30", player = "Ann Ex", season = 2019L)
  )
  d$career$first_season[d$career$playerId == "30"] <- 2018L
  d$career$seasons[d$career$playerId == "30"] <- 3L
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  ann <- out[out$playerId == "30", ]
  expect_false(ann$draft_eligible[ann$season == 2019L])
  expect_true(ann$draft_eligible[ann$season == 2020L])
  expect_equal(ann$eligible_season_index[ann$season == 2020L], 1L)
})

test_that("drafted labels land only on the draft-season row", {
  d <- make_inputs()
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  ward <- out[out$playerId == "10", ]
  expect_true(ward$outcome_drafted_next_draft[ward$draft_year == 2025L])
  expect_false(ward$outcome_drafted_next_draft[ward$draft_year == 2024L])
  expect_equal(
    ward$outcome_draft_round_next_draft[ward$draft_year == 2025L],
    1L
  )
  expect_equal(ward$outcome_draft_pick_next_draft[ward$draft_year == 2025L], 1L)
  expect_equal(
    ward$outcome_draft_round_group_next_draft[ward$draft_year == 2025L],
    "round_1"
  )
  expect_equal(
    ward$outcome_national_football_league_entry_type_next_draft[
      ward$draft_year == 2025L
    ],
    "drafted_round_1"
  )
  # Pre-draft rows: undrafted so far.
  expect_equal(
    ward$outcome_draft_round_group_next_draft[ward$draft_year == 2024L],
    "undrafted"
  )
})

test_that("UDFA entry is name-guarded and mutually exclusive with drafted", {
  d <- make_inputs()
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  allen <- out[out$playerId == "20", ]
  expect_true(allen$outcome_signed_undrafted_free_agent_next_draft[
    allen$draft_year == 2018L
  ])
  expect_false(allen$outcome_signed_undrafted_free_agent_next_draft[
    allen$draft_year == 2017L
  ])
  expect_true(allen$outcome_national_football_league_entry_next_draft[
    allen$draft_year == 2018L
  ])
  expect_equal(
    allen$outcome_national_football_league_entry_type_next_draft[
      allen$draft_year == 2018L
    ],
    "undrafted_free_agent"
  )
  # The entry-year success labels.
  expect_true(allen$outcome_made_roster_entry_year[allen$draft_year == 2018L])
  expect_equal(
    allen$outcome_rookie_games_entry_year[allen$draft_year == 2018L],
    3L
  )
  expect_true(is.na(allen$outcome_made_roster_entry_year[
    allen$draft_year == 2017L
  ]))
  # A drafted player never gets signed_undrafted_free_agent.
  ward <- out[out$playerId == "10", ]
  expect_true(all(
    is.na(ward$outcome_signed_undrafted_free_agent_next_draft) |
      !ward$outcome_signed_undrafted_free_agent_next_draft
  ))
  # Fixed horizon: Kyle entered at d = 2018, so k = 1 marks the 2018 row.
  expect_true(allen$outcome_national_football_league_entry_by_next_draft_plus_k[
    allen$draft_year == 2018L
  ])
})

test_that("an undrafted player with no roster match is FALSE, not NA", {
  d <- make_inputs()
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  # Ann Ex: observed, undrafted, no NFL link anywhere. The dict says
  # "else 0 (NA when censored)" — NA here would silently shrink naive
  # prevalence denominators (mean(na.rm = TRUE) reads 35% instead of 4.7%).
  ann <- out[out$playerId == "30", ]
  expect_false(is.na(ann$outcome_signed_undrafted_free_agent_next_draft))
  expect_false(ann$outcome_signed_undrafted_free_agent_next_draft)
  # Drafted players are FALSE by mutual exclusivity, not NA either.
  ward <- out[out$playerId == "10", ]
  expect_true(all(!is.na(ward$outcome_signed_undrafted_free_agent_next_draft)))
  expect_false(any(
    ward$outcome_signed_undrafted_free_agent_next_draft %in% TRUE
  ))
  expect_false(is.na(ward$outcome_signed_undrafted_free_agent_next_draft[
    ward$draft_year == 2025L
  ]))
  # Censoring remains the only source of NA.
  c_out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    last_complete_draft = 2024L
  )
  expect_true(is.na(c_out$outcome_signed_undrafted_free_agent_next_draft[
    c_out$playerId == "10" & c_out$draft_year == 2025L
  ]))
})

test_that("an ambiguous name match yields no UDFA label", {
  d <- make_inputs()
  # Two distinct gsis_ids share Kyle Allen's normalized name: no guess.
  d$nfl_rosters <- ps(
    gsis_id = c("00-2", "00-9"),
    player_name = c("Kyle Allen", "Kyle Allen"),
    season = c(2018L, 2018L),
    rookie_year = c(2018L, 2018L)
  )
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  allen <- out[out$playerId == "20", ]
  expect_true(all(
    is.na(allen$outcome_signed_undrafted_free_agent_next_draft) |
      !allen$outcome_signed_undrafted_free_agent_next_draft
  ))
  expect_false(any(
    allen$outcome_national_football_league_entry_next_draft %in% TRUE
  ))
  expect_equal(
    unique(allen$outcome_national_football_league_entry_type_next_draft),
    "none"
  )
})

test_that("administrative right-censoring NA's outcomes instead of zeroing", {
  d <- make_inputs()
  # Draft 2025 is not yet complete.
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    last_complete_draft = 2024L
  )
  ward <- out[out$playerId == "10", ]
  expect_false(ward$outcome_observed_next_draft[ward$draft_year == 2025L])
  expect_true(is.na(ward$outcome_drafted_next_draft[ward$draft_year == 2025L]))
  expect_true(is.na(ward$outcome_national_football_league_entry_next_draft[
    ward$draft_year == 2025L
  ]))
  expect_equal(ward$status_end_of_season[ward$draft_year == 2025L], "censored")
  # Earlier rows stay observed.
  expect_true(ward$outcome_observed_next_draft[ward$draft_year == 2024L])
})

test_that("survival bookkeeping: statuses, event time, no silent fan-out", {
  d <- make_inputs()
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  ward <- out[out$playerId == "10", ]
  # Cam enters at draft 2025: years_to_national_football_league_entry = 2025 - 2021 = 4.
  expect_true(all(ward$national_football_league_entry_event))
  expect_equal(unique(ward$years_to_national_football_league_entry), 4L)
  expect_equal(
    ward$status_end_of_season,
    c(
      "continuing",
      "continuing",
      "drafted"
    )
  )
  # Kyle never drafted in the fixture? He IS a UDFA (roster match), so his
  # final-season row IS the entry row: signed_undrafted_free_agent, not final_roster_season_without_national_football_league_entry.
  allen <- out[out$playerId == "20", ]
  expect_equal(
    allen$status_end_of_season,
    c("continuing", "signed_undrafted_free_agent")
  )
  # Censored event time: last observed draft year 2018 - hs 2014 = 4.
  expect_equal(unique(allen$years_to_national_football_league_entry), 4L)
  expect_true(all(allen$national_football_league_entry_event))
  # Ann: single final season, undrafted, no NFL link — final_roster_season_without_national_football_league_entry.
  expect_equal(
    out$status_end_of_season[out$playerId == "30"],
    "final_roster_season_without_national_football_league_entry"
  )
  expect_false(any(duplicated(out[c("playerId", "season")])))
})

# ---- label fixes (#99) --------------------------------------------------------

run_outcomes <- function(d, ...) {
  build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    last_complete_draft = 2025L,
    ...
  )
}

test_that("a draft after a final season with no stat line lands on the last stat row", {
  d <- make_inputs()
  # Wynn: stat lines 2014-2016, on the roster in 2017 without one, drafted
  # 2018. No row has draft_year 2018, so the pick lands on the 2016 row.
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "40", player = "Isaiah Wynn", season = 2014:2016)
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "40", last_season = 2017L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "40",
      year = 2018L,
      round = 1L,
      overall = 23L,
      gsis_id = "00-4"
    )
  )
  out <- run_outcomes(d)
  wynn <- out[out$playerId == "40", ]
  expect_equal(wynn$outcome_drafted_next_draft, c(FALSE, FALSE, TRUE))
  expect_equal(wynn$outcome_draft_round_next_draft[3], 1L)
  expect_equal(
    wynn$status_end_of_season,
    c("continuing", "continuing", "drafted")
  )
  expect_true(all(wynn$national_football_league_entry_event))
})

test_that("an undrafted signing after a no-stat final season lands on the last stat row", {
  d <- make_inputs()
  # Bushman: stat lines 2018-2019, injured through 2020, signed 2021.
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "50", player = "Matt Bushman", season = 2018:2019)
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "50", last_season = 2020L)
  )
  d$nfl_rosters <- dplyr::bind_rows(
    d$nfl_rosters,
    ps(gsis_id = "00-5", player_name = "Matt Bushman", season = 2021L)
  )
  out <- run_outcomes(d)
  bush <- out[out$playerId == "50", ]
  expect_equal(
    bush$outcome_signed_undrafted_free_agent_next_draft,
    c(FALSE, TRUE)
  )
  expect_equal(
    bush$status_end_of_season,
    c("continuing", "signed_undrafted_free_agent")
  )
})

test_that("an entry after the completeness cutoff stays censored, not flagged", {
  d <- make_inputs()
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "40", player = "Isaiah Wynn", season = 2023L)
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "40", last_season = 2024L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "40",
      year = 2026L,
      round = 1L,
      overall = 23L,
      gsis_id = "00-4"
    )
  )
  out <- run_outcomes(d)
  # The outcome after his last season is decided in 2026, past the cutoff.
  wynn <- out[out$playerId == "40", ]
  expect_false(wynn$outcome_observed_next_draft)
  expect_true(is.na(wynn$outcome_drafted_next_draft))
  expect_equal(wynn$status_end_of_season, "censored")
})

test_that("a pick on an id outside the population links by name and school", {
  d <- make_inputs()
  d$ps_pop <- dplyr::bind_rows(
    dplyr::mutate(d$ps_pop, team = "Elsewhere"),
    ps(
      playerId = "60",
      player = "Zay Jones",
      season = 2015:2016,
      team = "East Carolina"
    )
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "60", last_season = 2016L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    dplyr::mutate(d$picks_nfl, name = "Cam Ward", collegeTeam = "Miami"),
    # The pick carries a different CFBD id than the stat line.
    ps(
      playerId = "999",
      year = 2017L,
      round = 2L,
      overall = 37L,
      gsis_id = "00-6",
      name = "Zay Jones",
      collegeTeam = "East Carolina"
    )
  )
  # The name guard would also find him on a roster: drafted must win.
  d$nfl_rosters <- dplyr::bind_rows(
    d$nfl_rosters,
    ps(gsis_id = "00-6", player_name = "Zay Jones", season = 2017L)
  )
  out <- run_outcomes(d)
  zay <- out[out$playerId == "60", ]
  expect_equal(zay$outcome_drafted_next_draft, c(FALSE, TRUE))
  expect_equal(zay$outcome_draft_pick_next_draft[2], 37L)
  expect_false(any(zay$outcome_signed_undrafted_free_agent_next_draft))
  expect_equal(unique(zay$gsis_id), "00-6")
})

test_that("the name+school fallback skips a pick with two candidates", {
  d <- make_inputs()
  d$ps_pop <- dplyr::bind_rows(
    dplyr::mutate(d$ps_pop, team = "Elsewhere"),
    ps(
      playerId = c("60", "61"),
      player = "Zay Jones",
      season = 2016L,
      team = "East Carolina"
    )
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = c("60", "61"), last_season = 2016L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    dplyr::mutate(d$picks_nfl, name = "Cam Ward", collegeTeam = "Miami"),
    ps(
      playerId = "999",
      year = 2017L,
      round = 2L,
      overall = 37L,
      gsis_id = "00-6",
      name = "Zay Jones",
      collegeTeam = "East Carolina"
    )
  )
  out <- run_outcomes(d)
  expect_false(any(out$outcome_drafted_next_draft[
    out$playerId %in% c("60", "61")
  ]))
})

test_that("the UDFA guard never links a drafted player's gsis or an NFL debut during college", {
  d <- make_inputs()
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    # A namesake of a drafted player (Cam Ward, gsis 00-1, drafted 2025).
    ps(playerId = "70", player = "Cam Ward", season = 2022:2024),
    # A namesake already on an NFL roster while still playing college.
    ps(playerId = "80", player = "John Johnson", season = 2015:2017)
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = c("70", "80"), last_season = c(2024L, 2017L))
  )
  d$nfl_rosters <- dplyr::bind_rows(
    d$nfl_rosters,
    ps(gsis_id = "00-8", player_name = "John Johnson", season = 2017:2018)
  )
  out <- run_outcomes(d)
  # "Cam Ward" now has two candidate ids in the population: the real one
  # keeps his pick, the namesake gets nothing.
  expect_false(any(out$outcome_signed_undrafted_free_agent_next_draft[
    out$playerId == "70"
  ]))
  expect_true(all(is.na(out$gsis_id[out$playerId == "70"])))
  expect_false(any(out$outcome_signed_undrafted_free_agent_next_draft[
    out$playerId == "80"
  ]))
  expect_false(any(out$national_football_league_entry_event[
    out$playerId == "80"
  ]))
  expect_true(any(out$outcome_drafted_next_draft[out$playerId == "10"]))
})

test_that("contract_outcomes passes the fixture and catches a lost entry row", {
  skip_if_not_installed("pointblank")
  d <- make_inputs()
  out <- run_outcomes(d)
  expect_true(pointblank::all_passed(
    contract_outcomes(out, d$ps_pop, d$picks_nfl, stop_on_fail = FALSE)
  ))
  # An entrant whose entry row was lost.
  bad <- out
  bad$outcome_signed_undrafted_free_agent_next_draft[
    bad$playerId == "20"
  ] <- FALSE
  bad$outcome_national_football_league_entry_next_draft[
    bad$playerId == "20"
  ] <- FALSE
  bad$outcome_made_roster_entry_year[bad$playerId == "20"] <- NA
  expect_false(pointblank::all_passed(
    contract_outcomes(bad, d$ps_pop, d$picks_nfl, stop_on_fail = FALSE)
  ))
  # A UDFA carrying a drafted player's gsis.
  bad2 <- out
  bad2$gsis_id[bad2$playerId == "20"] <- "00-1"
  expect_false(pointblank::all_passed(
    contract_outcomes(bad2, d$ps_pop, d$picks_nfl, stop_on_fail = FALSE)
  ))
})

test_that("a pick years after the last college season is not a late entry", {
  d <- make_inputs()
  # A recycled id: stat lines end in 2014, a pick on the same id in 2020.
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "90", player = "Re Used", season = 2013:2014)
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "90", last_season = 2014L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "90",
      year = 2020L,
      round = 5L,
      overall = 150L,
      gsis_id = "00-9"
    )
  )
  out <- run_outcomes(d)
  expect_false(any(out$outcome_drafted_next_draft[out$playerId == "90"]))
  expect_false(any(out$national_football_league_entry_event[
    out$playerId == "90"
  ]))
})

# ---- roster population (#102) -------------------------------------------------

roster_inputs <- function() {
  d <- make_inputs()
  # Cam Ward is on a roster from 2021, a season with no stat line; a lineman
  # (40) is on rosters 2019-2022 with no stat line at all and drafted 2023.
  d$roster <- ps(
    playerId = c(rep("10", 4), "20", "20", "30", rep("40", 4)),
    season = c(2021:2024, 2016:2017, 2020L, 2019:2022),
    team = c(
      rep("Miami", 4),
      rep("Texas A&M", 2),
      "Toledo",
      rep("Iowa", 4)
    )
  )
  d$career <- dplyr::bind_rows(
    dplyr::mutate(
      d$career,
      first_season = c(2021L, 2016L, 2020L),
      seasons = c(4L, 2L, 1L)
    ),
    ps(
      playerId = "40",
      seasons = 4L,
      first_season = 2019L,
      last_season = 2022L,
      teams = 1L,
      gap_seasons = 0L,
      transfers = 0L
    )
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "40",
      year = 2023L,
      round = 3L,
      overall = 70L,
      gsis_id = "00-4",
      name = "Big Lineman",
      collegeTeam = "Iowa"
    )
  )
  d$picks_nfl$name[1] <- "Cam Ward"
  d$picks_nfl$collegeTeam[1] <- "Miami"
  d$team_season <- ps(
    team = c(rep("Miami", 4), rep("Texas A&M", 2), "Toledo", rep("Iowa", 4)),
    season = c(2021:2024, 2016:2017, 2020L, 2019:2022),
    tier = c(3L, 3L, 3L, 3L, 3L, 3L, 2L, 3L, 3L, 3L, 3L),
    tier_label = c(rep("Power", 6), "Group of 5", rep("Power", 4))
  )
  d
}

run_roster <- function(d, ...) {
  build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    roster = d$roster,
    team_season = d$team_season,
    last_complete_draft = 2025L,
    ...
  )
}

test_that("the roster backbone keeps every roster player-season, flagged by stat line", {
  d <- roster_inputs()
  out <- run_roster(d)
  expect_equal(nrow(out), 11L)
  expect_equal(
    nrow(out),
    nrow(outcomes_backbone(d$ps_pop, d$roster, d$career))
  )
  ward <- out[out$playerId == "10", ]
  expect_equal(ward$season, 2021:2024)
  expect_equal(ward$has_stat_line, c(FALSE, TRUE, TRUE, TRUE))
  lineman <- out[out$playerId == "40", ]
  expect_false(any(lineman$has_stat_line))
  expect_equal(lineman$tier, rep(3L, 4))
  expect_equal(unique(out$tier_label[out$playerId == "30"]), "Group of 5")
})

test_that("a drafted player with no stat line has his drafted row", {
  d <- roster_inputs()
  out <- run_roster(d)
  lineman <- out[out$playerId == "40", ]
  expect_equal(lineman$outcome_drafted_next_draft, c(FALSE, FALSE, FALSE, TRUE))
  expect_equal(lineman$draft_year[lineman$outcome_drafted_next_draft], 2023L)
  expect_equal(lineman$status_end_of_season[4], "drafted")
  # The pick's name stands in for the missing stat-line name.
  expect_equal(unique(lineman$player), "Big Lineman")
})

test_that("each player's first roster season is carried and flagged", {
  d <- roster_inputs()
  out <- run_roster(d)
  ward <- out[out$playerId == "10", ]
  expect_equal(unique(ward$first_roster_season), 2021L)
  expect_equal(ward$is_first_roster_season, c(TRUE, FALSE, FALSE, FALSE))
  expect_false(anyNA(out$is_first_roster_season))
})

test_that("a drafted row's draft_year is the draft it records", {
  d <- roster_inputs()
  # Off the roster after 2019, drafted in 2021: the pick lands on the 2019
  # row, and that row's draft and eligibility clock describe the 2021 draft.
  d$roster <- dplyr::bind_rows(
    d$roster,
    ps(playerId = "50", season = 2018:2019, team = "Iowa")
  )
  d$team_season <- dplyr::bind_rows(
    d$team_season,
    ps(team = "Iowa", season = 2018L, tier = 3L, tier_label = "Power")
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "50", first_season = 2018L, last_season = 2019L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "50",
      year = 2021L,
      round = 1L,
      overall = 15L,
      gsis_id = "00-5"
    )
  )
  out <- run_roster(d)
  late <- out[out$playerId == "50", ]
  expect_equal(late$outcome_drafted_next_draft, c(FALSE, TRUE))
  expect_equal(late$draft_year, c(2019L, 2021L))
  # Imputed clock: first roster season 2018; 2021 - 2018 = 3.
  expect_equal(late$years_since_high_school_graduation[2], 3L)
  expect_true(late$draft_eligible[2])
})

test_that("contract_outcomes checks the roster grain and the tier", {
  skip_if_not_installed("pointblank")
  d <- roster_inputs()
  out <- run_roster(d)
  ok <- function(x) {
    pointblank::all_passed(contract_outcomes(
      x,
      d$ps_pop,
      d$picks_nfl,
      roster = d$roster,
      career = d$career,
      stop_on_fail = FALSE
    ))
  }
  expect_true(ok(out))
  # A lost roster-only row is silent join loss.
  expect_false(ok(out[!(out$playerId == "40" & out$season == 2019L), ]))
  # A missing tier fails rather than defaulting.
  bad <- out
  bad$tier[1] <- NA
  expect_false(ok(bad))
  # A drafted row whose draft_year is not the pick's year.
  bad2 <- out
  bad2$draft_year[
    bad2$playerId == "40" & bad2$outcome_drafted_next_draft
  ] <- 2022L
  bad2$years_since_high_school_graduation <- bad2$draft_year -
    bad2$high_school_graduation_year
  bad2$draft_eligible <- bad2$years_since_high_school_graduation >=
    bad2$min_years_since_high_school_graduation
  expect_false(ok(bad2))
})

test_that("a pick after roster-only final seasons lands on the last roster row", {
  d <- roster_inputs()
  # Kenyon Green's shape: a stat line in 2019, on the roster without one in
  # 2020-2021, drafted 2022.
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "55", player = "Kenyon Green", season = 2019L)
  )
  d$roster <- dplyr::bind_rows(
    d$roster,
    ps(playerId = "55", season = 2019:2021, team = "Iowa")
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "55", first_season = 2019L, last_season = 2021L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "55",
      year = 2022L,
      round = 1L,
      overall = 15L,
      gsis_id = "00-55"
    )
  )
  out <- run_roster(d)
  green <- out[out$playerId == "55", ]
  expect_equal(green$has_stat_line, c(TRUE, FALSE, FALSE))
  expect_equal(green$outcome_drafted_next_draft, c(FALSE, FALSE, TRUE))
  expect_equal(green$draft_year, 2020:2022)
})

test_that("a censored roster-only row carries NA outcomes, never 0", {
  d <- roster_inputs()
  d$roster <- dplyr::bind_rows(
    d$roster,
    ps(playerId = "65", season = 2024:2025, team = "Iowa")
  )
  d$team_season <- dplyr::bind_rows(
    d$team_season,
    ps(team = "Iowa", season = 2023:2025, tier = 3L, tier_label = "Power")
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "65", first_season = 2024L, last_season = 2025L)
  )
  out <- run_roster(d)
  late <- out[out$playerId == "65" & out$season == 2025L, ]
  expect_false(late$has_stat_line)
  expect_false(late$outcome_observed_next_draft)
  expect_true(is.na(late$outcome_drafted_next_draft))
  expect_true(is.na(late$outcome_signed_undrafted_free_agent_next_draft))
  expect_equal(late$status_end_of_season, "censored")
})

test_that("a debut while the roster still lists the player lands on his row before it", {
  d <- roster_inputs()
  # Justin Hall's shape: rosters in 2018, 2019 and (lagging) 2022; signed
  # undrafted and on an NFL roster in 2022.
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "75", player = "Justin Hall", season = 2019L)
  )
  d$roster <- dplyr::bind_rows(
    d$roster,
    ps(playerId = "75", season = c(2018L, 2019L, 2022L), team = "Iowa")
  )
  d$team_season <- dplyr::bind_rows(
    d$team_season,
    ps(team = "Iowa", season = 2018L, tier = 3L, tier_label = "Power")
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "75", first_season = 2018L, last_season = 2022L)
  )
  d$nfl_rosters <- dplyr::bind_rows(
    d$nfl_rosters,
    ps(gsis_id = "00-75", player_name = "Justin Hall", season = 2022L)
  )
  out <- run_roster(d)
  hall <- out[out$playerId == "75", ]
  expect_equal(
    hall$outcome_signed_undrafted_free_agent_next_draft,
    c(FALSE, TRUE, FALSE)
  )
  expect_equal(hall$draft_year[2], 2022L)
  expect_equal(
    sum(hall$outcome_national_football_league_entry_next_draft %in% TRUE),
    1L
  )
})

test_that("a roster-only player is named from the roster and can sign undrafted", {
  d <- roster_inputs()
  # An undrafted lineman with no stat line, on the roster 2020-2021 and on an
  # NFL roster in 2022: only the roster carries his name.
  d$roster <- dplyr::bind_rows(
    dplyr::mutate(
      d$roster,
      first_name = NA_character_,
      last_name = NA_character_
    ),
    ps(
      playerId = "85",
      season = 2020:2021,
      team = "Iowa",
      first_name = "Lane",
      last_name = "Tackle"
    )
  )
  d$team_season <- dplyr::bind_rows(
    d$team_season,
    ps(team = "Iowa", season = 2020:2021, tier = 3L, tier_label = "Power") |>
      dplyr::filter(
        !.data$season %in% d$team_season$season[d$team_season$team == "Iowa"]
      )
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(playerId = "85", first_season = 2020L, last_season = 2021L)
  )
  d$nfl_rosters <- dplyr::bind_rows(
    d$nfl_rosters,
    ps(gsis_id = "00-85", player_name = "Lane Tackle", season = 2022L)
  )
  out <- run_roster(d)
  lane <- out[out$playerId == "85", ]
  expect_equal(unique(lane$player), "Lane Tackle")
  expect_equal(
    lane$outcome_signed_undrafted_free_agent_next_draft,
    c(FALSE, TRUE)
  )
  # A stat-line name still wins over the roster's.
  expect_equal(unique(out$player[out$playerId == "10"]), "Cam Ward")
})

test_that("a pick links through a nickname or spelling variant, never a different first name", {
  d <- roster_inputs()
  # Picks on other CFBD ids whose names differ from the college name.
  add_player <- function(d, id, name, team, seasons) {
    d$ps_pop <- dplyr::bind_rows(
      d$ps_pop,
      ps(playerId = id, player = name, season = seasons, team = team)
    )
    d$roster <- dplyr::bind_rows(
      d$roster,
      ps(playerId = id, season = seasons, team = team)
    )
    d$team_season <- dplyr::bind_rows(
      d$team_season,
      ps(team = team, season = seasons, tier = 3L, tier_label = "Power")
    ) |>
      dplyr::distinct(.data$team, .data$season, .keep_all = TRUE)
    d$career <- dplyr::bind_rows(
      d$career,
      ps(playerId = id, first_season = min(seasons), last_season = max(seasons))
    )
    d
  }
  d$ps_pop <- dplyr::mutate(d$ps_pop, team = "Elsewhere")
  d <- add_player(d, "91", "Mitch Trubisky", "North Carolina", 2014:2016)
  d <- add_player(d, "92", "Maurice Hurst", "Michigan", 2016:2017)
  d <- add_player(d, "93", "Dawuane Smoot", "Illinois", 2015:2016)
  d <- add_player(d, "94", "Devon Smith", "Penn State", 2013:2014)
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = c("901", "902", "903", "904"),
      year = c(2017L, 2018L, 2017L, 2015L),
      round = c(1L, 5L, 3L, 2L),
      overall = c(2L, 140L, 68L, 34L),
      gsis_id = c("00-91", "00-92", "00-93", "00-94"),
      name = c(
        "Mitchell Trubisky",
        "Mo Hurst",
        "Dawaune Smoot",
        "Donovan Smith"
      ),
      collegeTeam = c("North Carolina", "Michigan", "Illinois", "Penn State")
    )
  )
  out <- run_roster(d)
  drafted <- function(id) {
    any(out$outcome_drafted_next_draft[out$playerId == id] %in% TRUE)
  }
  expect_true(drafted("91"))
  expect_true(drafted("92"))
  expect_true(drafted("93"))
  # Donovan and Devon share a surname, a school and an initial: not one person.
  expect_false(drafted("94"))
})

# ---- transfer ids folded into one person (#187) --------------------------------

# Bo Nix: CFBD id 60 at Auburn (2019-2021, the recruiting record), id 61 at
# Oregon (2022-2023, the pick).
nix_inputs <- function() {
  d <- roster_inputs()
  d$ps_pop <- dplyr::bind_rows(
    d$ps_pop,
    ps(playerId = "60", player = "Bo Nix", season = 2019:2021),
    ps(playerId = "61", player = "Bo Nix", season = 2022:2023)
  )
  d$roster <- dplyr::bind_rows(
    d$roster,
    ps(playerId = "60", season = 2019:2021, team = "Auburn"),
    ps(playerId = "61", season = 2022:2023, team = "Oregon")
  )
  d$career <- dplyr::bind_rows(
    d$career,
    ps(
      playerId = c("60", "61"),
      first_season = c(2019L, 2022L),
      last_season = c(2021L, 2023L)
    )
  )
  d$recruiting <- dplyr::bind_rows(
    d$recruiting,
    ps(playerId = "60", recruit_name = "Bo Nix", hs_class = 2019L)
  )
  d$picks_nfl <- dplyr::bind_rows(
    d$picks_nfl,
    ps(
      playerId = "61",
      year = 2024L,
      round = 1L,
      overall = 12L,
      gsis_id = "00-6",
      name = "Bo Nix",
      collegeTeam = "Oregon"
    )
  )
  d$nfl_rosters <- dplyr::bind_rows(
    d$nfl_rosters,
    ps(gsis_id = "00-6", player_name = "Bo Nix", season = 2024L)
  )
  d$team_season <- dplyr::bind_rows(
    d$team_season,
    ps(
      team = c(rep("Auburn", 3), rep("Oregon", 2)),
      season = 2019:2023,
      tier = 3L,
      tier_label = "Power"
    )
  )
  d$id_links <- ps(playerId = "60", linked_id = "61", gap_seasons = 0L)
  d
}

test_that("a transfer's earlier id carries his NFL outcome (Bo Nix at Auburn)", {
  d <- nix_inputs()
  before <- run_roster(d)
  auburn <- before[before$playerId == "60", ]
  expect_false(any(auburn$national_football_league_entry_event))
  expect_equal(
    auburn$status_end_of_season[3],
    "final_roster_season_without_national_football_league_entry"
  )

  out <- run_roster(d, id_links = d$id_links)
  expect_equal(nrow(out), nrow(before))
  nix <- out[out$person_identifier == "61", ]
  # Each row keeps its own CFBD id; the person spans both.
  expect_equal(nix$playerId, c(rep("60", 3), rep("61", 2)))
  expect_equal(nix$season, 2019:2023)
  expect_true(all(nix$national_football_league_entry_event))
  expect_equal(unique(nix$gsis_id), "00-6")
  expect_equal(unique(nix$first_roster_season), 2019L)
  # Auburn's recruiting class dates the clock for his Oregon seasons too.
  expect_equal(unique(nix$high_school_graduation_year), 2019L)
  expect_false(any(nix$high_school_graduation_year_imputed))
  expect_equal(
    nix$status_end_of_season,
    c(rep("continuing", 4), "drafted")
  )
  expect_equal(
    nix$outcome_drafted_next_draft,
    c(FALSE, FALSE, FALSE, FALSE, TRUE)
  )
  expect_equal(unique(nix$years_to_national_football_league_entry), 5L)
  # Everyone else is their own person, labels unchanged.
  others <- out[!out$playerId %in% c("60", "61"), ]
  expect_equal(others$person_identifier, others$playerId)
  expect_equal(others, before[!before$playerId %in% c("60", "61"), ])
})

test_that("contract_outcomes passes folded ids and checks the person grain", {
  skip_if_not_installed("pointblank")
  d <- nix_inputs()
  out <- run_roster(d, id_links = d$id_links)
  ok <- function(x) {
    pointblank::all_passed(contract_outcomes(
      x,
      d$ps_pop,
      d$picks_nfl,
      roster = d$roster,
      career = d$career,
      stop_on_fail = FALSE
    ))
  }
  expect_true(ok(out))
  # Two rows of one person in one season.
  bad <- out
  bad$season[bad$playerId == "60" & bad$season == 2021L] <- 2022L
  expect_false(ok(bad))
})

test_that("links that would put one person on two rows in a season abort", {
  d <- nix_inputs()
  d$id_links <- ps(playerId = "60", linked_id = "10", gap_seasons = 0L)
  d$roster$season[d$roster$playerId == "60"] <- 2021:2023
  d$ps_pop$season[d$ps_pop$playerId == "60"] <- 2021:2023
  expect_error(run_roster(d, id_links = d$id_links))
})

# declared_early (feature F28, decision 0072) ---------------------------------

test_that("declared_early marks the declaration draft and stays NA outside coverage", {
  d <- make_inputs()
  # Ward (id 10) declared for the 2025 draft; an unmatched row contributes
  # nothing; one declaration outside the population is simply absent.
  declarations <- ps(
    name = c("Cam Ward", "Ghost Player", "Kyle Allen"),
    school = c("Miami", "Nowhere", "Texas A&M"),
    playerId = c("10", NA, "20"),
    draft_year = c(2025L, 2025L, 2018L)
  )
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    declarations = declarations
  )
  # Coverage is the declarations' span 2018-2025. Ward's rows: 2023 (draft
  # 2024) FALSE, 2024 (draft 2025) TRUE. Kyle Allen: 2017 row (draft 2018) TRUE.
  ward <- out[out$playerId == "10", ]
  expect_true(ward$declared_early[ward$season == 2024L])
  expect_false(ward$declared_early[ward$season == 2023L])
  allen <- out[out$playerId == "20", ]
  expect_true(allen$declared_early[allen$season == 2017L])
  # Ann Ex's row (draft 2021) is in coverage and observed -> FALSE, not NA.
  ex <- out[out$playerId == "30", ]
  expect_false(ex$declared_early)
})

test_that("declared_early is NA without declarations and outside the covered years", {
  d <- make_inputs()
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season
  )
  expect_true(all(is.na(out$declared_early)))
  # A declaration window that stops short of a row's draft year leaves NA.
  declarations <- ps(playerId = "10", draft_year = 2025L)
  late <- d$ps_pop |>
    dplyr::add_row(playerId = "40", player = "Old Guy", season = 2025L)
  career2 <- d$career |>
    dplyr::add_row(
      playerId = "40",
      seasons = 1L,
      first_season = 2025L,
      last_season = 2025L,
      teams = 1L,
      gap_seasons = 0L,
      transfers = 0L
    )
  out2 <- build_outcomes(
    late,
    career2,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    roster = NULL,
    declarations = declarations
  )
  old <- out2[out2$playerId == "40", ]
  # 2026 draft is outside the covered 2025..2025 window -> NA.
  expect_true(is.na(old$declared_early))
})

test_that("the declaration checks pass on the real shape and fail on a bogus row", {
  d <- make_inputs()
  declarations <- ps(playerId = c("10", "20"), draft_year = c(2025L, 2018L))
  out <- build_outcomes(
    d$ps_pop,
    d$career,
    d$recruiting,
    d$picks_nfl,
    d$nfl_rosters,
    d$statistic_player_season,
    declarations = declarations
  )
  expect_true(pointblank::all_passed(contract_outcomes(
    out,
    d$ps_pop,
    d$picks_nfl,
    declarations = declarations,
    stop_on_fail = FALSE
  )))
  bogus <- out
  bogus$declared_early[bogus$playerId == "30"] <- TRUE
  expect_false(pointblank::all_passed(contract_outcomes(
    bogus,
    d$ps_pop,
    d$picks_nfl,
    declarations = declarations,
    stop_on_fail = FALSE
  )))
  gap <- out
  gap$declared_early[gap$playerId == "30"] <- NA
  expect_false(pointblank::all_passed(contract_outcomes(
    gap,
    d$ps_pop,
    d$picks_nfl,
    declarations = declarations,
    stop_on_fail = FALSE
  )))
})

test_that("eligibility_clock matches the grouped cumulative count", {
  d <- tibble::tibble(
    playerId = c("b", "a", "b", "a", "c", "b", "a"),
    season = c(2021L, 2019L, 2020L, 2020L, 2020L, 2019L, 2021L),
    draft_eligible = c(TRUE, FALSE, TRUE, TRUE, FALSE, FALSE, TRUE)
  )
  want <- dplyr::mutate(
    d,
    eligible_season_index = dplyr::if_else(
      draft_eligible,
      cumsum(draft_eligible),
      NA_integer_
    ),
    first_eligible_season = dplyr::first(season[draft_eligible]),
    .by = "playerId"
  )
  expect_identical(eligibility_clock(d), want)
  # A missing flag takes the grouped path and gives the same answer.
  d$draft_eligible[3] <- NA
  want_na <- dplyr::mutate(
    d,
    eligible_season_index = dplyr::if_else(
      draft_eligible,
      cumsum(draft_eligible),
      NA_integer_
    ),
    first_eligible_season = dplyr::first(season[draft_eligible]),
    .by = "playerId"
  )
  expect_identical(eligibility_clock(d), want_na)
})
