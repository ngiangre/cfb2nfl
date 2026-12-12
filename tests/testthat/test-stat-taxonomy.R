# The stat-phase taxonomy makes the long player statistics interpretable. Guard its
# shape, the phase-ambiguous fumbles split, and the coverage contract.

test_that("stat_taxonomy() has valid, distinct, fully-populated rows", {
  tax <- stat_taxonomy()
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
  tax <- stat_taxonomy()
  fum <- tax[tax$category == "fumbles", ]
  expect_equal(fum$phase[fum$statType == "FUM"], "offense")
  expect_equal(fum$phase[fum$statType == "LOST"], "offense")
  expect_equal(fum$phase[fum$statType == "REC"], "defense")
})

test_that("label_stats() disambiguates a bare TD by phase", {
  stats <- tibble::tibble(
    playerId = c("1", "1"),
    category = c("passing", "defensive"),
    statType = c("TD", "TD"),
    stat = c("20", "2")
  )
  out <- label_stats(stats)
  expect_equal(out$phase, c("offense", "defense"))
  expect_equal(out$label, c("Passing touchdowns", "Defensive touchdowns"))
  expect_equal(nrow(out), nrow(stats))
})

test_that("label_stats() joins a statistic_* slice on the snake-case names", {
  stats <- tibble::tibble(
    statistic_category = c("passing", "defensive", "defensive"),
    statistic = c("td", "td", "qb_hur")
  )
  out <- label_stats(stats)
  expect_equal(
    out$label,
    c("Passing touchdowns", "Defensive touchdowns", "Quarterback hurries")
  )
  expect_equal(nrow(out), nrow(stats))
  # Every taxonomy row has a distinct snake-case key.
  tax <- stat_taxonomy()
  expect_false(anyDuplicated(tax[c("statistic_category", "statistic")]) > 0)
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
