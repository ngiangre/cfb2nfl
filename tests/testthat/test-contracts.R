test_that("conference_tier_levels is an ordered 3-tier scale", {
  lv <- conference_tier_levels()
  expect_equal(unname(lv), c(1L, 2L, 3L))
  expect_equal(names(lv), c("FCS and below", "Group of 5", "Power"))
})

test_that("contract_conference_tiers passes a well-formed lookup and its coverage", {
  skip_if_not_installed("pointblank")
  tiers <- tibble::tibble(
    season = c(2015L, 2015L),
    conference = c("SEC", "Sun Belt"),
    tier = c(3L, 2L),
    tier_label = c("Power", "Group of 5")
  )
  stats <- tibble::tibble(
    season = 2015L,
    recorded_conference = c("SEC", "Sun Belt")
  )
  agents <- contract_conference_tiers(tiers, stats, stop_on_fail = FALSE)
  expect_true(pointblank::all_passed(agents$lookup))
  expect_true(pointblank::all_passed(agents$coverage))
})

teams_fixture <- function() {
  tibble::tibble(
    team = c("Alabama", "Troy", "Wabash"),
    logo_light = c("a.png", NA_character_, "w.png"),
    logo_dark = c("a-dark.png", NA_character_, "w-dark.png"),
    conference = c("SEC", "Sun Belt", "NCAC"),
    classification = c("fbs", "fbs", "iii"),
    venue = c("Bryant-Denny Stadium", "Veterans Memorial Stadium", NA),
    city = c("Tuscaloosa", "Troy", NA),
    state = c("AL", "AL", NA),
    latitude = c(33.21, 31.8, NA),
    longitude = c(-87.55, -85.95, NA)
  )
}

test_that("contract_teams passes when every player_season team resolves", {
  skip_if_not_installed("pointblank")
  teams <- teams_fixture()
  ps <- tibble::tibble(team = c("Alabama", "Troy", "Wabash"))
  agents <- contract_teams(teams, ps, stop_on_fail = FALSE)
  expect_true(pointblank::all_passed(agents$dim))
  # A missing logo (Troy) is allowed; only coverage (row presence) is enforced.
  expect_true(pointblank::all_passed(agents$coverage))
  # A non-FBS program without a home venue (Wabash) is allowed.
  expect_true(pointblank::all_passed(agents$location))
})

test_that("contract_teams flags an FBS program with no home coordinates", {
  skip_if_not_installed("pointblank")
  teams <- teams_fixture()
  teams$latitude[teams$team == "Troy"] <- NA_real_
  agents <- contract_teams(teams, teams["team"], stop_on_fail = FALSE)
  expect_false(pointblank::all_passed(agents$location))
  expect_error(contract_teams(teams, teams["team"]), "coordinates")
})

test_that("contract_teams flags coordinates outside the United States", {
  skip_if_not_installed("pointblank")
  teams <- teams_fixture()
  # A swapped latitude/longitude pair is the likely data-entry error.
  teams$latitude[teams$team == "Alabama"] <- -87.55
  teams$longitude[teams$team == "Alabama"] <- 33.21
  agents <- contract_teams(teams, teams["team"], stop_on_fail = FALSE)
  expect_false(pointblank::all_passed(agents$dim))
})

test_that("contract_teams flags a team with no dimension row", {
  skip_if_not_installed("pointblank")
  teams <- teams_fixture()
  ps <- tibble::tibble(team = c("Alabama", "Nonexistent State"))
  agents <- contract_teams(teams, ps, stop_on_fail = FALSE)
  expect_false(pointblank::all_passed(agents$coverage))
})

