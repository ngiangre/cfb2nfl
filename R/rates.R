# Rates for small groups (Post 2 of plans/conferences-teams.md): a school
# with 1 draftee from 3 players should not outrank Alabama, so raw rates are
# pulled toward their group's rate in proportion to how little data they have.

#' Shrink rates toward their group rate (beta-binomial empirical Bayes)
#'
#' Estimates, within each group, how much true rates vary between units
#' beyond binomial sampling noise (method of moments), then returns each
#' unit's posterior mean `(x + k * m) / (n + k)`, where `m` is the group's
#' pooled rate and `k` the prior strength. Units with few trials move most of
#' the way to `m`; units with many barely move. If the units vary no more
#' than chance alone predicts, every unit gets `m`.
#'
#' @param x Integer successes per unit (e.g. players drafted).
#' @param n Integer trials per unit (e.g. eligible players), `x <= n`.
#' @param group Optional grouping vector (e.g. conference); shrinkage is
#'   toward each group's own pooled rate. `NULL` pools everything.
#' @return Numeric vector of shrunk rates, `NA` where `n == 0`.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' # Draftees per exit at three schools. Troy's 0 of 3 is too few to trust,
#' # so it moves most of the way to the overall rate; the large schools barely move.
#' x <- c(12, 2, 0)
#' n <- c(40, 40, 3)
#' round(cbind(raw = x / n, shrunk = shrink_rate(x, n)), 3)
#' }
shrink_rate <- function(x, n, group = NULL) {
  stopifnot(length(x) == length(n), all(x <= n, na.rm = TRUE))
  if (is.null(group)) {
    group <- rep(1L, length(x))
  }
  out <- rep(NA_real_, length(x))
  for (g in unique(group)) {
    i <- which(group == g & n > 0)
    if (length(i) == 0L) {
      next
    }
    m <- sum(x[i]) / sum(n[i])
    p <- x[i] / n[i]
    # Between-unit variance of raw rates minus the share expected from
    # binomial noise alone is the true-rate variance tau2.
    # Trial-weighted, so binomial noise contributes m(1-m) per unit / total n.
    s2 <- stats::weighted.mean((p - m)^2, n[i])
    noise <- m * (1 - m) * length(i) / sum(n[i])
    tau2 <- s2 - noise
    out[i] <- if (length(i) < 2L || tau2 <= 0 || m %in% c(0, 1)) {
      m
    } else {
      k <- max(m * (1 - m) / tau2 - 1, 0)
      (x[i] + k * m) / (n[i] + k)
    }
  }
  out
}

#' Odds ratios for 2x2 tables, with Fisher's exact test
#'
#' Each table has a first row (say NFL-bound players) of `a` with the
#' outcome and `b` without, and a second row of `c` with and `d` without.
#' The odds ratio is the odds of the outcome in the first row over the
#' second; above 1, the first row has it more often. Estimate, interval and
#' p-value come from [stats::fisher.test()] (conditional maximum likelihood,
#' exact interval), so they behave with small counts.
#'
#' @param a,b First row: counts with and without the outcome.
#' @param c,d Second row: counts with and without the outcome.
#' @param conf_level Confidence level of the interval.
#' @return A tibble, one row per table: `odds_ratio`, `lo`, `hi`, `p_value`;
#'   all `NA` for a table with an empty row or column.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' # 30 of 40 NFL-bound players and 10 of 40 others lack a bowl line.
#' fit_odds_ratio(a = 30, b = 10, c = 10, d = 30)
#' }
fit_odds_ratio <- function(a, b, c, d, conf_level = 0.95) {
  stopifnot(length(unique(lengths(list(a, b, c, d)))) == 1L)
  rows <- Map(
    function(a, b, c, d) {
      if (anyNA(c(a, b, c, d)) || min(a + b, c + d, a + c, b + d) == 0) {
        return(tibble::tibble(
          odds_ratio = NA_real_,
          lo = NA_real_,
          hi = NA_real_,
          p_value = NA_real_
        ))
      }
      ft <- stats::fisher.test(
        matrix(c(a, c, b, d), 2),
        conf.level = conf_level
      )
      tibble::tibble(
        odds_ratio = unname(ft$estimate),
        lo = ft$conf.int[1],
        hi = ft$conf.int[2],
        p_value = ft$p.value
      )
    },
    a,
    b,
    c,
    d
  )
  dplyr::bind_rows(rows)
}

