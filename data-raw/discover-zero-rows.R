# Pairs each compute function with the fixture that matches its first
# argument, for the zero-row registry inst/design-contract.csv (function,
# fixture, argument) that tests/testthat/test-zero-rows.R replays (F30, #274).
#
# The fixture is the table the function's callers pass it: the one named in
# `inputs` below, else the fixture named like the argument (or its published
# alias). There is no search over other fixtures: one that merely happens to
# share a column or two (`games` has `id` and `season`, like a raw roster)
# would pass and test nothing. The pairing qualifies only if, like
# test-zero-rows.R checks:
#   1. on the full fixture the function runs without error or warning;
#   2. on zero rows it returns zero rows with the same columns;
#   3. it reads the fixture: with the fixture's columns renamed, the call
#      errors, warns or returns something different (`$` on a missing column
#      is NULL, so without this an unread fixture passes).
#
# Functions are the existing registry rows plus any listed in a design-check
# violations CSV given as the first argument. Run from the repo root:
#   Rscript data-raw/discover-zero-rows.R [violations.csv]
# Functions with no qualifying fixture are printed, not registered: give each
# a zero-row assertion in its own test (with inline rows) or, when its input
# is not a table, a zero_rows exemption with that reason.
pkgload::load_all(quiet = TRUE)
todo <- utils::read.csv("inst/design-contract.csv", check.names = FALSE)[[
  "function"
]]
args <- commandArgs(trailingOnly = TRUE)
if (length(args)) {
  viol <- utils::read.csv(args[[1]], check.names = FALSE)
  todo <- union(todo, viol[["function"]][viol$rule == "zero_rows"])
}

# Functions whose argument names a role, not a table: the fixture their
# callers pass (read from the call sites).
inputs <- c(
  na_profile = "combine",
  transfer_moves = "forecast_risk_set",
  realignment_moves = "team_season",
  stat_coverage = "team_season",
  school_position_rates = "team_draft",
  hook_nfl_draft_picks_games = "nfl_draft_picks",
  hook_nfl_player_stats_games = "nfl_player_stats",
  hook_teams_fbs_coordinates = "teams",
  hook_combine_linking = "combine",
  add_change_features = "ps_pop",
  membership_nfl_roster_weekly = "fact_membership_week",
  eligibility_clock = "outcomes",
  game_week_slots = "fact_game",
  team_record = "games_joined",
  team_game_schedule = "games_joined",
  playoff_teams = "games",
  reused_players = "roster_enrolled",
  build_career_summary = "roster_enrolled"
)
# Raw argument names whose cleaned/published fixture goes by another name.
aliases <- c(
  nfl_pbp = "national_football_league_play_by_play",
  nfl_participation = "national_football_league_participation",
  plays = "fact_play",
  membership_season = "fact_membership_season",
  membership_week = "fact_membership_week"
)

fx <- fixture_names()
cache <- new.env()
fixture <- function(name) {
  if (is.null(cache[[name]])) {
    cache[[name]] <- tryCatch(
      dplyr::collect(load_fixture(name)),
      error = \(e) FALSE
    )
  }
  cache[[name]]
}
# Run f(x); a warning counts as a failure unless `quiet`. The zero-row call
# is quiet: min()/max() over dplyr's empty prototype warns, and the contract
# here is the columns.
run <- function(f, x, quiet = FALSE) {
  tryCatch(
    {
      setTimeLimit(elapsed = 30, transient = TRUE)
      withCallingHandlers(
        f(x),
        warning = \(w) {
          if (!quiet) {
            stop(conditionMessage(w))
          }
          invokeRestart("muffleWarning")
        },
        message = \(m) invokeRestart("muffleMessage")
      )
    },
    error = \(e) e,
    finally = setTimeLimit()
  )
}
qualifies <- function(f, x) {
  if (!is.data.frame(x) || !nrow(x)) {
    return(FALSE)
  }
  some <- run(f, x)
  if (!is.data.frame(some)) {
    return(FALSE)
  }
  empty <- run(f, x[0, , drop = FALSE], quiet = TRUE)
  if (
    !is.data.frame(empty) ||
      nrow(empty) ||
      !identical(names(empty), names(some))
  ) {
    return(FALSE)
  }
  blind <- x
  names(blind) <- paste0("zz_", names(x))
  !identical(run(f, blind), some)
}

rows <- list()
missing <- character()
for (fn in todo) {
  f <- get(fn, envir = asNamespace("cfb2nfl"))
  arg <- names(formals(f))[1]
  nm <- if (fn %in% names(inputs)) {
    inputs[[fn]]
  } else {
    intersect(c(arg, aliases[arg]), fx)[1]
  }
  hit <- if (!is.na(nm) && qualifies(f, fixture(nm))) nm
  if (is.null(hit)) {
    missing <- c(missing, fn)
  } else {
    rows[[fn]] <- data.frame(
      `function` = fn,
      fixture = hit,
      argument = arg,
      check.names = FALSE
    )
  }
}
reg <- do.call(rbind, rows)
utils::write.csv(reg, "inst/design-contract.csv", row.names = FALSE)
cat(nrow(reg), "of", length(todo), "functions registered\n")
if (length(missing)) {
  cat("No qualifying fixture:\n", paste0("  ", missing, "\n"), sep = "")
}