test_that("contract_player_trajectory passes a complete spine", {
  skip_if_not_installed("pointblank")
  spine <- tibble::tibble(
    who = c("A", "A", "B"),
    cfb_athlete_id = c("1", "1", "2"),
    season = c(2015L, 2018L, 2016L),
    team = c("Texas", "KC", "Texas A&M"),
    stage = c("College", "NFL", "College"),
    drafted = c(TRUE, TRUE, FALSE)
  )
  agent <- contract_player_trajectory(spine, stop_on_fail = FALSE)
  expect_true(pointblank::all_passed(agent))
})

test_that("contract_player_trajectory flags a null who/team/stage", {
  skip_if_not_installed("pointblank")
  spine <- tibble::tibble(
    who = c("A", NA_character_),
    cfb_athlete_id = c("1", "2"),
    season = c(2015L, 2018L),
    team = c("Texas", "KC"),
    stage = c("College", "NFL"),
    drafted = c(TRUE, FALSE)
  )
  agent <- contract_player_trajectory(spine, stop_on_fail = FALSE)
  expect_false(pointblank::all_passed(agent))
})

test_that("contract_conference_tiers flags an unmapped conference", {
  skip_if_not_installed("pointblank")
  tiers <- tibble::tibble(
    season = 2015L,
    conference = "SEC",
    tier = 3L,
    tier_label = "Power"
  )
  stats <- tibble::tibble(season = 2015L, recorded_conference = c("SEC", "MAC"))
  agents <- contract_conference_tiers(tiers, stats, stop_on_fail = FALSE)
  expect_false(pointblank::all_passed(agents$coverage))
})

test_that("contract_career_summary passes a valid summary and flags bounds", {
  skip_if_not_installed("pointblank")
  good <- tibble::tibble(
    playerId = c("1", "2"),
    seasons = c(4L, 1L),
    first_season = c(2018L, 2022L),
    last_season = c(2021L, 2022L),
    teams = c(2L, 1L),
    gap_seasons = c(0L, 0L),
    transfers = c(1L, 0L)
  )
  expect_true(pointblank::all_passed(
    contract_career_summary(good, stop_on_fail = FALSE)
  ))
  bad <- good |> dplyr::mutate(seasons = c(9L, 1L), gap_seasons = c(-1L, 0L))
  expect_false(pointblank::all_passed(
    contract_career_summary(bad, stop_on_fail = FALSE)
  ))
})

test_that("assert_contracts_pass stops listing failures and passes clean results", {
  expect_true(assert_contracts_pass(list(picks = TRUE, roster = NA)))
  expect_error(
    assert_contracts_pass(list(picks = TRUE, roster = FALSE, tiers = NA)),
    "roster"
  )
  expect_error(
    assert_contracts_pass(list(roster = FALSE, career = FALSE)),
    "2 data contracts failed"
  )
})

test_that("contract_player_season asserts grain uniqueness at (playerId, season, team)", {
  skip_if_not_installed("pointblank")
  good <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2013L, 2013L, 2013L),
    team = c("IU", "Miami", "IU")
  )
  expect_true(pointblank::all_passed(
    contract_player_season(good, stop_on_fail = FALSE)
  ))
  # A true duplicate at the grain fails.
  bad <- good |> dplyr::add_row(playerId = "1", season = 2013L, team = "IU")
  expect_false(pointblank::all_passed(
    contract_player_season(bad, stop_on_fail = FALSE)
  ))
  # Out-of-window season fails.
  bad_year <- good |> dplyr::mutate(season = 2009L)
  expect_false(pointblank::all_passed(
    contract_player_season(bad_year, stop_on_fail = FALSE)
  ))
})