#' Shrink the odds ratios of many small 2x2 tables toward their pooled value
#'
#' For units too small to read alone (one school's NFL-bound players). Each
#' table's log odds ratio (0.5 added to every cell, so empty cells stay
#' finite) is pulled toward the random-effects pooled log odds ratio in
#' proportion to its noise: the between-unit variance is DerSimonian and
#' Laird's, and the shrunk value is the empirical Bayes posterior mean. When
#' the units vary no more than chance predicts, every unit gets the pooled
#' value. The interval adds the pooled value's own uncertainty.
#'
#' @inheritParams fit_odds_ratio
#' @return A tibble, one row per table, on the odds-ratio scale: the raw
#'   `odds_ratio` (with the 0.5 correction), `shrunk`, its interval `lo` and
#'   `hi`, and the `pooled` odds ratio (the same on every row).
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' # Three schools: the first has two NFL-bound players, both without a line.
#' shrink_odds_ratio(a = c(2, 20, 15), b = c(0, 30, 25), c = c(8, 60, 50), d = c(10, 60, 55))
#' }
shrink_odds_ratio <- function(a, b, c, d, conf_level = 0.95) {
  stopifnot(length(unique(lengths(list(a, b, c, d)))) == 1L)
  y <- log((a + 0.5) * (d + 0.5) / ((b + 0.5) * (c + 0.5)))
  v <- 1 / (a + 0.5) + 1 / (b + 0.5) + 1 / (c + 0.5) + 1 / (d + 0.5)
  w <- 1 / v
  fixed <- sum(w * y) / sum(w)
  q <- sum(w * (y - fixed)^2)
  tau2 <- max(0, (q - (length(y) - 1)) / (sum(w) - sum(w^2) / sum(w)))
  w_re <- 1 / (v + tau2)
  mu <- sum(w_re * y) / sum(w_re)
  # Weight on each unit's own estimate; 0 when the units agree.
  own <- tau2 / (tau2 + v)
  post <- mu + own * (y - mu)
  se <- sqrt(own * v + (1 - own)^2 / sum(w_re))
  z <- stats::qnorm(1 - (1 - conf_level) / 2)
  tibble::tibble(
    odds_ratio = exp(y),
    shrunk = exp(post),
    lo = exp(post - z * se),
    hi = exp(post + z * se),
    pooled = exp(mu)
  )
}

#' Difference between two shares, with Newcombe's interval
#'
#' `x1 / n1 - x2 / n2` (say, the share of NFL-bound players with no
#' postseason statistics minus the share of the rest), with the hybrid score
#' interval built from each share's [wilson()] interval (Newcombe's method
#' 10), which stays sensible for small groups and shares near 0 or 1.
#'
#' @param x1,n1 Successes and trials in the first group.
#' @param x2,n2 Successes and trials in the second group.
#' @param z Normal quantile (1.96 for a 95% interval).
#' @return A tibble, one row per pair: `difference`, `lo`, `hi`; all `NA`
#'   where either group has no trials.
#' @family model stage
#' @export
#' @examples
#' \dontrun{
#' # 30 of 100 drafted players against 20 of 100 others: 10 points more.
#' share_difference(x1 = 30, n1 = 100, x2 = 20, n2 = 100)
#' }
share_difference <- function(x1, n1, x2, n2, z = 1.96) {
  stopifnot(length(unique(lengths(list(x1, n1, x2, n2)))) == 1L)
  rows <- Map(
    function(x1, n1, x2, n2) {
      if (anyNA(c(x1, n1, x2, n2)) || n1 == 0 || n2 == 0) {
        return(tibble::tibble(
          difference = NA_real_,
          lo = NA_real_,
          hi = NA_real_
        ))
      }
      p1 <- x1 / n1
      p2 <- x2 / n2
      w1 <- wilson(x1, n1, z)
      w2 <- wilson(x2, n2, z)
      tibble::tibble(
        difference = p1 - p2,
        lo = p1 - p2 - sqrt((p1 - w1[["lo"]])^2 + (w2[["hi"]] - p2)^2),
        hi = p1 - p2 + sqrt((w1[["hi"]] - p1)^2 + (p2 - w2[["lo"]])^2)
      )
    },
    x1,
    n1,
    x2,
    n2
  )
  dplyr::bind_rows(rows)
}
