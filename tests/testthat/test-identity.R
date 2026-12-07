# build_dimension_identifier(tables, transfer_links): one row per
# (namespace, identifier_value) across the supplied published tables. Edge
# cases come from the toy world (examples.R) and small synthetic tables.

athlete <- "college_football_data_athlete"
recruit <- "college_football_data_recruit"
nfl_athlete <- "college_football_data_national_football_league_athlete"
gsis <- "national_football_league_game_stats_and_info_service"
pfr <- "pro_football_reference"
sports_ref <- "sports_reference_college_football"
coach <- "college_football_data_coach"

# Id columns per published table, as namespaces (design doc section 3).
id_columns <- list(
  roster = c(playerId = athlete),
  player_stats = c(playerId = athlete),
  picks = c(collegeAthleteId = athlete, nflAthleteId = nfl_athlete),
  nfl_draft_picks = c(
    gsis_id = gsis,
    pfr_player_id = pfr,
    cfb_player_id = sports_ref
  ),
  combine = c(athlete_id = athlete, pfr_id = pfr, cfb_id = sports_ref),
  recruiting = c(playerId = recruit),
  coaches = c(coach_id = coach),
  nfl_rosters = c(gsis_id = gsis),
  nfl_rosters_weekly = c(gsis_id = gsis, pfr_id = pfr),
  nfl_player_stats = c(gsis_id = gsis),
  nfl_snap_counts = c(pfr_player_id = pfr),
  outcomes = c(playerId = athlete, gsis_id = gsis)
)

toy_tables <- function() {
  list(
    roster = example_roster(),
    player_stats = example_player_stats(),
    picks = example_picks(),
    nfl_draft_picks = example_nfl_draft_picks(),
    combine = example_combine(),
    recruiting = example_recruiting(),
    coaches = example_coaches(),
    nfl_rosters = example_nfl_rosters(),
    nfl_rosters_weekly = example_nfl_rosters_weekly(),
    nfl_player_stats = example_nfl_player_stats(),
    nfl_snap_counts = example_nfl_snap_counts()
  )
}

toy_transfers <- function() {
  tibble::tibble(
    playerId = "401",
    linked_id = "402",
    player = "Owen Reyes",
    last_season = 2025L,
    linked_first_season = 2026L,
    gap_seasons = 0L,
    span_seasons = 5L,
    hometown = "Tyler, TX"
  )
}

person_of <- function(out, namespace, value) {
  key <- out$person_key[
    out$namespace == namespace & out$identifier_value == value
  ]
  expect_length(key, 1L)
  key
}

row_of <- function(out, namespace, value) {
  out[out$namespace == namespace & out$identifier_value == value, ]
}

test_that("every id value in each supplied table appears under its namespace", {
  tables <- toy_tables()
  out <- build_dimension_identifier(tables, transfer_links = toy_transfers())
  have <- paste(out$namespace, out$identifier_value)
  for (tbl in names(tables)) {
    for (col in names(id_columns[[tbl]])) {
      expect_true(col %in% names(tables[[tbl]]), info = paste(tbl, col))
      vals <- unique(stats::na.omit(as.character(tables[[tbl]][[col]])))
      want <- paste(id_columns[[tbl]][[col]], vals)
      expect_true(all(want %in% have), info = paste(tbl, col))
    }
  }
})

test_that("each (namespace, identifier_value) appears exactly once", {
  out <- build_dimension_identifier(
    toy_tables(),
    transfer_links = toy_transfers()
  )
  expect_false(anyDuplicated(out[c("namespace", "identifier_value")]) > 0)
})

test_that("the output has the designed columns", {
  out <- build_dimension_identifier(toy_tables())
  expect_named(
    out,
    c(
      "person_key",
      "namespace",
      "identifier_value",
      "link_method",
      "link_function",
      "reused_identifier",
      "conflicting_link",
      "first_source_table"
    )
  )
  expect_type(out$reused_identifier, "logical")
  expect_type(out$conflicting_link, "logical")
})