test_that("contract_picks keys on draft slot; id reuse is tolerated", {
  skip_if_not_installed("pointblank")
  make_picks <- function() {
    tibble::tibble(
      collegeAthleteId = c("1", "1", "2", NA_character_),
      year = c(1978L, 2009L, 2015L, 2015L),
      round = c(1L, 1L, 3L, 3L),
      overall = c(12L, 26L, 90L, 91L),
      pick = c(1L, 1L, 2L, 3L),
      nflAthleteId = NA_character_,
      collegeId = 1L,
      collegeConference = "B1G",
      nflTeamId = 1L,
      nflTeam = "X",
      name = c("a", "a", "b", "c"),
      preDraftPositionRanking = NA_integer_,
      preDraftGrade = NA_real_,
      hometownInfo_city = NA_character_,
      hometownInfo_country = "USA",
      hometownInfo_latitude = NA_real_,
      hometownInfo_longitude = NA_real_,
      hometownInfo_countyFips = NA_character_
    )
  }
  expect_true(pointblank::all_passed(
    contract_picks(make_picks(), stop_on_fail = FALSE)
  ))
  # Even an id repeated within one draft year (real case: two Derrick
  # Johnsons, Texas, 2005 — rounds 1 and 6) passes when the slot is unique.
  same_year <- make_picks() |>
    dplyr::mutate(
      year = c(2005L, 2005L, 2015L, 2015L),
      round = c(1L, 6L, 3L, 3L)
    )
  expect_true(pointblank::all_passed(
    contract_picks(same_year, stop_on_fail = FALSE)
  ))
  # A duplicated slot fails.
  bad_slot <- make_picks() |>
    dplyr::mutate(year = 2015L, round = 3L, pick = 2L)
  expect_false(pointblank::all_passed(
    contract_picks(bad_slot, stop_on_fail = FALSE)
  ))
})

test_that("contract_coach_link pins the sanctioned coach fan-out", {
  skip_if_not_installed("pointblank")
  backbone <- tibble::tibble(
    playerId = c("1", "2", "3"),
    season = c(2020L, 2020L, 2020L),
    team = c("IU", "IU", "Miami")
  )
  coaches <- tibble::tibble(
    school = c("IU", "IU", "Miami"),
    season = c(2020L, 2020L, 2020L),
    coach_id = c(10L, 11L, 20L)
  )
  # IU had 2 coaches in 2020 -> keys 1 and 2 fan out to 2 rows each.
  ps <- tibble::tibble(
    playerId = c("1", "1", "2", "2", "3"),
    season = 2020L,
    team = c("IU", "IU", "IU", "IU", "Miami"),
    coach_identifier = c(10L, 11L, 10L, 11L, 20L),
    coach_name = "x",
    games = 12L,
    wins = 6L,
    losses = 6L,
    simple_rating_system = 1.0,
    sp_plus_overall = 1.0,
    sp_plus_defense = 1.0
  )
  expect_true(pointblank::all_passed(
    contract_coach_link(ps, backbone, coaches, stop_on_fail = FALSE)
  ))
  # Dropping a fanned-out row breaks the pinned row count.
  bad <- ps[-1, ]
  expect_false(pointblank::all_passed(
    contract_coach_link(bad, backbone, coaches, stop_on_fail = FALSE)
  ))
})

test_that("contract_tier_link asserts tiers preserved rows and are valid", {
  skip_if_not_installed("pointblank")
  ps_coach <- tibble::tibble(playerId = "1", season = 2020L, team = "IU")
  good <- ps_coach |> dplyr::mutate(tier = 3L, tier_label = "Power")
  expect_true(pointblank::all_passed(
    contract_tier_link(good, ps_coach, stop_on_fail = FALSE)
  ))
  bad <- good |> dplyr::mutate(tier = 4L)
  expect_false(pointblank::all_passed(
    contract_tier_link(bad, ps_coach, stop_on_fail = FALSE)
  ))
})

test_that("contract_reused_filter pins rows dropped to the reused ids", {
  skip_if_not_installed("pointblank")
  ps_draft <- tibble::tibble(
    playerId = c("1", "2"),
    season = c(2020L, 2020L),
    team = c("IU", "IU")
  )
  good <- ps_draft |> dplyr::filter(playerId == "2")
  expect_true(pointblank::all_passed(
    contract_reused_filter(good, ps_draft, "1", stop_on_fail = FALSE)
  ))
  bad <- good |> dplyr::add_row(playerId = "3", season = 2020L, team = "IU")
  expect_false(pointblank::all_passed(
    contract_reused_filter(bad, ps_draft, "1", stop_on_fail = FALSE)
  ))
})

