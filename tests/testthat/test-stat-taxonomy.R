# The stat-phase taxonomy makes the long player statistics interpretable. Guard its
# shape, the phase-ambiguous fumbles split, and the coverage contract.

test_that("read_stat_taxonomy() has valid, distinct, fully-populated rows", {
  tax <- read_stat_taxonomy()
  expect_setequal(
    names(tax),
    c(
      "category",
      "statType",
      "statistic_category",
      "statistic",
      "phase",
      "label",
      "kind",
      "description"
    )
  )
  expect_true(all(tax$phase %in% c("offense", "defense", "special_teams")))
  expect_true(all(tax$kind %in% c("scoring", "volume", "rate")))
  expect_false(anyNA(tax[c("category", "statType", "phase", "label", "kind")]))
  # No duplicate (category, statType) pairs.
  expect_equal(
    nrow(tax),
    nrow(dplyr::distinct(tax, .data$category, .data$statType))
  )
})

test_that("fumbles are split by statType, not lumped into one phase", {
  tax <- read_stat_taxonomy()
  fum <- tax[tax$category == "fumbles", ]
  expect_equal(fum$phase[fum$statType == "FUM"], "offense")
  expect_equal(fum$phase[fum$statType == "LOST"], "offense")
  expect_equal(fum$phase[fum$statType == "REC"], "defense")
})

test_that("contract_stat_taxonomy coverage passes when all pairs are mapped", {
  skip_if_not_installed("pointblank")
  ps <- tibble::tibble(
    league = "college_football_data",
    statistic_category = c("passing", "rushing", "defensive"),
    statistic = c("td", "yds", "sacks")
  )
  agents <- contract_stat_taxonomy(ps, stop_on_fail = FALSE)
  expect_true(pointblank::all_passed(agents$lookup))
  expect_true(pointblank::all_passed(agents$coverage))
})

test_that("contract_stat_taxonomy coverage fails on an unmapped pair", {
  skip_if_not_installed("pointblank")
  ps <- tibble::tibble(
    league = "college_football_data",
    statistic_category = c("passing", "newphase"),
    statistic = c("td", "mystery")
  )
  agents <- contract_stat_taxonomy(ps, stop_on_fail = FALSE)
  expect_false(pointblank::all_passed(agents$coverage))
})

test_that("contract_stat_taxonomy coverage skips NFL rows", {
  skip_if_not_installed("pointblank")
  ps <- tibble::tibble(
    league = c("college_football_data", "national_football_league"),
    statistic_category = c("passing", NA),
    statistic = c("td", "pass_yards")
  )
  agents <- contract_stat_taxonomy(ps, stop_on_fail = FALSE)
  expect_true(pointblank::all_passed(agents$coverage))
})
