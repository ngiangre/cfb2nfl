# Competing endings of a college career (feature F24): each draft-eligible
# player's career ends once, in one of three ways, on an eligible-season clock.
# A final season off every roster resolves to final_roster_season_without_national_football_league_entry in
# build_outcomes(), so the left_data label is kept only as a guard.
# Built on the fly from `outcomes` (decision 0041); NFL labels stay outcomes.

#' Reader-facing labels for the career endings
#'
#' @return A named character vector: ending code to label, in plot order.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' ending_labels()
#' }
ending_labels <- function() {
  c(
    drafted = "Drafted",
    signed_undrafted_free_agent = "Signed undrafted",
    final_roster_season_without_national_football_league_entry = "Eligibility ended, undrafted",
    left_data = "Left the data"
  )
}

#' One row per eligible player: when and how the college career ended
#'
#' Reduces the person-period `outcomes` table to its competing-risks form.
#' A player's ending is the status of his **final** eligible row: a
#' `left_data` row followed by later seasons is a missed season, not an
#' ending. Time is the eligible-season index of that row. Players whose final
#' row is `continuing` or `censored` are right-censored at the last eligible
#' season whose outcome is known (0 when none is, which drops them from every
#' risk set). The position group is the roster position in the first
#' eligible season. A transfer CFBD split across two ids is one career, keyed
#' by his `person_identifier` (decision 0057).
#'
#' @param outcomes The `outcomes` table (see [build_outcomes()]).
#' @param roster_pos One row per `(playerId, season)` with `position`.
#' @return A tibble, one row per career (key `playerId`, the person's id) of
#'   the draft-eligible players in `outcomes`: `player`, `group`,
#'   `high_school_graduation_year_imputed`, `time` (eligible seasons played, integer), `ending` (an
#'   [ending_labels()] code or `"censored"`), `round` (draft round, `NA` unless
#'   drafted), `final_season` (the final eligible season's calendar year) and
#'   `missed_season` (the career has a mid-career `left_data`
#'   row).
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' endings
#' }
career_endings <- function(outcomes, roster_pos) {
  elig <- with_person_id(outcomes) |>
    eligible_rows() |>
    dplyr::arrange(.data$person_identifier, .data$season)
  # The first eligible season can be on a split transfer's earlier id.
  first_pos <- elig |>
    dplyr::slice_min(.data$season, n = 1, by = "person_identifier") |>
    dplyr::select("person_identifier", "playerId", "season") |>
    dplyr::left_join(roster_pos, by = c("playerId", "season")) |>
    dplyr::distinct(.data$person_identifier, .keep_all = TRUE) |>
    dplyr::transmute(
      playerId = .data$person_identifier,
      group = position_group(.data$position)
    )
  elig$playerId <- elig$person_identifier
  out <- elig |>
    dplyr::summarise(
      player = dplyr::first(.data$player),
      high_school_graduation_year_imputed = dplyr::first(
        .data$high_school_graduation_year_imputed
      ),
      final_status = dplyr::last(.data$status_end_of_season),
      final_index = dplyr::last(.data$eligible_season_index),
      observed_index = suppressWarnings(max(
        .data$eligible_season_index[.data$outcome_observed_next_draft],
        0L
      )),
      round = dplyr::last(.data$outcome_draft_round_next_draft),
      missed_season = any(
        .data$status_end_of_season[-dplyr::n()] == "left_data"
      ),
      final_season = dplyr::last(.data$season),
      .by = "playerId"
    ) |>
    dplyr::mutate(
      censored = .data$final_status %in% c("continuing", "censored"),
      ending = dplyr::if_else(.data$censored, "censored", .data$final_status),
      time = as.integer(dplyr::if_else(
        .data$censored,
        .data$observed_index,
        .data$final_index
      )),
      round = dplyr::if_else(
        .data$ending == "drafted",
        .data$round,
        NA_integer_
      )
    ) |>
    dplyr::left_join(first_pos, by = "playerId") |>
    dplyr::select(
      "playerId",
      "player",
      "group",
      "high_school_graduation_year_imputed",
      "time",
      "ending",
      "round",
      "final_season",
      "missed_season"
    )
  stopifnot(
    nrow(out) == dplyr::n_distinct(elig$playerId),
    all(out$ending %in% c(names(ending_labels()), "censored"))
  )
  out
}

