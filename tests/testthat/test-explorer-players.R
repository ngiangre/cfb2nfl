test_that("explorer_positions lists headline stats for every group", {
  defs <- explorer_positions()
  expect_setequal(
    unique(defs$pos),
    c("QB", "RB", "WR", "TE", "OL", "DL", "LB", "DB", "ST")
  )
  # The line has no box-score stat; it is ranked on roster weight and height.
  expect_equal(defs$category[defs$pos == "OL"], c("roster", "roster"))
  expect_true(all(defs$group %in% position_group_levels()))
  # Keys are unique within a group; a key means the same stat everywhere.
  expect_equal(anyDuplicated(defs[c("pos", "key")]), 0L)
  same <- dplyr::distinct(defs, .data$key, .data$category, .data$stat_type)
  expect_equal(anyDuplicated(same$key), 0L)
  expect_equal(defs$key[defs$pos == "QB"][[1]], "passing_yds")
})

test_that("explorer_player_groups fills an unrecorded position from the nearest season", {
  g <- explorer_player_groups(explorer_player_stats_fixture())
  expect_equal(g$group[g$playerId == "w1" & g$season == 2026L], "Receiver")
  expect_equal(g$group[g$playerId == "o1"], "Offensive line")
  # The position code is filled the same way ("?" is not a position).
  expect_equal(g$position[g$playerId == "w1" & g$season == 2026L], "WR")
  expect_equal(g$position[g$playerId == "o1"], "OT")
})

test_that("build_explorer_player_seasons attaches the roster jersey", {
  ps <- explorer_player_seasons_fixture()
  # The player-team-season roster row wins; a season without a roster row
  # falls back to any jersey the player wore that season.
  q <- ps[ps$player_id == "q1" & ps$season == 2025L, ]
  expect_equal(q$jersey, 7L)
  # A player absent from the roster has NA, and the column survives the
  # per-group write.
  paths <- write_explorer_players(ps, file.path(tempdir(), "explorer-test"))
  d <- arrow::read_parquet(paths[[1]])
  expect_true("jersey" %in% names(d))
  expect_type(d$jersey, "integer")
})

test_that("build_explorer_player_seasons ranks within group and season", {
  ps <- explorer_player_seasons_fixture()
  qb25 <- dplyr::filter(ps, .data$pos == "QB", .data$season == 2025L)
  expect_equal(nrow(qb25), 3L)
  pct <- setNames(qb25$passing_yds_pct, qb25$player_id)
  expect_equal(pct[["q1"]], 100L)
  expect_equal(pct[["q2"]], 0L)
  # Rate stats need 100 attempts: the backup keeps the value, not a rank.
  expect_equal(qb25$passing_ypa[qb25$player_id == "q2"], 7.5)
  expect_true(is.na(qb25$passing_ypa_pct[qb25$player_id == "q2"]))
  # Interceptions are reversed: fewer is better.
  int <- setNames(qb25$passing_int_pct, qb25$player_id)
  expect_gt(int[["q1"]], int[["q3"]])
  # A lone qualifier in a season sits at 100.
  q26 <- dplyr::filter(ps, .data$pos == "QB", .data$season == 2026L)
  expect_equal(q26$passing_yds_pct, 100L)
})

test_that("build_explorer_player_seasons keeps NFL linemen and every stat line", {
  ps <- explorer_player_seasons_fixture()
  # A lineman who never reached the NFL is not listed; one who did is, ranked
  # on roster weight among the NFL linemen of his season.
  expect_false("o1" %in% ps$player_id)
  o2 <- ps[ps$player_id == "o2", ]
  expect_equal(o2$season, c(2024L, 2025L))
  expect_equal(o2$pos, c("OL", "OL"))
  expect_equal(o2$name, c("Omar Tackle", "Omar Tackle"))
  expect_equal(o2$roster_weight, c(315, 315))
  expect_equal(o2$roster_weight_pct[o2$season == 2025L], 100L)
  expect_equal(ps$roster_weight_pct[ps$player_id == "o3"], 0L)
  expect_equal(o2$outcome, c("round_1", "round_1"))
  expect_equal(sort(unique(ps$pos)), c("OL", "QB", "WR"))
  w <- dplyr::filter(ps, .data$player_id == "w1")
  expect_equal(w$season, c(2025L, 2026L))
  expect_true(all(is.na(w$passing_yds)))
  expect_equal(w$position, c("WR", "WR"))
  # A drafted quarterback's roster season without a stat line is listed,
  # with no stats and his roster name.
  q3 <- ps[ps$player_id == "q3" & ps$season == 2024L, ]
  expect_equal(nrow(q3), 1L)
  expect_true(is.na(q3$passing_yds))
  expect_equal(q3$name, "Quade Other")
  expect_equal(q3$team, "Alabama")
})