test_that("contract_change_features verifies flag definitions and row count", {
  skip_if_not_installed("pointblank")
  ps_pop <- tibble::tibble(
    playerId = c("1", "1"),
    season = c(2019L, 2020L),
    team = c("IU", "Miami"),
    coach_identifier = c(10L, 20L)
  )
  good <- ps_pop |>
    dplyr::mutate(
      previous_team = c(NA_character_, "IU"),
      previous_tier = c(NA_real_, 3),
      previous_coach_identifier = c(NA_real_, 10),
      transferred = c(FALSE, TRUE),
      transfer_direction = c(NA_character_, "up"),
      head_coach_changed = c(NA, TRUE),
      followed_coach = c(NA, FALSE)
    )
  expect_true(pointblank::all_passed(
    contract_change_features(good, ps_pop, stop_on_fail = FALSE)
  ))
  # Inconsistent flag fails (transferred says TRUE but teams match).
  bad <- good |> dplyr::mutate(team = c("IU", "IU"))
  expect_false(pointblank::all_passed(
    contract_change_features(bad, ps_pop, stop_on_fail = FALSE)
  ))
})

test_that("contract_roster guards key uniqueness and class_year range", {
  skip_if_not_installed("pointblank")
  good <- tibble::tibble(
    # Two teams in one season is legitimate (mid-season transfer); the key
    # includes team, so this passes.
    playerId = c("1", "1", "2"),
    season = c(2021L, 2021L, 2021L),
    team = c("Florida State", "Louisville", "USC"),
    height = c(74L, 74L, NA_integer_),
    weight = c(210L, 210L, NA_integer_),
    class_year = c(4L, 4L, NA_integer_),
    jersey = c(7L, 7L, NA_integer_)
  )
  expect_true(pointblank::all_passed(
    contract_roster(good, stop_on_fail = FALSE)
  ))
  # Exact duplicate row (same player-team-season twice) fails the key check.
  bad_key <- good |>
    dplyr::add_row(playerId = "2", season = 2021L, team = "USC")
  expect_false(pointblank::all_passed(
    contract_roster(bad_key, stop_on_fail = FALSE)
  ))
  # Season-valued class_year contamination (CFBD older seasons) fails the
  # range check; NA passes.
  bad_class <- good |> dplyr::mutate(class_year = c(2018L, 4L, NA_integer_))
  expect_false(pointblank::all_passed(
    contract_roster(bad_class, stop_on_fail = FALSE)
  ))
  # Jersey outside 0-99 fails; NA passes.
  bad_jersey <- good |> dplyr::mutate(jersey = c(7L, 137L, NA_integer_))
  expect_false(pointblank::all_passed(
    contract_roster(bad_jersey, stop_on_fail = FALSE)
  ))
})

test_that("contract_model_table checks the roster grain and the weight range", {
  skip_if_not_installed("pointblank")
  backbone <- tibble::tibble(playerId = c("1", "2"), season = 2020L)
  good <- backbone |>
    dplyr::mutate(
      has_stat_line = c(TRUE, FALSE),
      weight = c(210L, NA),
      hs_stars = c(4L, NA_integer_),
      hs_rating = c(0.92, NA),
      recruiting_status = c("rated", "absent")
    )
  expect_true(pointblank::all_passed(
    contract_model_table(good, backbone, stop_on_fail = FALSE)
  ))
  # An absent recruit cannot carry HS values (the name guard leak).
  leak <- good
  leak$hs_stars[2] <- 3L
  expect_false(pointblank::all_passed(
    contract_model_table(leak, backbone, stop_on_fail = FALSE)
  ))
  bad_status <- good
  bad_status$recruiting_status[2] <- "unknown"
  expect_false(pointblank::all_passed(
    contract_model_table(bad_status, backbone, stop_on_fail = FALSE)
  ))
  expect_false(pointblank::all_passed(
    contract_model_table(good[1, ], backbone, stop_on_fail = FALSE)
  ))
  expect_false(pointblank::all_passed(
    contract_model_table(
      dplyr::bind_rows(good, good[1, ]),
      backbone,
      stop_on_fail = FALSE
    )
  ))
  bad <- dplyr::mutate(good, weight = c(23L, NA))
  expect_false(pointblank::all_passed(
    contract_model_table(bad, backbone, stop_on_fail = FALSE)
  ))
})