#' Rows where a player counts as draft-eligible
#'
#' A season is eligible when the eligibility clock says so (`draft_eligible`)
#' or the player declared early for that season's draft (`declared_early`,
#' decision 0072): a declaration makes an underclassman eligible. Without the
#' `declared_early` column, only the clock counts.
#'
#' @param outcomes The `outcomes` table (or a subset of its rows).
#' @return A logical vector, one value per row.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' declared_or_clock_eligible(load_fixture("outcomes"))
#' }
declared_or_clock_eligible <- function(outcomes) {
  declared <- if ("declared_early" %in% names(outcomes)) {
    outcomes$declared_early %in% TRUE
  } else {
    FALSE
  }
  (outcomes$draft_eligible %in% TRUE) | declared
}

#' The eligible rows of `outcomes`, with the eligible-season count
#'
#' Keeps the rows `declared_or_clock_eligible()` accepts and recounts
#' `eligible_season_index` over them per person, so a declared underclassman's
#' first season is eligible season 1.
#'
#' @param outcomes The `outcomes` table with a `person_identifier` column
#'   ([with_person_id()]).
#' @return The eligible rows of `outcomes`, with `eligible_season_index`
#'   recounted per person.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' eligible_rows(with_person_id(load_fixture("outcomes")))
#' }
eligible_rows <- function(outcomes) {
  outcomes[declared_or_clock_eligible(outcomes), ] |>
    dplyr::arrange(.data$person_identifier, .data$season) |>
    dplyr::mutate(
      eligible_season_index = dplyr::row_number(),
      .by = "person_identifier"
    )
}

#' NFL entrants the eligibility clock never makes eligible
#'
#' Players who were drafted or signed before their first draft-eligible
#' season by the clock (early entrants, or an estimated high-school year that
#' runs late), and who never declared early (a declaration makes them
#' eligible, so they are in [career_endings()] instead). They enter no risk set, so the ending curves leave them out.
#' A transfer CFBD split across two ids is one player, keyed by his
#' `person_identifier` (decision 0057).
#'
#' @inheritParams career_endings
#' @return A tibble, one row per player who reached the NFL before any
#'   draft-eligible season (key `playerId`): `player`, `group` and `route`
#'   (`"drafted"` or `"signed_undrafted_free_agent"`). Zero rows when there is none.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' # No toy player reached the NFL before becoming draft-eligible.
#' never_eligible_entrants(load_fixture("outcomes"), roster_pos)
#' }
never_eligible_entrants <- function(outcomes, roster_pos) {
  check_columns(
    outcomes,
    c(
      "playerId",
      "player",
      "season",
      "draft_eligible",
      "outcome_national_football_league_entry_next_draft",
      "outcome_drafted_next_draft"
    )
  )
  check_columns(roster_pos, c("playerId", "season", "position"))
  # The entry row is on the person's own id, so his roster position there
  # joins on it.
  outcomes <- with_person_id(outcomes)
  outcomes$playerId <- outcomes$person_identifier
  outcomes$eligible_row <- declared_or_clock_eligible(outcomes)
  never <- outcomes |>
    dplyr::summarise(
      eligible = any(.data$eligible_row),
      entry_season = dplyr::first(
        .data$season[
          .data$outcome_national_football_league_entry_next_draft %in% TRUE
        ]
      ),
      route = dplyr::if_else(
        any(.data$outcome_drafted_next_draft %in% TRUE),
        "drafted",
        "signed_undrafted_free_agent"
      ),
      player = dplyr::first(.data$player),
      .by = "playerId"
    ) |>
    dplyr::filter(!.data$eligible, !is.na(.data$entry_season))
  never |>
    dplyr::left_join(
      dplyr::distinct(
        roster_pos,
        .data$playerId,
        .data$season,
        .keep_all = TRUE
      ),
      by = c("playerId", "entry_season" = "season")
    ) |>
    dplyr::transmute(
      .data$playerId,
      .data$player,
      group = position_group(.data$position),
      .data$route
    )
}