test_that("build_explorer_player_seasons joins team id, tier and outcome", {
  ps <- explorer_player_seasons_fixture()
  q1 <- ps[ps$player_id == "q1" & ps$season == 2025L, ]
  expect_equal(q1$team_id, 1L)
  expect_equal(q1$tier, 3L)
  expect_equal(q1$outcome_label, "Still playing")
  # A D-II player has no team id and no outcome row: tier 1, no NFL.
  d2 <- ps[ps$player_id == "d2", ]
  expect_true(is.na(d2$team_id))
  expect_equal(d2$tier, 1L)
  expect_equal(d2$outcome, "none")
  expect_equal(d2$outcome_label, "No NFL")
})

test_that("build_explorer_player_outcomes orders drafted, UDFA, still playing", {
  career_end <- tibble::tibble(
    playerId = c("a", "b", "c", "d", "e"),
    first_season = 2019L,
    last_season = c(2022L, 2022L, 2026L, 2022L, 2022L),
    drafted = c(TRUE, FALSE, FALSE, FALSE, TRUE),
    signed_undrafted_free_agent = c(FALSE, TRUE, FALSE, FALSE, FALSE)
  )
  picks_nfl <- tibble::tibble(
    playerId = c("a", "a", "e"),
    year = c(2023L, 2018L, 2023L),
    round = c(2L, 1L, 5L),
    overall = c(40L, 3L, 150L),
    nflTeam = c("Chicago", "Old", "Denver")
  )
  out <- build_explorer_player_outcomes(career_end, picks_nfl, 2026L)
  expect_equal(
    out$outcome,
    c(
      "rounds_2_to_3",
      "undrafted_free_agent",
      "active",
      "none",
      "rounds_4_to_7"
    )
  )
  # The pick before the first season belongs to someone else (id reuse).
  expect_equal(
    out$outcome_label[[1]],
    "Drafted 2023, round 2, pick 40 (Chicago)"
  )
  # No signing detail passed: the label still names the route.
  expect_equal(out$outcome_label[[2]], "Signed as an undrafted free agent")
  expect_true(all(out$outcome %in% explorer_outcome_levels()$outcome))

  signings <- tibble::tibble(
    playerId = "b",
    udfa_season = 2023L,
    udfa_team = "Denver"
  )
  out <- build_explorer_player_outcomes(
    career_end,
    picks_nfl,
    2026L,
    udfa_signings = signings
  )
  expect_equal(
    out$outcome_label[[2]],
    "Signed as an undrafted free agent, 2023 (Denver)"
  )
  expect_equal(nrow(out), nrow(career_end))
})

test_that("build_explorer_player_outcomes never calls an unheld draft No NFL", {
  # f left college after 2025, but the 2026 draft is not in the data yet:
  # right-censored, so pending, not No NFL.
  career_end <- tibble::tibble(
    playerId = c("d", "f"),
    first_season = 2019L,
    last_season = c(2022L, 2025L),
    drafted = FALSE,
    signed_undrafted_free_agent = FALSE,
    right_censored = c(FALSE, TRUE)
  )
  picks_nfl <- tibble::tibble(
    playerId = character(),
    year = integer(),
    round = integer(),
    overall = integer(),
    nflTeam = character()
  )
  out <- build_explorer_player_outcomes(career_end, picks_nfl, 2026L)
  expect_equal(out$outcome, c("none", "active"))
  expect_equal(out$outcome_label[[2]], "Draft pending")
})

test_that("explorer_nfl_team_cities names each roster abbreviation by its picks", {
  picks_nfl <- tibble::tibble(
    gsis_id = c("g1", "g2", "g3", "g4", NA),
    year = c(2020L, 2020L, 2021L, 2016L, 2020L),
    nflTeam = c("Denver", "Denver", "Baltimore", "Oakland", "Chicago")
  )
  nfl_rosters <- tibble::tibble(
    gsis_id = c("g1", "g2", "g3", "g4", "g2"),
    season = c(2020L, 2020L, 2021L, 2016L, 2021L),
    # nflverse spells Baltimore two ways across seasons.
    nfl_team = c("DEN", "DEN", "BLT", "OAK", "CHI")
  )
  cities <- explorer_nfl_team_cities(picks_nfl, nfl_rosters)
  expect_equal(
    cities$city[match(c("DEN", "BLT", "OAK"), cities$nfl_team)],
    c("Denver", "Baltimore", "Oakland")
  )
  # Only the draft-year roster pairs an abbreviation with the pick's city.
  expect_false("CHI" %in% cities$nfl_team)
  expect_equal(anyDuplicated(cities$nfl_team), 0L)
})