test_that("lazy game and play stats contribute the same ids as eager tables", {
  play_stats <- tibble::tibble(
    playId = c("p1", "p2", "p3"),
    athleteId = c(5001L, 5002L, 5001L),
    statTypeId = 1L
  )
  game_player_stats <- tibble::tibble(
    gameId = c(1L, 1L),
    athleteId = c(5002L, 5003L)
  )
  eager <- build_dimension_identifier(
    list(play_stats = play_stats, game_player_stats = game_player_stats)
  )
  lazy <- build_dimension_identifier(
    list(
      play_stats = as_lazy(play_stats),
      game_player_stats = as_lazy(game_player_stats)
    )
  )
  expect_equal(
    dplyr::arrange(lazy, namespace, identifier_value),
    dplyr::arrange(eager, namespace, identifier_value)
  )
  expect_setequal(
    eager$identifier_value[eager$namespace == athlete],
    c("5001", "5002", "5003")
  )
})

test_that("a draft-slot link joins the gsis id to the CFBD id it was drafted as", {
  out <- build_dimension_identifier(
    toy_tables(),
    transfer_links = toy_transfers()
  )
  gsis_row <- row_of(out, gsis, "00-0099402")
  expect_equal(gsis_row$link_method, "draft_slot")
  expect_equal(gsis_row$link_function, "link_nfl_draft")
  expect_equal(
    person_of(out, gsis, "00-0099402"),
    person_of(out, athlete, "402")
  )
})

test_that("a transfer split joins two CFBD ids; the later one is native", {
  out <- build_dimension_identifier(
    toy_tables(),
    transfer_links = toy_transfers()
  )
  earlier <- row_of(out, athlete, "401")
  expect_equal(earlier$link_method, "transfer_link")
  expect_equal(earlier$link_function, "link_transfer_ids")
  expect_equal(row_of(out, athlete, "402")$link_method, "native")
  expect_equal(
    person_of(out, athlete, "401"),
    person_of(out, athlete, "402")
  )
  expect_equal(
    person_of(out, athlete, "401"),
    "college_football_data_athlete:401"
  )
})

test_that("a name-guard failure leaves the nflverse gsis id on its own person", {
  out <- build_dimension_identifier(toy_tables())
  mismatch <- row_of(out, gsis, "00-0099501")
  expect_equal(mismatch$link_method, "unlinked")
  expect_false(mismatch$conflicting_link)
  expect_false(
    person_of(out, gsis, "00-0099501") == person_of(out, athlete, "501")
  )
  expect_equal(
    person_of(out, gsis, "00-0099501"),
    paste0(gsis, ":00-0099501")
  )
})

test_that("a gsis id matched by name to two CFBD ids is flagged, not merged", {
  outcomes <- tibble::tibble(
    playerId = c("701", "702"),
    season = 2024L,
    gsis_id = "00-0077001",
    player = "Chris Williams"
  )
  out <- build_dimension_identifier(list(outcomes = outcomes))
  expect_false(
    person_of(out, athlete, "701") == person_of(out, athlete, "702")
  )
  flagged <- out[
    out$namespace %in%
      c(athlete, gsis) &
      out$identifier_value %in% c("701", "702", "00-0077001"),
  ]
  expect_true(all(flagged$conflicting_link))
  expect_equal(
    person_of(out, gsis, "00-0077001"),
    paste0(gsis, ":00-0077001")
  )
  expect_equal(row_of(out, athlete, "701")$link_method, "undrafted_name_match")
  expect_equal(row_of(out, athlete, "701")$link_function, "resolve_nfl_outcome")
})

test_that("a CFBD id on picks more than seven draft years apart is reused", {
  picks <- tibble::tibble(
    collegeAthleteId = c(900L, 900L, 960L, 960L, 961L),
    nflAthleteId = c(1L, 2L, 3L, 4L, 5L),
    year = c(1985L, 2005L, 2005L, 2005L, 2005L),
    round = c(1L, 1L, 1L, 2L, 3L),
    overall = c(10L, 20L, 21L, 40L, 80L),
    pick = c(10L, 20L, 21L, 8L, 16L),
    name = c("Lionel Watts", "Lionel Watts", "A Two", "A Two", "Lone Pick")
  )
  out <- build_dimension_identifier(list(picks = picks))
  expect_true(row_of(out, athlete, "900")$reused_identifier)
  expect_true(row_of(out, athlete, "960")$reused_identifier)
  expect_false(row_of(out, athlete, "961")$reused_identifier)
})

test_that("a roster id spanning more than seven seasons is reused", {
  roster <- tibble::tibble(
    playerId = c(rep("950", 11), "951"),
    season = c(2010:2020, 2019L),
    team = "Oregon",
    first_name = "Pat",
    last_name = "Long"
  )
  out <- build_dimension_identifier(list(roster = roster))
  expect_true(row_of(out, athlete, "950")$reused_identifier)
  expect_false(row_of(out, athlete, "951")$reused_identifier)
})