test_that("contract_recruit_link asserts the name guard leaves no HS values", {
  skip_if_not_installed("pointblank")
  player_season <- tibble::tibble(
    playerId = c("1", "2"),
    season = 2020L,
    team = "IU"
  )
  good <- player_season |>
    dplyr::mutate(
      recruit_matched = c(TRUE, FALSE),
      hs_class = c(2019L, NA_integer_),
      hs_stars = c(4L, NA_integer_),
      hs_rating = c(0.9, NA_real_),
      hs_national_rank = c(50L, NA_integer_)
    )
  expect_true(pointblank::all_passed(
    contract_recruit_link(good, player_season, stop_on_fail = FALSE)
  ))
  # An unmatched row carrying HS values violates the name guard.
  bad <- good |> dplyr::mutate(hs_stars = c(4L, 3L))
  expect_false(pointblank::all_passed(
    contract_recruit_link(bad, player_season, stop_on_fail = FALSE)
  ))
})

test_that("contract_team_season passes a well-formed table and flags a bad record", {
  skip_if_not_installed("pointblank")
  ts <- tibble::tibble(
    team = c("LSU", "Montana"),
    season = 2019L,
    conference = c("SEC", "Big Sky"),
    classification = c("fbs", "fcs"),
    conference_filled = FALSE,
    tier = c(3L, 1L),
    tier_label = c("Power", "FCS and below"),
    games_played = c(15L, 12L),
    wins = c(15L, 9L),
    losses = c(0L, 3L),
    ties = 0L,
    win_pct = c(1, 0.75),
    srs = c(34.2, NA),
    sp_overall = c(30.1, NA),
    n_roster = c(120L, 95L),
    n_stat_players = c(70L, 40L),
    has_stat_lines = TRUE
  )
  expect_true(pointblank::all_passed(contract_team_season(
    ts,
    stop_on_fail = FALSE
  )))
  bad <- ts
  bad$wins[1] <- 16L # wins + losses + ties != games_played
  expect_false(pointblank::all_passed(contract_team_season(
    bad,
    stop_on_fail = FALSE
  )))
  bad <- ts
  bad$tier[1] <- NA # an FBS team must carry a tier
  expect_false(pointblank::all_passed(contract_team_season(
    bad,
    stop_on_fail = FALSE
  )))
})

