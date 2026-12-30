# build_dimension_identifier(tables, transfer_links): one row per
# (namespace, identifier_value) across the supplied published tables. Edge
# cases come from real fixtures plus small inline rows.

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

# Real fixture rows plus a few inline edge cases the real cast cannot supply:
# a transfer split across two CFBD ids (401 Troy, 402 LSU), a draft slot whose
# name guard fails (501), a benign name variant (603), a pick with no CFBD id
# (pre-2004), an agreeing slot, a gsis-only person and a Sports Reference-only
# combine invitee. The extra rows keep the fixtures' own column shapes.
toy_tables <- function() {
  skip_if_not(
    all(c("roster", "picks", "fact_membership_season") %in% fixture_names()),
    "CFBD fixtures not built"
  )
  fact <- load_fixture("fact_membership_season")
  org <- load_fixture("dimension_organization")
  weekly <- membership_nfl_roster_weekly(load_fixture("fact_membership_week"))
  roster_rows <- tibble::tibble(
    playerId = rep(c("401", "402", "603"), c(2, 2, 2)),
    season = c(2022L, 2023L, 2024L, 2025L, 2024L, 2025L),
    first_name = rep(c("Owen", "Jalen"), c(4, 2)),
    last_name = rep(c("Reyes", "Smith"), c(4, 2)),
    team = rep(c("Troy", "LSU", "Oregon"), each = 2)
  )
  pick_rows <- tibble::tibble(
    collegeAthleteId = c(9101L, 9101L, 402L, 501L, 602L, 603L, NA),
    year = c(2026L, 1985L, 2026L, 2026L, 2026L, 2026L, 1998L),
    overall = c(40L, 87L, 150L, 80L, 41L, 81L, 1L),
    round = c(2L, 4L, 5L, 3L, 2L, 3L, 1L),
    pick = c(8L, 3L, 6L, 16L, 9L, 17L, 1L),
    name = c(
      "Avery Brooks",
      "Lionel Watts",
      "Owen Reyes",
      "Joe Mahoney",
      "Jalen Smith",
      "Josh Hines-Allen",
      "Pat Hadley"
    ),
    nflAthleteId = c(4430101L, 3101987L, rep(NA_integer_, 5)),
    collegeTeam = c(
      "Alabama",
      "Auburn",
      "LSU",
      "Troy",
      "Oregon",
      "Kentucky",
      NA
    ),
    nflTeam = c("Kansas City", "Buffalo", rep(NA_character_, 5)),
    position = "Running Back"
  )
  slot_rows <- tibble::tibble(
    season = 2026L,
    round = c(2L, 5L, 3L, 3L),
    pick = c(40L, 150L, 80L, 81L),
    gsis_id = c("00-0099101", "00-0099402", "00-0099501", "00-0099603"),
    pfr_player_id = c("BrooAv00", "ReyeOw00", "SmytJo00", "AlleJo00"),
    pfr_player_name = c(
      "Avery Brooks",
      "Owen Reyes",
      "Jordan Smyth",
      "Josh Allen"
    ),
    position = "RB",
    side = "O",
    college = c("Alabama", "LSU", "Michigan", "Kentucky"),
    team = c("KC", "LV", "NYJ", "TEN")
  )
  nfl_picks <- load_fixture("nfl_draft_picks")
  list(
    roster = dplyr::bind_rows(load_fixture("roster"), roster_rows),
    player_stats = load_fixture("player_stats"),
    picks = dplyr::bind_rows(load_fixture("picks"), pick_rows),
    nfl_draft_picks = dplyr::bind_rows(nfl_picks, slot_rows),
    combine = dplyr::bind_rows(
      load_fixture("combine"),
      tibble::tibble(
        player_name = "Sam Ortiz",
        pfr_id = "OrtiSa00",
        cfb_id = "sam-ortiz-2"
      )
    ),
    recruiting = load_fixture("recruiting"),
    coaches = membership_coaches(fact, org),
    nfl_rosters = membership_nfl_roster(fact),
    nfl_rosters_weekly = dplyr::bind_rows(
      weekly,
      tibble::tibble(
        gsis_id = "00-0099201",
        pfr_id = "DuprCo00",
        full_name = "Cole Dupree",
        season = 2026L
      )
    ),
    nfl_player_stats = load_fixture("nfl_player_stats"),
    nfl_snap_counts = load_fixture("nfl_snap_counts")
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
      if (!length(vals)) {
        next
      }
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
      "first_source_table",
      "strong_bridge"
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
    playerId = c(5002L, 5003L)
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

person_table <- function(
  tables = toy_tables(),
  transfer_links = toy_transfers()
) {
  identifier <- build_dimension_identifier(
    tables,
    transfer_links = transfer_links
  )
  list(
    identifier = identifier,
    person = build_dimension_person(identifier, tables)
  )
}

test_that("build_dimension_person has one row per identifier component", {
  x <- person_table()
  expect_equal(nrow(x$person), dplyr::n_distinct(x$identifier$person_key))
  expect_equal(anyDuplicated(x$person$person_key), 0L)
  expect_setequal(x$person$person_key, x$identifier$person_key)
})

test_that("identifier_count counts each id the person holds", {
  x <- person_table()
  counts <- dplyr::count(x$identifier, .data$person_key, name = "n")
  joined <- dplyr::left_join(x$person, counts, by = "person_key")
  expect_equal(joined$identifier_count, joined$n)
})

test_that("a transfer split is one person anchored on the lowest CFBD id", {
  x <- person_table()
  key <- person_of(x$identifier, athlete, "402")
  expect_equal(key, person_of(x$identifier, athlete, "401"))
  expect_equal(key, paste0(athlete, ":401"))
  row <- x$person[x$person$person_key == key, ]
  expect_equal(row$full_name, "Owen Reyes")
  expect_equal(row$identifier_count, sum(x$identifier$person_key == key))
  # Both CFBD ids, the draft-slot gsis id and the PFR id.
  expect_gte(row$identifier_count, 4L)
})

test_that("a roster name wins over a picks name for the same person", {
  tables <- toy_tables()
  tables$picks$name[tables$picks$collegeAthleteId == 402L] <- "O. Reyes"
  x <- person_table(tables)
  row <- x$person[x$person$person_key == paste0(athlete, ":401"), ]
  expect_equal(row$full_name, "Owen Reyes")
  expect_equal(row$name_source, "roster")
})

test_that("a name falls through to the next source when earlier ones lack one", {
  tables <- toy_tables()
  tables$roster <- tables$roster[tables$roster$playerId != "602", ]
  x <- person_table(tables)
  row <- x$person[
    x$person$person_key == person_of(x$identifier, athlete, "602"),
  ]
  expect_equal(row$full_name, "Jalen Smith")
  expect_equal(row$name_source, "picks")
})

test_that("a gsis-only person is named from nflverse", {
  x <- person_table()
  key <- person_of(x$identifier, gsis, "00-0099201")
  row <- x$person[x$person$person_key == key, ]
  expect_equal(row$full_name, "Cole Dupree")
  expect_equal(row$name_source, "nflverse")
})

test_that("a pick with only an NFL athlete id is named from the pick", {
  tables <- toy_tables()
  tables$picks$collegeAthleteId[1] <- NA_integer_
  x <- person_table(tables)
  nfl_id <- as.character(tables$picks$nflAthleteId[1])
  row <- x$person[
    x$person$person_key == person_of(x$identifier, nfl_athlete, nfl_id),
  ]
  expect_equal(row$full_name, tables$picks$name[1])
  expect_equal(row$name_source, "picks")
})

test_that("a person known only by a Sports Reference id takes the combine name", {
  x <- person_table()
  key <- person_of(x$identifier, sports_ref, "sam-ortiz-2")
  row <- x$person[x$person$person_key == key, ]
  expect_false(is.na(row$full_name))
  expect_equal(row$name_source, "combine")
})

test_that("merged_reused_identifier is TRUE only for people holding a recycled id", {
  x <- person_table()
  reused_keys <- unique(x$identifier$person_key[x$identifier$reused_identifier])
  expect_equal(
    x$person$person_key[x$person$merged_reused_identifier],
    reused_keys
  )
})

test_that("the person table carries no measurements or places", {
  x <- person_table()
  expect_false(any(c("height", "weight", "hometown") %in% names(x$person)))
})

test_that("contract_dimension_person passes the toy world", {
  skip_if_not_installed("pointblank")
  x <- person_table()
  expect_true(pointblank::all_passed(contract_dimension_person(
    x$person,
    x$identifier,
    stop_on_fail = FALSE
  )))
})

test_that("contract_dimension_person catches a duplicated or missing person", {
  skip_if_not_installed("pointblank")
  x <- person_table()
  ok <- function(p) {
    pointblank::all_passed(contract_dimension_person(
      p,
      x$identifier,
      stop_on_fail = FALSE
    ))
  }
  expect_false(ok(dplyr::bind_rows(x$person, x$person[1, ])))
  expect_false(ok(x$person[-1, ]))
})

# build_fact_draft_selection(): one row per draft pick, with the selectee
# resolved through the identifier dimension and the two sources compared.

fact_table <- function() {
  x <- person_table()
  tables <- toy_tables()
  fact <- build_fact_draft_selection(
    tables$picks,
    tables$nfl_draft_picks,
    x$identifier
  )
  list(
    identifier = x$identifier,
    person = x$person,
    fact = fact
  )
}

row_of_pick <- function(fact, year, overall) {
  fact[fact$draft_year == year & fact$overall_pick == overall, ]
}

test_that("one row per pick, with the designed columns and key", {
  x <- fact_table()
  expect_equal(nrow(x$fact), nrow(toy_tables()$picks))
  expect_named(
    x$fact,
    c(
      "draft_year",
      "round",
      "pick_in_round",
      "overall_pick",
      "selectee_person_key",
      "nflverse_selectee_person_key",
      "sources_agree",
      "national_football_league_club",
      "college_team",
      "position",
      "side_of_ball",
      "age_at_draft"
    )
  )
  expect_false(
    anyDuplicated(
      x$fact[c("draft_year", "round", "pick_in_round")]
    ) >
      0
  )
})

test_that("an agreeing slot resolves to the CFBD person", {
  x <- fact_table()
  picks <- toy_tables()$picks
  burrow <- row_of_pick(x$fact, 2020, 1)
  source <- picks[picks$year == 2020 & picks$overall == 1, ]
  expect_true(burrow$sources_agree)
  expect_equal(
    burrow$selectee_person_key,
    person_of(x$identifier, athlete, as.character(source$collegeAthleteId))
  )
  expect_true(is.na(burrow$nflverse_selectee_person_key))
  expect_equal(burrow$national_football_league_club, source$nflTeam)
  expect_equal(burrow$college_team, source$collegeTeam)
  expect_equal(burrow$pick_in_round, source$pick)
  expect_equal(burrow$side_of_ball, "offense")
  expect_false(is.na(burrow$age_at_draft))
})

test_that("the split transfer resolves to its folded person", {
  # Owen Reyes' draft id 402 is folded into 401 by transfer_links (0057), so
  # the pick's person is the earlier id's component.
  x <- fact_table()
  reyes <- row_of_pick(x$fact, 2026, 150)
  expect_true(reyes$sources_agree)
  expect_equal(
    reyes$selectee_person_key,
    person_of(x$identifier, athlete, "401")
  )
})

test_that("a name-guard failure keeps the two people apart", {
  x <- fact_table()
  mahoney <- row_of_pick(x$fact, 2026, 80)
  expect_false(mahoney$sources_agree)
  expect_equal(
    mahoney$selectee_person_key,
    person_of(x$identifier, athlete, "501")
  )
  expect_equal(
    mahoney$nflverse_selectee_person_key,
    person_of(x$identifier, gsis, "00-0099501")
  )
})

test_that("a benign name variant agrees (issue #243)", {
  x <- fact_table()
  hines <- row_of_pick(x$fact, 2026, 81)
  expect_true(hines$sources_agree)
  expect_equal(
    hines$selectee_person_key,
    person_of(x$identifier, athlete, "603")
  )
  expect_true(is.na(hines$nflverse_selectee_person_key))
})

test_that("a pick outside the nflverse window has no source comparison", {
  x <- fact_table()
  hadley <- row_of_pick(x$fact, 1998, 1)
  expect_true(is.na(hadley$sources_agree))
  expect_true(is.na(hadley$selectee_person_key))
  expect_true(is.na(hadley$nflverse_selectee_person_key))
  # A pre-2004 pick with a CFBD id still resolves its selectee.
  watts <- row_of_pick(x$fact, 1985, 87)
  expect_true(is.na(watts$sources_agree))
  expect_equal(
    watts$selectee_person_key,
    person_of(x$identifier, athlete, "9101")
  )
})

test_that("side_of_ball is spelled out", {
  x <- fact_table()
  expect_true(all(
    stats::na.omit(x$fact$side_of_ball) %in%
      c("offense", "defense", "special_teams")
  ))
  tables <- toy_tables()
  picks <- tables$picks
  slots <- tables$nfl_draft_picks
  slots$side <- rep_len(c("O", "D", "S"), nrow(slots))
  x2 <- person_table(
    tables = utils::modifyList(tables, list(nfl_draft_picks = slots))
  )
  fact2 <- build_fact_draft_selection(
    picks,
    slots,
    x2$identifier
  )
  expect_setequal(
    unique(fact2$side_of_ball[!is.na(fact2$side_of_ball)]),
    c("offense", "defense", "special_teams")
  )
})

test_that("real data builds 13,080 draft selections", {
  skip_if_not_installed("DBI")
  skip_if_not_installed("duckdb")
  skip_without_checkout()
  db <- checkout_path("data", "cfb2nfl.duckdb")
  skip_if_not(file.exists(db), "real DuckDB not present")
  con <- DBI::dbConnect(
    duckdb::duckdb(),
    db,
    read_only = TRUE
  )
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  tables <- list(
    picks = DBI::dbGetQuery(con, "SELECT * FROM picks"),
    nfl_draft_picks = DBI::dbGetQuery(con, "SELECT * FROM nfl_draft_picks")
  )
  identifier <- build_dimension_identifier(tables)
  fact <- build_fact_draft_selection(
    tables$picks,
    tables$nfl_draft_picks,
    identifier
  )
  expect_equal(nrow(fact), 13080L)
  # Every real pick resolves a selectee through the fallback chain.
  expect_false(any(is.na(fact$selectee_person_key)))
})

test_that("contract_fact_draft_selection passes the toy world", {
  skip_if_not_installed("pointblank")
  x <- fact_table()
  expect_true(pointblank::all_passed(contract_fact_draft_selection(
    x$fact,
    toy_tables()$picks,
    x$person,
    stop_on_fail = FALSE
  )))
})

test_that("contract_fact_draft_selection catches a bad fact", {
  skip_if_not_installed("pointblank")
  x <- fact_table()
  ok <- function(f) {
    pointblank::all_passed(contract_fact_draft_selection(
      f,
      toy_tables()$picks,
      x$person,
      stop_on_fail = FALSE
    ))
  }
  # A duplicated slot.
  expect_false(ok(dplyr::bind_rows(x$fact, x$fact[1, ])))
  # A dropped pick.
  expect_false(ok(x$fact[-1, ]))
  # A selectee that resolves to nobody.
  orphan <- x$fact
  orphan$selectee_person_key[1] <- "college_football_data_athlete:999999"
  expect_false(ok(orphan))
  # An unspelled side of ball.
  bad_side <- x$fact
  bad_side$side_of_ball[!is.na(bad_side$side_of_ball)][1] <- "O"
  expect_false(ok(bad_side))
})

test_that("contract_dimension_identifier accepts the documented exceptions", {
  skip_if_not_installed("pointblank")
  x <- person_table()
  ok <- function(id) {
    pointblank::all_passed(contract_dimension_identifier(
      id,
      transfer_links = toy_transfers(),
      stop_on_fail = FALSE
    ))
  }
  # Two Sports Reference slugs one source-variant bridge joined: explained.
  variant <- x$identifier
  extra <- variant[1, ]
  extra$namespace <- sports_ref
  extra$identifier_value <- "same-person-1"
  extra$link_method <- "same_source_row"
  extra$reused_identifier <- FALSE
  extra$conflicting_link <- FALSE
  variant <- dplyr::bind_rows(
    variant,
    extra,
    dplyr::mutate(
      extra,
      identifier_value = "same-person-2",
      link_method = "draft_slot"
    )
  )
  expect_true(ok(variant))
  # A non-positive CFBD athlete id is a placeholder, not a person split.
  placeholder <- x$identifier
  extra2 <- row_of(x$identifier, athlete, "9101")
  extra2$identifier_value <- "-42"
  extra2$link_method <- "native"
  extra2$reused_identifier <- FALSE
  extra2$conflicting_link <- FALSE
  placeholder <- dplyr::bind_rows(placeholder, extra2)
  expect_true(ok(placeholder))
  # Two real athlete ids joined only by an outcome-side name match are no
  # longer accepted: the name-variant fold must explain them (#244). Attach
  # the extra id to a person outside the transfer fold.
  split <- x$identifier
  extra3 <- split[
    split$namespace == athlete & split$identifier_value == "501",
  ][1, ]
  extra3$identifier_value <- "999999"
  extra3$link_method <- "undrafted_name_match"
  extra3$reused_identifier <- FALSE
  extra3$conflicting_link <- FALSE
  split <- dplyr::bind_rows(split, extra3)
  expect_false(ok(split))
  # The same split with a non-positive CFBD placeholder id on the person
  # stays the counted exception (decision 0060, #244): the fold cannot reach
  # a placeholder row.
  phony <- dplyr::bind_rows(
    split,
    dplyr::mutate(
      extra3,
      identifier_value = "-42",
      link_method = "native"
    )
  )
  expect_true(ok(phony))
  # But two unrelated athletes the same gsis claims stay conflicted.
  conf <- x$identifier
  conf2 <- conf[conf$namespace == gsis, ][1, ]
  conf3 <- conf[conf$namespace == athlete, ][1, ]
  conf3$person_key <- "college_football_data_athlete:777"
  expect_false(ok(dplyr::bind_rows(conf, conf3)))
})

test_that("identifier_roots names each component by its lowest node", {
  expect_identical(
    identifier_roots(6L, c(2L, 5L, 3L), c(4L, 6L, 4L)),
    c(1L, 2L, 2L, 2L, 5L, 5L)
  )
  expect_identical(identifier_roots(3L, integer(), integer()), 1:3)
  # A chain whose edges arrive in the worst order still collapses.
  expect_identical(identifier_roots(5L, 4:1, 5:2), rep(1L, 5))
})

test_that("strong_bridge_flag needs several athlete ids on one strong root", {
  person <- c("p1", "p1", "p1", "p2", "p2", "p3")
  athlete <- c(TRUE, TRUE, FALSE, TRUE, TRUE, TRUE)
  root <- c(1L, 1L, 9L, 2L, 3L, 4L)
  expect_identical(
    strong_bridge_flag(person, athlete, root),
    c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE)
  )
})

test_that("identifier_edges and identifier_name_sources keep their columns on zero rows", {
  skip_if_not("outcomes" %in% fixture_names(), "CFBD fixtures not built")
  tables <- list(
    roster = load_fixture("roster"),
    picks = load_fixture("picks"),
    nfl_draft_picks = load_fixture("nfl_draft_picks")
  )
  none <- lapply(tables, \(x) x[0, ])
  edges <- identifier_edges(tables)
  expect_identical(
    names(suppressWarnings(identifier_edges(none))),
    names(edges)
  )
  expect_identical(nrow(suppressWarnings(identifier_edges(none))), 0L)
  names_src <- identifier_name_sources(tables)
  expect_identical(
    names(suppressWarnings(identifier_name_sources(none))),
    names(names_src)
  )
})

test_that("identifier_nodes and build_dimension_person keep their columns on zero rows", {
  tables <- toy_tables()
  empty_tables <- lapply(tables, \(x) x[0, ])
  full_nodes <- identifier_nodes(tables)
  empty_nodes <- identifier_nodes(empty_tables)
  expect_identical(nrow(empty_nodes), 0L)
  expect_identical(names(empty_nodes), names(full_nodes))

  identifier <- build_dimension_identifier(
    tables,
    transfer_links = toy_transfers()
  )
  full <- build_dimension_person(identifier, tables)
  empty <- build_dimension_person(identifier[0, ], empty_tables)
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