test_that("a recruit id joins a roster id only when the name guard passes", {
  roster <- tibble::tibble(
    playerId = c("960", "961"),
    season = 2022L,
    team = "Oregon",
    first_name = c("Ty", "Dre"),
    last_name = c("Carr", "Hollins")
  )
  # link_recruiting() joins on the number, then name-guards: the same number
  # with a different name is a different person.
  recruiting <- tibble::tibble(
    playerId = c("960", "961"),
    recruit_name = c("Ty Carr", "Lou Gehrig"),
    stars = c(4L, 3L),
    rating = c(0.9, 0.8),
    national_rank = c(120L, 800L),
    hs_class = c(2021L, 2021L)
  )
  out <- build_dimension_identifier(
    list(roster = roster, recruiting = recruiting)
  )
  linked <- row_of(out, recruit, "960")
  expect_equal(linked$link_method, "name_guard")
  expect_equal(linked$link_function, "link_recruiting")
  expect_equal(
    person_of(out, recruit, "960"),
    person_of(out, athlete, "960")
  )
  expect_false(
    person_of(out, recruit, "961") == person_of(out, athlete, "961")
  )
})

# contract_dimension_identifier(): explained merges pass, unexplained ones fail.
test_that("contract_dimension_identifier passes the toy world and the conflict case", {
  skip_if_not_installed("pointblank")
  out <- build_dimension_identifier(
    toy_tables(),
    transfer_links = toy_transfers()
  )
  ok <- function(x, links = toy_transfers()) {
    pointblank::all_passed(contract_dimension_identifier(
      x,
      transfer_links = links,
      stop_on_fail = FALSE
    ))
  }
  expect_true(ok(out))
  expect_true(ok(out[0, ]))
  outcomes <- tibble::tibble(
    playerId = c("701", "702"),
    season = 2024L,
    gsis_id = "00-0077001",
    player = "Chris Williams"
  )
  conflict <- build_dimension_identifier(list(outcomes = outcomes))
  expect_true(ok(conflict, links = NULL))
})

test_that("contract_dimension_identifier catches an unexplained merge", {
  skip_if_not_installed("pointblank")
  out <- build_dimension_identifier(
    toy_tables(),
    transfer_links = toy_transfers()
  )
  ok <- function(x) {
    pointblank::all_passed(contract_dimension_identifier(
      x,
      transfer_links = toy_transfers(),
      stop_on_fail = FALSE
    ))
  }
  # 501 has no transfer link and is not recycled: folding it into 402 fails.
  merged <- out
  merged$person_key[
    merged$namespace == athlete & merged$identifier_value == "501"
  ] <-
    person_of(out, athlete, "402")
  expect_false(ok(merged))
})

test_that("contract_dimension_identifier catches a duplicated id and a misplaced flag", {
  skip_if_not_installed("pointblank")
  out <- build_dimension_identifier(
    toy_tables(),
    transfer_links = toy_transfers()
  )
  ok <- function(x) {
    pointblank::all_passed(contract_dimension_identifier(
      x,
      transfer_links = toy_transfers(),
      stop_on_fail = FALSE
    ))
  }
  expect_false(ok(dplyr::bind_rows(out, out[1, ])))
  recruit_flag <- out
  recruit_flag$conflicting_link[recruit_flag$namespace == recruit] <- TRUE
  expect_false(ok(recruit_flag))
  gsis_reuse <- out
  gsis_reuse$reused_identifier[gsis_reuse$namespace == gsis] <- TRUE
  expect_false(ok(gsis_reuse))
})

test_that("contract_dimension_identifier catches a conflicting gsis id that is not alone", {
  skip_if_not_installed("pointblank")
  outcomes <- tibble::tibble(
    playerId = c("701", "702"),
    season = 2024L,
    gsis_id = "00-0077001",
    player = "Chris Williams"
  )
  out <- build_dimension_identifier(list(outcomes = outcomes))
  merged <- out
  merged$person_key[merged$namespace == gsis] <- person_of(out, athlete, "701")
  expect_false(pointblank::all_passed(contract_dimension_identifier(
    merged,
    stop_on_fail = FALSE
  )))
})