test_that("explorer_udfa_signings dates and names each signing", {
  outcomes <- tibble::tibble(
    playerId = c("b", "b", "c", "d"),
    season = c(2021L, 2022L, 2022L, 2022L),
    gsis_id = c("gb", "gb", "gc", NA),
    outcome_signed_undrafted_free_agent_next_draft = c(
      FALSE,
      TRUE,
      FALSE,
      FALSE
    )
  )
  nfl_rosters <- tibble::tibble(
    gsis_id = c("gb", "gb", "gc"),
    season = c(2024L, 2023L, 2023L),
    nfl_team = c("CHI", "DEN", "KC")
  )
  cities <- tibble::tibble(nfl_team = "DEN", city = "Denver")
  s <- explorer_udfa_signings(outcomes, nfl_rosters, cities)
  # Only signed undrafted players; the first NFL roster season dates it.
  expect_equal(s$playerId, "b")
  expect_equal(s$udfa_season, 2023L)
  expect_equal(s$udfa_team, "Denver")
  # An abbreviation with no city stays as it is.
  s2 <- explorer_udfa_signings(outcomes, nfl_rosters, cities[0, ])
  expect_equal(s2$udfa_team, "DEN")
})

test_that("explorer outcome colours come from the card palette", {
  lv <- explorer_outcome_levels()
  ends <- ending_palette()
  expect_equal(
    lv$color[lv$outcome == "undrafted_free_agent"],
    unname(ends["Signed undrafted"])
  )
  expect_equal(
    lv$color[lv$outcome == "none"],
    unname(ends["Eligibility ended, undrafted"])
  )
  # Still playing is not an ending: a colour no card or position uses, so it
  # can't be read as No NFL.
  expect_false(
    lv$color[lv$outcome == "active"] %in% c(ends, position_palette())
  )
  # Round bands are shades of drafted green, round 1 darkest.
  drafted <- lv$color[lv$lane == "drafted"]
  expect_length(unique(drafted), 3L)
  expect_true(all(drafted %in% leaf_palette()))
  expect_true(all(grepl("^#[0-9A-F]{6}$", lv$color, ignore.case = TRUE)))
  # Pale fills carry an outline so they show on white.
  expect_false(is.na(lv$stroke[lv$outcome == "none"]))
  expect_setequal(lv$lane, explorer_outcome_lanes()$lane)

  cmb <- explorer_combine_outcome_levels()
  expect_equal(
    cmb$color[match(c("round_1", "undrafted_free_agent"), cmb$outcome)],
    lv$color[match(c("round_1", "undrafted_free_agent"), lv$outcome)]
  )
  expect_equal(
    cmb$color[cmb$outcome == "undrafted"],
    lv$color[lv$outcome == "none"]
  )
  expect_equal(
    cmb$color[cmb$outcome == "pending"],
    lv$color[lv$outcome == "active"]
  )
})

test_that("explorer_outcome_lanes order drafted, undrafted, no NFL, still playing", {
  lanes <- explorer_outcome_lanes()
  expect_equal(
    lanes$lane,
    c("drafted", "undrafted_free_agent", "none", "active")
  )
  expect_equal(lanes$label[[2]], "Undrafted free agent")
})

test_that("write_explorer_players writes one file per group with its stats", {
  dir <- withr::local_tempdir()
  ps <- explorer_player_seasons_fixture()
  paths <- write_explorer_players(ps, dir)
  expect_setequal(
    basename(paths),
    paste0(unique(explorer_positions()$pos), ".parquet")
  )
  qb <- arrow::read_parquet(file.path(dir, "players", "QB.parquet"))
  expect_equal(nrow(qb), sum(ps$pos == "QB"))
  expect_true(all(c("passing_yds", "passing_yds_pct") %in% names(qb)))
  expect_false("receiving_yds" %in% names(qb))
  expect_type(qb$season, "integer")
  expect_equal(unique(qb$position), "QB")
  # Names are kept only for teams without an id.
  wr <- arrow::read_parquet(file.path(dir, "players", "WR.parquet"))
  expect_equal(wr$team[wr$player_id == "d2"], "Ferris State")
  expect_true(all(is.na(wr$team[!is.na(wr$team_id)])))
  # A stale file from an old build is removed.
  writeLines("x", file.path(dir, "players", "XX.parquet"))
  write_explorer_players(ps, dir)
  expect_false(file.exists(file.path(dir, "players", "XX.parquet")))
})