#' Cumulative incidence of each career ending, by eligible season
#'
#' The Aalen-Johansen estimate (via [survival::survfit()] with a multi-state
#' outcome) of the share of a group's eligible players whose career has
#' ended each way by each eligible season, with 95% intervals. Each season's
#' shares plus the share still playing sum to one.
#'
#' @param endings Output of [career_endings()].
#' @param by Grouping column, or `NULL` for everyone together.
#' @return A tibble, one row per `by` value, `time` and `state` (time 0 to
#'   the last season with players at risk; `state` an [ending_labels()] code or
#'   `"playing"`), with the cumulative `estimate`, its interval `lower` and
#'   `upper`, and `n_risk` (players still playing going into that season, the
#'   same on every state's row).
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' inc <- ending_incidence(endings, by = NULL)
#' inc[inc$state != "playing", c("time", "state", "estimate", "n_risk")]
#' }
ending_incidence <- function(endings, by = "group") {
  rlang::check_installed(
    "survival",
    reason = "for the Aalen-Johansen estimate."
  )
  states <- names(ending_labels())
  endings <- dplyr::filter(endings, .data$time > 0L)
  if (!nrow(endings)) {
    # No careers, no curve: the same columns, zero rows.
    empty <- tibble::tibble(
      time = integer(),
      state = character(),
      estimate = double(),
      lower = double(),
      upper = double(),
      n_risk = integer()
    )
    if (!is.null(by)) {
      empty <- tibble::add_column(empty, !!by := endings[[by]], .before = 1)
    }
    return(empty)
  }
  groups <- if (is.null(by)) list(endings) else split(endings, endings[[by]])
  purrr::imap(groups, function(d, g) {
    present <- intersect(states, unique(d$ending))
    status <- factor(d$ending, levels = c("censored", present))
    fit <- suppressWarnings(survival::survfit(
      survival::Surv(d$time, status) ~ 1
    ))
    times <- seq_len(max(d$time))
    # The log-scale interval is undefined at a share of exactly 0 or 1, where
    # it collapses to the estimate.
    s <- suppressWarnings(summary(fit, times = times, extend = TRUE))
    cols <- match(c(present, "(s0)"), s$states)
    long <- function(m, nm) {
      m <- matrix(m[, cols], ncol = length(cols))
      colnames(m) <- c(present, "playing")
      tibble::as_tibble(m) |>
        dplyr::mutate(time = s$time) |>
        tidyr::pivot_longer(-"time", names_to = "state", values_to = nm)
    }
    n_risk <- vapply(times, \(t) sum(d$time >= t), integer(1))
    est <- long(s$pstate, "estimate") |>
      dplyr::left_join(long(s$lower, "lower"), by = c("time", "state")) |>
      dplyr::left_join(long(s$upper, "upper"), by = c("time", "state")) |>
      dplyr::left_join(
        tibble::tibble(time = times, n_risk = n_risk),
        by = "time"
      ) |>
      dplyr::mutate(
        lower = dplyr::if_else(
          is.finite(.data$lower),
          .data$lower,
          .data$estimate
        ),
        upper = dplyr::if_else(
          is.finite(.data$upper),
          .data$upper,
          .data$estimate
        )
      )
    start <- tibble::tibble(
      time = 0,
      state = c(present, "playing"),
      estimate = c(rep(0, length(present)), 1),
      lower = .data$estimate,
      upper = .data$estimate,
      n_risk = nrow(d)
    )
    out <- dplyr::bind_rows(start, est) |>
      dplyr::mutate(time = as.integer(.data$time))
    if (!is.null(by)) {
      out[[by]] <- g
      out <- dplyr::relocate(out, dplyr::all_of(by))
    }
    out
  }) |>
    purrr::list_rbind()
}

