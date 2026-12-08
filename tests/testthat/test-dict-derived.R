# The derived tables bundled in DuckDB (decisions 0021, 0041) are not published
# parquet, so the published-schema drift test (test-dict.R) can't cover them. Instead, validate
# each derived dict against the feature function's OUTPUT schema on a fixture,
# so the dictionaries can never silently drift from the derived tables either.

# dict `type` token -> the R storage type (typeof) it must map to.
dict_type_to_typeof <- c(
  int32 = "integer",
  string = "character",
  double = "double",
  logical = "logical"
)

check_dict <- function(ds, actual) {
  dict_dir <- system.file("dict", package = "cfb2nfl")
  skip_if(identical(dict_dir, ""), "installed dict/ not found")

  dict <- yaml::read_yaml(file.path(dict_dir, paste0(ds, ".yml")))
  documented <- vapply(dict$columns, function(col) col$name, character(1))
  documented_type <- vapply(dict$columns, function(col) col$type, character(1))
  names(documented_type) <- documented

  actual_type <- vapply(actual, typeof, character(1))
  # Set equality both ways: no undocumented columns, no phantom entries.
  expect_setequal(documented, names(actual_type))

  common <- intersect(documented, names(actual_type))
  expect_equal(
    unname(dict_type_to_typeof[documented_type[common]]),
    unname(actual_type[common]),
    info = ds
  )
}

test_that("build_career_summary dict matches build_career_summary() output schema", {
  skip_if_not_installed("yaml")
  roster <- tibble::tibble(
    playerId = c("1", "1", "2"),
    season = c(2015L, 2016L, 2015L),
    team = c("Alpha", "Beta", "Alpha")
  )
  check_dict("career_summary", build_career_summary(roster))
})

test_that("player_season_changes dict matches add_change_features() output schema", {
  skip_if_not_installed("yaml")
  # Full-fidelity ps fixture: every pass-through column of the link chain
  # (all player_season_changes columns minus the seven add_change_features()
  # derives). No label columns: they live only in outcomes (F26 slice 9).
  ps <- tibble::tibble(
    playerId = c("1", "1", "2"),
    player = "Test Player",
    season = c(2015L, 2016L, 2015L),
    team = c("Alpha", "Beta", "Alpha"),
    conference = c("SEC", "SEC", "SEC"),
    position = "QB",
    coach_identifier = c(1L, 1L, 1L),
    coach_name = "Head One",
    coach_conference = "SEC",
    games = 13L,
    wins = 9L,
    losses = 4L,
    simple_rating_system = 5.1,
    sp_plus_overall = 1.2,
    sp_plus_offense = 0.9,
    sp_plus_defense = 1.5,
    tier = c(3L, 3L, 3L),
    tier_label = "Power"
  )
  check_dict("player_season_changes", add_change_features(ps))
})

test_that("player_game dict matches build_player_game() output schema", {
  skip_if_not_installed("yaml")
  game_player_stats <- tibble::tibble(
    gameId = 1L,
    season = 2024L,
    week = 1L,
    seasonType = "regular",
    team = c("Alpha", "Alpha", "Beta"),
    conference = "SEC",
    homeAway = c("home", "home", "away"),
    points = 30L,
    category = c("passing", "rushing", "defensive"),
    statType = c("C/ATT", "CAR", "TOT"),
    playerId = c("1", "1", "2"),
    player = "Test Player",
    stat = c("20/30", "4", "6")
  )
  games <- tibble::tibble(
    id = 1L,
    season = 2024L,
    week = 1L,
    seasonType = "regular",
    homeTeam = "Alpha",
    awayTeam = "Beta",
    homeClassification = "fbs",
    awayClassification = "fbs",
    homeConference = "SEC",
    awayConference = "SEC",
    homePoints = 30L,
    awayPoints = 20L,
    homePregameElo = 1500,
    awayPregameElo = 1400,
    neutralSite = FALSE,
    completed = TRUE
  )
  check_dict("player_game", build_player_game(game_player_stats, games))
})

team_fixture_dict <- function() {
  list(
    games = tibble::tibble(
      season = 2019L,
      completed = TRUE,
      homeTeam = "LSU",
      homeConference = "SEC",
      homeClassification = "fbs",
      homePoints = 42L,
      awayTeam = "Alabama",
      awayConference = "SEC",
      awayClassification = "fbs",
      awayPoints = 25L
    ),
    roster = tibble::tibble(
      playerId = c("1", "2"),
      season = 2019L,
      team = "LSU",
      position = c("QB", "OT")
    ),
    tiers = tibble::tibble(
      season = 2019L,
      conference = "SEC",
      tier = 3L,
      tier_label = "Power"
    ),
    player_season = tibble::tibble(
      playerId = "1",
      season = 2019L,
      team = "LSU"
    ),
    coaches = tibble::tibble(
      school = "LSU",
      season = 2019L,
      srs = 34.2,
      sp_overall = 30.1
    )
  )
}

test_that("team_season dict matches build_team_season() output schema", {
  skip_if_not_installed("yaml")
  f <- team_fixture_dict()
  check_dict(
    "team_season",
    build_team_season(f$roster, f$games, f$tiers, f$player_season, f$coaches)
  )
})

test_that("team_draft dict matches build_team_draft() output schema", {
  skip_if_not_installed("yaml")
  f <- team_fixture_dict()
  ts <- build_team_season(
    f$roster,
    f$games,
    f$tiers,
    f$player_season,
    f$coaches
  )
  cohort <- build_exit_cohort(
    f$roster,
    tibble::tibble(playerId = "1", year = 2020L, round = 1L),
    udfa_ids = character(),
    reused = character(),
    last_roster_season = 2020L
  )
  check_dict("team_draft", build_team_draft(cohort, ts))
})

test_that("dimension_identifier dict matches build_dimension_identifier() output", {
  skip_if_not_installed("yaml")
  tables <- list(
    roster = example_roster(),
    picks = example_picks(),
    nfl_draft_picks = example_nfl_draft_picks()
  )
  check_dict("dimension_identifier", build_dimension_identifier(tables))
})

test_that("dimension_person dict matches build_dimension_person() output", {
  skip_if_not_installed("yaml")
  tables <- list(
    roster = example_roster(),
    picks = example_picks(),
    nfl_draft_picks = example_nfl_draft_picks()
  )
  identifier <- build_dimension_identifier(tables)
  check_dict("dimension_person", build_dimension_person(identifier, tables))
})

test_that("fact_draft_selection dict matches build_fact_draft_selection() output", {
  skip_if_not_installed("yaml")
  tables <- list(
    picks = example_picks(),
    nfl_draft_picks = example_nfl_draft_picks()
  )
  identifier <- build_dimension_identifier(tables)
  check_dict(
    "fact_draft_selection",
    build_fact_draft_selection(tables$picks, tables$nfl_draft_picks, identifier)
  )
})
