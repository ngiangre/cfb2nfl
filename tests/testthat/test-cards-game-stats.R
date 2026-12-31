# Game-stat distributions card (feature F25): per-game values of every count
# stat. Synthetic box-score rows, so the rules are checked without the data.

test_that("the catalog lists count stats once, with positive bin widths", {
  cat <- game_stat_catalog()
  expect_false(anyDuplicated(cat$stat) > 0)
  expect_true(all(cat$width > 0))
  # Derived stats are functions of the counts, so they are not listed.
  expect_false(any(
    cat$stat_type %in% c("AVG", "LONG", "PCT", "QBR", "C/ATT", "FG", "XP")
  ))
  expect_equal(cat$width[cat$stat == "passing YDS"], 25)
  expect_equal(cat$width[cat$stat == "defensive SACKS"], 0.5)
})

gps_fixture <- function() {
  tibble::tibble(
    league = "college_football_data",
    game_identifier = c(rep("1", 8), "2", "3"),
    identifier_namespace = "college_football_data_athlete",
    identifier_value = c("q", "q", "q", "d", "r", "k", "q", "q", "q", "q"),
    statistic_category = c(
      "passing",
      "passing",
      "passing",
      "defensive",
      "rushing",
      "kicking",
      "passing",
      "passing",
      "passing",
      "passing"
    ),
    statistic = c(
      "completions",
      "attempts",
      "avg",
      "pd",
      "yds",
      "field_goal_attempts",
      "field_goals_made",
      "yds",
      "yds",
      "yds"
    ),
    statistic_value = c(20, 31, 8.1, 0, -4, 2, 0, 250, 300, 100),
    season = c(rep(2020L, 9), 2026L)
  )
}

# Game 2 is a postseason game, so only games 1 and 3 can be regular season.
pg_fixture <- function() {
  tibble::tibble(
    playerId = c("q", "d", "r", "k", "q", "q"),
    gameId = c(1L, 1L, 1L, 1L, 2L, 3L),
    seasonType = c(
      "regular",
      "regular",
      "regular",
      "regular",
      "postseason",
      "regular"
    ),
    team = "Alpha",
    team_conference = "SEC"
  )
}

test_that("values keep split measures, drop derived stats, zeros and other seasons", {
  v <- game_stat_values(gps_fixture(), pg_fixture(), through = 2025L)
  got <- stats::setNames(v$value, v$stat)
  expect_equal(
    got[order(names(got))],
    c(
      `kicking FGA` = 2,
      `passing ATT` = 31,
      `passing COMP` = 20,
      `passing YDS` = 250,
      `rushing YDS` = -4
    )
  )
  # FGM 0 and PD 0 are recorded zeros: not plotted.
  expect_false(any(v$value == 0))
  expect_equal(unique(v$team), "Alpha")
  expect_equal(unique(v$conference), "SEC")
})

test_that("values read a lazy dataset the same as a data frame", {
  expect_equal(
    game_stat_values(as_lazy(gps_fixture()), as_lazy(pg_fixture()), 2025L),
    game_stat_values(gps_fixture(), pg_fixture(), through = 2025L)
  )
})

test_that("catalog names map to the long table's statistics", {
  cat <- game_stat_catalog()
  expect_equal(cat$statistic[cat$stat == "passing COMP"], "completions")
  expect_equal(cat$statistic[cat$stat == "kicking XPA"], "extra_point_attempts")
  expect_equal(cat$statistic[cat$stat == "defensive QB HUR"], "qb_hur")
  expect_equal(
    cat$statistic_category[cat$stat == "kickReturns NO"],
    "kickreturns"
  )
})

test_that("bins are fixed per stat from the pooled values, with an open top bin", {
  v <- tibble::tibble(
    stat = c(rep("rushing YDS", 1000), rep("rushing CAR", 3)),
    value = c(-23, seq_len(998), 400, 1, 2, 3)
  )
  b <- game_stat_bins(v)
  yds <- b[b$stat == "rushing YDS", ]
  expect_equal(yds$width, 10)
  expect_equal(yds$lo, -30)
  p995 <- stats::quantile(v$value[v$stat == "rushing YDS"], 0.995)
  expect_equal(yds$top, unname(ceiling(p995 / 10) * 10))
  car <- b[b$stat == "rushing CAR", ]
  expect_equal(c(car$lo, car$width), c(0, 1))
})