test_that("contract_team_draft checks counts and pick attribution coverage", {
  skip_if_not_installed("pointblank")
  cohort <- tibble::tibble(
    playerId = c("1", "2"),
    drafted = c(TRUE, FALSE),
    draft_class = 2020L
  )
  td <- tibble::tibble(
    team = "LSU",
    season = 2019L,
    conference = "SEC",
    tier = 3L,
    tier_label = "Power",
    position_group = "Quarterback",
    n_exits = 2L,
    n_eligible = 2L,
    n_drafted = 1L,
    n_round1 = 1L,
    n_udfa = 1L
  )
  picks <- tibble::tibble(playerId = "1", year = 2020L)
  expect_true(pointblank::all_passed(
    contract_team_draft(
      td,
      cohort,
      picks,
      reused = character(),
      min_class = 2014L,
      stop_on_fail = FALSE
    )
  ))
  # A pick that never attributes drops coverage to 50% < 93%.
  picks2 <- tibble::tibble(playerId = c("1", "7"), year = 2020L)
  expect_false(pointblank::all_passed(
    contract_team_draft(
      td,
      cohort,
      picks2,
      reused = character(),
      min_class = 2014L,
      stop_on_fail = FALSE
    )
  ))
  # Exit totals must equal the cohort (no silent loss in aggregation).
  td2 <- td
  td2$n_exits <- 3L
  td2$n_eligible <- 3L
  expect_false(pointblank::all_passed(
    contract_team_draft(
      td2,
      cohort,
      picks,
      reused = character(),
      min_class = 2014L,
      stop_on_fail = FALSE
    )
  ))
})

test_that("contract_team_season flags NA win_pct with games and empty tables", {
  skip_if_not_installed("pointblank")
  ts <- tibble::tibble(
    team = "LSU",
    season = 2019L,
    conference = "SEC",
    classification = "fbs",
    conference_filled = FALSE,
    tier = 3L,
    tier_label = "Power",
    games_played = 15L,
    wins = 15L,
    losses = 0L,
    ties = 0L,
    win_pct = 1,
    srs = 34.2,
    sp_overall = 30.1,
    n_roster = 120L,
    n_stat_players = 70L,
    has_stat_lines = TRUE
  )
  expect_true(pointblank::all_passed(contract_team_season(
    ts,
    stop_on_fail = FALSE
  )))
  bad <- ts
  bad$win_pct <- NA_real_ # games played but no win_pct
  expect_false(pointblank::all_passed(contract_team_season(
    bad,
    stop_on_fail = FALSE
  )))
  expect_false(pointblank::all_passed(contract_team_season(
    ts[0, ],
    stop_on_fail = FALSE
  )))
})

test_that("contract_team_draft flags NA tiers, empty tables, and bad groups", {
  skip_if_not_installed("pointblank")
  cohort <- tibble::tibble(
    playerId = c("1", "2"),
    drafted = c(TRUE, FALSE),
    draft_class = 2020L
  )
  td <- tibble::tibble(
    team = "LSU",
    season = 2019L,
    conference = "SEC",
    tier = 3L,
    tier_label = "Power",
    position_group = "Quarterback",
    n_exits = 2L,
    n_eligible = 2L,
    n_drafted = 1L,
    n_round1 = 1L,
    n_udfa = 1L
  )
  picks <- tibble::tibble(playerId = "1", year = 2020L)
  run <- function(x, ...) {
    pointblank::all_passed(contract_team_draft(
      x,
      cohort,
      picks,
      reused = character(),
      stop_on_fail = FALSE,
      ...
    ))
  }
  expect_true(run(td))
  bad <- td
  bad$tier <- NA_integer_
  expect_false(run(bad))
  bad <- td
  bad$tier_label <- NA_character_
  expect_false(run(bad))
  expect_false(run(td[0, ]))
  bad <- td
  bad$n_eligible <- 1L
  bad$n_exits <- 0L # eligible > exits
  expect_false(run(bad))
  bad <- td
  bad$position_group <- "Kicker"
  expect_false(run(bad))
  # A pick after the draft window is not counted in the coverage denominator.
  picks_late <- tibble::tibble(playerId = c("1", "7"), year = c(2020L, 2030L))
  expect_true(pointblank::all_passed(contract_team_draft(
    td,
    cohort,
    picks_late,
    reused = character(),
    stop_on_fail = FALSE
  )))
})