test_that("contract_explorer_players passes the fixture and catches loss", {
  dir <- withr::local_tempdir()
  ps <- explorer_player_seasons_fixture()
  paths <- write_explorer_players(ps, dir)
  stats <- explorer_statistic_season_fixture()
  expect_true(pointblank::all_passed(
    contract_explorer_players(
      ps,
      stats,
      explorer_roster_fixture(),
      paths,
      stop_on_fail = FALSE
    )
  ))
  # A lost stat row fails; the roster-only rows are extra, not required.
  expect_false(pointblank::all_passed(contract_explorer_players(
    ps[-which(ps$player_id == "q1")[1], ],
    stats,
    explorer_roster_fixture(),
    paths,
    stop_on_fail = FALSE
  )))
  bad <- ps
  bad$passing_yds_pct[which(ps$player_id == "q1")[1]] <- 101L
  expect_false(pointblank::all_passed(
    contract_explorer_players(
      bad,
      stats,
      explorer_roster_fixture(),
      paths,
      stop_on_fail = FALSE
    )
  ))
  expect_false(pointblank::all_passed(contract_explorer_players(
    ps,
    stats,
    explorer_roster_fixture(),
    paths,
    max_bytes = 10,
    stop_on_fail = FALSE
  )))
})

test_that("build_explorer_player_outcomes gives a split transfer's earlier id his pick", {
  career_end <- tibble::tibble(
    playerId = c("early", "late"),
    person_identifier = "late",
    first_season = c(2018L, 2020L),
    last_season = c(2019L, 2021L),
    drafted = TRUE,
    signed_undrafted_free_agent = FALSE
  )
  picks_nfl <- tibble::tibble(
    playerId = "late",
    year = 2022L,
    round = 1L,
    overall = 12L,
    nflTeam = "Denver"
  )
  out <- build_explorer_player_outcomes(career_end, picks_nfl, 2026L)
  expect_equal(out$playerId, c("early", "late"))
  expect_equal(
    out$outcome_label,
    rep("Drafted 2022, round 1, pick 12 (Denver)", 2)
  )
  # An undrafted signing on the person's id shows on both too.
  career_end$drafted <- FALSE
  career_end$signed_undrafted_free_agent <- TRUE
  signings <- tibble::tibble(
    playerId = "late",
    udfa_season = 2022L,
    udfa_team = "Denver"
  )
  out <- build_explorer_player_outcomes(
    career_end,
    picks_nfl[0, ],
    2026L,
    udfa_signings = signings
  )
  expect_equal(
    out$outcome_label,
    rep("Signed as an undrafted free agent, 2022 (Denver)", 2)
  )
  # Both ids name the person, the key the Players tab draws one career on.
  expect_equal(out$person_identifier, c("late", "late"))
})

test_that("build_explorer_player_seasons keys a split transfer's seasons on one person", {
  ts <- build_explorer_team_season(
    explorer_games_fixture(),
    explorer_tiers_fixture()
  )
  # As if CFBD had split q3 in two: his 2024 roster-only season keeps the
  # id q2, whose stat line is the 2025 Alabama season.
  outcomes <- explorer_player_outcomes_fixture()
  outcomes$person_identifier <- outcomes$playerId
  outcomes$person_identifier[outcomes$playerId == "q2"] <- "q3"
  ps <- build_explorer_player_seasons(
    explorer_statistic_season_fixture(),
    explorer_tiers_fixture(),
    build_explorer_teams(explorer_teams_fixture(), ts),
    outcomes,
    explorer_roster_fixture(),
    current_season = 2026L
  )
  # Each season keeps its own CFBD id; the person is the career key.
  expect_equal(unique(ps$person_identifier[ps$player_id == "q2"]), "q3")
  expect_equal(unique(ps$person_identifier[ps$player_id == "q3"]), "q3")
  # A player with no outcome row is his own person.
  expect_equal(unique(ps$person_identifier[ps$player_id == "d2"]), "d2")
  expect_false(anyNA(ps$person_identifier))
  # The shard carries it only where it differs from the id (file size).
  dir <- withr::local_tempdir()
  write_explorer_players(ps, dir)
  qb <- arrow::read_parquet(file.path(dir, "players", "QB.parquet"))
  expect_equal(unique(qb$person_identifier[qb$player_id == "q2"]), "q3")
  expect_true(all(is.na(qb$person_identifier[qb$player_id != "q2"])))
  # The fixture outcomes have no person_identifier: everyone is their own person.
  plain <- explorer_player_seasons_fixture()
  expect_equal(plain$person_identifier, plain$player_id)
})

test_that("contract_explorer_players catches one person on two ids in a season", {
  dir <- withr::local_tempdir()
  ps <- explorer_player_seasons_fixture()
  paths <- write_explorer_players(ps, dir)
  stats <- explorer_statistic_season_fixture()
  # q1 and q2 both played QB in 2025: they can't be one person.
  bad <- ps
  bad$person_identifier[bad$player_id == "q2"] <- "q1"
  expect_false(pointblank::all_passed(
    contract_explorer_players(
      bad,
      stats,
      explorer_roster_fixture(),
      paths,
      stop_on_fail = FALSE
    )
  ))
  bad <- ps
  bad$person_identifier[1] <- NA_character_
  expect_false(pointblank::all_passed(
    contract_explorer_players(
      bad,
      stats,
      explorer_roster_fixture(),
      paths,
      stop_on_fail = FALSE
    )
  ))
})