test_that("binning keeps every value in exactly one bin", {
  v <- tibble::tibble(
    stat = "rushing YDS",
    value = c(-23, -1, 1, 9, 10, 55, 427),
    group = "Running back"
  )
  b <- tibble::tibble(stat = "rushing YDS", width = 10, lo = -30, top = 50)
  out <- bin_game_stats(v, b, .by = "group")
  expect_equal(sum(out$games), nrow(v))
  expect_equal(out$bin, c(-30, -10, 0, 10, 50))
  expect_equal(out$games, c(1L, 1L, 2L, 1L, 2L))
})

test_that("bin labels name ranges and the open top bin", {
  expect_equal(
    game_stat_bin_label(c(-10, 0, 50), width = 10, top = 50),
    c("-10 to -1", "0 to 9", "50 or more")
  )
  expect_equal(
    game_stat_bin_label(c(1, 1.5), width = 0.5, top = 4),
    c("1", "1.5")
  )
})

test_that("one-value bars centre on their value, wider bars span their range", {
  b <- game_stat_bar(c(2, 1.5, 10), c(1, 0.5, 10))
  expect_equal(b$centre, c(2, 1.5, 15))
  expect_equal(b$xmin, c(1.5, 1.25, 10))
  expect_equal(b$xmax, c(2.5, 1.75, 20))
})

test_that("FBS conferences keep their name and everything else pools", {
  expect_equal(
    game_stat_conference(
      c("SEC", "Pac-10", "Big Sky", NA, "Heartland"),
      c(3, 3, 1, NA, NA)
    ),
    c("SEC", "Pac-12", "FCS and below", "FCS and below", "FCS and below")
  )
})

test_that("the plotly view has one frame per stat and season and fixed traces", {
  binned <- tidyr::expand_grid(
    stat = c("rushing CAR", "passing ATT"),
    season = c("All seasons", "2024"),
    panel = c("Alpha", "Beta"),
    bin = c(1, 2)
  ) |>
    dplyr::mutate(lo = 0, width = 1, top = 30, games = 5L)
  # A panel with no rows in one frame still gets its (empty) trace.
  binned <- binned[
    !(binned$panel == "Beta" &
      binned$season == "2024" &
      binned$stat == "rushing CAR"),
  ]
  w <- game_stat_plotly(
    binned,
    panels = c("Alpha", "Beta"),
    colours = c(Alpha = "#111111", Beta = "#222222")
  )
  fr <- w$x$frames
  expect_length(fr, 4)
  expect_setequal(
    vapply(fr, `[[`, "", "name"),
    c(
      "rushing CAR|All seasons",
      "rushing CAR|2024",
      "passing ATT|All seasons",
      "passing ATT|2024"
    )
  )
  expect_true(all(lengths(lapply(fr, `[[`, "data")) == 2))
  expect_length(w$x$layout$updatemenus[[1]]$buttons, 2)
  # Each panel's bars are shares of that panel's games.
  first <- fr[[1]]$data[[1]]
  expect_equal(sum(unlist(first$y)), 100)
})

test_that("game_stat_bins and bin_game_stats keep their columns on zero rows", {
  v <- tibble::tibble(
    stat = c("rushing YDS", "rushing YDS", "rushing CAR"),
    value = c(-23, 50, 3),
    group = "Running back"
  )
  full <- game_stat_bins(v)
  empty <- suppressWarnings(game_stat_bins(v[0, ]))
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))

  b <- tibble::tibble(stat = "rushing YDS", width = 10, lo = -30, top = 50)
  full <- bin_game_stats(v, b, .by = "group")
  empty <- bin_game_stats(v[0, ], b[0, ], .by = "group")
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