#' Per-season chance of each ending among players still playing
#'
#' The discrete-time cause-specific hazard: of the players still playing
#' going into eligible season `t`, the share whose career ends each way in
#' that season.
#'
#' @inheritParams ending_incidence
#' @return A tibble, one row per `by` value, eligible season `time` and
#'   `ending`: `at_risk` (players playing going into it), `events` (careers
#'   ending that way in it), `hazard` (`events / at_risk`) and its 95% Wilson
#'   interval `lower` and `upper`.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' ending_hazards(endings, by = NULL)
#' }
ending_hazards <- function(endings, by = "group") {
  check_columns(endings, c("time", "ending", by))
  endings <- dplyr::filter(endings, .data$time > 0L)
  times <- seq_len(max(endings$time, 0L))
  by_cols <- if (is.null(by)) character() else by
  at_risk <- purrr::map(times, \(t) {
    endings |>
      dplyr::filter(.data$time >= t) |>
      dplyr::count(dplyr::across(dplyr::all_of(by_cols)), name = "at_risk") |>
      dplyr::mutate(time = t)
  }) |>
    purrr::list_rbind()
  # No endings: keep the columns (list_rbind() of nothing has none).
  if (length(times) == 0L) {
    at_risk <- endings[0, by_cols] |>
      dplyr::mutate(at_risk = integer(), time = integer())
  }
  grid <- tidyr::expand_grid(at_risk, ending = names(ending_labels()))
  events <- endings |>
    dplyr::filter(.data$ending != "censored") |>
    dplyr::count(
      dplyr::across(dplyr::all_of(c(by_cols, "time", "ending"))),
      name = "events"
    )
  grid |>
    dplyr::left_join(events, by = c(by_cols, "time", "ending")) |>
    dplyr::mutate(
      events = dplyr::coalesce(.data$events, 0L),
      hazard = .data$events / .data$at_risk,
      # Wilson interval for a binomial share.
      centre = (.data$hazard + 1.96^2 / (2 * .data$at_risk)) /
        (1 + 1.96^2 / .data$at_risk),
      half = 1.96 /
        (1 + 1.96^2 / .data$at_risk) *
        sqrt(
          .data$hazard *
            (1 - .data$hazard) /
            .data$at_risk +
            1.96^2 / (4 * .data$at_risk^2)
        ),
      lower = pmax(0, .data$centre - .data$half),
      upper = pmin(1, .data$centre + .data$half)
    ) |>
    dplyr::select(-"centre", -"half") |>
    dplyr::relocate(dplyr::all_of(by_cols), "time", "ending")
}

