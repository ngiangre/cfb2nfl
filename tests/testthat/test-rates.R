test_that("shrink_rate leaves rates alone when units do not vary", {
  x <- c(10L, 20L, 30L)
  n <- c(100L, 200L, 300L)
  expect_equal(shrink_rate(x, n), rep(0.1, 3))
})

test_that("shrink_rate pulls small units toward the group rate more than large ones", {
  x <- c(1L, 40L, 5L, 60L, 10L)
  n <- c(1L, 100L, 100L, 300L, 200L)
  out <- shrink_rate(x, n)
  m <- sum(x) / sum(n)
  # The 1-for-1 unit moves most of the way back toward the pooled rate.
  expect_lt(abs(out[1] - m), abs(1 - m) / 2)
  # The 40/100 unit stays well above the pooled rate.
  expect_gt(out[2], m)
  expect_lt(abs(out[2] - 0.4), abs(out[1] - 1))
  expect_true(all(out > 0 & out < 1))
})

test_that("shrink_rate shrinks within each group", {
  x <- c(1L, 2L, 30L, 40L)
  n <- c(100L, 100L, 100L, 100L)
  g <- c("a", "a", "b", "b")
  out <- shrink_rate(x, n, group = g)
  expect_true(all(out[g == "a"] < 0.05))
  expect_true(all(out[g == "b"] > 0.25))
})

test_that("shrink_rate returns NA for units with no trials", {
  out <- shrink_rate(c(0L, 5L, 10L), c(0L, 50L, 60L))
  expect_true(is.na(out[1]))
  expect_false(anyNA(out[-1]))
})

test_that("fit_odds_ratio matches fisher.test on each table", {
  out <- fit_odds_ratio(
    a = c(10, 3),
    b = c(20, 7),
    c = c(30, 40),
    d = c(15, 50)
  )
  ft <- stats::fisher.test(matrix(c(10, 30, 20, 15), 2))
  expect_equal(nrow(out), 2L)
  expect_equal(out$odds_ratio[1], unname(ft$estimate))
  expect_equal(c(out$lo[1], out$hi[1]), ft$conf.int[1:2])
  expect_equal(out$p_value[1], ft$p.value)
  # More no-line players in the first row than the second: odds ratio above 1.
  expect_gt(fit_odds_ratio(30, 10, 10, 30)$odds_ratio, 1)
})

test_that("fit_odds_ratio returns NA for a table with an empty row or column", {
  out <- fit_odds_ratio(a = c(0, 5), b = c(0, 5), c = c(3, 5), d = c(4, 5))
  expect_true(all(is.na(out[1, ])))
  expect_false(anyNA(out[2, ]))
})

test_that("shrink_odds_ratio pulls thin tables toward the pooled odds ratio", {
  a <- c(1, 40, 2, 60, 30)
  b <- c(0, 60, 8, 40, 70)
  c <- c(5, 100, 9, 150, 80)
  d <- c(5, 100, 11, 150, 120)
  out <- shrink_odds_ratio(a, b, c, d)
  expect_named(out, c("odds_ratio", "shrunk", "lo", "hi", "pooled"))
  # The 1-to-0 table has an extreme raw odds ratio and moves most.
  moved <- abs(log(out$shrunk) - log(out$odds_ratio))
  expect_equal(which.max(moved), 1L)
  expect_true(all(out$lo < out$shrunk & out$shrunk < out$hi))
  expect_true(all(
    pmin(out$odds_ratio, out$pooled) <= out$shrunk + 1e-12 &
      out$shrunk <= pmax(out$odds_ratio, out$pooled) + 1e-12
  ))
})

test_that("shrink_odds_ratio gives every table the pooled value when they agree", {
  out <- shrink_odds_ratio(c(10, 20), c(10, 20), c(10, 20), c(10, 20))
  expect_equal(out$shrunk, c(1, 1))
  expect_equal(out$pooled, c(1, 1))
})

test_that("share_difference gives the difference with Newcombe's interval", {
  out <- share_difference(
    x1 = c(30, 5),
    n1 = c(100, 10),
    x2 = c(20, 5),
    n2 = c(100, 10)
  )
  expect_equal(out$difference, c(0.1, 0))
  # Newcombe's hybrid score interval from the two Wilson intervals.
  w1 <- wilson(30, 100)
  w2 <- wilson(20, 100)
  expect_equal(
    out$lo[1],
    0.1 - sqrt((0.3 - w1[["lo"]])^2 + (w2[["hi"]] - 0.2)^2)
  )
  expect_equal(
    out$hi[1],
    0.1 + sqrt((w1[["hi"]] - 0.3)^2 + (0.2 - w2[["lo"]])^2)
  )
  expect_true(out$lo[2] < 0 && out$hi[2] > 0)
  expect_true(all(is.na(share_difference(1, 0, 1, 2))))
})
