test_that("build_player_trajectory assembles both stages and marks undrafted", {
  subjects <- tibble::tibble(
    who = c("Drafted Player", "Undrafted Player"),
    cfb_athlete_id = c("100", "200"),
    gsis_id = c("00-d", "00-u")
  )
  roster <- tibble::tibble(
    playerId = c("100", "200", "999"),
    season = c(2015L, 2016L, 2015L),
    team = c("Texas", "Texas A&M", "Other")
  )
  nfl_rosters <- tibble::tibble(
    gsis_id = c("00-d", "00-d", "00-u"),
    season = c(2018L, 2019L, 2021L),
    nfl_team = c("KC", "KC", "BUF")
  )
  nfl_draft_picks <- tibble::tibble(
    gsis_id = "00-d",
    season = 2018L,
    round = 3L,
    pick = 90L
  )

  out <- build_player_trajectory(subjects, roster, nfl_rosters, nfl_draft_picks)

  # Only subject ids; college + distinct NFL seasons (2 subjects: 1+2 and 1+1).
  expect_equal(nrow(out), 5L)
  expect_setequal(out$who, c("Drafted Player", "Undrafted Player"))
  expect_setequal(unique(out$stage), c("College", "NFL"))

  # Draft status is derived from the pick table, not asserted.
  drafted <- out[out$who == "Drafted Player", ]
  expect_true(all(drafted$drafted))
  expect_equal(unique(drafted$draft_year), 2018L)
  expect_equal(unique(drafted$draft_overall), 90L)

  undrafted <- out[out$who == "Undrafted Player", ]
  expect_false(any(undrafted$drafted))
  expect_true(all(is.na(undrafted$draft_year)))
})

test_that("build_player_trajectory errors when the registry lacks required keys", {
  bad <- tibble::tibble(who = "X", cfb_athlete_id = "1")
  expect_error(
    build_player_trajectory(
      bad,
      tibble::tibble(),
      tibble::tibble(),
      tibble::tibble()
    )
  )
})


test_that("name_variant(initials = FALSE) needs more than a shared initial", {
  expect_true(name_variant(
    "Mitchell Trubisky",
    "Mitch Trubisky",
    initials = FALSE
  ))
  expect_true(name_variant("Mo Hurst", "Maurice Hurst", initials = FALSE))
  expect_true(name_variant(
    "Obo Okoronkwo",
    "Ogbonnia Okoronkwo",
    initials = FALSE
  ))
  expect_true(name_variant("Dawaune Smoot", "Dawuane Smoot", initials = FALSE))
  expect_false(name_variant("Donovan Smith", "Devon Smith", initials = FALSE))
  expect_false(name_variant(
    "Duke Johnson",
    "De'Andre Johnson",
    initials = FALSE
  ))
  # The default keeps the shared-initial rule the recruiting link relies on.
  expect_true(name_variant("Donovan Smith", "Devon Smith"))
})

test_that("name_agrees accepts exact names and benign variants, not strangers", {
  expect_true(name_agrees("Avery Brooks", "Avery Brooks"))
  expect_true(name_agrees("Josh Hines-Allen", "Josh Allen"))
  expect_true(name_agrees("Pat Surtain II", "Patrick Surtain"))
  expect_true(name_agrees("Chris Bispham", "Christopher Bispham"))
  expect_false(name_agrees("Joe Mahoney", "Jordan Smyth"))
  expect_false(name_agrees(NA_character_, "Josh Allen"))
  expect_false(name_agrees("Josh Allen", NA_character_))
})

test_that("build_player_trajectory keeps its columns on zero rows", {
  subjects <- tibble::tibble(
    who = c("Drafted Player", "Undrafted Player"),
    cfb_athlete_id = c("100", "200"),
    gsis_id = c("00-d", "00-u")
  )
  roster <- tibble::tibble(
    playerId = c("100", "200"),
    season = c(2015L, 2016L),
    team = c("Texas", "Texas A&M")
  )
  nfl_rosters <- tibble::tibble(
    gsis_id = c("00-d", "00-u"),
    season = c(2018L, 2021L),
    nfl_team = c("KC", "BUF")
  )
  nfl_draft_picks <- tibble::tibble(
    gsis_id = "00-d",
    season = 2018L,
    round = 3L,
    pick = 90L
  )
  full <- build_player_trajectory(
    subjects,
    roster,
    nfl_rosters,
    nfl_draft_picks
  )
  empty <- build_player_trajectory(
    subjects[0, ],
    roster[0, ],
    nfl_rosters[0, ],
    nfl_draft_picks[0, ]
  )
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