#' Discrete-time competing-risks model of the career endings
#'
#' Expands [career_endings()] into one row per player per eligible season
#' still playing, whose outcome is the ending in that season or `"playing"`
#' (played on, or censored after it), and fits a multinomial logit
#' ([nnet::multinom()]) with `"playing"` as the reference. With one term per
#' eligible season and no covariate the fitted chances are the per-season
#' hazards of [ending_hazards()] and they compound into the Aalen-Johansen
#' shares of [ending_incidence()]; with a single intercept each ending has one
#' chance for every season. A `by` covariate adds one main effect per group,
#' the same shift in each ending's log odds in every season.
#'
#' @inheritParams ending_incidence
#' @param season_terms Fit one term per eligible season (`TRUE`) or a single
#'   intercept per ending (`FALSE`).
#' @param by Covariate column added as a main effect, or `NULL` for none.
#' @return A tibble, one row per `by` value, `time` and `state` (an ending
#'   code or `"playing"`): `chance` (fitted share of players still playing
#'   going into `time` who end that way in it), `cumulative` (share of all
#'   players whose career has ended that way by `time`; for `"playing"`, still
#'   playing after it) and `n_risk`. The fitted `nnet::multinom` model is
#'   attached as the `"fit"` attribute.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' roster_pos <- dplyr::distinct(load_fixture("roster"), playerId, season, position)
#' endings <- career_endings(load_fixture("outcomes"), roster_pos)
#' # One intercept per ending: four players are too few for season terms.
#' fit <- ending_multinom(endings, season_terms = FALSE)
#' fit[c("time", "state", "chance", "cumulative", "n_risk")]
#' }
ending_multinom <- function(endings, season_terms = TRUE, by = NULL) {
  rlang::check_installed("nnet", reason = "for the multinomial model.")
  endings <- dplyr::filter(endings, .data$time > 0L)
  if (!is.null(by)) {
    endings[[by]] <- droplevels(as.factor(endings[[by]]))
  }
  times <- seq_len(max(endings$time))
  present <- intersect(names(ending_labels()), unique(endings$ending))
  # Person-period rows, aggregated to counts per season, group and outcome.
  pp <- purrr::map(times, \(t) {
    endings |>
      dplyr::filter(.data$time >= t) |>
      dplyr::mutate(
        y = dplyr::if_else(
          .data$time == t & .data$ending != "censored",
          .data$ending,
          "playing"
        )
      ) |>
      dplyr::count(dplyr::across(dplyr::all_of(c(by, "y")))) |>
      dplyr::mutate(time = t)
  }) |>
    purrr::list_rbind() |>
    dplyr::mutate(
      y = factor(.data$y, c("playing", present)),
      season = factor(.data$time, levels = times)
    )
  terms <- c(if (season_terms) "season", by)
  form <- stats::reformulate(if (length(terms)) terms else "1", response = "y")
  fit <- nnet::multinom(
    form,
    data = pp,
    weights = n,
    trace = FALSE,
    maxit = 1000,
    reltol = 1e-12
  )
  groups <- if (is.null(by)) list(NULL) else as.list(levels(endings[[by]]))
  out <- purrr::map(groups, function(g) {
    newdata <- data.frame(season = factor(times, levels = times))
    d <- endings
    if (!is.null(by)) {
      newdata[[by]] <- factor(g, levels = levels(endings[[by]]))
      d <- endings[endings[[by]] == g, ]
    }
    p <- stats::predict(fit, newdata = newdata, type = "probs")
    p <- matrix(p, nrow = length(times), dimnames = list(NULL, levels(pp$y)))
    # Each season's endings apply to the share still playing going into it.
    surv_before <- c(1, cumprod(p[, "playing"]))[times]
    cumulative <- apply(p[, present, drop = FALSE] * surv_before, 2, cumsum)
    cumulative <- matrix(cumulative, nrow = length(times))
    cumulative <- cbind(cumulative, cumprod(p[, "playing"]))
    colnames(cumulative) <- c(present, "playing")
    n_risk <- vapply(times, \(t) sum(d$time >= t), integer(1))
    long <- function(m, nm) {
      tibble::as_tibble(m[, c(present, "playing"), drop = FALSE]) |>
        dplyr::mutate(time = times) |>
        tidyr::pivot_longer(-"time", names_to = "state", values_to = nm)
    }
    res <- long(p, "chance") |>
      dplyr::left_join(
        long(cumulative, "cumulative"),
        by = c("time", "state")
      ) |>
      dplyr::left_join(
        tibble::tibble(time = times, n_risk = n_risk),
        by = "time"
      )
    if (!is.null(by)) {
      res[[by]] <- g
      res <- dplyr::relocate(res, dplyr::all_of(by))
    }
    res
  }) |>
    purrr::list_rbind()
  attr(out, "fit") <- fit
  out
}