# A tibble that satisfies a dictionary: every column, typed from the dict.
dict_rows <- function(name, n = 3L) {
  cols <- read_dict(name)$columns
  fill <- list(
    int32 = \(i) seq_len(n) + 0L,
    double = \(i) seq_len(n) + 0.5,
    string = \(i) as.character(seq_len(n)),
    logical = \(i) rep(TRUE, n)
  )
  out <- lapply(cols, \(col) fill[[col$type]](col))
  out <- stats::setNames(out, vapply(cols, \(col) col$name, character(1)))
  out <- tibble::as_tibble(out)
  for (col in cols) {
    if (!is.null(col$range)) {
      out[[col$name]] <- rep(as.integer(col$range[[1]]), n)
    }
  }
  out
}

passes <- \(data, name) {
  pointblank::all_passed(
    contract_schema(data, source_specs()[[name]], stop_on_fail = FALSE)
  )
}

test_that("contract_schema passes dictionary-shaped data and names failures", {
  skip_if_not_installed("pointblank")
  picks <- dict_rows("picks") |>
    dplyr::mutate(year = c(2001L, 2002L, 2003L), round = 1L, pick = 1:3)
  expect_true(passes(picks, "picks"))

  # Missing dictionary column, out-of-range year, null in a range column
  # without na_pass, and a duplicated slot each fail.
  expect_false(passes(dplyr::select(picks, -nflTeam), "picks"))
  expect_false(passes(dplyr::mutate(picks, year = 1900L), "picks"))
  expect_false(passes(dplyr::mutate(picks, year = NA_integer_), "picks"))
  expect_true(passes(dplyr::mutate(picks, round = NA_integer_), "picks"))
  expect_false(passes(dplyr::mutate(picks, year = 2001L, pick = 1L), "picks"))

  stats <- dict_rows("player_stats") |> dplyr::mutate(season = 2020L)
  expect_true(passes(stats, "player_stats"))
  expect_false(passes(
    dplyr::mutate(stats, playerId = NA_character_),
    "player_stats"
  ))
  expect_false(passes(dplyr::mutate(stats, season = 2009L), "player_stats"))
})

test_that("contract_schema aborts, and runs spec hooks on the agent", {
  skip_if_not_installed("pointblank")
  picks <- dict_rows("picks") |> dplyr::mutate(year = 1900L)
  expect_error(contract_schema(picks, source_specs()$picks), "picks")
  expect_error(
    contract_schema(picks, source_specs()$coaches),
    class = "cfb2nfl_error_spec"
  )

  hooked <- source_specs()$picks
  hook_overall_positive <- \(agent) {
    pointblank::col_vals_gt(agent, "overall", 100)
  }
  hooked$contract_hooks <- list(hook_overall_positive)
  good <- dplyr::mutate(picks, year = 2001L)
  expect_false(pointblank::all_passed(
    contract_schema(good, hooked, stop_on_fail = FALSE)
  ))
})

test_that("contract_schema agrees with the hand-written contracts", {
  skip_if_not_installed("pointblank")
  skip_without_checkout()
  data_file <- \(x) checkout_path("data", x)
  skip_if(!file.exists(data_file("picks.parquet")), "No published picks.")
  picks <- tibble::as_tibble(arrow::read_parquet(data_file("picks.parquet")))
  old <- \(x) pointblank::all_passed(contract_picks(x, stop_on_fail = FALSE))
  for (data in list(
    picks,
    dplyr::mutate(picks, year = replace(year, 1, 1900L)),
    dplyr::bind_rows(picks, utils::head(picks, 1))
  )) {
    expect_equal(passes(data, "picks"), old(data))
  }
  stats <- tibble::as_tibble(arrow::read_parquet(data_file(
    "player_stats.parquet"
  )))
  oldps <- \(x) {
    pointblank::all_passed(contract_player_stats(x, stop_on_fail = FALSE))
  }
  for (data in list(
    stats,
    dplyr::mutate(stats, season = replace(season, 1, 2009L)),
    dplyr::mutate(stats, playerId = replace(playerId, 1, NA))
  )) {
    expect_equal(passes(data, "player_stats"), oldps(data))
  }
})
