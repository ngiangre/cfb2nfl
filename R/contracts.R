# Data contracts (decisions 0005, 0023). pointblank agents that assert the
# schema, key integrity, and value ranges we depend on, run as pipeline targets
# so broken assumptions fail fast. contract_conference_tiers() lives in
# conference_tiers.R; these cover the other core datasets. Kept intentionally
# shallow for the skeleton — tighten as features land.

#' Run a contract and optionally abort
#'
#' @param agent An interrogated pointblank agent.
#' @param label Dataset label for the error message.
#' @param stop_on_fail Abort on failure?
#' @return The agent, invisibly.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' agent <- pointblank::create_agent(load_fixture("roster"), label = "roster") |>
#'   pointblank::col_vals_between("class_year", 1, 5, na_pass = TRUE) |>
#'   pointblank::interrogate()
#' enforce_contract(agent, "roster", stop_on_fail = TRUE) # passes: returns the agent
#' bad <- pointblank::create_agent(load_fixture("roster"), label = "roster") |>
#'   pointblank::col_vals_lt("class_year", 2) |>
#'   pointblank::interrogate()
#' try(enforce_contract(bad, "roster", stop_on_fail = TRUE))
#' }
enforce_contract <- function(agent, label, stop_on_fail) {
  if (stop_on_fail && !pointblank::all_passed(agent)) {
    cli::cli_abort("The {.val {label}} data contract failed.")
  }
  invisible(agent)
}

#' Enforce contract results in the pipeline
#'
#' Stops the build when any contract's pass/fail record is `FALSE` (decision
#' 0023): the `ok_*` targets record per-table outcomes for the audit log, and
#' this gate is the enforcement point that makes a failing contract block
#' `tar_make()`. Steps without a contract (`NA`) are not failures — they are
#' tracked separately in audit-hygiene workstream C.
#'
#' @param results A named list or vector of contract outcomes (`TRUE`/`FALSE`/
#'   `NA`), e.g. `list(picks = ok_picks, roster = ok_roster)`.
#'
#' @return `TRUE` invisibly when every non-`NA` result passed.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' assert_contracts_pass(list(roster = TRUE, picks = TRUE, outcomes = NA))
#' try(assert_contracts_pass(list(roster = TRUE, picks = FALSE)))
#' }
assert_contracts_pass <- function(results) {
  failed <- names(results)[!is.na(results) & !unlist(results)]
  if (length(failed) > 0) {
    cli::cli_abort(
      c(
        "{length(failed)} data contract{?s} failed: {.val {failed}}.",
        "i" = "Inspect the audit log and the failing contracts before rebuilding."
      ),
      call = rlang::caller_env()
    )
  }
  invisible(TRUE)
}

#' Data contract for cleaned picks
#'
#' @param picks Cleaned picks (see [clean_picks()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' picks <- load_fixture("picks")
#' pointblank::all_passed(contract_picks(picks, stop_on_fail = FALSE))
#' # A repeated draft slot breaks the (year, round, pick) key.
#' pointblank::all_passed(contract_picks(
#'   rbind(picks, picks[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_picks <- function(picks, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  # Raw picks carry the full NFL draft history (back to 1936), not just our
  # 2010-2026 stats window; bound the year check accordingly.
  agent <- pointblank::create_agent(picks, label = "picks") |>
    pointblank::col_exists(c("collegeAthleteId", "year", "round", "overall")) |>
    # Columns documented in inst/dict/picks.yml that clean_picks passes through.
    pointblank::col_exists(c(
      "nflAthleteId",
      "collegeId",
      "collegeConference",
      "nflTeamId",
      "nflTeam",
      "pick",
      "name",
      "preDraftPositionRanking",
      "preDraftGrade",
      "hometownInfo_city",
      "hometownInfo_country",
      "hometownInfo_latitude",
      "hometownInfo_longitude",
      "hometownInfo_countyFips"
    )) |>
    pointblank::col_vals_between("year", 1936, 2027) |>
    pointblank::col_vals_between("round", 1, 30, na_pass = TRUE) |>
    # Grain: one draft pick, keyed by slot (year, round, pick). `collegeAthleteId`
    # is NOT unique — CFBD recycles ids across people (decision 0022), even
    # within a draft year (two different Derrick Johnsons at Texas in 2005
    # share one id) — so the slot, not the id, is the asserted key.
    pointblank::rows_distinct(pointblank::vars(year, round, pick)) |>
    pointblank::interrogate()
  enforce_contract(agent, "picks", stop_on_fail)
}

#' Data contract for the player-season backbone
#'
#' Asserts the grain of [build_player_season()]: one row per
#' `(playerId, season, team)` — a player who switched schools mid-season
#' legitimately has two rows for one season — with non-null keys.
#'
#' @param player_season Player-season backbone (see [build_player_season()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ps <- load_fixture("player_season")
#' pointblank::all_passed(contract_player_season(ps, stop_on_fail = FALSE))
#' # A player-season with no athlete id fails.
#' pointblank::all_passed(contract_player_season(
#'   dplyr::mutate(ps, playerId = replace(playerId, 1, NA)),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_player_season <- function(player_season, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(player_season, label = "player_season") |>
    pointblank::col_exists(c("playerId", "season", "team")) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId, season, team)) |>
    pointblank::rows_distinct(pointblank::vars(playerId, season, team)) |>
    # Seasons stay inside the data window.
    pointblank::col_vals_between("season", 2010, 2026) |>
    pointblank::interrogate()
  enforce_contract(agent, "player_season", stop_on_fail)
}

#' Data contract for cleaned long player stats
#'
#' @param player_stats Cleaned long stats (see [clean_player_stats()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' stats <- load_fixture("player_stats")
#' pointblank::all_passed(contract_player_stats(stats, stop_on_fail = FALSE))
#' # A stat line with no athlete id fails.
#' pointblank::all_passed(contract_player_stats(
#'   dplyr::mutate(stats, playerId = replace(playerId, 1, NA)),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_player_stats <- function(player_stats, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(player_stats, label = "player_stats") |>
    pointblank::col_exists(c(
      "season",
      "playerId",
      "team",
      "conference",
      "category",
      "statType",
      "stat"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId, season)) |>
    pointblank::col_vals_between("season", 2010, 2026) |>
    pointblank::interrogate()
  enforce_contract(agent, "player_stats", stop_on_fail)
}

#' Data contract for cleaned coaches
#'
#' @param coaches Cleaned coaches (see [clean_coaches()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' pointblank::all_passed(contract_coaches(coaches, stop_on_fail = FALSE))
#' # A coach-season with no season fails.
#' pointblank::all_passed(contract_coaches(
#'   dplyr::mutate(coaches, season = replace(season, 1, NA)),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_coaches <- function(coaches, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(coaches, label = "coaches") |>
    pointblank::col_exists(c("coach_id", "school", "season", "srs", "wins")) |>
    pointblank::col_vals_not_null(pointblank::vars(coach_id, school, season)) |>
    pointblank::col_vals_between("season", 1869, 2027) |>
    pointblank::interrogate()
  enforce_contract(agent, "coaches", stop_on_fail)
}

#' Data contract for the team dimension
#'
#' Validates the cleaned team dimension and, crucially, its *coverage*: every
#' `team` present in the player-season backbone must resolve to a row so a
#' logo/color join never silently drops a program. Logo *presence* is not a hard
#' check — a few small programs legitimately carry no logo URL (a placeholder is
#' used at display time), so that is left to a softer signal.
#'
#' Home-venue coordinates must fall inside the United States bounding box
#' (Hawaii to Maine, so a swapped latitude/longitude pair fails), and every FBS
#' program must carry them so a map never silently drops one. Lower divisions
#' are often missing a venue and are not held to coverage.
#'
#' @param teams Cleaned team dimension (see [clean_teams()]).
#' @param player_season Player-season backbone (see [build_player_season()]); the
#'   coverage universe the dimension must fully cover.
#' @param stop_on_fail If `TRUE` (default), raise an error when any check fails.
#'
#' @return Invisibly, a list of the three interrogated `pointblank` agents
#'   (`dim`, `coverage`, `location`).
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' teams <- load_fixture("teams")
#' ps <- load_fixture("player_season")
#' vapply(
#'   contract_teams(teams, ps, stop_on_fail = FALSE),
#'   pointblank::all_passed,
#'   logical(1)
#' )
#' # Dropping Troy leaves its players' team without display metadata.
#' vapply(
#'   contract_teams(teams[teams$team != "Troy", ], ps, stop_on_fail = FALSE),
#'   pointblank::all_passed,
#'   logical(1)
#' )
#' }
contract_teams <- function(teams, player_season, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  teams <- dplyr::collect(teams)
  player_season <- dplyr::collect(player_season)

  agent_dim <-
    pointblank::create_agent(teams, label = "teams: dimension") |>
    pointblank::col_exists(c(
      "team",
      "logo_light",
      "logo_dark",
      "conference",
      "classification",
      "latitude",
      "longitude"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(team)) |>
    pointblank::rows_distinct(pointblank::vars(team)) |>
    pointblank::col_vals_between(
      pointblank::vars(latitude),
      18,
      72,
      na_pass = TRUE
    ) |>
    pointblank::col_vals_between(
      pointblank::vars(longitude),
      -170,
      -60,
      na_pass = TRUE
    ) |>
    pointblank::interrogate()

  fbs <- dplyr::filter(teams, .data$classification %in% "fbs")
  agent_location <-
    pointblank::create_agent(fbs, label = "teams: FBS home coordinates") |>
    pointblank::col_vals_not_null(pointblank::vars(latitude, longitude)) |>
    pointblank::interrogate()

  # Referential coverage: every player_season team has a dimension row.
  coverage <- player_season |>
    dplyr::distinct(.data$team) |>
    dplyr::filter(!is.na(.data$team)) |>
    dplyr::left_join(
      dplyr::transmute(teams, team = .data$team, has_row = TRUE),
      by = "team"
    ) |>
    dplyr::mutate(has_row = !is.na(.data$has_row))

  agent_coverage <-
    pointblank::create_agent(coverage, label = "teams: coverage") |>
    pointblank::col_vals_equal("has_row", TRUE) |>
    pointblank::interrogate()

  if (stop_on_fail) {
    if (!pointblank::all_passed(agent_dim)) {
      cli::cli_abort("The {.file teams} dimension failed its data contract.")
    }
    if (!pointblank::all_passed(agent_coverage)) {
      missing <- dplyr::filter(coverage, !.data$has_row)
      cli::cli_abort(c(
        "The {.file teams} dimension does not cover all of {.var player_season}.",
        "x" = "{nrow(missing)} team{?s} unmapped.",
        "i" = "e.g. {.val {utils::head(missing$team, 3)}}"
      ))
    }
    if (!pointblank::all_passed(agent_location)) {
      missing <- dplyr::filter(
        fbs,
        is.na(.data$latitude) | is.na(.data$longitude)
      )
      cli::cli_abort(c(
        "FBS programs in {.file teams} are missing home-venue coordinates.",
        "x" = "{nrow(missing)} program{?s} without coordinates.",
        "i" = "e.g. {.val {utils::head(missing$team, 3)}}"
      ))
    }
  }

  invisible(list(
    dim = agent_dim,
    coverage = agent_coverage,
    location = agent_location
  ))
}

#' Data contract for the coach link
#'
#' Asserts the sanctioned fan-out of [link_coaches()]: every
#' `(playerId, season, team)` key from the backbone appears exactly once when
#' its school-season has no recorded head coach, else once per recorded coach —
#' so the row count is pinned to the coaches table, not merely "bigger."
#'
#' @param ps_coach Player-seasons with coach context (see [link_coaches()]).
#' @param player_season Player-season backbone (see [build_player_season()]).
#' @param coaches Cleaned coaches (see [clean_coaches()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ps_coach <- load_fixture("ps_coach")
#' ps <- load_fixture("player_season")
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' pointblank::all_passed(contract_coach_link(
#'   ps_coach,
#'   ps,
#'   coaches,
#'   stop_on_fail = FALSE
#' ))
#' # A player-season lost in the join fails.
#' pointblank::all_passed(contract_coach_link(
#'   ps_coach[-1, ],
#'   ps,
#'   coaches,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_coach_link <- function(
  ps_coach,
  player_season,
  coaches,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  expected <- player_season |>
    dplyr::count(.data$team, .data$season, name = "n_keys") |>
    dplyr::left_join(
      dplyr::count(coaches, school, season, name = "n_coaches"),
      by = c("team" = "school", "season")
    ) |>
    dplyr::mutate(n_coaches = dplyr::coalesce(.data$n_coaches, 0L)) |>
    dplyr::summarise(
      expected = sum(.data$n_keys * pmax(1L, .data$n_coaches))
    ) |>
    dplyr::pull(.data$expected)
  agent <- pointblank::create_agent(ps_coach, label = "coach_link") |>
    pointblank::col_exists(c(
      "coach_identifier",
      "coach_name",
      "games",
      "wins",
      "losses",
      "simple_rating_system",
      "sp_plus_overall",
      "sp_plus_defense"
    )) |>
    pointblank::col_vals_not_null(
      pointblank::vars(playerId, season, team)
    ) |>
    pointblank::col_vals_equal("n", expected, preconditions = function(x) {
      dplyr::mutate(x, n = nrow(x))
    }) |>
    pointblank::interrogate()
  enforce_contract(agent, "coach_link", stop_on_fail)
}

#' Data contract for the tier link
#'
#' Asserts [link_tiers()] preserved the backbone row count and attached a
#' valid season-aware tier to every row (coverage of the lookup itself is
#' guaranteed by [contract_conference_tiers()]).
#'
#' @param ps_tier Player-seasons with tiers (see [link_tiers()]).
#' @param ps_coach Player-seasons with coach context (see [link_coaches()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ps_tier <- load_fixture("ps_tier")
#' ps_coach <- load_fixture("ps_coach")
#' pointblank::all_passed(contract_tier_link(
#'   ps_tier,
#'   ps_coach,
#'   stop_on_fail = FALSE
#' ))
#' # A conference-season the lookup missed leaves a tier NA.
#' pointblank::all_passed(contract_tier_link(
#'   dplyr::mutate(ps_tier, tier = replace(tier, 1, NA)),
#'   ps_coach,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_tier_link <- function(ps_tier, ps_coach, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(ps_tier, label = "tier_link") |>
    pointblank::col_exists(c("tier", "tier_label")) |>
    pointblank::col_vals_not_null(pointblank::vars(tier, tier_label)) |>
    pointblank::col_vals_between("tier", 1, 3) |>
    pointblank::col_vals_in_set(
      pointblank::vars(tier_label),
      c("Power", "Group of 5", "FCS and below")
    ) |>
    pointblank::col_vals_equal(
      "n",
      nrow(ps_coach),
      preconditions = function(x) {
        dplyr::mutate(x, n = nrow(x))
      }
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "tier_link", stop_on_fail)
}

#' Data contract for the reused-id filter
#'
#' Asserts the model population ([reused_ids()], decision 0022) is exactly the
#' player-season chain minus rows whose `playerId` is a reused id — the filter
#' drops rows, never adds or mutates them.
#'
#' @param ps_pop Filtered model population (the `ps_pop` target).
#' @param ps_pre Player-season chain before the filter (the `ps_tier` target).
#' @param reused Character vector of reused ids (see [reused_ids()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ps_pop <- load_fixture("ps_pop")
#' ps_tier <- load_fixture("ps_tier")
#' pointblank::all_passed(contract_reused_filter(
#'   ps_pop,
#'   ps_tier,
#'   character(),
#'   stop_on_fail = FALSE
#' ))
#' # Claiming id 101 is reused when ps_pop still holds it fails.
#' pointblank::all_passed(contract_reused_filter(
#'   ps_pop,
#'   ps_tier,
#'   "101",
#'   stop_on_fail = FALSE
#' ))
#' }
contract_reused_filter <- function(
  ps_pop,
  ps_pre,
  reused,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  expected <- sum(!ps_pre$playerId %in% reused)
  agent <- pointblank::create_agent(ps_pop, label = "reused_filter") |>
    pointblank::col_vals_not_null(
      pointblank::vars(playerId, season, team)
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(!.data$reused_flag),
      preconditions = function(x) {
        dplyr::mutate(x, reused_flag = .data$playerId %in% reused)
      }
    ) |>
    pointblank::col_vals_equal("n", expected, preconditions = function(x) {
      dplyr::mutate(x, n = nrow(x))
    }) |>
    pointblank::interrogate()
  enforce_contract(agent, "reused_filter", stop_on_fail)
}

#' Data contract for change features
#'
#' Asserts [add_change_features()] is row-preserving and that the lag-derived
#' flags equal their definitions (no drift between formula and data):
#' `transferred` / `head_coach_changed` compare the previous observed season, and
#' `followed_coach` combines both. `head_coach_changed` / `followed_coach` may be `NA`
#' when a coach record is missing on either side (the comparison is then
#' unknowable, not FALSE) — the contract compares both sides `NA`-coalesced
#' to `FALSE` so the flag always agrees with its definition.
#'
#' @param player_season_changes Player-seasons with change features
#'   (see [add_change_features()]).
#' @param ps_pop Model population (the `ps_pop` target).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' changes <- load_fixture("player_season_changes")
#' ps_pop <- load_fixture("ps_pop")
#' pointblank::all_passed(contract_change_features(
#'   changes,
#'   ps_pop,
#'   stop_on_fail = FALSE
#' ))
#' # A lost row means the change features dropped a player-season.
#' pointblank::all_passed(contract_change_features(
#'   changes[-1, ],
#'   ps_pop,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_change_features <- function(
  player_season_changes,
  ps_pop,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    player_season_changes,
    label = "change_features"
  ) |>
    pointblank::col_exists(c(
      "previous_team",
      "previous_tier",
      "previous_coach_identifier",
      "transferred",
      "transfer_direction",
      "head_coach_changed",
      "followed_coach"
    )) |>
    pointblank::col_is_logical(
      pointblank::vars(transferred, head_coach_changed, followed_coach)
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(
        is.na(.data$transfer_direction) |
          .data$transfer_direction %in% c("up", "down", "lateral")
      )
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(
        .data$transferred ==
          (!is.na(.data$previous_team) &
            .data$team != .data$previous_team)
      )
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(
        dplyr::coalesce(.data$head_coach_changed, FALSE) ==
          dplyr::coalesce(
            !is.na(.data$previous_coach_identifier) &
              !is.na(.data$coach_identifier) &
              (.data$coach_identifier != .data$previous_coach_identifier),
            FALSE
          )
      )
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(
        dplyr::coalesce(.data$followed_coach, FALSE) ==
          dplyr::coalesce(
            .data$transferred &
              !is.na(.data$previous_coach_identifier) &
              !is.na(.data$coach_identifier) &
              (.data$coach_identifier == .data$previous_coach_identifier),
            FALSE
          )
      )
    ) |>
    pointblank::col_vals_equal("n", nrow(ps_pop), preconditions = function(x) {
      dplyr::mutate(x, n = nrow(x))
    }) |>
    pointblank::interrogate()
  enforce_contract(agent, "change_features", stop_on_fail)
}

#' Data contract for the roster-population model table
#'
#' Asserts [build_model_table()] keeps exactly the outcome grain: one row per
#' `(playerId, season)` of `backbone` ([outcomes_backbone()]), so the model
#' table and `outcomes` join one to one; every row says whether it has a stat
#' line; the static roster weight stays in its plausible range.
#'
#' @param model_table The model table ([build_model_table()]).
#' @param backbone The outcome population keys ([outcomes_backbone()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' mt <- load_fixture("model_table")
#' backbone <- outcomes_backbone(
#'   load_fixture("ps_pop"),
#'   load_fixture("roster_enrolled"),
#'   load_fixture("career")
#' )
#' pointblank::all_passed(contract_model_table(mt, backbone, stop_on_fail = FALSE))
#' # A duplicated player-season breaks the backbone grain.
#' pointblank::all_passed(contract_model_table(
#'   rbind(mt, mt[1, ]),
#'   backbone,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_model_table <- function(model_table, backbone, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  missing_keys <- nrow(dplyr::anti_join(
    backbone,
    model_table,
    by = c("playerId", "season")
  ))
  # The roster/recruiting/team tier (F17): the harmonized position group and
  # the recruiting status with "unrated" as a category, consistent with the
  # name-guarded link (an unmatched row carries no HS values).
  consistent <- model_table |>
    dplyr::transmute(
      status = .data$recruiting_status,
      stars_leaked = .data$recruiting_status == "absent" &
        !is.na(.data$hs_stars)
    ) |>
    dplyr::summarise(leaked = sum(.data$stars_leaked))
  agent <- pointblank::create_agent(model_table, label = "model_table") |>
    pointblank::rows_distinct(pointblank::vars(playerId, season)) |>
    pointblank::col_vals_not_null(pointblank::vars(has_stat_line)) |>
    pointblank::col_vals_between("weight", 100, 500, na_pass = TRUE) |>
    pointblank::col_vals_in_set(
      "recruiting_status",
      c(
        "rated",
        "unrated",
        "absent"
      )
    ) |>
    pointblank::col_vals_between("hs_stars", 0, 5, na_pass = TRUE) |>
    pointblank::col_vals_between("hs_rating", 0, 1, na_pass = TRUE) |>
    pointblank::col_vals_equal(
      pointblank::vars(n),
      nrow(backbone),
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_equal(
      pointblank::vars(n),
      0L,
      preconditions = function(x) tibble::tibble(n = missing_keys)
    ) |>
    pointblank::col_vals_equal(
      pointblank::vars(n),
      0L,
      preconditions = function(x) tibble::tibble(n = consistent$leaked)
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "model_table", stop_on_fail)
}

#' Data contract for the recruiting link
#'
#' Asserts [link_recruiting()] is row-preserving, the HS rating columns stay
#' in their documented ranges, and the name guard is honored: unmatched rows
#' carry no HS values (matched rows may still lack `stars`/`rating` when the
#' feed omits them).
#'
#' @param ps_recruit Player-seasons with HS recruiting ratings
#'   (see [link_recruiting()]).
#' @param player_season Player-season backbone (see [build_player_season()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ps_recruit <- load_fixture("ps_recruit")
#' ps <- load_fixture("player_season")
#' pointblank::all_passed(contract_recruit_link(
#'   ps_recruit,
#'   ps,
#'   stop_on_fail = FALSE
#' ))
#' # A lost row means the recruiting join dropped a player-season.
#' pointblank::all_passed(contract_recruit_link(
#'   ps_recruit[-1, ],
#'   ps,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_recruit_link <- function(
  ps_recruit,
  player_season,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(ps_recruit, label = "recruit_link") |>
    pointblank::col_exists(c(
      "recruit_matched",
      "hs_stars",
      "hs_rating",
      "hs_national_rank",
      "hs_class"
    )) |>
    pointblank::col_is_logical(pointblank::vars(recruit_matched)) |>
    pointblank::col_vals_between("hs_stars", 0, 5, na_pass = TRUE) |>
    pointblank::col_vals_between("hs_rating", 0, 1, na_pass = TRUE) |>
    # Unmatched rows carry no HS values; matched rows may or may not.
    pointblank::col_vals_expr(
      rlang::expr(
        .data$recruit_matched |
          (is.na(.data$hs_stars) & is.na(.data$hs_rating))
      )
    ) |>
    pointblank::col_vals_equal(
      "n",
      nrow(player_season),
      preconditions = function(x) {
        dplyr::mutate(x, n = nrow(x))
      }
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "recruit_link", stop_on_fail)
}

#' Data contract for cleaned rosters
#'
#' Guards the roster backbone: the `(playerId, season, team)` key is unique
#' (a player-team-season may appear once; a player legitimately appears on
#' multiple teams within a season, so the team is part of the key), and
#' `class_year` is a plausible eligibility class (1-5 or NA — `clean_roster()`
#' coerces CFBD's year-valued contamination to NA, decision 0009 precedent).
#'
#' @param roster Cleaned roster (see [clean_roster()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' roster <- load_fixture("roster")
#' pointblank::all_passed(contract_roster(roster, stop_on_fail = FALSE))
#' # An eligibility class of 7 is impossible.
#' pointblank::all_passed(contract_roster(
#'   dplyr::mutate(roster, class_year = 7L),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_roster <- function(roster, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(roster, label = "roster") |>
    pointblank::col_exists(c("playerId", "season", "weight", "height")) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId, season)) |>
    pointblank::col_vals_between("weight", 100, 500, na_pass = TRUE) |>
    pointblank::col_vals_between("height", 60, 85, na_pass = TRUE) |>
    pointblank::rows_distinct(pointblank::vars(playerId, season, team)) |>
    pointblank::col_vals_between("class_year", 1L, 5L, na_pass = TRUE) |>
    pointblank::col_vals_between("jersey", 0, 99, na_pass = TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "roster", stop_on_fail)
}

#' Data contract for redshirt flags
#'
#' Sanity-checks the redshirt flags ([flag_redshirt()], Explore question 12):
#' flag columns exist and are never null, and a redshirt-shaped season always
#' lacks a stat line (the flag's definition). The flags are approximate by
#' design — see the function docs — so no stronger bound is asserted here.
#'
#' @param roster_flagged Roster with redshirt flags (see [flag_redshirt()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' flagged <- flag_redshirt(
#'   load_fixture("roster"),
#'   load_fixture("statistic_player_season")
#' )
#' pointblank::all_passed(contract_redshirt(flagged, stop_on_fail = FALSE))
#' # A season with no redshirt verdict fails.
#' pointblank::all_passed(contract_redshirt(
#'   dplyr::mutate(flagged, redshirt_season = replace(redshirt_season, 1, NA)),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_redshirt <- function(roster_flagged, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    roster_flagged,
    label = "redshirt"
  ) |>
    pointblank::col_exists(c(
      "has_stats",
      "redshirt_season",
      "redshirt_career",
      "fifth_year_career"
    )) |>
    pointblank::col_vals_not_null(
      pointblank::vars(has_stats, redshirt_season, redshirt_career)
    ) |>
    # A redshirt-shaped season must lack a stat line.
    pointblank::col_vals_expr(
      rlang::expr(!.data$has_stats | !.data$redshirt_season)
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "redshirt", stop_on_fail)
}

#' Data contract for career summaries
#'
#' Validates the per-player career table ([build_career_summary()]) against the
#' Explore plan's career-length bounds: 1-7 seasons on a roster (CFBD
#' rosters cover 2010-2026, so a longer span implies duplicate identities),
#' and no negative gaps or transfers.
#'
#' @param career Per-player career summary (see [build_career_summary()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' career <- load_fixture("career")
#' pointblank::all_passed(contract_career_summary(career, stop_on_fail = FALSE))
#' # A player with two career rows fails.
#' pointblank::all_passed(contract_career_summary(
#'   rbind(career, career[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_career_summary <- function(career, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(career, label = "career_summary") |>
    pointblank::col_exists(c(
      "playerId",
      "seasons",
      "first_season",
      "last_season",
      "gap_seasons",
      "transfers"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId, seasons)) |>
    pointblank::rows_distinct(pointblank::vars(playerId)) |>
    pointblank::col_vals_between("seasons", 1L, 7L) |>
    pointblank::col_vals_gte("gap_seasons", 0L) |>
    pointblank::col_vals_between("transfers", 0L, 6L) |>
    pointblank::interrogate()
  enforce_contract(agent, "career_summary", stop_on_fail)
}

#' Data contract for career endings
#'
#' Validates [career_end_status()] (issue #51, part 1; decision 0039). One row
#' per career, so the row count equals the career universe (no silent row loss).
#' Every career gets exactly one category from `career_end_levels`, so the
#' categories are exhaustive and mutually exclusive. Censored careers are never
#' early stops, and the early-stop proxy flag is exactly the `early_stop`
#' category with its defining conditions (single school, eligibility left, no
#' NFL entry, not censored).
#'
#' @param career_end Output of [career_end_status()].
#' @param career Per-player career summary the table was built from; its row
#'   count is the expected row count.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' career <- load_fixture("career")
#' ends <- career_end_status(
#'   career,
#'   load_fixture("outcomes"),
#'   load_fixture("picks_nfl"),
#'   last_complete_draft = 2026L
#' )
#' pointblank::all_passed(contract_career_end(ends, career, stop_on_fail = FALSE))
#' # A career with no ending fails.
#' pointblank::all_passed(contract_career_end(
#'   ends[-1, ],
#'   career,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_career_end <- function(career_end, career, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  expected <- nrow(career)
  agent <- pointblank::create_agent(career_end, label = "career_end") |>
    pointblank::col_exists(c(
      "playerId",
      "career_end",
      "early_stop_proxy",
      "right_censored",
      "eligibility_remaining",
      "clock_seasons_used",
      "transfers",
      "drafted",
      "signed_undrafted_free_agent",
      "in_model_population"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId, career_end)) |>
    pointblank::col_vals_equal(
      pointblank::vars(n),
      expected,
      preconditions = function(x) {
        dplyr::mutate(x, n = nrow(x))
      }
    ) |>
    pointblank::rows_distinct(pointblank::vars(playerId)) |>
    pointblank::col_vals_in_set(
      pointblank::vars(career_end),
      set = names(career_end_levels)
    ) |>
    pointblank::col_vals_expr(rlang::expr(
      right_censored == (career_end == "right_censored")
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      early_stop_proxy == (career_end == "early_stop")
    )) |>
    # The proxy's defining conditions, restated so a rule change cannot drift.
    pointblank::col_vals_expr(rlang::expr(
      !early_stop_proxy |
        (!right_censored &
          !drafted &
          !signed_undrafted_free_agent &
          in_model_population &
          transfers == 0L &
          eligibility_remaining > 0L)
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      !(drafted & signed_undrafted_free_agent)
    )) |>
    pointblank::interrogate()
  enforce_contract(agent, "career_end", stop_on_fail)
}

#' Data contract for the team-season table
#'
#' Guards [build_team_season()]: one row per `(team, season)`, a record that
#' adds up, `win_pct` in 0 to 1 (NA exactly when no games), non-negative counts, and a tier on every FBS
#' team-season (an untiered FBS conference means the tier lookup is stale).
#'
#' @param team_season Output of [build_team_season()].
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ts <- load_fixture("team_season")
#' pointblank::all_passed(contract_team_season(ts, stop_on_fail = FALSE))
#' # A repeated team-season breaks the key.
#' pointblank::all_passed(contract_team_season(
#'   rbind(ts, ts[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_team_season <- function(team_season, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(team_season, label = "team_season") |>
    pointblank::col_exists(c(
      "team",
      "season",
      "conference",
      "tier",
      "games_played",
      "wins",
      "losses",
      "ties",
      "win_pct",
      "n_roster",
      "n_stat_players"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(team, season)) |>
    pointblank::rows_distinct(pointblank::vars(team, season)) |>
    pointblank::col_vals_expr(rlang::expr(
      wins + losses + ties == games_played
    )) |>
    pointblank::col_vals_between("win_pct", 0, 1, na_pass = TRUE) |>
    pointblank::col_vals_expr(rlang::expr(
      is.na(win_pct) == (games_played == 0L)
    )) |>
    # Row floor: an empty table must not pass vacuously.
    pointblank::col_vals_gt(
      "n",
      0L,
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_gte(
      pointblank::vars(games_played, n_roster, n_stat_players),
      0L
    ) |>
    pointblank::col_vals_not_null(
      pointblank::vars(tier),
      preconditions = function(x) {
        dplyr::filter(x, .data$classification %in% "fbs")
      }
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "team_season", stop_on_fail)
}

#' Data contract for the team draft table
#'
#' Guards [build_team_draft()]: one row per `(team, season, position_group)`;
#' drafted + UDFA <= eligible <= exits; exit totals equal the cohort (no
#' silent loss in aggregation); and at least `min_coverage` of id-bearing,
#' non-reused picks from `min_class` on are attributed to a team (picks with
#' no roster season before the draft cannot be credited).
#'
#' @param team_draft Output of [build_team_draft()].
#' @param cohort Output of [build_exit_cohort()].
#' @param picks Cleaned picks.
#' @param reused Reused athlete ids ([reused_ids()]).
#' @param min_class First draft class in the coverage check.
#' @param draft_window Plausible draft years; picks after `max(draft_window)`
#'   are outside the cohort and not counted in the coverage denominator.
#' @param min_coverage Minimum attributed share (default 0.93; 94.6% observed
#'   2026-10-31).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' td <- load_fixture("team_draft")
#' exits <- load_fixture("exits")
#' pointblank::all_passed(contract_team_draft(
#'   td,
#'   exits,
#'   load_fixture("picks"),
#'   character(),
#'   stop_on_fail = FALSE
#' ))
#' # A repeated team-season-position row double-counts exits.
#' pointblank::all_passed(contract_team_draft(
#'   rbind(td, td[1, ]),
#'   exits,
#'   load_fixture("picks"),
#'   character(),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_team_draft <- function(
  team_draft,
  cohort,
  picks,
  reused,
  min_class = 2014L,
  min_coverage = 0.93,
  draft_window = 2010:2027,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  n_picks <- picks |>
    dplyr::filter(
      !is.na(.data$playerId),
      !.data$playerId %in% reused,
      .data$year >= min_class,
      .data$year <= max(draft_window)
    ) |>
    dplyr::distinct(.data$playerId) |>
    nrow()
  n_attributed <- sum(cohort$drafted & cohort$draft_class >= min_class)
  coverage <- if (n_picks > 0) n_attributed / n_picks else 1
  n_cohort <- nrow(cohort)
  agent <- pointblank::create_agent(team_draft, label = "team_draft") |>
    pointblank::rows_distinct(pointblank::vars(team, season, position_group)) |>
    pointblank::col_vals_not_null(pointblank::vars(tier, tier_label)) |>
    # Row floor: an empty table must not pass vacuously.
    pointblank::col_vals_gt(
      "n",
      0L,
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_in_set(
      "position_group",
      c(position_group_levels(), "Position not recorded")
    ) |>
    pointblank::col_vals_expr(rlang::expr(n_drafted + n_udfa <= n_eligible)) |>
    pointblank::col_vals_expr(rlang::expr(n_eligible <= n_exits)) |>
    pointblank::col_vals_expr(rlang::expr(n_round1 <= n_drafted)) |>
    pointblank::col_vals_equal(
      "total_exits",
      n_cohort,
      preconditions = function(x) {
        tibble::tibble(total_exits = sum(x$n_exits))
      }
    ) |>
    pointblank::col_vals_gte(
      "coverage",
      min_coverage,
      preconditions = function(x) tibble::tibble(coverage = .env$coverage)
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "team_draft", stop_on_fail)
}

#' Data contract for cleaned recruiting ratings
#'
#' Validates the per-athlete recruiting-rating table ([clean_recruiting()]):
#' keyed 1:1 on a non-null `playerId`, with `stars`/`rating`/`national_rank` in
#' their documented ranges and the HS class inside a plausible window. The
#' wrong-person id-collision is a *join-time* concern handled by the name guard
#' in [link_recruiting()] (decision 0013), not asserted here.
#'
#' @param recruiting Cleaned recruiting (see [clean_recruiting()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' recruiting <- load_fixture("recruiting")
#' pointblank::all_passed(contract_recruiting(recruiting, stop_on_fail = FALSE))
#' # Two records for one recruit break the one-per-athlete key.
#' pointblank::all_passed(contract_recruiting(
#'   rbind(recruiting, recruiting[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_recruiting <- function(recruiting, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(recruiting, label = "recruiting") |>
    pointblank::col_exists(c(
      "playerId",
      "recruit_name",
      "hs_class",
      "stars",
      "rating",
      "national_rank"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId)) |>
    pointblank::rows_distinct(pointblank::vars(playerId)) |>
    pointblank::col_vals_between("stars", 2, 5, na_pass = TRUE) |>
    # Composite is a 0-1 index by construction; most rated players sit ~0.7-1.0
    # but a tail of 2-stars dips lower, so bound structurally at [0, 1].
    pointblank::col_vals_between("rating", 0, 1.0, na_pass = TRUE) |>
    pointblank::col_vals_between("hs_class", 2010, 2027, na_pass = TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "recruiting", stop_on_fail)
}

# ---- NFL outcomes via nflverse (decision 0014) ------------------------------

#' Data contract for cleaned NFL draft picks (nflverse)
#'
#' Asserts the bridge/career table ([clean_nfl_draft_picks()]) is keyed 1:1 on
#' the draft slot (`season`/`round`/`pick`) — the join key to CFBD picks — with
#' the season inside the nflverse window and career counts non-negative.
#'
#' @param nfl_draft_picks Cleaned nflverse draft picks.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' picks <- load_fixture("nfl_draft_picks")
#' pointblank::all_passed(contract_nfl_draft_picks(picks, stop_on_fail = FALSE))
#' # A repeated draft slot breaks the key.
#' pointblank::all_passed(contract_nfl_draft_picks(
#'   rbind(picks, picks[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_draft_picks <- function(nfl_draft_picks, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    nfl_draft_picks,
    label = "nfl_draft_picks"
  ) |>
    pointblank::col_exists(c(
      "season",
      "round",
      "pick",
      "gsis_id",
      "pfr_player_id",
      "pfr_player_name",
      "to",
      "games",
      "seasons_started"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(season, round, pick)) |>
    pointblank::rows_distinct(pointblank::vars(season, round, pick)) |>
    pointblank::col_vals_between("season", 2010, 2026) |>
    pointblank::col_vals_gte("games", 0, na_pass = TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_draft_picks", stop_on_fail)
}

#' Data contract for cleaned NFL rosters (nflverse)
#'
#' Asserts the roster table ([clean_nfl_rosters()]) is keyed 1:1 on
#' `gsis_id` × `season` (the basis for the roster-seasons longevity measure),
#' with the season inside the window and weight in a plausible NFL range.
#'
#' @param nfl_rosters Cleaned nflverse rosters.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' rosters <- membership_nfl_roster(load_fixture("fact_membership_season"))
#' pointblank::all_passed(contract_nfl_rosters(rosters, stop_on_fail = FALSE))
#' # A repeated player-season breaks the (gsis_id, season) key.
#' pointblank::all_passed(contract_nfl_rosters(
#'   rbind(rosters, rosters[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_rosters <- function(nfl_rosters, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(nfl_rosters, label = "nfl_rosters") |>
    pointblank::col_exists(c(
      "gsis_id",
      "season",
      "player_name",
      "nfl_team",
      "years_exp",
      "jersey_number"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(gsis_id, season)) |>
    pointblank::rows_distinct(pointblank::vars(gsis_id, season)) |>
    pointblank::col_vals_between("season", 2010, 2026) |>
    pointblank::col_vals_between("weight", 100, 500, na_pass = TRUE) |>
    pointblank::col_vals_between("jersey_number", 0, 99, na_pass = TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_rosters", stop_on_fail)
}

#' Data contract for cleaned NFL player stats (nflverse)
#'
#' Asserts the season-aggregated stats table ([clean_nfl_player_stats()]) is
#' keyed 1:1 on `gsis_id` × `season`, in-window, with non-negative counting
#' totals.
#'
#' @param nfl_player_stats Cleaned nflverse player-season stats.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' stats <- load_fixture("nfl_player_stats")
#' pointblank::all_passed(contract_nfl_player_stats(stats, stop_on_fail = FALSE))
#' # A repeated player-season breaks the key.
#' pointblank::all_passed(contract_nfl_player_stats(
#'   rbind(stats, stats[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_player_stats <- function(nfl_player_stats, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    nfl_player_stats,
    label = "nfl_player_stats"
  ) |>
    pointblank::col_exists(c(
      "gsis_id",
      "season",
      "games",
      "pass_yards",
      "rush_yards",
      "rec_yards"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(gsis_id, season)) |>
    pointblank::rows_distinct(pointblank::vars(gsis_id, season)) |>
    pointblank::col_vals_between("season", 2010, 2026) |>
    pointblank::col_vals_gte("games", 0) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_player_stats", stop_on_fail)
}

# ---- play-level NFL tables (feature F23) ------------------------------------

# GSIS ids look like 00-0035228.
gsis_pattern <- "^00-00[0-9]{5}$"

#' Data contract for cleaned NFL play-by-play
#'
#' One row per `(game_id, play_id)`, seasons inside the play-level NFL window
#' (`nfl_play_min_season` to the current NFL season), regular season or
#' postseason, EPA in a plausible range, and every credited-player column a
#' GSIS id (the join to `outcomes.gsis_id`).
#'
#' @param nfl_pbp Cleaned play-by-play ([clean_nfl_pbp()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pbp <- load_fixture("national_football_league_play_by_play")
#' pointblank::all_passed(contract_nfl_pbp(pbp, stop_on_fail = FALSE))
#' # A repeated play breaks the (game_id, play_id) key.
#' pointblank::all_passed(contract_nfl_pbp(
#'   rbind(pbp, pbp[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_pbp <- function(nfl_pbp, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  id_cols <- grep("_player_id$", names(nfl_pbp), value = TRUE)
  nfl_pbp <- collect_cols(
    nfl_pbp,
    c("game_id", "play_id", "season", "season_type", "epa", id_cols)
  )
  agent <- pointblank::create_agent(nfl_pbp, label = "nfl_pbp") |>
    pointblank::col_vals_not_null(pointblank::vars(game_id, play_id, season)) |>
    pointblank::rows_distinct(pointblank::vars(game_id, play_id)) |>
    pointblank::col_vals_between(
      "season",
      nfl_play_min_season,
      refresh_season_for("nfl_pbp")
    ) |>
    pointblank::col_vals_in_set("season_type", c("REG", "POST")) |>
    pointblank::col_vals_between("epa", -15, 15, na_pass = TRUE) |>
    pointblank::col_vals_regex(
      pointblank::vars(!!!rlang::syms(id_cols)),
      gsis_pattern,
      na_pass = TRUE
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_pbp", stop_on_fail)
}

#' Data contract for cleaned NFL play participation
#'
#' One row per `(nflverse_game_id, play_id)`, seasons inside the play-level
#' NFL window.
#'
#' @param nfl_participation Cleaned participation
#'   ([clean_nfl_participation()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' part <- load_fixture("national_football_league_participation")
#' pointblank::all_passed(contract_nfl_participation(part, stop_on_fail = FALSE))
#' # A repeated play breaks the key.
#' pointblank::all_passed(contract_nfl_participation(
#'   rbind(part, part[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_participation <- function(nfl_participation, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  nfl_participation <- collect_cols(
    nfl_participation,
    c("nflverse_game_id", "play_id", "season")
  )
  agent <- pointblank::create_agent(
    nfl_participation,
    label = "nfl_participation"
  ) |>
    pointblank::col_vals_not_null(
      pointblank::vars(nflverse_game_id, play_id, season)
    ) |>
    pointblank::rows_distinct(pointblank::vars(nflverse_game_id, play_id)) |>
    pointblank::col_vals_between(
      "season",
      nfl_play_min_season,
      refresh_season_for("nfl_participation")
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_participation", stop_on_fail)
}

#' Data contract for cleaned NFL snap counts
#'
#' One row per `(game_id, pfr_player_id)`, seasons inside the play-level NFL
#' window, non-negative snaps and snap shares between 0 and 1.
#'
#' @param nfl_snap_counts Cleaned snap counts ([clean_nfl_snap_counts()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' snaps <- load_fixture("nfl_snap_counts")
#' pointblank::all_passed(contract_nfl_snap_counts(snaps, stop_on_fail = FALSE))
#' # A repeated player-game breaks the key.
#' pointblank::all_passed(contract_nfl_snap_counts(
#'   rbind(snaps, snaps[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_snap_counts <- function(nfl_snap_counts, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    nfl_snap_counts,
    label = "nfl_snap_counts"
  ) |>
    pointblank::col_vals_not_null(
      pointblank::vars(game_id, pfr_player_id, season)
    ) |>
    pointblank::rows_distinct(pointblank::vars(game_id, pfr_player_id)) |>
    pointblank::col_vals_between(
      "season",
      nfl_play_min_season,
      refresh_season_for("nfl_snap_counts")
    ) |>
    pointblank::col_vals_in_set(
      "game_type",
      c("REG", "WC", "DIV", "CON", "SB")
    ) |>
    pointblank::col_vals_gte(
      pointblank::vars(offense_snaps, defense_snaps, st_snaps),
      0,
      na_pass = TRUE
    ) |>
    pointblank::col_vals_between(
      pointblank::vars(offense_pct, defense_pct, st_pct),
      0,
      1,
      na_pass = TRUE
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_snap_counts", stop_on_fail)
}

#' Data contract for cleaned NFL weekly rosters
#'
#' One row per `(season, week, team, gsis_id)`, seasons inside the play-level
#' NFL window, GSIS ids well formed, and status a three-character nflverse
#' code. The code set is not closed: besides ACT, DEV, RES, INA, CUT, RET and
#' TRD, nflverse uses rare codes such as E14, TRT, PUP and SUS.
#'
#' @param nfl_rosters_weekly Cleaned weekly rosters
#'   ([clean_nfl_rosters_weekly()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' weekly <- membership_nfl_roster_weekly(load_fixture("fact_membership_week"))
#' pointblank::all_passed(contract_nfl_rosters_weekly(
#'   weekly,
#'   stop_on_fail = FALSE
#' ))
#' # A repeated player-team-week breaks the key.
#' pointblank::all_passed(contract_nfl_rosters_weekly(
#'   rbind(weekly, weekly[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_rosters_weekly <- function(
  nfl_rosters_weekly,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    nfl_rosters_weekly,
    label = "nfl_rosters_weekly"
  ) |>
    pointblank::col_vals_not_null(
      pointblank::vars(season, week, team, gsis_id)
    ) |>
    pointblank::rows_distinct(pointblank::vars(season, week, team, gsis_id)) |>
    pointblank::col_vals_between(
      "season",
      nfl_play_min_season,
      refresh_season_for("nfl_rosters_weekly")
    ) |>
    pointblank::col_vals_regex("gsis_id", gsis_pattern) |>
    pointblank::col_vals_regex("status", "^[A-Z0-9]{3}$", na_pass = TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_rosters_weekly", stop_on_fail)
}

#' Coverage of the play-level NFL bridge
#'
#' The model population reaches the play-level NFL tables two ways:
#' `outcomes.gsis_id` (drafted and undrafted alike) joins `nfl_rosters_weekly`
#' and `nfl_pbp` directly, and `nfl_snap_counts` reaches a `gsis_id` through
#' the nflverse pfr -> gsis crosswalk (`nfl_players`). The entrants are the
#' distinct players with an NFL entry (`outcome_national_football_league_entry_next_draft`) on a row with
#' `draft_year >= nfl_play_min_season`; those with no `gsis_id` are counted
#' separately, since they cannot join any NFL table.
#'
#' @param outcomes The `outcomes` table.
#' @param nfl_rosters_weekly Cleaned weekly rosters.
#' @param nfl_snap_counts Cleaned snap counts.
#' @param nfl_players The crosswalk, with `pfr_id` and `gsis_id`
#'   ([ingest_nfl_players()]).
#' @return A one-row tibble: `n_entrants`, `n_no_gsis`, `roster_share` (share
#'   of all entrants found in the weekly rosters; one with no `gsis_id` counts
#'   as not found) and
#'   `snap_share` (share of snap rows whose `pfr_player_id` maps to a
#'   `gsis_id`).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' nfl_bridge_coverage(
#'   load_fixture("outcomes"),
#'   membership_nfl_roster_weekly(load_fixture("fact_membership_week")),
#'   load_fixture("nfl_snap_counts"),
#'   load_fixture("nfl_players")
#' )
#' }
nfl_bridge_coverage <- function(
  outcomes,
  nfl_rosters_weekly,
  nfl_snap_counts,
  nfl_players
) {
  entrants <- outcomes |>
    dplyr::filter(
      .data$outcome_national_football_league_entry_next_draft %in% TRUE,
      .data$draft_year >= nfl_play_min_season
    ) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE)
  linked <- entrants$gsis_id[!is.na(entrants$gsis_id)]
  mapped <- nfl_players$pfr_id[!is.na(nfl_players$gsis_id)]
  tibble::tibble(
    n_entrants = nrow(entrants),
    n_no_gsis = sum(is.na(entrants$gsis_id)),
    # Entrants with no gsis_id count as unlinked, so a broken upstream link
    # fails the contract instead of shrinking the denominator.
    roster_share = sum(linked %in% nfl_rosters_weekly$gsis_id) /
      max(nrow(entrants), 1L),
    snap_share = mean(nfl_snap_counts$pfr_player_id %in% mapped)
  )
}

#' Data contract for the play-level NFL bridge
#'
#' Fails when the model population stops reaching the play-level NFL tables
#' ([nfl_bridge_coverage()]): fewer than `min_roster_share` of NFL entrants
#' from 2022 on found in the weekly rosters, or fewer than `min_snap_share`
#' of snap rows mapping to a `gsis_id`. The thresholds were set from the
#' first backfill (2026-11-22: 99.7% (2,288 of 2,295 entrants; 7 have no
#' `gsis_id`) and 99.88%).
#'
#' @inheritParams nfl_bridge_coverage
#' @param min_roster_share,min_snap_share Smallest allowed shares.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' outcomes <- load_fixture("outcomes")
#' weekly <- membership_nfl_roster_weekly(load_fixture("fact_membership_week"))
#' snaps <- load_fixture("nfl_snap_counts")
#' pointblank::all_passed(contract_nfl_bridge(
#'   outcomes,
#'   weekly,
#'   snaps,
#'   load_fixture("nfl_players"),
#'   stop_on_fail = FALSE
#' ))
#' # With no weekly rosters, the NFL entrants cannot be found there.
#' pointblank::all_passed(contract_nfl_bridge(
#'   outcomes,
#'   weekly[0, ],
#'   snaps,
#'   load_fixture("nfl_players"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_bridge <- function(
  outcomes,
  nfl_rosters_weekly,
  nfl_snap_counts,
  nfl_players,
  min_roster_share = 0.99,
  min_snap_share = 0.99,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  coverage <- nfl_bridge_coverage(
    outcomes,
    nfl_rosters_weekly,
    nfl_snap_counts,
    nfl_players
  )
  agent <- pointblank::create_agent(coverage, label = "nfl_bridge") |>
    pointblank::col_vals_gt("n_entrants", 0) |>
    pointblank::col_vals_gte("roster_share", min_roster_share) |>
    pointblank::col_vals_gte("snap_share", min_snap_share) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_bridge", stop_on_fail)
}

#' Data contract for the NFL draft-slot bridge
#'
#' Guards [link_nfl_draft()]: the slot join must preserve the `picks` row count
#' exactly (nflverse slots are unique, so no fan-out), `nfl_matched` must be a
#' complete logical, and an attached `gsis_id` must imply a validated
#' name-guarded match.
#'
#' @param picks_nfl Picks with nflverse ids attached (see [link_nfl_draft()]).
#' @param picks The pre-join CFBD picks; its row count is what `picks_nfl` must
#'   preserve.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' picks_nfl <- load_fixture("picks_nfl")
#' picks <- load_fixture("picks")
#' pointblank::all_passed(contract_nfl_link(
#'   picks_nfl,
#'   picks,
#'   stop_on_fail = FALSE
#' ))
#' # A pick lost in the bridge fails.
#' pointblank::all_passed(contract_nfl_link(
#'   picks_nfl[-1, ],
#'   picks,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_nfl_link <- function(picks_nfl, picks, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  n_expected <- nrow(picks)
  check <- picks_nfl |>
    dplyr::mutate(
      # An attached id must coincide with a validated match.
      id_implies_match = is.na(.data$gsis_id) | .data$nfl_matched
    )
  agent <- pointblank::create_agent(check, label = "nfl_link") |>
    pointblank::col_exists(c("gsis_id", "pfr_player_id", "nfl_matched")) |>
    pointblank::col_is_logical(pointblank::vars(nfl_matched)) |>
    pointblank::col_vals_not_null(pointblank::vars(nfl_matched)) |>
    pointblank::col_vals_equal("n", n_expected, preconditions = function(x) {
      dplyr::mutate(x, n = nrow(x))
    }) |>
    pointblank::col_vals_equal("id_implies_match", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "nfl_link", stop_on_fail)
}

#' Data contract for the linked NFL combine table
#'
#' Guards [clean_combine()] + [link_combine()] (decision 0043): one row per
#' invitee on `(season, player_name, school, pos)`, measurables inside
#' [combine_ranges], `link_method` in its three values with `athlete_id` set
#' exactly when linked, an id linked at most once per combine, link-rate
#' floors (drafted invitees from draft year 2013 on, the window where CFBD
#' picks carry ids, at `min_drafted_rate`; undrafted invitees from 2011 on,
#' when their final season is in the CFBD window, at `min_undrafted_rate`),
#' and the slot `pfr_id` cross-check disagreeing on at most 1% of drafted rows.
#'
#' @param combine Linked combine table (the published `combine` parquet).
#' @param n_expected Optional pre-link row count (the ingested rows); when
#'   given, the link must preserve it exactly.
#' @param min_drafted_rate,min_undrafted_rate Link-rate floors.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' combine <- load_fixture("combine")
#' # The undrafted-link floor (60%) is sized for real classes; the fixture holds
#' # only the cast's invitees.
#' pointblank::all_passed(contract_combine(
#'   combine,
#'   min_undrafted_rate = 0.5,
#'   stop_on_fail = FALSE
#' ))
#' # A repeated invitee breaks the key.
#' pointblank::all_passed(contract_combine(
#'   rbind(combine, combine[1, ]),
#'   min_undrafted_rate = 0.5,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_combine <- function(
  combine,
  n_expected = NULL,
  min_drafted_rate = 0.95,
  min_undrafted_rate = 0.6,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  rate <- function(rows) {
    if (!any(rows)) {
      return(1)
    }
    mean(!is.na(combine$athlete_id[rows]))
  }
  drafted <- !is.na(combine$draft_ovr) & combine$draft_year >= 2013L
  undrafted <- is.na(combine$draft_ovr) & combine$season >= 2011L
  slot <- !is.na(combine$pfr_agrees)
  linked <- combine[!is.na(combine$athlete_id), c("season", "athlete_id")]
  check <- combine |>
    dplyr::mutate(
      n = nrow(combine),
      id_iff_linked = is.na(.data$athlete_id) ==
        (.data$link_method == "unmatched"),
      drafted_rate = rate(drafted),
      undrafted_rate = rate(undrafted),
      pfr_disagree = if (any(slot)) mean(!combine$pfr_agrees[slot]) else 0,
      ids_unique = !anyDuplicated(linked)
    )
  agent <- pointblank::create_agent(check, label = "combine") |>
    pointblank::col_exists(c(
      "season",
      "player_name",
      "school",
      "pos",
      "athlete_id",
      "link_method",
      "pfr_agrees"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(season, player_name)) |>
    pointblank::rows_distinct(pointblank::vars(
      season,
      player_name,
      school,
      pos
    )) |>
    pointblank::col_vals_between("season", 2010, 2026)
  for (col in names(combine_ranges)) {
    agent <- pointblank::col_vals_between(
      agent,
      dplyr::all_of(col),
      combine_ranges[[col]][1],
      combine_ranges[[col]][2],
      na_pass = TRUE
    )
  }
  agent <- agent |>
    pointblank::col_vals_in_set(
      "link_method",
      c("draft_slot", "name_school", "unmatched")
    ) |>
    pointblank::col_vals_equal("id_iff_linked", TRUE) |>
    pointblank::col_vals_equal("ids_unique", TRUE) |>
    pointblank::col_vals_gte("drafted_rate", min_drafted_rate) |>
    pointblank::col_vals_gte("undrafted_rate", min_undrafted_rate) |>
    pointblank::col_vals_lte("pfr_disagree", 0.01)
  if (!is.null(n_expected)) {
    agent <- pointblank::col_vals_equal(agent, "n", n_expected)
  }
  agent <- pointblank::interrogate(agent)
  enforce_contract(agent, "combine", stop_on_fail)
}

#' Data contract for the college->NFL trajectory spine
#'
#' Guards [build_player_trajectory()] output: every spine row must carry a resolved
#' player (`who`), `team`, and `stage` — a null in any of these means a subject
#' id failed to join to a name or a roster row, which would silently break the
#' timeline figure and its caption. `stage` is also constrained to the two
#' expected values, and `drafted` must be a complete logical.
#'
#' @param spine Trajectory spine (see [build_player_trajectory()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' subjects <- tibble::tibble(
#'   who = "Avery Brooks",
#'   cfb_athlete_id = "101",
#'   gsis_id = "00-0099101"
#' )
#' spine <- build_player_trajectory(
#'   subjects,
#'   load_fixture("roster"),
#'   membership_nfl_roster(load_fixture("fact_membership_season")),
#'   load_fixture("nfl_draft_picks")
#' )
#' pointblank::all_passed(contract_player_trajectory(spine, stop_on_fail = FALSE))
#' # A season with no stage fails.
#' pointblank::all_passed(contract_player_trajectory(
#'   dplyr::mutate(spine, stage = replace(stage, 1, NA)),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_player_trajectory <- function(spine, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(spine, label = "player_trajectory") |>
    pointblank::col_exists(c("who", "team", "stage", "season", "drafted")) |>
    pointblank::col_vals_not_null(pointblank::vars(who, team, stage)) |>
    pointblank::col_vals_in_set("stage", c("College", "NFL")) |>
    pointblank::col_is_logical(pointblank::vars(drafted)) |>
    pointblank::col_vals_not_null(pointblank::vars(drafted)) |>
    pointblank::interrogate()
  enforce_contract(agent, "player_trajectory", stop_on_fail)
}

#' Data contract for the stat-phase taxonomy
#'
#' Validates the taxonomy lookup and, crucially, its *coverage*: every
#' `(category, statType)` pair present in `player_stats` must resolve to a
#' taxonomy row, so a new stat appearing in a refresh fails fast rather than
#' going silently unlabeled (the analogue of the conference-tier coverage
#' guard). Intended to run in the pipeline.
#'
#' @param statistic_player_season Long `statistic_player_season` (decision
#'   0067); coverage is over its college rows' (category, statistic) pairs;
#'   the coverage universe the taxonomy must fully cover.
#' @param taxonomy The taxonomy lookup; defaults to [stat_taxonomy()].
#' @param stop_on_fail If `TRUE` (default), raise an error when any check fails.
#'
#' @return Invisibly, a list of the two interrogated `pointblank` agents
#'   (`lookup`, `coverage`).
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' stats <- load_fixture("statistic_player_season")
#' vapply(
#'   contract_stat_taxonomy(stats, stop_on_fail = FALSE),
#'   pointblank::all_passed,
#'   logical(1)
#' )
#' # A stat type the taxonomy does not label fails coverage.
#' vapply(
#'   contract_stat_taxonomy(
#'     dplyr::mutate(stats, statistic = "new_stat"),
#'     stop_on_fail = FALSE
#'   ),
#'   pointblank::all_passed,
#'   logical(1)
#' )
#' }
contract_stat_taxonomy <- function(
  statistic_player_season,
  taxonomy = stat_taxonomy(),
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the stat-taxonomy data contract."
  )
  taxonomy <- dplyr::collect(taxonomy)
  player_stats <- dplyr::collect(statistic_player_season)
  # The taxonomy maps CFBD's stat vocabulary; the NFL side uses nflverse's
  # snake-cased names and is not covered (decision 0067). A caller may pass a
  # league-less slice (tests); then everything is college by construction.
  if ("league" %in% names(player_stats)) {
    player_stats <- dplyr::filter(
      player_stats,
      .data$league == "college_football_data"
    )
  }
  player_stats <- dplyr::transmute(
    player_stats,
    category = .data$statistic_category,
    statType = .data$statistic
  )
  # The lookup carries the snake-cased names the statistic table stores.
  taxonomy <- dplyr::transmute(
    taxonomy,
    category = .data$statistic_category,
    statType = .data$statistic,
    .data$phase,
    .data$label,
    .data$kind
  )

  # Intrinsic checks on the taxonomy table itself.
  agent_lookup <-
    pointblank::create_agent(taxonomy, label = "stat_taxonomy: lookup") |>
    pointblank::col_exists(
      c("category", "statType", "phase", "label", "kind")
    ) |>
    pointblank::col_vals_not_null(
      pointblank::vars(category, statType, phase, label, kind)
    ) |>
    pointblank::col_vals_in_set(
      "phase",
      c("offense", "defense", "special_teams")
    ) |>
    pointblank::col_vals_in_set("kind", c("scoring", "volume", "rate")) |>
    pointblank::rows_distinct(pointblank::vars(category, statType)) |>
    pointblank::interrogate()

  # Referential coverage: no (category, statType) in player_stats is unmapped.
  coverage <- player_stats |>
    dplyr::distinct(.data$category, .data$statType) |>
    dplyr::left_join(
      dplyr::transmute(
        taxonomy,
        .data$category,
        .data$statType,
        has_phase = TRUE
      ),
      by = c("category", "statType")
    ) |>
    dplyr::mutate(has_phase = !is.na(.data$has_phase))

  agent_coverage <-
    pointblank::create_agent(coverage, label = "stat_taxonomy: coverage") |>
    pointblank::col_vals_equal("has_phase", TRUE) |>
    pointblank::interrogate()

  if (stop_on_fail) {
    if (!pointblank::all_passed(agent_lookup)) {
      cli::cli_abort(
        "The {.file stat_taxonomy} lookup failed its data contract."
      )
    }
    if (!pointblank::all_passed(agent_coverage)) {
      missing <- dplyr::filter(coverage, !.data$has_phase)
      examples <- utils::head(paste(missing$category, missing$statType), 3)
      cli::cli_abort(c(
        "The {.file stat_taxonomy} does not cover all of {.var player_stats}.",
        "x" = "{nrow(missing)} (category, statType) pair{?s} unmapped.",
        "i" = "e.g. {.val {examples}}"
      ))
    }
  }

  invisible(list(lookup = agent_lookup, coverage = agent_coverage))
}

#' Data contract for the wide player-season stat table
#'
#' Validates the DuckDB-bundled wide stat table ([build_player_season_stats()]):
#' keyed 1:1 on `(playerId, season, team)`, key columns non-null, seasons in the
#' ingested window, and every stat column finite (the pivot casts `stat` to
#' double; Inf would mean a bad value in the feed). NOTE: stat columns may be
#' NEGATIVE (sack-adjusted rushing yards, return averages on negative plays),
#' so non-negativity is NOT asserted.
#'
#' @param player_season_stats Wide stat table (see [build_player_season_stats()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' wide <- build_player_season_stats(load_fixture("statistic_player_season"))
#' pointblank::all_passed(contract_player_season_stats(wide, stop_on_fail = FALSE))
#' # A repeated player-season-team breaks the key.
#' pointblank::all_passed(contract_player_season_stats(
#'   rbind(wide, wide[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_player_season_stats <- function(
  player_season_stats,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  key_cols <- c(
    "playerId",
    "season",
    "team",
    "conference"
  )
  stat_cols <- setdiff(names(player_season_stats), key_cols)
  agent <- pointblank::create_agent(
    player_season_stats,
    label = "player_season_stats"
  ) |>
    pointblank::col_exists(pointblank::vars(!!!rlang::syms(key_cols))) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId, season, team)) |>
    pointblank::rows_distinct(pointblank::vars(playerId, season, team)) |>
    pointblank::col_vals_between("season", 2010L, 2026L)
  # Finiteness for every stat column; NA (pair not logged) is skipped.
  # (pointblank has no col_vals_finite; expr form: is.na(.) | is.finite(.)).
  for (col in stat_cols) {
    agent <- pointblank::col_vals_expr(
      agent,
      expr = rlang::expr(
        is.na(!!rlang::sym(col)) | is.finite(!!rlang::sym(col))
      )
    )
  }
  agent <- pointblank::interrogate(agent)
  enforce_contract(agent, "player_season_stats", stop_on_fail)
}

#' Data contract for game metadata
#'
#' Validates one-row-per-game uniqueness (`id`), period bounds matching the
#' 2010–2026 ingest window, and required join columns.
#'
#' @param games Cleaned games (see [clean_games()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' games <- load_fixture("games")
#' pointblank::all_passed(contract_games(games, stop_on_fail = FALSE))
#' # A repeated game id breaks the key.
#' pointblank::all_passed(contract_games(
#'   rbind(games, games[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_games <- function(games, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(games, label = "games") |>
    pointblank::col_exists(c(
      "id",
      "season",
      "week",
      "seasonType",
      "homeTeam",
      "awayTeam",
      "homePoints",
      "awayPoints",
      "startDate",
      "completed"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(id, season, week)) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::rows_distinct(pointblank::vars(id)) |>
    pointblank::interrogate()
  enforce_contract(agent, "games", stop_on_fail)
}

#' Data contract for team game statistics
#'
#' One row per team-game-category-stat; keys and period bounds enforced.
#'
#' @param game_team_stats Cleaned team game stats (see [clean_game_team_stats()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' game_teams_raw <- tibble::tibble(
#'   id = 401L,
#'   teams = list(tibble::tibble(
#'     teamId = 333L,
#'     team = "Alabama",
#'     conference = "SEC",
#'     homeAway = "away",
#'     points = 27L,
#'     stats = list(tibble::tibble(
#'       category = c("rushingYards", "totalYards"),
#'       stat = c("187", "402")
#'     ))
#'   ))
#' )
#' flat <- ingest_flatten_game_team_stats(
#'   game_teams_raw,
#'   2025L,
#'   10L,
#'   "regular"
#' )
#' gts <- clean_game_team_stats(flat)
#' pointblank::all_passed(contract_game_team_stats(gts, stop_on_fail = FALSE))
#' # A repeated team-game-category row breaks the key.
#' pointblank::all_passed(contract_game_team_stats(
#'   rbind(gts, gts[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_game_team_stats <- function(game_team_stats, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(
    game_team_stats,
    label = "game_team_stats"
  ) |>
    pointblank::col_exists(c(
      "gameId",
      "season",
      "week",
      "seasonType",
      "team",
      "category",
      "stat"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(gameId, team, category)) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::rows_distinct(pointblank::vars(gameId, team, category)) |>
    pointblank::interrogate()
  enforce_contract(agent, "game_team_stats", stop_on_fail)
}

#' Data contract for player game statistics
#'
#' One row per player-game-category-statType-stat; `playerId` must be present
#' (the shared athlete-id namespace) and period bounds enforced.
#'
#' @param game_player_stats Cleaned player game stats (see
#'   [clean_game_player_stats()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' gps <- load_fixture("game_player_stats")
#' pointblank::all_passed(contract_game_player_stats(gps, stop_on_fail = FALSE))
#' # A repeated player-game-stat row breaks the key.
#' pointblank::all_passed(contract_game_player_stats(
#'   rbind(gps, gps[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_game_player_stats <- function(
  game_player_stats,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- c(
    "gameId",
    "season",
    "week",
    "seasonType",
    "team",
    "category",
    "statType",
    "playerId",
    "stat"
  )
  game_player_stats <- collect_cols(game_player_stats, cols)
  agent <- pointblank::create_agent(
    game_player_stats,
    label = "game_player_stats"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(gameId, playerId, category, statType)
    ) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::rows_distinct(
      pointblank::vars(gameId, playerId, category, statType)
    ) |>
    pointblank::specially(
      fn = box_scores_list_many_players,
      label = "most team-games list more than one rusher"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "game_player_stats", stop_on_fail)
}

#' Do the box scores list more than one rusher per team-game?
#'
#' A truncated `/games/players` pull keeps one athlete per stat type (the
#' flatten bug fixed in decision 0029), so every team-game shows a single
#' ball carrier. At least half the team-games with carries must list more
#' than one rusher; the check applies once there are `min_team_games`.
#'
#' @param x Cleaned player game stats ([clean_game_player_stats()]).
#' @param min_team_games Team-games needed before the check applies.
#' @return A single logical: `TRUE` when fewer than `min_team_games`
#'   team-games have carries, or when at least half of them list two or more
#'   rushers.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' gps <- load_fixture("game_player_stats")
#' # The fixture keeps one ball carrier per team-game: the shape of a truncated pull.
#' box_scores_list_many_players(gps, min_team_games = 1L)
#' # A teammate also carries the ball: two rushers, as an untruncated pull lists.
#' teammate <- dplyr::mutate(
#'   gps[gps$statType == "CAR", ],
#'   playerId = "0", player = "A Teammate", stat = "6"
#' )
#' box_scores_list_many_players(dplyr::bind_rows(gps, teammate), min_team_games = 1L)
#' }
box_scores_list_many_players <- function(x, min_team_games = 100L) {
  rushers <- x |>
    dplyr::filter(.data$category == "rushing", .data$statType == "CAR") |>
    dplyr::count(.data$gameId, .data$team, name = "n_players")
  nrow(rushers) < min_team_games || mean(rushers$n_players > 1L) >= 0.5
}

#' Data contract for a play-by-play dimension
#'
#' Shared by `play_types` and `play_stat_types` (decision 0031): a non-null,
#' unique integer `id`, a label column, and at least `min_rows` rows, so an
#' empty or truncated dimension fails before the plays lose their labels.
#'
#' @param dim Cleaned dimension ([clean_play_types()] or
#'   [clean_play_stat_types()]).
#' @param label_col The label column (`"text"` or `"name"`).
#' @param label Dataset label.
#' @param min_rows Smallest plausible row count.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' types <- load_fixture("play_types")
#' pointblank::all_passed(contract_play_dimension(
#'   types,
#'   "text",
#'   "play_types",
#'   min_rows = 3L,
#'   stop_on_fail = FALSE
#' ))
#' # A repeated type id breaks the dimension's key.
#' pointblank::all_passed(contract_play_dimension(
#'   rbind(types, types[1, ]),
#'   "text",
#'   "play_types",
#'   min_rows = 3L,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_play_dimension <- function(
  dim,
  label_col,
  label,
  min_rows,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  agent <- pointblank::create_agent(dim, label = label) |>
    pointblank::col_exists(dplyr::all_of(c("id", label_col))) |>
    pointblank::col_vals_not_null(dplyr::all_of(c("id", label_col))) |>
    pointblank::rows_distinct(pointblank::vars(id)) |>
    pointblank::specially(
      fn = function(x) nrow(x) >= min_rows,
      label = paste("at least", min_rows, "rows")
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, label, stop_on_fail)
}

#' Data contract for plays
#'
#' One row per play, keyed by `id` (decision 0031). Every `gameId` is a real
#' game, every played FBS week has plays, every play type maps to the
#' dimension, and the situational columns stay in the ranges [clean_plays()]
#' normalizes to: `down` 0 to 4 (0 on kickoffs and
#' other non-scrimmage plays), `yardsToGoal` 0 to 100, `period` 1 or more
#' (overtimes run past 4).
#'
#' @param plays Cleaned plays ([clean_plays()]).
#' @param games Cleaned games (the game-id reference set).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' ) # one week's /plays pull: week 10 of 2025
#' games <- load_fixture("games")
#' pointblank::all_passed(contract_plays(
#'   plays,
#'   games[games$week == 10, ],
#'   stop_on_fail = FALSE
#' ))
#' # The full schedule has Alabama at Troy in week 11, never pulled: a hole the
#' # row counts cannot see.
#' pointblank::all_passed(contract_plays(plays, games, stop_on_fail = FALSE))
#' }
contract_plays <- function(plays, games, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  cols <- c(
    "id",
    "gameId",
    "driveId",
    "season",
    "week",
    "seasonType",
    "offense",
    "defense",
    "period",
    "down",
    "distance",
    "yardsToGoal",
    "playTypeId",
    "playType",
    "ppa"
  )
  plays <- collect_cols(plays, cols)
  agent <- pointblank::create_agent(plays, label = "plays") |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(id, gameId, season, week, seasonType)
    ) |>
    pointblank::rows_distinct(pointblank::vars(id)) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_between("down", 0L, 4L, na_pass = TRUE) |>
    pointblank::col_vals_between("yardsToGoal", 0L, 100L, na_pass = TRUE) |>
    pointblank::col_vals_gte("period", 1L, na_pass = TRUE) |>
    pointblank::specially(
      fn = function(x) all(unique(x$gameId) %in% games$id),
      label = "every gameId is in games"
    ) |>
    pointblank::specially(
      fn = function(x) plays_cover_played_weeks(x, games),
      label = "every played week has plays"
    ) |>
    pointblank::specially(
      fn = function(x) !any(is.na(x$playTypeId) & !is.na(x$playType)),
      label = "every play type is in play_types"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "plays", stop_on_fail)
}

#' Do the plays cover every week with an FBS game?
#'
#' A week CFBD played with an FBS team in it must have plays: a failed or
#' skipped week pull leaves a hole the row-count checks cannot see. Judged on
#' the seasons present in `plays`, so a partial (test or backfill) table
#' passes; season completeness is the season-coverage contract's job.
#'
#' @param plays Cleaned plays (`season`, `seasonType`, `week`).
#' @param games Cleaned games ([clean_games()]).
#' @return A single logical: `TRUE` when every completed FBS week of the
#'   plays' seasons has at least one play.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' games <- load_fixture("games")
#' plays_cover_played_weeks(plays, games[games$week == 10, ])
#' plays_cover_played_weeks(plays, games) # week 11 of 2025 has no plays
#' }
plays_cover_played_weeks <- function(plays, games) {
  played <- games |>
    dplyr::filter(
      .data$completed,
      .data$season %in% unique(plays$season),
      .data$homeClassification %in% "fbs" | .data$awayClassification %in% "fbs"
    ) |>
    dplyr::distinct(.data$season, .data$seasonType, .data$week)
  have <- dplyr::distinct(plays, .data$season, .data$seasonType, .data$week)
  nrow(dplyr::anti_join(
    played,
    have,
    by = c("season", "seasonType", "week")
  )) ==
    0L
}

#' Data contract for the game fact
#'
#' Validates [build_fact_game()] output (decision 0066): a unique non-null
#' `game_identifier`, the full column set, `league` `college`, a `regular` or
#' `postseason` season type, a week from 0 to 30, non-null flags, the
#' 2010-2026 window and a non-negative attendance. With `dimension_season`,
#' every `(league, season, season_type, week)` must be a row of it (the
#' composite foreign key). With `fact_team_game`, every game has exactly two
#' team-game rows and every team-game row a game.
#'
#' @param fact_game Output of [build_fact_game()].
#' @param fact_team_game Optional output of [build_fact_team_game()].
#' @param dimension_season Optional output of [build_dimension_season()].
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' games <- load_fixture("games")
#' fact_game <- build_fact_game(games)
#' pointblank::all_passed(contract_fact_game(
#'   fact_game,
#'   build_fact_team_game(games),
#'   stop_on_fail = FALSE
#' ))
#' # A repeated game id breaks the key.
#' pointblank::all_passed(contract_fact_game(
#'   rbind(fact_game, fact_game[1, ]),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_fact_game <- function(
  fact_game,
  fact_team_game = NULL,
  dimension_season = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  fact_game <- collect_cols(fact_game)
  season_fk_ok <- function(x) {
    if (is.null(dimension_season)) {
      return(TRUE)
    }
    dim <- collect_cols(
      dimension_season,
      c("league", "season", "season_type", "week")
    )
    nrow(dplyr::anti_join(
      dplyr::distinct(
        x,
        .data$league,
        .data$season,
        .data$season_type,
        .data$week
      ),
      dim,
      by = c("league", "season", "season_type", "week")
    )) ==
      0L
  }
  two_sides_ok <- function(x) {
    if (is.null(fact_team_game)) {
      return(TRUE)
    }
    ids <- collect_cols(fact_team_game, "game_identifier")$game_identifier
    all(ids %in% x$game_identifier) &&
      all(tabulate(match(ids, x$game_identifier), nbins = nrow(x)) == 2L)
  }
  agent <- pointblank::create_agent(fact_game, label = "fact_game") |>
    pointblank::col_exists(dplyr::all_of(fact_game_columns)) |>
    pointblank::col_vals_not_null(dplyr::all_of(c(
      "game_identifier",
      "league",
      "season",
      "season_type",
      "week",
      "start_time_to_be_determined",
      "completed",
      "neutral_site",
      "conference_game"
    ))) |>
    pointblank::rows_distinct("game_identifier") |>
    pointblank::col_vals_in_set("league", "college") |>
    pointblank::col_vals_in_set("season_type", c("regular", "postseason")) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_between("week", 0L, 30L) |>
    pointblank::col_vals_gte("attendance", 0, na_pass = TRUE) |>
    pointblank::specially(
      fn = season_fk_ok,
      label = "(league, season, season_type, week) is in dimension_season"
    ) |>
    pointblank::specially(
      fn = two_sides_ok,
      label = "every game has exactly two fact_team_game rows"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_game", stop_on_fail)
}

#' Data contract for the team-game fact
#'
#' Validates [build_fact_team_game()] output (decision 0066): a unique
#' `(game_identifier, side)`, `side` `home` or `away` with exactly one of each
#' per game (so no many-to-many expansion), a non-null
#' `college_program|<id>` organization key, non-negative points and a win
#' probability from 0 to 1. With `fact_game`, every row's game exists; with
#' `organization`, every organization key resolves.
#'
#' @param fact_team_game Output of [build_fact_team_game()].
#' @param fact_game Optional output of [build_fact_game()].
#' @param organization Optional output of [build_dimension_organization()].
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' games <- load_fixture("games")
#' team_game <- build_fact_team_game(games)
#' pointblank::all_passed(contract_fact_team_game(
#'   team_game,
#'   build_fact_game(games),
#'   stop_on_fail = FALSE
#' ))
#' # Two home rows for one game break the one-home-one-away rule.
#' twice <- team_game
#' twice$side[2] <- "home"
#' pointblank::all_passed(contract_fact_team_game(twice, stop_on_fail = FALSE))
#' }
contract_fact_team_game <- function(
  fact_team_game,
  fact_game = NULL,
  organization = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  fact_team_game <- collect_cols(fact_team_game)
  one_of_each <- function(x) {
    sides <- split(x$side, x$game_identifier)
    all(vapply(
      sides,
      \(s) length(s) == 2L && setequal(s, c("home", "away")),
      logical(1)
    ))
  }
  game_fk_ok <- function(x) {
    is.null(fact_game) ||
      all(
        x$game_identifier %in%
          collect_cols(fact_game, "game_identifier")$game_identifier
      )
  }
  organization_fk_ok <- function(x) {
    is.null(organization) ||
      all(
        x$organization_key %in%
          collect_cols(organization, "organization_key")$organization_key
      )
  }
  agent <- pointblank::create_agent(
    fact_team_game,
    label = "fact_team_game"
  ) |>
    pointblank::col_exists(dplyr::all_of(fact_team_game_columns)) |>
    pointblank::col_vals_not_null(dplyr::all_of(c(
      "game_identifier",
      "side",
      "organization_key"
    ))) |>
    pointblank::rows_distinct(dplyr::all_of(c("game_identifier", "side"))) |>
    pointblank::col_vals_in_set("side", c("home", "away")) |>
    pointblank::col_vals_regex(
      "organization_key",
      "^college_program\\|[0-9]+$"
    ) |>
    pointblank::col_vals_gte("points", 0L, na_pass = TRUE) |>
    pointblank::col_vals_between(
      "postgame_win_probability",
      0,
      1,
      na_pass = TRUE
    ) |>
    pointblank::specially(
      fn = one_of_each,
      label = "exactly one home and one away row per game"
    ) |>
    pointblank::specially(
      fn = game_fk_ok,
      label = "every game_identifier is in fact_game"
    ) |>
    pointblank::specially(
      fn = organization_fk_ok,
      label = "every organization_key is in dimension_organization"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_team_game", stop_on_fail)
}

#' Data contract for the play fact
#'
#' Validates [build_fact_play()] output (decision 0066), reading a lazy table
#' through [collect_cols()]: the full column set, a unique non-null
#' `play_identifier`, every game in `fact_game` with the play's `season`
#' equal to the game's, `offense_side` and `defense_side` opposite `home` and
#' `away` sides whose `(game_identifier, side)` rows exist in
#' `fact_team_game`, the recorded offense and defense names equal to those
#' sides' recorded team names, and the situational ranges [clean_plays()]
#' normalizes to: `down` 0 to 4, `yards_to_goal` 0 to 100, `period` 1 or
#' more, `clock_minutes` 0 to 15 and `clock_seconds` 0 to 59; every play type
#' text has its number. With `cover_weeks`, every completed week with an FBS
#' game also has plays ([fact_play_cover_played_weeks()]).
#'
#' @param fact_play Output of [build_fact_play()]; a data frame or lazy Arrow
#'   table.
#' @param fact_game Output of [build_fact_game()].
#' @param fact_team_game Output of [build_fact_team_game()].
#' @param cover_weeks Also require plays for every completed FBS week of the
#'   plays' seasons? Off by default so a one-week toy or backfill passes.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' play <- load_fixture("fact_play")
#' fact_game <- load_fixture("fact_game")
#' team_game <- load_fixture("fact_team_game")
#' pointblank::all_passed(
#'   contract_fact_play(play, fact_game, team_game, stop_on_fail = FALSE)
#' )
#' # A play whose offense and defense are the same side fails.
#' play$defense_side <- play$offense_side
#' pointblank::all_passed(
#'   contract_fact_play(play, fact_game, team_game, stop_on_fail = FALSE)
#' )
#' }
contract_fact_play <- function(
  fact_play,
  fact_game,
  fact_team_game,
  cover_weeks = FALSE,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  present <- names(fact_play)
  cols <- c(
    "play_identifier",
    "game_identifier",
    "season",
    "offense_side",
    "defense_side",
    "recorded_offense_team_name",
    "recorded_defense_team_name",
    "period",
    "clock_minutes",
    "clock_seconds",
    "yards_to_goal",
    "down",
    "play_type_text",
    "play_type_number"
  )
  play <- collect_cols(fact_play, cols)
  game <- collect_cols(fact_game, c("game_identifier", "season"))
  team <- collect_cols(
    fact_team_game,
    c("game_identifier", "side", "recorded_team_name")
  )
  team_key <- paste(team$game_identifier, team$side)
  side_name <- function(x, side) {
    team$recorded_team_name[match(paste(x$game_identifier, side), team_key)]
  }
  same <- \(a, b) !is.na(a) & !is.na(b) & a == b
  agent <- pointblank::create_agent(play, label = "fact_play") |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::specially(
      fn = function(x) all(fact_play_columns %in% present),
      label = "every fact_play column is present"
    ) |>
    pointblank::col_vals_not_null(dplyr::all_of(c(
      "play_identifier",
      "game_identifier",
      "season",
      "offense_side",
      "defense_side"
    ))) |>
    pointblank::rows_distinct("play_identifier") |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_in_set("offense_side", c("home", "away")) |>
    pointblank::col_vals_in_set("defense_side", c("home", "away")) |>
    pointblank::col_vals_between("down", 0L, 4L, na_pass = TRUE) |>
    pointblank::col_vals_between("yards_to_goal", 0L, 100L, na_pass = TRUE) |>
    pointblank::col_vals_gte("period", 1L, na_pass = TRUE) |>
    pointblank::col_vals_between("clock_minutes", 0L, 15L, na_pass = TRUE) |>
    pointblank::col_vals_between("clock_seconds", 0L, 59L, na_pass = TRUE) |>
    pointblank::specially(
      fn = function(x) !any(same(x$offense_side, x$defense_side)),
      label = "offense and defense are opposite sides"
    ) |>
    pointblank::specially(
      fn = function(x) all(x$game_identifier %in% game$game_identifier),
      label = "every game_identifier is in fact_game"
    ) |>
    pointblank::specially(
      fn = function(x) {
        all(same(
          x$season,
          game$season[match(x$game_identifier, game$game_identifier)]
        ))
      },
      label = "season equals the game's season"
    ) |>
    pointblank::specially(
      fn = function(x) {
        all(paste(x$game_identifier, x$offense_side) %in% team_key) &&
          all(paste(x$game_identifier, x$defense_side) %in% team_key)
      },
      label = "(game_identifier, offense_side/defense_side) are in fact_team_game"
    ) |>
    pointblank::specially(
      fn = function(x) {
        all(same(x$recorded_offense_team_name, side_name(x, x$offense_side))) &&
          all(same(
            x$recorded_defense_team_name,
            side_name(x, x$defense_side)
          ))
      },
      label = "recorded offense and defense names are their sides' teams"
    ) |>
    pointblank::specially(
      fn = function(x) {
        !any(is.na(x$play_type_number) & !is.na(x$play_type_text))
      },
      label = "every play type is in play_types"
    ) |>
    pointblank::specially(
      fn = function(x) {
        !cover_weeks ||
          fact_play_cover_played_weeks(x, fact_game, fact_team_game)
      },
      label = "every played week has plays"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_play", stop_on_fail)
}

#' Do the plays cover every week with an FBS game?
#'
#' The `fact_play` counterpart of [plays_cover_played_weeks()]: a week CFBD
#' played with an FBS team in it must have plays, judged on the seasons
#' present in the plays. A play's week and season type come from its game in
#' `fact_game`; classification comes from the game's two `fact_team_game`
#' rows.
#'
#' @param fact_play Output of [build_fact_play()]; a data frame or lazy Arrow
#'   table (only `game_identifier` and `season` are read).
#' @param fact_game Output of [build_fact_game()].
#' @param fact_team_game Output of [build_fact_team_game()].
#' @return A single logical: `TRUE` when every completed FBS week of the
#'   plays' seasons has at least one play.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' fact_play_cover_played_weeks(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' }
fact_play_cover_played_weeks <- function(
  fact_play,
  fact_game,
  fact_team_game
) {
  play <- collect_cols(fact_play, c("game_identifier", "season"))
  game <- collect_cols(
    fact_game,
    c("game_identifier", "season", "season_type", "week", "completed")
  )
  team <- collect_cols(
    fact_team_game,
    c("game_identifier", "recorded_classification")
  )
  fbs_games <- unique(team$game_identifier[
    team$recorded_classification %in% "fbs"
  ])
  slot <- \(g) paste(g$season, g$season_type, g$week)
  played <- game[
    game$completed %in%
      TRUE &
      game$season %in% unique(play$season) &
      game$game_identifier %in% fbs_games,
  ]
  have <- game[game$game_identifier %in% play$game_identifier, ]
  all(slot(played) %in% slot(have))
}

#' Data contract for play stats
#'
#' One row per athlete-play-stat, keyed by `(playId, athleteId, statTypeId)`
#' (decision 0031). Guards the per-game pull: no game reaches the 2,000-row
#' cap that silently truncates the week grain, every play is a known play,
#' every stat type maps to the dimension, and `athleteId` stays in the shared
#' athlete namespace (at least `min_roster_share` of ids are roster
#' `playerId`s; 100% on the 2026-10 probe). An empty table (no season pulled
#' yet) passes.
#'
#' @param play_stats Cleaned play stats ([clean_play_stats()]).
#' @param plays Cleaned plays or `fact_play` (the play-id reference set).
#' @param roster Cleaned roster (the athlete-id reference set).
#' @param min_roster_share Smallest share of distinct `athleteId`s on a roster.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' play_stats <- load_fixture("play_stats")
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' pointblank::all_passed(contract_play_stats(
#'   play_stats,
#'   plays,
#'   load_fixture("roster"),
#'   stop_on_fail = FALSE
#' ))
#' # A repeated athlete-play-stat row breaks the key.
#' pointblank::all_passed(contract_play_stats(
#'   rbind(play_stats, play_stats[1, ]),
#'   plays,
#'   load_fixture("roster"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_play_stats <- function(
  play_stats,
  plays,
  roster,
  min_roster_share = 0.95,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- c(
    "gameId",
    "season",
    "playId",
    "athleteId",
    "statTypeId",
    "statType",
    "stat"
  )
  play_stats <- collect_cols(play_stats, cols)
  play_ids <- collect_play_cols(plays, "id")$id
  agent <- pointblank::create_agent(play_stats, label = "play_stats") |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(gameId, season, playId, athleteId, statTypeId)
    ) |>
    pointblank::rows_distinct(
      pointblank::vars(playId, athleteId, statTypeId)
    ) |>
    pointblank::specially(
      fn = function(x) !any(table(x$gameId) >= 2000L),
      label = "no game hits the 2,000-row cap"
    ) |>
    pointblank::specially(
      fn = function(x) all(unique(x$playId) %in% play_ids),
      label = "every playId is in plays"
    ) |>
    pointblank::specially(
      fn = function(x) {
        ids <- unique(x$athleteId)
        !length(ids) || mean(ids %in% roster$playerId) >= min_roster_share
      },
      label = "athleteId is in the roster namespace"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "play_stats", stop_on_fail)
}

#' Data contract for the player x game table
#'
#' Guards [build_player_game()] (decision 0035). Enforces the key
#' `(playerId, gameId)`, that every `gameId` is a real game, and no silent row
#' loss: the output has exactly one row per distinct `(playerId, gameId)` in
#' `game_player_stats`. Elo is allowed to be `NA` (FCS and lower-division
#' opponents have none), so its share is reported by the audit row rather than
#' failed here. Usage counts are non-negative where present.
#'
#' @param player_game Output of [build_player_game()].
#' @param statistic_player_game Cleaned long player-game statistics
#'   (decision 0067; the input).
#' @param games Cleaned games (the game-id reference set).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pg <- load_fixture("player_game")
#' spg <- load_fixture("statistic_player_game")
#' pointblank::all_passed(contract_player_game(
#'   pg,
#'   spg,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' ))
#' # A repeated player-game breaks the key.
#' pointblank::all_passed(contract_player_game(
#'   rbind(pg, pg[1, ]),
#'   spg,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_player_game <- function(
  player_game,
  statistic_player_game,
  games,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  college <- collect_cols(
    statistic_player_game,
    c("league", "identifier_value", "game_identifier")
  ) |>
    dplyr::filter(.data$league == "college_football_data")
  n_expected <- dplyr::n_distinct(
    college[c("identifier_value", "game_identifier")]
  )
  # Yardage is signed (sacks and rushing losses are negative), so it gets a
  # range check instead of the non-negative count check.
  yard_stat_cols <- c("pass_yds", "rush_yds", "rec_yds")
  count_stat_cols <- c(
    "pass_cmp",
    "pass_att",
    "pass_td",
    "pass_int",
    "rush_car",
    "rush_td",
    "rec",
    "rec_td",
    "tackles",
    "solo_tackles",
    "tfl",
    "sacks"
  )
  stat_cols <- c(count_stat_cols, yard_stat_cols)
  agent <- pointblank::create_agent(player_game, label = "player_game") |>
    pointblank::col_exists(c(
      "playerId",
      "gameId",
      "season",
      "week",
      "seasonType",
      "team",
      "team_conference",
      "opponent",
      "opponent_conference",
      "home_away",
      "neutral_site",
      "team_points",
      "opponent_points",
      "team_pregame_elo",
      "opponent_pregame_elo",
      "team_games",
      dplyr::all_of(stat_cols)
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(
      playerId,
      gameId,
      season,
      week,
      seasonType,
      neutral_site
    )) |>
    pointblank::rows_distinct(pointblank::vars(playerId, gameId)) |>
    # No silent row loss: one row per distinct (playerId, gameId) in the input.
    pointblank::col_vals_equal(
      "n",
      n_expected,
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_in_set("gameId", set = unique(games$id)) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_gte("week", 1L) |>
    pointblank::col_vals_expr(rlang::expr(
      is.na(home_away) | home_away %in% c("home", "away")
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      is.na(opponent) | opponent != team
    )) |>
    pointblank::col_vals_between("team_games", 1L, 20L, na_pass = TRUE) |>
    pointblank::col_vals_gte("team_points", 0L, na_pass = TRUE) |>
    pointblank::col_vals_gte("opponent_points", 0L, na_pass = TRUE) |>
    pointblank::col_vals_between(
      "team_pregame_elo",
      500,
      3000,
      na_pass = TRUE
    ) |>
    pointblank::col_vals_between(
      "opponent_pregame_elo",
      500,
      3000,
      na_pass = TRUE
    )
  # Usage counts are non-negative where present; NA means no line in that
  # category for the player-game (see build_player_game()). Yards are bounded
  # loosely (a single game's passing or rushing yards stay well inside this).
  agent <- agent |>
    pointblank::col_vals_gte(
      columns = dplyr::all_of(count_stat_cols),
      value = 0,
      na_pass = TRUE
    ) |>
    pointblank::col_vals_between(
      columns = dplyr::all_of(yard_stat_cols),
      left = -200,
      right = 1000,
      na_pass = TRUE
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "player_game", stop_on_fail)
}

#' Data contract for the season-arc table
#'
#' Guards [build_season_arcs()]. Enforces the key `(playerId, season, category,
#' statType)` and no silent row loss: the output has exactly one row per
#' player-season that has a numeric value for each headline stat in
#' `player_stats`. Yardage and tackle totals are bounded loosely, and every
#' `season_index` is at least 1.
#'
#' @param season_arc Output of [build_season_arcs()].
#' @param statistic_player_season Cleaned `statistic_player_season` (the
#'   input).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' stats <- load_fixture("statistic_player_season")
#' arcs <- build_season_arcs(stats)
#' pointblank::all_passed(contract_season_arc(arcs, stats, stop_on_fail = FALSE))
#' # A repeated player-season-stat row breaks the key.
#' pointblank::all_passed(contract_season_arc(
#'   rbind(arcs, arcs[1, ]),
#'   stats,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_season_arc <- function(
  season_arc,
  statistic_player_season,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  keys <- season_arc_stat_map
  expected <- statistic_player_season |>
    dplyr::collect() |>
    dplyr::semi_join(
      dplyr::transmute(
        keys,
        statistic_category = statistic_name(.data$category),
        statistic = statistic_name(.data$statType)
      ),
      by = c("statistic_category", "statistic")
    ) |>
    dplyr::filter(!is.na(.data$statistic_value)) |>
    dplyr::distinct(
      .data$identifier_value,
      .data$season,
      .data$statistic_category,
      .data$statistic
    ) |>
    nrow()
  agent <- pointblank::create_agent(season_arc, label = "season_arc") |>
    pointblank::col_exists(c(
      "playerId",
      "season",
      "season_index",
      "team",
      "category",
      "statType",
      "value"
    )) |>
    pointblank::rows_distinct(pointblank::vars(
      playerId,
      season,
      category,
      statType
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(
      playerId,
      season,
      season_index,
      category,
      statType,
      value
    )) |>
    # No silent row loss: one row per numeric player-season-stat in the input.
    pointblank::col_vals_equal(
      "n",
      expected,
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_gte("season_index", 1L) |>
    pointblank::col_vals_between("value", -500, 6000) |>
    pointblank::interrogate()
  enforce_contract(agent, "season_arc", stop_on_fail)
}

#' Data contract for the opponent-adjusted game-production table
#'
#' Guards [build_game_production()] (decision 0037). Enforces the key
#' `(playerId, gameId, stat)` and no silent row loss: one row per non-`NA`
#' yardage value in `player_game`. Every opponent Elo band is one of the
#' declared bands (`"Unrated"` included, never dropped), and every residual is
#' a finite number.
#'
#' @param game_production Output of [build_game_production()].
#' @param player_game Output of [build_player_game()] (the input).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pg <- load_fixture("player_game")
#' prod <- build_game_production(pg)
#' pointblank::all_passed(contract_game_production(prod, pg, stop_on_fail = FALSE))
#' # A repeated player-game-stat row breaks the key.
#' pointblank::all_passed(contract_game_production(
#'   rbind(prod, prod[1, ]),
#'   pg,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_game_production <- function(
  game_production,
  player_game,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  n_expected <- sum(
    !is.na(
      player_game[game_production_stat_cols]
    )
  )
  agent <- pointblank::create_agent(
    game_production,
    label = "game_production"
  ) |>
    pointblank::col_exists(c(
      "playerId",
      "gameId",
      "season",
      "week",
      "team",
      "opponent",
      "opponent_elo_band",
      "stat",
      "value",
      "baseline",
      "band_n",
      "residual"
    )) |>
    pointblank::rows_distinct(pointblank::vars(playerId, gameId, stat)) |>
    # No silent row loss: one row per non-NA yardage value in player_game.
    pointblank::col_vals_equal(
      "n",
      n_expected,
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_not_null(pointblank::vars(
      playerId,
      gameId,
      season,
      team,
      opponent,
      opponent_elo_band,
      stat,
      value,
      baseline,
      residual
    )) |>
    pointblank::col_vals_in_set(
      "opponent_elo_band",
      set = opponent_elo_band_levels
    ) |>
    pointblank::col_vals_in_set("stat", set = game_production_stat_cols) |>
    pointblank::col_vals_in_set("gameId", set = unique(player_game$gameId)) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_gte("band_n", 1L) |>
    pointblank::col_vals_between("residual", -1e6, 1e6) |>
    pointblank::interrogate()
  enforce_contract(agent, "game_production", stop_on_fail)
}

#' Data contract for the player usage table
#'
#' Guards [build_player_usage()] (issue #50, decision 0038). Enforces the key
#' `(playerId, season, team)`; `games_appeared <= team_games` (the requirement
#' issue #51 depends on); the same bounds for the regular-season columns; and
#' no silent row loss on either join: the games-appeared counts sum to the
#' player-game rows, and each team-season's `team_games` equals
#' [team_record()]'s `games_played`. Appearance rates are not failed on a
#' low value: no stat line does not mean the player did not play (offensive
#' linemen and special teams rarely log one), so that caveat lives in the
#' post, not in the contract.
#'
#' @param player_usage Output of [build_player_usage()].
#' @param player_game Output of [build_player_game()] (the input).
#' @param games Cleaned games (the team-game reference set).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' usage <- load_fixture("player_usage")
#' pg <- load_fixture("player_game")
#' pointblank::all_passed(contract_player_usage(
#'   usage,
#'   pg,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' ))
#' # A repeated player-season-team breaks the key.
#' pointblank::all_passed(contract_player_usage(
#'   rbind(usage, usage[1, ]),
#'   pg,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_player_usage <- function(
  player_usage,
  player_game,
  games,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  # Rows whose team could not be resolved (decision 0067) cannot join the
  # team-game sequence and are not expected in the appearance counts.
  n_expected <- sum(!is.na(player_game$team))
  # Tie-out: each team-season's team_games (the schedule count) must equal the
  # games_played that team_record() reports for the same season and team.
  rec <- team_record(games) |>
    dplyr::select("season", "team", rec_games = "games_played")
  team_seasons <- player_usage |>
    dplyr::distinct(.data$season, .data$team, .data$team_games) |>
    dplyr::inner_join(rec, by = c("season", "team"))
  n_team_mismatch <- sum(team_seasons$team_games != team_seasons$rec_games)

  agent <- pointblank::create_agent(player_usage, label = "player_usage") |>
    pointblank::col_exists(c(
      "playerId",
      "season",
      "team",
      "position_group",
      "class_year",
      "on_roster",
      "team_games",
      "games_appeared",
      "appearance_rate",
      "reg_team_games",
      "reg_games_appeared",
      "reg_appearance_rate",
      "pass_att_pg",
      "rush_car_pg",
      "rec_pg",
      "tackles_pg"
    )) |>
    pointblank::rows_distinct(pointblank::vars(playerId, season, team)) |>
    pointblank::col_vals_not_null(pointblank::vars(
      playerId,
      season,
      on_roster,
      games_appeared,
      reg_games_appeared
    )) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::col_vals_gte("team_games", 0L, na_pass = TRUE) |>
    pointblank::col_vals_gte("games_appeared", 0L) |>
    # An unresolved team (no roster or season-stat row names the player's
    # side, decision 0067) leaves the team columns NA; the count checks pass
    # those rows on.
    pointblank::col_vals_expr(rlang::expr(
      is.na(team_games) | games_appeared <= team_games
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      is.na(reg_team_games) | reg_games_appeared <= reg_team_games
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      is.na(reg_team_games) | is.na(team_games) | reg_team_games <= team_games
    )) |>
    pointblank::col_vals_between(
      "appearance_rate",
      0,
      1,
      na_pass = TRUE
    ) |>
    # NA is allowed: a stat-line-only player-season has no roster position.
    pointblank::col_vals_in_set(
      "position_group",
      set = c(harmonized_position_levels(), NA_character_)
    ) |>
    pointblank::col_vals_between(
      "class_year",
      1L,
      5L,
      na_pass = TRUE
    ) |>
    # No silent row loss: every player-game row is counted once.
    pointblank::col_vals_equal(
      "n",
      n_expected,
      preconditions = function(x) {
        tibble::tibble(n = sum(x$games_appeared))
      }
    ) |>
    # Team-game tie-out with team_record(): zero mismatched team-seasons.
    pointblank::col_vals_equal(
      "n",
      0L,
      preconditions = function(x) tibble::tibble(n = n_team_mismatch)
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "player_usage", stop_on_fail)
}

# ---- transfer id links (decision 0057) --------------------------------------

#' Contract for the transfer id links
#'
#' Validates [link_transfer_ids()] output: every earlier id links to one NFL
#' id and every NFL id takes at most one earlier id, no link chains (an NFL
#' id is never itself folded away), the gap stays within the junior-college
#' bound and the span within one career (decision 0022), and the earlier id
#' never entered the NFL on its own, unless its NFL id is a draft-only id
#' (a same-school split, which has no roster seasons). A draft id is never the
#' earlier id.
#'
#' @param links Transfer id links ([link_transfer_ids()]).
#' @param outcomes The outcome rows the links were found in (`playerId`,
#'   `national_football_league_entry_event`).
#' @param picks Optional cleaned picks the links were found with, which admit
#'   draft-only NFL ids.
#' @param max_gap Most seasons off every roster between the two ids.
#' @param max_span Most seasons from the earlier id's first to the later id's
#'   last.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' links <- tibble::tibble(
#'   playerId = "202",
#'   linked_id = "201",
#'   gap_seasons = 0L,
#'   span_seasons = 4L
#' )
#' outcomes <- load_fixture("outcomes")
#' pointblank::all_passed(contract_transfer_links(
#'   links,
#'   outcomes,
#'   stop_on_fail = FALSE
#' ))
#' # Folding an NFL entrant's own id into another fails.
#' pointblank::all_passed(contract_transfer_links(
#'   dplyr::mutate(links, playerId = "101"),
#'   outcomes,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_transfer_links <- function(
  links,
  outcomes,
  picks = NULL,
  max_gap = 2L,
  max_span = 7L,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  outcomes <- dplyr::collect(outcomes)
  outcome_ids <- unique(outcomes$playerId)
  entrants <- outcomes |>
    dplyr::filter(.data$national_football_league_entry_event %in% TRUE) |>
    dplyr::pull("playerId") |>
    unique()
  draft_ids <- if (is.null(picks)) {
    character()
  } else {
    unique(as.character(dplyr::collect(picks)$collegeAthleteId))
  }
  checked <- links |>
    dplyr::mutate(
      # A draft-only NFL id has no roster seasons, so a roster id may be its
      # earlier id even when the roster id itself carries the NFL flag.
      earlier_entrant = .data$playerId %in%
        entrants &
        .data$linked_id %in% outcome_ids,
      earlier_draft = .data$playerId %in% draft_ids,
      chain = .data$playerId %in% .data$linked_id
    )
  agent <- pointblank::create_agent(checked, label = "transfer_links") |>
    pointblank::col_vals_not_null(
      pointblank::vars(playerId, linked_id, gap_seasons, span_seasons)
    ) |>
    pointblank::rows_distinct(pointblank::vars(playerId)) |>
    pointblank::rows_distinct(pointblank::vars(linked_id)) |>
    pointblank::col_vals_between(
      pointblank::vars(gap_seasons),
      0L,
      max_gap
    ) |>
    pointblank::col_vals_lte(pointblank::vars(span_seasons), max_span) |>
    pointblank::col_vals_equal(pointblank::vars(chain), FALSE) |>
    pointblank::col_vals_equal(pointblank::vars(earlier_entrant), FALSE) |>
    pointblank::col_vals_equal(pointblank::vars(earlier_draft), FALSE) |>
    pointblank::col_vals_in_set(
      pointblank::vars(linked_id),
      unique(c(entrants, draft_ids))
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "transfer_links", stop_on_fail)
}

# ---- dimension_identifier (F26 slice 1) ------------------------------------

#' Contract for the identifier-to-person table
#'
#' Validates [build_dimension_identifier()] output. `(namespace,
#' identifier_value)` is unique and every id has a namespace, a link method
#' and a source. A person may hold two ids of one namespace only when the
#' design doc's rules explain it: a CFBD athlete id in a `transfer_links` pair
#' (rule 2), a person that holds a recycled CFBD id (rule 4), or a person
#' whose athlete ids stay connected on strong edges alone (`strong_bridge`,
#' decision 0073 — draft slot, combine and same-source rows, never the
#' undrafted name match). A gsis id
#' matched by name to several CFBD ids is flagged `conflicting_link` and
#' stands alone (rule 3). Only gsis and CFBD athlete ids may be flagged, and
#' only CFBD athlete ids may be recycled.
#'
#' @param identifier Output of [build_dimension_identifier()].
#' @param transfer_links Optional `transfer_links` table (`playerId`,
#'   `linked_id`) the identifier was built with.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' out <- build_dimension_identifier(list(picks = load_fixture("picks")))
#' pointblank::all_passed(contract_dimension_identifier(out, stop_on_fail = FALSE))
#' }
contract_dimension_identifier <- function(
  identifier,
  transfer_links = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the identifier data contract."
  )
  identifier <- dplyr::collect(identifier)
  athlete_ns <- identifier_namespaces[["athlete"]]
  gsis_ns <- identifier_namespaces[["gsis"]]
  transfer_ids <- unique(c(transfer_links$playerId, transfer_links$linked_id))

  checked <- identifier |>
    dplyr::mutate(
      in_transfer = .data$namespace == athlete_ns &
        .data$identifier_value %in% transfer_ids,
      recycled = .data$namespace == athlete_ns &
        .data$reused_identifier %in% TRUE
    ) |>
    dplyr::mutate(
      person_recycled = any(.data$recycled),
      ids_in_person = dplyr::n(),
      .by = "person_key"
    ) |>
    dplyr::mutate(
      ids_in_person_ns = dplyr::n(),
      .by = c("person_key", "namespace")
    ) |>
    dplyr::mutate(
      # Source-variant ids (design doc section 6, rule 5): two ids of a
      # non-athlete namespace whose links come from rows sharing another of
      # the person's identifiers — e.g. the two Sports Reference slugs the
      # combine and the draft-picks sources record for one person.
      source_variant = .data$namespace != athlete_ns &
        .data$link_method %in%
          c(
            "same_source_row",
            "draft_slot",
            "name_guard",
            "name_and_school"
          ),
      placeholder = .data$namespace == athlete_ns &
        !is.na(suppressWarnings(as.numeric(.data$identifier_value))) &
        suppressWarnings(as.numeric(.data$identifier_value)) <= 0
    ) |>
    dplyr::mutate(
      source_variant_person = all(.data$source_variant),
      placeholder_person = all(.data$placeholder),
      .by = c("person_key", "namespace")
    ) |>
    dplyr::mutate(
      # A counted exception (decisions 0060, #244): an athlete-id split the
      # transfer fold could not reach because one of the two ids is a CFBD
      # non-positive placeholder row (its early seasons carry no real id),
      # joined through a name-guarded match outside the fold. Splits of two
      # real ids must be explained by the name-variant fold instead.
      source_split = .data$namespace == athlete_ns &
        any(.data$placeholder) &
        any(
          .data$link_method %in% c("undrafted_name_match", "name_and_school")
        ),
      .by = "person_key"
    ) |>
    dplyr::mutate(
      unexplained_multi = .data$ids_in_person_ns > 1L &
        !(.data$in_transfer |
          .data$person_recycled |
          .data$source_variant_person |
          .data$placeholder_person |
          .data$source_split |
          .data$strong_bridge),
      bad_conflict = .data$conflicting_link &
        !.data$namespace %in% c(gsis_ns, athlete_ns),
      conflict_not_alone = .data$conflicting_link &
        .data$namespace == gsis_ns &
        .data$ids_in_person > 1L,
      bad_reuse = .data$reused_identifier %in%
        TRUE &
        .data$namespace != athlete_ns
    )

  agent <- pointblank::create_agent(checked, label = "dimension_identifier") |>
    pointblank::col_exists(c(
      "person_key",
      "namespace",
      "identifier_value",
      "link_method",
      "link_function",
      "reused_identifier",
      "conflicting_link",
      "first_source_table",
      "strong_bridge"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(
      person_key,
      namespace,
      identifier_value,
      link_method,
      reused_identifier,
      conflicting_link,
      first_source_table,
      strong_bridge
    )) |>
    pointblank::col_vals_in_set("namespace", unname(identifier_namespaces)) |>
    pointblank::col_vals_in_set("link_method", identifier_methods) |>
    pointblank::rows_distinct(pointblank::vars(namespace, identifier_value)) |>
    pointblank::col_vals_equal("unexplained_multi", FALSE) |>
    pointblank::col_vals_equal("bad_conflict", FALSE) |>
    pointblank::col_vals_equal("conflict_not_alone", FALSE) |>
    pointblank::col_vals_equal("bad_reuse", FALSE) |>
    pointblank::interrogate()
  enforce_contract(agent, "dimension_identifier", stop_on_fail)
}

#' Contract for the one-row-per-person table
#'
#' Validates [build_dimension_person()] output: exactly one row per component
#' of the identifier table, a unique non-null `person_key`, and an
#' `identifier_count` that matches the ids the identifier table holds for the
#' person.
#'
#' @param person Output of [build_dimension_person()].
#' @param identifier Output of [build_dimension_identifier()] the person table
#'   was built from.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' tables <- list(picks = load_fixture("picks"))
#' identifier <- build_dimension_identifier(tables)
#' person <- build_dimension_person(identifier, tables)
#' pointblank::all_passed(contract_dimension_person(person, identifier, stop_on_fail = FALSE))
#' }
contract_dimension_person <- function(
  person,
  identifier,
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the person data contract."
  )
  person <- dplyr::collect(person)
  identifier <- dplyr::collect(identifier)
  ids_per_person <- dplyr::count(identifier, .data$person_key, name = "n_ids")
  checked <- person |>
    dplyr::left_join(ids_per_person, by = "person_key") |>
    dplyr::mutate(
      in_identifier = .data$person_key %in% identifier$person_key,
      count_matches = !is.na(.data$n_ids) &
        .data$identifier_count == .data$n_ids,
      one_per_component = nrow(person) ==
        dplyr::n_distinct(identifier$person_key)
    )

  agent <- pointblank::create_agent(checked, label = "dimension_person") |>
    pointblank::col_exists(c(
      "person_key",
      "full_name",
      "name_source",
      "identifier_count",
      "merged_reused_identifier"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(
      person_key,
      identifier_count,
      merged_reused_identifier
    )) |>
    pointblank::rows_distinct(pointblank::vars(person_key)) |>
    pointblank::col_vals_equal("in_identifier", TRUE) |>
    pointblank::col_vals_equal("count_matches", TRUE) |>
    pointblank::col_vals_equal("one_per_component", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "dimension_person", stop_on_fail)
}

#' Contract for the draft-selection fact table
#'
#' Validates [build_fact_draft_selection()] output: one row per CFBD pick (no
#' silent join loss against the picks table), a unique
#' `(draft_year, round, pick_in_round)` key, every resolved selectee (CFBD-side
#' and, on a name-guard failure, the nflverse side) resolving to a
#' [build_dimension_person()] person, and `side_of_ball` spelled out.
#'
#' @param fact Output of [build_fact_draft_selection()].
#' @param picks Cleaned CFBD picks the fact was built from.
#' @param person Output of [build_dimension_person()].
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' tables <- list(picks = load_fixture("picks"), nfl_draft_picks = load_fixture("nfl_draft_picks"))
#' identifier <- build_dimension_identifier(tables)
#' fact <- build_fact_draft_selection(tables$picks, tables$nfl_draft_picks, identifier)
#' person <- build_dimension_person(identifier, tables)
#' pointblank::all_passed(
#'   contract_fact_draft_selection(fact, tables$picks, person, stop_on_fail = FALSE)
#' )
#' }
contract_fact_draft_selection <- function(
  fact,
  picks,
  person,
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the draft-selection data contract."
  )
  fact <- dplyr::collect(fact)
  person <- dplyr::collect(person)
  checked <- fact |>
    dplyr::mutate(
      count_matches_picks = nrow(fact) == nrow(picks),
      selectee_resolves = is.na(.data$selectee_person_key) |
        .data$selectee_person_key %in% person$person_key,
      nflverse_resolves = is.na(.data$nflverse_selectee_person_key) |
        .data$nflverse_selectee_person_key %in% person$person_key,
      side_ok = is.na(.data$side_of_ball) |
        .data$side_of_ball %in% c("offense", "defense", "special_teams")
    )

  agent <- pointblank::create_agent(checked, label = "fact_draft_selection") |>
    pointblank::col_exists(c(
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
    )) |>
    pointblank::rows_distinct(pointblank::vars(
      draft_year,
      round,
      pick_in_round
    )) |>
    pointblank::col_vals_equal("count_matches_picks", TRUE) |>
    pointblank::col_vals_equal("selectee_resolves", TRUE) |>
    pointblank::col_vals_equal("nflverse_resolves", TRUE) |>
    pointblank::col_vals_equal("side_ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_draft_selection", stop_on_fail)
}

# ---- person-period outcome table (decision 0032) ---------------------------

#' Contract for the person-period outcome table
#'
#' Validates `build_outcomes()` output: the modeling labels must preserve the
#' population grain (no silent join loss), the drafted/UDFA events must stay
#' mutually exclusive, `nfl_entry` must equal the union of its components, and
#' administrative right-censoring must carry `NA` outcomes — never a fabricated
#' 0. Each person (`person_identifier`, a transfer's CFBD ids folded together,
#' decision 0057) is on one row a season and enters the NFL on at most one
#' row, every entrant whose entry
#' falls inside the observed window has that row, and (given `picks_nfl`) no
#' undrafted entrant carries the `gsis_id` of a drafted player.
#'
#' @param outcomes Person-period outcome table (see [build_outcomes()]).
#' @param ps_pop Model population the table was built from; its
#'   `(playerId, season)` row count is the expected row count.
#' @param picks_nfl,nfl_draft_picks Optional CFBD picks bridged to nflverse
#'   ([link_nfl_draft()]) and nflverse draft picks; their `gsis_id`s are the
#'   drafted players, and every drafted row's `draft_year` must be one of its
#'   player's draft years.
#' @param roster,career Optional cleaned roster and career summary. Given,
#'   the expected grain is every roster player-season too
#'   ([outcomes_backbone()]), every row must carry a tier, and every pick on a
#'   population id inside its entry window must have its drafted row.
#' @param declarations Optional matched early-declaration records
#'   ([link_declarations()], feature F28). Given, `declared_early` must be
#'   NA exactly outside the covered draft years, TRUE only on a row whose
#'   `(playerId, draft_year)` is a matched declaration, and never TRUE on a
#'   censored row.
#' @param id_links Optional transfer id links ([link_transfer_ids()]) used to
#'   build `outcomes`: the declaration keys are folded the same way before
#'   the TRUE-row check.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' outcomes <- load_fixture("outcomes")
#' args <- list(
#'   load_fixture("ps_pop"),
#'   load_fixture("picks_nfl"),
#'   load_fixture("nfl_draft_picks"),
#'   load_fixture("roster_enrolled"),
#'   load_fixture("career")
#' )
#' check <- function(x) {
#'   do.call(contract_outcomes, c(list(x), args, stop_on_fail = FALSE))
#' }
#' pointblank::all_passed(check(outcomes))
#' # A repeated player-season breaks the person-period grain.
#' pointblank::all_passed(check(rbind(outcomes, outcomes[1, ])))
#' }
contract_outcomes <- function(
  outcomes,
  ps_pop,
  picks_nfl = NULL,
  nfl_draft_picks = NULL,
  roster = NULL,
  career = NULL,
  declarations = NULL,
  id_links = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  expected <- nrow(outcomes_backbone(ps_pop, roster, career))
  drafted_gsis <- unique(stats::na.omit(c(
    picks_nfl$gsis_id,
    if (!is.null(nfl_draft_picks)) dplyr::collect(nfl_draft_picks)$gsis_id
  )))
  observed_to <- max(outcomes$draft_year[
    outcomes$outcome_observed_next_draft %in% TRUE
  ])
  # A drafted row must name a real pick, `(draft_year, overall)`, that is its
  # player's: same CFBD id, same gsis, or same name (picks linked by name +
  # school sit on another CFBD id and may lack a gsis).
  wrong_pick_year <- function(x) {
    d <- dplyr::filter(x, .data$outcome_drafted_next_draft %in% TRUE)
    picks <- dplyr::collect(picks_nfl) |>
      dplyr::transmute(
        draft_year = as.integer(.data$year),
        outcome_draft_pick_next_draft = as.integer(.data$overall),
        pick_id = .data$playerId,
        pick_gsis = .data$gsis_id,
        pick_name = if ("name" %in% names(picks_nfl)) {
          .data$name
        } else {
          NA_character_
        }
      )
    ok <- dplyr::left_join(
      d,
      picks,
      by = c("draft_year", "outcome_draft_pick_next_draft"),
      relationship = "many-to-many"
    ) |>
      dplyr::summarise(
        ok = any(
          .data$pick_id %in%
            .data$playerId[1] |
            (!is.na(.data$pick_gsis) & .data$pick_gsis %in% .data$gsis_id[1]) |
            (!is.na(.data$pick_name) &
              !is.na(.data$player[1]) &
              # The same strict variant build_outcomes() links picks by.
              as.logical(name_variant(
                .data$pick_name,
                .data$player[1],
                initials = FALSE
              )) %in%
                TRUE)
        ),
        .by = c("playerId", "season")
      )
    tibble::tibble(n = sum(!ok$ok))
  }
  # A pick on a population id, inside the entry window and the observed
  # years, that never became a drafted row (the no-stat-line lineman case).
  lost_picks <- function(x) {
    span <- x |>
      dplyr::summarise(
        first = min(.data$season),
        last = max(.data$last_season),
        drafted = any(.data$outcome_drafted_next_draft %in% TRUE),
        .by = "playerId"
      )
    latest <- dplyr::collect(picks_nfl) |>
      dplyr::filter(!is.na(.data$playerId)) |>
      dplyr::summarise(year = max(as.integer(.data$year)), .by = "playerId")
    lost <- dplyr::inner_join(span, latest, by = "playerId") |>
      dplyr::filter(
        .data$year > .data$first,
        .data$year <= .data$last + 2L,
        .data$year <= .env$observed_to,
        !.data$drafted
      )
    tibble::tibble(n = nrow(lost))
  }
  # Entry is per person: a transfer's folded ids share one entry row
  # (decision 0057).
  person <- if ("person_identifier" %in% names(outcomes)) {
    "person_identifier"
  } else {
    "playerId"
  }
  per_player <- function(x) {
    x |>
      dplyr::summarise(
        entry_rows = sum(
          .data$outcome_national_football_league_entry_next_draft %in% TRUE
        ),
        entrant = any(.data$national_football_league_entry_event),
        entry_year = dplyr::first(
          .data$years_to_national_football_league_entry +
            .data$high_school_graduation_year
        ),
        .by = dplyr::all_of(person)
      )
  }
  agent <- pointblank::create_agent(outcomes, label = "outcomes") |>
    pointblank::col_vals_not_null(
      pointblank::vars(
        playerId,
        season,
        draft_year,
        high_school_graduation_year,
        draft_eligible,
        outcome_observed_next_draft
      )
    ) |>
    pointblank::col_vals_equal(
      pointblank::vars(n),
      expected,
      preconditions = function(x) {
        dplyr::mutate(x, n = nrow(x))
      }
    ) |>
    pointblank::rows_distinct(pointblank::vars(playerId, season)) |>
    pointblank::col_vals_equal(
      pointblank::vars(n),
      0L,
      preconditions = function(x) {
        tibble::tibble(n = sum(duplicated(x[c(person, "season")])))
      },
      label = "one row per person a season"
    ) |>
    pointblank::col_vals_expr(rlang::expr(
      draft_eligible ==
        (.data$years_since_high_school_graduation >=
          .data$min_years_since_high_school_graduation)
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      !(dplyr::coalesce(.data$outcome_drafted_next_draft, FALSE) &
        dplyr::coalesce(
          .data$outcome_signed_undrafted_free_agent_next_draft,
          FALSE
        ))
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      dplyr::coalesce(
        .data$outcome_national_football_league_entry_next_draft,
        FALSE
      ) ==
        (dplyr::coalesce(.data$outcome_drafted_next_draft, FALSE) |
          dplyr::coalesce(
            .data$outcome_signed_undrafted_free_agent_next_draft,
            FALSE
          ))
    )) |>
    pointblank::col_vals_expr(rlang::expr(
      .data$outcome_observed_next_draft |
        is.na(.data$outcome_drafted_next_draft)
    )) |>
    # Censoring is the ONLY source of NA in the UDFA flag: an observed
    # undrafted player with no roster match is 0, not NA (the left-join
    # artifact this guards against makes naive prevalence denominators wrong).
    pointblank::col_vals_expr(rlang::expr(
      !.data$outcome_observed_next_draft |
        !is.na(.data$outcome_signed_undrafted_free_agent_next_draft)
    )) |>
    pointblank::col_vals_not_null(
      pointblank::vars(
        outcome_draft_round_next_draft,
        outcome_draft_pick_next_draft
      ),
      preconditions = function(x) {
        dplyr::filter(x, .data$outcome_drafted_next_draft %in% TRUE)
      }
    ) |>
    pointblank::col_vals_expr(rlang::expr(
      (.data$outcome_national_football_league_entry_next_draft %in% TRUE) ==
        !is.na(
          .data$outcome_made_roster_entry_year
        )
    )) |>
    pointblank::col_vals_gt(
      pointblank::vars(t),
      0,
      preconditions = function(x) {
        dplyr::transmute(x, t = .data$years_to_national_football_league_entry)
      }
    ) |>
    # One entry row per player, and an entrant inside the observed window
    # always has it (a lost row reads as "never entered").
    pointblank::col_vals_lte(
      pointblank::vars(entry_rows),
      1,
      preconditions = per_player
    ) |>
    pointblank::col_vals_equal(
      pointblank::vars(entry_rows),
      1,
      preconditions = function(x) {
        dplyr::filter(
          per_player(x),
          .data$entrant,
          .data$entry_year <= .env$observed_to
        )
      }
    ) |>
    # A drafted player's gsis on an undrafted entrant is a namesake link.
    pointblank::col_vals_not_in_set(
      pointblank::vars(gsis_id),
      drafted_gsis,
      preconditions = function(x) {
        dplyr::filter(
          x,
          .data$outcome_signed_undrafted_free_agent_next_draft %in% TRUE
        )
      }
    )
  if (!is.null(picks_nfl)) {
    agent <- agent |>
      pointblank::col_vals_equal(
        pointblank::vars(n),
        0L,
        preconditions = wrong_pick_year,
        label = "drafted rows carry the pick's draft year"
      )
  }
  if (!is.null(roster)) {
    # A missing tier fails here; it is never defaulted.
    agent <- agent |>
      pointblank::col_vals_not_null(
        pointblank::vars(has_stat_line, tier, is_first_roster_season)
      )
    if (!is.null(picks_nfl)) {
      agent <- agent |>
        pointblank::col_vals_equal(
          pointblank::vars(n),
          0L,
          preconditions = lost_picks,
          label = "every pick on a population id has its drafted row"
        )
    }
  }
  # declared_early (feature F28, decision 0072): NA exactly outside the
  # covered draft years (no list exists there), TRUE only on a matched
  # declaration's row, never TRUE on a censored row. Skipped when the
  # published table predates the column (a track-mode build racing the
  # refresh that publishes it).
  if (
    !is.null(declarations) &&
      "declared_early" %in% names(outcomes) &&
      nrow(dplyr::collect(declarations)) > 0
  ) {
    decl <- dplyr::collect(declarations) |>
      dplyr::filter(!is.na(.data$playerId)) |>
      dplyr::mutate(draft_year = as.integer(.data$draft_year))
    if (!is.null(id_links) && nrow(id_links) > 0) {
      decl$playerId <- dplyr::coalesce(
        id_links$linked_id[match(decl$playerId, id_links$playerId)],
        decl$playerId
      )
    }
    decl_keys <- unique(paste(decl$playerId, decl$draft_year))
    decl_lo <- min(decl$draft_year)
    decl_hi <- max(decl$draft_year)
    # TRUE rows carry the row's own CFBD id; declarations were matched (and
    # folded) on the person the labels were built on.
    person_col <- if ("person_identifier" %in% names(outcomes)) {
      "person_identifier"
    } else {
      "playerId"
    }
    bogus_declared <- function(x) {
      tibble::tibble(
        n = sum(
          x$declared_early %in%
            TRUE &
            !paste(x[[person_col]], x$draft_year) %in% decl_keys
        )
      )
    }
    agent <- agent |>
      pointblank::col_vals_expr(rlang::expr(
        is.na(.data$declared_early) ==
          (!.data$outcome_observed_next_draft |
            .data$draft_year < !!decl_lo |
            .data$draft_year > !!decl_hi)
      )) |>
      pointblank::col_vals_equal(
        pointblank::vars(n),
        0L,
        preconditions = bogus_declared,
        label = "every declared_early row is a matched declaration"
      )
  }
  agent <- pointblank::interrogate(agent)
  enforce_contract(agent, "outcomes", stop_on_fail)
}

#' Data contract for pick-level coach links
#'
#' Asserts [link_coaches_picks()] produced a valid pick x coach table: unique
#' `(year, overall, coach_id)` key, every linked coach-season exists in the
#' coaches table, every crediting roster season is before the draft year, and
#' under the `last` rule each pick's `season` is that pick's **maximum**
#' roster season. Also asserts the link is not silently empty relative to the
#' eligible pick population (coverage floor guards against a broken join).
#'
#' @param linked Pick-coach links from [link_coaches_picks()].
#' @param picks Cleaned picks (same input as the link).
#' @param roster Roster backbone (same input as the link).
#' @param coaches Cleaned coach-seasons (same input as the link).
#' @param rule Attribution rule used.
#' @param draft_year_min Draft-year floor used by the link.
#' @param min_coverage Minimum share of eligible picks that must appear with
#'   at least one coach (guards silent join loss).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' picks <- load_fixture("picks")
#' roster <- load_fixture("roster")
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' linked <- link_coaches_picks(picks, roster, coaches)
#' pointblank::all_passed(contract_coaches_picks(
#'   linked,
#'   picks,
#'   roster,
#'   coaches,
#'   stop_on_fail = FALSE
#' ))
#' # Its referential, rule and coverage checks run outside the agent, so an
#' # empty link fails only with stop_on_fail = TRUE.
#' try(contract_coaches_picks(linked[0, ], picks, roster, coaches))
#' }
contract_coaches_picks <- function(
  linked,
  picks,
  roster,
  coaches,
  rule = c("last", "any"),
  draft_year_min = 2011L,
  min_coverage = 0.9,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  rule <- rlang::arg_match(rule)
  eligible <- picks |>
    dplyr::filter(!is.na(.data$playerId), .data$year >= .env$draft_year_min) |>
    dplyr::distinct(.data$year, .data$overall)
  covered <- dplyr::distinct(linked, .data$year, .data$overall)
  coverage <- nrow(covered) / nrow(eligible)

  # expected seasons pool per pick: what the link should have joined against
  pool <- picks |>
    dplyr::filter(!is.na(.data$playerId), .data$year >= .env$draft_year_min) |>
    dplyr::distinct(.data$playerId, .data$year, .data$overall) |>
    dplyr::inner_join(
      dplyr::distinct(roster, .data$playerId, .data$season, .data$team),
      by = "playerId",
      relationship = "many-to-many"
    ) |>
    dplyr::filter(.data$season < .data$year)

  agent <- pointblank::create_agent(linked, label = "coaches_picks") |>
    pointblank::col_exists(c(
      "year",
      "overall",
      "position",
      "name",
      "playerId",
      "team",
      "season",
      "coach_identifier",
      "coach_name"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(year, overall, coach_id)) |>
    pointblank::col_vals_not_null(pointblank::vars(season)) |>
    pointblank::col_vals_equal(
      "n",
      nrow(dplyr::distinct(linked, .data$year, .data$overall, .data$coach_id)),
      preconditions = function(x) dplyr::mutate(x, n = nrow(x))
    ) |>
    pointblank::interrogate()
  # referential checks pointblank can't express against another table; run as
  # hard assertions alongside the agent.
  ok_ref <- all(linked$season < linked$year) &&
    all(linked$season %in% coaches$season) &&
    all(
      paste(linked$team, linked$season, linked$coach_id) %in%
        paste(coaches$school, coaches$season, coaches$coach_id)
    )
  ok_rule <- if (rule == "last") {
    expected_last <- pool |>
      dplyr::group_by(.data$year, .data$overall) |>
      dplyr::summarise(max_season = max(.data$season), .groups = "drop")
    nrow(dplyr::anti_join(
      linked,
      expected_last |> dplyr::rename(season = "max_season"),
      by = c("year", "overall", "season")
    )) ==
      0L
  } else {
    nrow(dplyr::anti_join(linked, pool, by = c("year", "overall", "season"))) ==
      0L
  }
  ok_cov <- coverage >= min_coverage
  ok <- ok_ref && ok_rule && ok_cov
  if (!ok && stop_on_fail) {
    stop(sprintf(
      "coaches_picks contract failed: referential=%s, rule=%s, coverage=%.3f",
      ok_ref,
      ok_rule,
      coverage
    ))
  }
  invisible(agent)
}

#' Season coverage of the season-keyed published tables (decision 0034)
#'
#' A season-scoped refresh rewrites only the selected seasons, so this checks
#' that no season silently went missing: every season from `min_season`
#' through the last completed one must have rows in each table. The current
#' season (or incoming recruiting class) may still be empty early in its cycle,
#' so it is not required.
#'
#' @param seasons_by_table Named list; each element is the season column of
#'   one table (e.g. `list(roster = roster$season)`).
#' @param required Named list of required season vectors, same names.
#' @param stop_on_fail Abort on failure.
#' @return The pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' required <- list(roster = 2022:2025, plays = 2025L)
#' have <- list(roster = 2022:2026, plays = 2025L)
#' pointblank::all_passed(contract_season_coverage(
#'   have,
#'   required,
#'   stop_on_fail = FALSE
#' ))
#' # A season-scoped refresh that lost 2024 from the roster fails.
#' have$roster <- c(2022L, 2023L, 2025L, 2026L)
#' pointblank::all_passed(contract_season_coverage(
#'   have,
#'   required,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_season_coverage <- function(
  seasons_by_table,
  required,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  tbl <- tibble::tibble(
    table = names(seasons_by_table),
    n_missing = vapply(
      names(seasons_by_table),
      function(t) {
        length(setdiff(required[[t]], unique(seasons_by_table[[t]])))
      },
      integer(1)
    )
  )
  agent <- pointblank::create_agent(tbl, label = "season_coverage") |>
    pointblank::col_vals_equal("n_missing", 0L) |>
    pointblank::interrogate()
  enforce_contract(agent, "season_coverage", stop_on_fail)
}

#' Seasons each season-keyed table must contain
#'
#' `min_season` through the season before each source's current one
#' ([refresh_season_for()]): the last completed season for college data, the
#' current season's signed class for recruiting.
#'
#' @param sources Season-keyed source names.
#' @param min_season The earliest season in the window.
#' @param date The date the window is evaluated at.
#' @return A named list of integer season vectors.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' # Every season before each source's current one: on 2026-11-29 that is
#' # through 2025 for college data and recruiting alike.
#' str(required_seasons(
#'   c("roster", "recruiting"),
#'   min_season = 2022L,
#'   date = as.Date("2026-11-29")
#' ))
#' }
required_seasons <- function(sources, min_season = 2010L, date = Sys.Date()) {
  stats::setNames(
    lapply(sources, function(s) {
      seq.int(min_season, refresh_season_for(s, date) - 1L)
    }),
    sources
  )
}

#' Data contract for the explorer shell assets
#'
#' Guards the first-view assets of the explorer (plans/explorer.md): one row
#' per `(team_id, season)` with a record that adds up; no silent loss (the
#' team-seasons' games equal the FBS/FCS sides of completed, scored games);
#' every team-season has a display row with a color, and teams playing in the
#' default season also a logo (defunct programs like Jacksonville may lack
#' one); every team-season has a tier; Elo on every
#' FBS team-season from 2022 on (coverage is ~100% there); `meta` agrees with
#' the games and names only documented tables; and the gzipped first view fits
#' the budget (decision 0046).
#'
#' @param teams Output of [build_explorer_teams()].
#' @param team_season Output of [build_explorer_team_season()].
#' @param meta Output of [build_explorer_meta()].
#' @param games Cleaned games.
#' @param max_gzip_bytes First-view budget in gzipped bytes.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' teams <- load_fixture("explorer_teams")
#' ts <- load_fixture("explorer_team_season")
#' meta <- build_explorer_meta(load_fixture("games"))
#' # The fixtures hold only the cast's slice of the schedule, so the whole-table
#' # checks (games played, colours, logos, stadium locations) cannot hold; the
#' # full explorer tables pass. The steps that fail:
#' shell <- contract_explorer_shell(
#'   teams,
#'   ts,
#'   meta,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' )
#' steps <- shell$validation_set
#' steps[!steps$all_passed, c("i", "assertion_type")]
#' # A repeated team-season breaks the key (step 15) as well.
#' repeated <- contract_explorer_shell(
#'   teams,
#'   rbind(ts, ts[1, ]),
#'   meta,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' )
#' steps <- repeated$validation_set
#' steps$i[!steps$all_passed]
#' }
contract_explorer_shell <- function(
  teams,
  team_season,
  meta,
  games,
  max_gzip_bytes = 250000L,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  expected_games <- explorer_game_sides(games) |>
    dplyr::filter(
      .data$classification %in% c("fbs", "fcs"),
      !is.na(.data$points),
      !is.na(.data$opp_points)
    ) |>
    nrow()
  has_color <- teams$team_id[!is.na(teams$color)]
  current_ids <- unique(
    team_season$team_id[team_season$season == meta$default_season]
  )
  has_logo <- teams$team_id[!is.na(teams$logo)]
  fbs_ids <- unique(team_season$team_id[team_season$classification == "fbs"])
  located <- teams$team_id[!is.na(teams$latitude) & !is.na(teams$longitude)]
  dicts <- sub("\\.yml$", "", list.files(app_sys("dict"), "\\.yml$"))
  gzip_bytes <- sum(vapply(
    list(meta, teams, team_season),
    explorer_json_gzip_bytes,
    integer(1)
  ))
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  agent <- pointblank::create_agent(team_season, label = "explorer_shell") |>
    pointblank::col_exists(c(
      "team_id",
      "season",
      "conference",
      "classification",
      "tier",
      "games",
      "wins",
      "losses",
      "ties",
      "elo_end",
      "win_pct"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(team_id, season, tier)) |>
    pointblank::rows_distinct(pointblank::vars(team_id, season)) |>
    pointblank::col_vals_expr(rlang::expr(
      wins + losses + ties == games
    )) |>
    pointblank::col_vals_gt("games", 0L) |>
    pointblank::col_vals_between("win_pct", 0, 1) |>
    pointblank::col_vals_lte("season", meta$default_season) |>
    pointblank::col_vals_not_null(
      pointblank::vars(elo_end),
      preconditions = function(x) {
        dplyr::filter(x, .data$classification == "fbs", .data$season >= 2022L)
      }
    ) |>
    check(nrow(team_season) > 0L) |>
    check(sum(team_season$games) == expected_games) |>
    check(all(team_season$team_id %in% has_color)) |>
    check(all(current_ids %in% has_logo)) |>
    # The Teams map places every FBS program at its home stadium (#48).
    check(all(fbs_ids %in% located)) |>
    check(all(
      dplyr::between(teams$latitude, 18, 72) &
        dplyr::between(teams$longitude, -170, -60),
      na.rm = TRUE
    )) |>
    check(identical(meta$default_season, explorer_default_season(games))) |>
    # The page falls back to the default team and season when the hash names
    # an unknown one, so both must exist; the season menu is contiguous.
    check(meta$default_team %in% teams$team_id) |>
    check(identical(
      meta$seasons,
      seq.int(min(meta$seasons), meta$default_season)
    )) |>
    check(all(unlist(meta$sources) %in% dicts)) |>
    check(gzip_bytes <= max_gzip_bytes) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_shell", stop_on_fail)
}

#' Data contract for the explorer team-games table
#'
#' Guards [build_explorer_team_games()]: one row per `(team_id, game_id)`; no
#' loss against the team-season records; a result that matches the score;
#' win probabilities in 0 to 1; an Elo change that equals post minus pre; and
#' the largest season's gzipped JSON within the first-view budget (decision
#' 0046), so the page's first load stays small as seasons accumulate.
#'
#' @param team_games Output of [build_explorer_team_games()].
#' @param team_season Output of [build_explorer_team_season()].
#' @param max_gzip_bytes Largest allowed gzipped size of one season's file.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' tg <- load_fixture("explorer_team_games")
#' ts <- load_fixture("explorer_team_season")
#' pointblank::all_passed(contract_explorer_team_games(
#'   tg,
#'   ts,
#'   stop_on_fail = FALSE
#' ))
#' # A repeated team-game breaks the key.
#' pointblank::all_passed(contract_explorer_team_games(
#'   rbind(tg, tg[1, ]),
#'   ts,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_explorer_team_games <- function(
  team_games,
  team_season,
  max_gzip_bytes = 150000L,
  stop_on_fail = TRUE
) {
  season_bytes <- vapply(
    split(team_games, team_games$season),
    explorer_json_gzip_bytes,
    integer(1)
  )
  rlang::check_installed("pointblank")
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  agent <- pointblank::create_agent(
    team_games,
    label = "explorer_team_games"
  ) |>
    pointblank::col_vals_not_null(pointblank::vars(
      team_id,
      game_id,
      season,
      result
    )) |>
    pointblank::rows_distinct(pointblank::vars(team_id, game_id)) |>
    pointblank::col_vals_in_set("result", c("W", "L", "T")) |>
    pointblank::col_vals_expr(rlang::expr(
      (result == "W") == (points > opp_points) &
        (result == "L") == (points < opp_points)
    )) |>
    pointblank::col_vals_between("wp_pre", 0, 1, na_pass = TRUE) |>
    pointblank::col_vals_between("wp_post", 0, 1, na_pass = TRUE) |>
    pointblank::col_vals_expr(
      rlang::expr(abs(elo_delta - (elo_post - elo_pre)) <= 1L),
      preconditions = function(x) {
        dplyr::filter(x, !is.na(.data$elo_pre), !is.na(.data$elo_post))
      }
    ) |>
    check(nrow(team_games) > 0L) |>
    check(nrow(team_games) == sum(team_season$games)) |>
    check(max(c(0L, season_bytes)) <= max_gzip_bytes) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_team_games", stop_on_fail)
}

#' Data contract for the explorer plays table
#'
#' Guards [build_explorer_plays()]: one row per input play (no loss); every
#' play's game is in `games`; the margin equals the home score minus the away
#' score; cumulative PPA is never missing; and at least 99.9% of plays have an
#' elapsed time (the rest have a missing clock). Plays whose period the cleaner
#' nulled (CFBD period 0, 37 plays in 2010-2013) are kept with no elapsed time.
#'
#' @param explorer_plays Output of [build_explorer_plays()].
#' @param plays Cleaned plays.
#' @param games Cleaned games.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ep <- load_fixture("explorer_plays")
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' pointblank::all_passed(contract_explorer_plays(
#'   ep,
#'   plays,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' ))
#' # A repeated play breaks the key.
#' pointblank::all_passed(contract_explorer_plays(
#'   rbind(ep, ep[1, ]),
#'   plays,
#'   load_fixture("games"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_explorer_plays <- function(
  explorer_plays,
  plays,
  games,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  explorer_plays <- collect_cols(
    explorer_plays,
    c(
      "game_id",
      "play_id",
      "home_cum_ppa",
      "home_margin",
      "home_score",
      "away_score",
      "elapsed"
    )
  )
  agent <- pointblank::create_agent(explorer_plays, label = "explorer_plays") |>
    pointblank::col_vals_not_null(pointblank::vars(
      game_id,
      play_id,
      home_cum_ppa
    )) |>
    pointblank::rows_distinct(pointblank::vars(play_id)) |>
    pointblank::col_vals_expr(rlang::expr(
      home_margin == home_score - away_score
    )) |>
    pointblank::col_vals_gte("elapsed", 0L, na_pass = TRUE) |>
    check(nrow(explorer_plays) == n_rows(plays)) |>
    check(all(explorer_plays$game_id %in% games$id)) |>
    check(mean(!is.na(explorer_plays$elapsed)) >= 0.999) |>
    check(
      !any(
        explorer_plays |>
          dplyr::filter(!is.na(.data$elapsed)) |>
          dplyr::summarise(
            back = any(diff(.data$elapsed) < 0),
            .by = "game_id"
          ) |>
          dplyr::pull("back")
      )
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_plays", stop_on_fail)
}

#' Data contract for the Explorer's text-only play chips
#'
#' Guards [build_play_text_players()] output: one row per play and player, every
#' row resolved to a named player on a real play, and none the play-stats log
#' already names on that play (those would be shown twice).
#'
#' @param text_players Output of [build_play_text_players()].
#' @param plays Cleaned plays.
#' @param statistic_player_play Cleaned play-level statistics
#'   (decision 0067).
#' @param stop_on_fail Abort on failure (default) or return the agent.
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' tp <- load_fixture("explorer_text_players")
#' plays <- plays_from_facts(
#'   load_fixture("fact_play"),
#'   load_fixture("fact_game"),
#'   load_fixture("fact_team_game")
#' )
#' spp <- load_fixture("statistic_player_play")
#' pointblank::all_passed(contract_explorer_text_players(
#'   tp,
#'   plays,
#'   spp,
#'   stop_on_fail = FALSE
#' ))
#' # A repeated play-player chip fails.
#' pointblank::all_passed(contract_explorer_text_players(
#'   rbind(tp, tp[1, ]),
#'   plays,
#'   spp,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_explorer_text_players <- function(
  text_players,
  plays,
  statistic_player_play,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  logged_stats <- collect_cols(
    statistic_player_play,
    c("play_identifier", "identifier_value")
  )
  logged <- paste(logged_stats$play_identifier, logged_stats$identifier_value)
  play_ids <- distinct_values(plays, play_column(plays, "id"))
  agent <- pointblank::create_agent(
    text_players,
    label = "explorer_text_players"
  ) |>
    pointblank::col_vals_not_null(pointblank::vars(
      id,
      playerId,
      player,
      roles
    )) |>
    pointblank::rows_distinct(pointblank::vars(id, playerId)) |>
    check(all(text_players$id %in% play_ids)) |>
    check(!any(paste(text_players$id, text_players$playerId) %in% logged)) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_text_players", stop_on_fail)
}

#' Data contract for the explorer plays shard files
#'
#' Guards the directory [write_explorer_plays()] writes: exactly one
#' `plays/<season>/<shard>.parquet` per (season, shard) in `explorer_plays`,
#' no other files, and no shard above `max_bytes` (each is fetched whole by
#' the page). A missing shard would blank the timeline; a stray file would be
#' served as if it were a shard.
#'
#' @param plays_dir The `plays/` directory.
#' @param explorer_plays Output of [build_explorer_plays()].
#' @param max_bytes Largest allowed shard file, in bytes.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ep <- load_fixture("explorer_plays")
#' dir <- write_explorer_plays(ep, dir = tempfile())
#' pointblank::all_passed(contract_explorer_plays_files(
#'   dir,
#'   ep,
#'   stop_on_fail = FALSE
#' ))
#' # A 10-byte cap stands in for a shard too large for the page.
#' pointblank::all_passed(contract_explorer_plays_files(
#'   dir,
#'   ep,
#'   max_bytes = 10,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_explorer_plays_files <- function(
  plays_dir,
  explorer_plays,
  max_bytes = 400000,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  explorer_plays <- collect_cols(explorer_plays, c("season", "game_id"))
  shards <- dplyr::distinct(
    tibble::tibble(
      season = explorer_plays$season,
      shard = explorer_plays_shard(explorer_plays$game_id)
    )
  )
  expected <- file.path(
    "plays",
    shards$season,
    paste0(shards$shard, ".parquet")
  )
  found_rel <- if (dir.exists(plays_dir)) {
    list.files(plays_dir, recursive = TRUE)
  } else {
    character()
  }
  found <- file.path("plays", found_rel)
  sizes <- file.size(file.path(plays_dir, found_rel))
  counts <- tibble::tibble(
    count_diff = length(found) - nrow(shards),
    missing = sum(!expected %in% found),
    extra = sum(!found %in% expected),
    max_size = if (length(sizes)) max(sizes) else 0,
    dir_exists = dir.exists(plays_dir)
  )
  agent <- pointblank::create_agent(counts, label = "explorer_plays_files") |>
    pointblank::col_vals_equal("dir_exists", TRUE) |>
    pointblank::col_vals_equal("count_diff", 0L) |>
    pointblank::col_vals_equal("missing", 0L) |>
    pointblank::col_vals_equal("extra", 0L) |>
    pointblank::col_vals_lte("max_size", max_bytes) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_plays_files", stop_on_fail)
}

#' Data contract for the explorer player-season table
#'
#' Guards [build_explorer_player_seasons()] and its files: every
#' player-season-team with a headline stat line in a stat position group is
#' kept (no silent loss against `player_stats`), NFL entrants' roster-only
#' seasons and linemen come on top, no duplicates, every season keyed to a
#' person with at most one CFBD id a season (decision 0057), every
#' percentile in 0-100, every outcome a known code with a label, and one
#' file per group under
#' `max_bytes` (each is fetched whole).
#'
#' @param player_seasons Output of [build_explorer_player_seasons()].
#' @param statistic_player_season Cleaned `statistic_player_season`
#'   (decision 0067; the input).
#' @param roster Season roster (the membership view), for the position-group
#'   lookup the builder applies.
#' @param paths Files written by [write_explorer_players()].
#' @param max_bytes Largest allowed group file, in bytes.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ps <- load_fixture("explorer_player_seasons")
#' paths <- write_explorer_players(ps, dir = tempfile())
#' pointblank::all_passed(contract_explorer_players(
#'   ps,
#'   load_fixture("statistic_player_season"),
#'   load_fixture("roster"),
#'   paths,
#'   stop_on_fail = FALSE
#' ))
#' # A 10-byte cap stands in for a file too large for the page.
#' pointblank::all_passed(contract_explorer_players(
#'   ps,
#'   load_fixture("statistic_player_season"),
#'   load_fixture("roster"),
#'   paths,
#'   max_bytes = 10,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_explorer_players <- function(
  player_seasons,
  statistic_player_season,
  roster,
  paths,
  max_bytes = 1000000,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  defs <- explorer_positions()
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  expected <- statistic_player_season |>
    dplyr::collect() |>
    dplyr::filter(.data$league == "college_football_data") |>
    dplyr::filter(!is.na(.data$statistic_value)) |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      .data$season,
      team = .data$recorded_team_name,
      category = .data$statistic_category,
      statistic = .data$statistic
    ) |>
    dplyr::inner_join(
      explorer_player_groups(roster),
      by = c("playerId", "season"),
      relationship = "many-to-many"
    ) |>
    dplyr::inner_join(
      dplyr::distinct(
        defs,
        .data$group,
        .data$category,
        statistic = statistic_name(.data$stat_type)
      ),
      by = c("group", "category", "statistic"),
      relationship = "many-to-many"
    ) |>
    dplyr::distinct(.data$playerId, .data$season, .data$team)
  pct <- unlist(
    player_seasons[grepl("_pct$", names(player_seasons))],
    use.names = FALSE
  )
  pct <- pct[!is.na(pct)]
  # A split transfer's two ids are one career, never two players at once.
  ids_a_season <- player_seasons |>
    dplyr::filter(!is.na(.data$person_identifier)) |>
    dplyr::summarise(
      n = dplyr::n_distinct(.data$player_id),
      .by = c("pos", "person_identifier", "season")
    )
  agent <- pointblank::create_agent(
    player_seasons,
    label = "explorer_players"
  ) |>
    pointblank::col_vals_not_null(pointblank::vars(
      pos,
      player_id,
      person_identifier,
      name,
      season,
      tier,
      outcome,
      outcome_label
    )) |>
    pointblank::rows_distinct(pointblank::vars(pos, player_id, season, team)) |>
    pointblank::col_vals_in_set("pos", unique(defs$pos)) |>
    pointblank::col_vals_in_set("outcome", explorer_outcome_levels()$outcome) |>
    pointblank::col_vals_in_set("tier", 1:3) |>
    # No stat row is lost; NFL entrants' roster-only seasons come on top.
    check(
      nrow(dplyr::anti_join(
        expected,
        player_seasons,
        by = c(playerId = "player_id", "season", "team")
      )) ==
        0L
    ) |>
    check(all(ids_a_season$n == 1L)) |>
    check(all(pct >= 0L & pct <= 100L)) |>
    check(setequal(
      basename(paths),
      paste0(unique(defs$pos), ".parquet")
    )) |>
    check(all(file.size(paths) <= max_bytes)) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_players", stop_on_fail)
}

#' Data contract for the explorer combine table
#'
#' Guards [build_explorer_combine()] and its file: one row per combine
#' invitee (no loss), every row in a position group with a known outcome,
#' every linked invitee carrying its athlete id, and `combine.json` under
#' `max_gzip_bytes` (it loads whole when the Combine tab opens).
#'
#' @param explorer_combine Output of [build_explorer_combine()].
#' @param combine Cleaned, linked combine table.
#' @param path The written `combine.json`.
#' @param max_gzip_bytes Largest allowed gzipped size, in bytes.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' ec <- load_fixture("explorer_combine")
#' path <- write_explorer_combine(ec, dir = tempfile())
#' pointblank::all_passed(contract_explorer_combine(
#'   ec,
#'   load_fixture("combine"),
#'   path,
#'   stop_on_fail = FALSE
#' ))
#' # A 10-byte cap stands in for an asset too large for the page.
#' pointblank::all_passed(contract_explorer_combine(
#'   ec,
#'   load_fixture("combine"),
#'   path,
#'   max_gzip_bytes = 10L,
#'   stop_on_fail = FALSE
#' ))
#' }
contract_explorer_combine <- function(
  explorer_combine,
  combine,
  path,
  max_gzip_bytes = 200000L,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  linked <- combine$link_method != "unmatched"
  gz <- length(memCompress(readBin(path, "raw", file.size(path)), "gzip"))
  agent <- pointblank::create_agent(
    explorer_combine,
    label = "explorer_combine"
  ) |>
    pointblank::col_vals_not_null(pointblank::vars(
      season,
      name,
      pos,
      outcome,
      outcome_label
    )) |>
    pointblank::col_vals_in_set("pos", explorer_combine_groups()$pos) |>
    pointblank::col_vals_in_set(
      "outcome",
      explorer_combine_outcome_levels()$outcome
    ) |>
    check(nrow(explorer_combine) == nrow(combine)) |>
    check(sum(!is.na(explorer_combine$athlete_id)) == sum(linked)) |>
    check(gz <= max_gzip_bytes) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_combine", stop_on_fail)
}

#' Data contract for the explorer Draft & careers asset
#'
#' Guards [build_explorer_careers()] and its file: one row per draft pick in
#' the data window (no loss), every pick in a position group and tier, NFL
#' seasons known exactly for the picks linked to nflverse, transfer arrivals
#' summing to [transfer_counts()], and `careers.json` under `max_gzip_bytes`
#' (it loads whole when the tab opens).
#'
#' @param careers Output of [build_explorer_careers()].
#' @param picks_nfl CFBD picks linked to nflverse.
#' @param player_season_changes Player-season change features.
#' @param first_season First season of the data window (the first season in
#'   the conference tiers); picks from earlier drafts are not shipped.
#' @param path The written `careers.json`.
#' @param max_gzip_bytes Largest allowed gzipped size, in bytes.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' season <- load_fixture("fact_membership_season")
#' draft <- build_explorer_draft(
#'   load_fixture("picks_nfl"),
#'   membership_nfl_roster(season),
#'   load_fixture("tiers"),
#'   load_fixture("explorer_teams"),
#'   load_fixture("explorer_player_seasons")
#' )
#' careers <- build_explorer_careers(
#'   draft,
#'   build_explorer_transfers(
#'     load_fixture("player_season_changes"),
#'     load_fixture("explorer_teams")
#'   ),
#'   transfer_rate(load_fixture("career")),
#'   membership_nfl_roster(season)
#' )
#' path <- write_explorer_careers(careers, dir = tempfile())
#' check <- function(...) {
#'   contract_explorer_careers(
#'     careers,
#'     load_fixture("picks_nfl"),
#'     load_fixture("player_season_changes"),
#'     2022L,
#'     path,
#'     ...,
#'     stop_on_fail = FALSE
#'   )
#' }
#' pointblank::all_passed(check())
#' # A 10-byte cap stands in for an asset too large for the page.
#' pointblank::all_passed(check(max_gzip_bytes = 10L))
#' }
contract_explorer_careers <- function(
  careers,
  picks_nfl,
  player_season_changes,
  first_season,
  path,
  max_gzip_bytes = 150000L,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  check <- function(agent, ok) {
    pointblank::col_vals_equal(
      agent,
      "ok",
      TRUE,
      preconditions = function(x) tibble::tibble(ok = ok)
    )
  }
  draft <- careers$draft
  kept <- picks_nfl[picks_nfl$year >= first_season, ]
  gz <- length(memCompress(readBin(path, "raw", file.size(path)), "gzip"))
  agent <- pointblank::create_agent(draft, label = "explorer_careers") |>
    pointblank::col_vals_not_null(pointblank::vars(
      year,
      round,
      overall,
      name,
      pos,
      team,
      tier
    )) |>
    pointblank::col_vals_in_set("pos", explorer_combine_groups()$pos) |>
    pointblank::col_vals_in_set("tier", 1:3) |>
    pointblank::col_vals_gte("nfl_seasons", 0L, na_pass = TRUE) |>
    check(nrow(draft) == nrow(kept)) |>
    check(sum(!is.na(draft$nfl_seasons)) == sum(kept$nfl_matched)) |>
    check(
      sum(careers$transfers$n) ==
        sum(transfer_counts(player_season_changes)$n_transfers)
    ) |>
    check(gz <= max_gzip_bytes) |>
    pointblank::interrogate()
  enforce_contract(agent, "explorer_careers", stop_on_fail)
}

#' Contract: every observed raw position is mapped (issue #49)
#'
#' Each feed's distinct raw position values must all be listed in the shared
#' harmonization map (see [unmapped_positions()]). A new code in any feed
#' fails here rather than silently dropping out of the position groups.
#'
#' @param feeds Named list of raw position vectors, names from
#'   [position_sources()].
#' @param stop_on_fail Abort on failure.
#' @return The pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_position_mapping(
#'   list(roster = load_fixture("roster")$position),
#'   stop_on_fail = FALSE
#' ))
#' # A raw code the map does not cover fails.
#' pointblank::all_passed(contract_position_mapping(
#'   list(roster = c("QB", "WILDCAT")),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_position_mapping <- function(feeds, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  n_unmapped <- vapply(
    names(feeds),
    function(s) length(unmapped_positions(feeds[[s]], s)),
    integer(1)
  )
  tbl <- tibble::tibble(
    source = names(feeds),
    n_unmapped = as.integer(n_unmapped)
  )
  agent <- pointblank::create_agent(tbl, label = "position_mapping") |>
    pointblank::col_vals_equal("n_unmapped", 0L) |>
    pointblank::interrogate()
  enforce_contract(agent, "position_mapping", stop_on_fail)
}

#' Contract: the per-player position path (issue #49)
#'
#' Checks the derived `position_path` table: one row per non-reused college
#' athlete id (row count equals the roster universe, so no silent row loss),
#' harmonized groups drawn from the shared levels, the link flags agree with
#' the group they gate (an HS group only when the name guard passed; an NFL
#' group only for a slot-linked draftee), the change flag matches the group
#' count, and slot-link coverage of CFBD draftees meets a floor.
#'
#' @param position_path The derived table from [build_position_path()].
#' @param n_universe Expected row count: non-reused roster athlete ids.
#' @param n_picks_universe CFBD draft picks (2010+) whose id is in the
#'   universe and unique among picks.
#' @param min_nfl_coverage Floor on the slot-linked share of those picks
#'   (decision 0014 measured 99.7% in its spike; the 2010+ linked share is
#'   about 98.9%).
#' @param n_recruits_universe Recruit records whose id is in the universe;
#'   `NULL` skips the HS coverage check.
#' @param min_hs_coverage Floor on the linked share of those recruits
#'   (decision 0036 measured about 98%).
#' @param stop_on_fail Abort on failure.
#' @return The pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' picks_nfl <- load_fixture("picks_nfl")
#' path <- build_position_path(
#'   load_fixture("roster"),
#'   load_fixture("recruiting"),
#'   load_fixture("player_season"),
#'   picks_nfl,
#'   load_fixture("nfl_draft_picks")
#' )
#' counts <- build_position_universe_counts(
#'   load_fixture("roster"),
#'   picks_nfl,
#'   recruiting = load_fixture("recruiting")
#' )
#' # The 95% high-school floor is sized for real data; the toy's one recruiting
#' # id collision is a quarter of its recruits.
#' check <- function(path, ...) {
#'   contract_position_path(
#'     path,
#'     counts$n_universe,
#'     counts$n_picks_universe,
#'     n_recruits_universe = counts$n_recruits_universe,
#'     ...,
#'     stop_on_fail = FALSE
#'   )
#' }
#' pointblank::all_passed(check(path, min_hs_coverage = 0.75))
#' pointblank::all_passed(check(path))
#' }
contract_position_path <- function(
  position_path,
  n_universe,
  n_picks_universe,
  min_nfl_coverage = 0.97,
  n_recruits_universe = NULL,
  min_hs_coverage = 0.95,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  levels <- harmonized_position_levels()
  n_nfl <- sum(position_path$nfl_linked, na.rm = TRUE)
  nfl_coverage <- if (n_picks_universe > 0) n_nfl / n_picks_universe else 1
  n_hs <- sum(position_path$hs_linked, na.rm = TRUE)
  hs_coverage <- if (is.null(n_recruits_universe) || n_recruits_universe == 0) {
    1
  } else {
    n_hs / n_recruits_universe
  }
  agent <- pointblank::create_agent(position_path, label = "position_path") |>
    pointblank::col_exists(c(
      "playerId",
      "hs_linked",
      "hs_link_method",
      "hs_class",
      "hs_group",
      "college_seasons",
      "college_groups",
      "college_first_group",
      "college_last_group",
      "college_modal_group",
      "college_changed",
      "drafted",
      "nfl_linked",
      "nfl_group"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(playerId)) |>
    pointblank::rows_distinct(pointblank::vars(playerId)) |>
    # Row floor and row count: an empty table must not pass vacuously, and
    # every universe id must be present (no silent row loss).
    pointblank::col_vals_gt(
      "n",
      0L,
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    pointblank::col_vals_equal(
      "n",
      as.integer(n_universe),
      preconditions = function(x) tibble::tibble(n = nrow(x))
    ) |>
    # Group columns are NA when a stage is unlinked or unrecorded; every
    # non-NA value must be a shared level (pointblank's col_vals_in_set() would
    # fail the NAs, so count the off-level values instead).
    pointblank::col_vals_equal(
      "n_off_level",
      0L,
      preconditions = function(x) {
        off <- function(v) sum(!is.na(v) & !v %in% levels)
        tibble::tibble(
          n_off_level = off(x$hs_group) +
            off(x$college_first_group) +
            off(x$college_last_group) +
            off(x$college_modal_group) +
            off(x$nfl_group)
        )
      }
    ) |>
    pointblank::col_vals_expr(rlang::expr(!hs_linked | !is.na(hs_group))) |>
    pointblank::col_vals_expr(rlang::expr(hs_linked | is.na(hs_group))) |>
    pointblank::col_vals_expr(
      rlang::expr(hs_linked == !is.na(hs_link_method))
    ) |>
    pointblank::col_vals_in_set(
      "hs_link_method",
      c("name", "name_variant", "school_year"),
      preconditions = function(x) dplyr::filter(x, !is.na(.data$hs_link_method))
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(!nfl_linked | (drafted & !is.na(nfl_group)))
    ) |>
    pointblank::col_vals_expr(
      rlang::expr(college_changed == (college_groups > 1L))
    ) |>
    pointblank::col_vals_gte(
      "nfl_coverage",
      min_nfl_coverage,
      preconditions = function(x) {
        tibble::tibble(nfl_coverage = .env$nfl_coverage)
      }
    ) |>
    pointblank::col_vals_gte(
      "hs_coverage",
      min_hs_coverage,
      preconditions = function(x) {
        tibble::tibble(hs_coverage = .env$hs_coverage)
      }
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "position_path", stop_on_fail)
}

#' Data contract for the season x conference -> tier lookup
#'
#' Validates the conference-tier lookup and, crucially, its *coverage*: every
#' `(season, conference)` pair present in `player_stats` must resolve to a tier,
#' so transfer-direction features never silently drop a conference. Intended to
#' run in the pipeline and fail fast (decision 0003).
#'
#' @param tiers Lookup table with columns `season`, `conference`, `tier`,
#'   `tier_label` (the `conference_tiers` compatibility view).
#' @param statistic_player_season Player-season table with `season` and
#'   `recorded_conference` (college rows); the
#'   coverage universe the lookup must fully cover.
#' @param stop_on_fail If `TRUE` (default), raise an error when any check fails.
#'
#' @return Invisibly, a list of the two interrogated `pointblank` agents
#'   (`lookup`, `coverage`).
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' tiers <- load_fixture("tiers")
#' stats <- load_fixture("statistic_player_season")
#' vapply(
#'   contract_conference_tiers(tiers, stats, stop_on_fail = FALSE),
#'   pointblank::all_passed,
#'   logical(1)
#' )
#' # A conference-season missing from the lookup fails coverage.
#' vapply(
#'   contract_conference_tiers(tiers[-1, ], stats, stop_on_fail = FALSE),
#'   pointblank::all_passed,
#'   logical(1)
#' )
#' }
contract_conference_tiers <- function(
  tiers,
  statistic_player_season,
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the conference-tier data contract."
  )
  tier_levels <- conference_tier_levels()
  tiers <- dplyr::collect(tiers)
  player_stats <- dplyr::collect(statistic_player_season)
  # The tiers derive from the college rows only; a league-less slice (tests)
  # is college by construction (decision 0067).
  if ("league" %in% names(player_stats)) {
    player_stats <- dplyr::filter(
      player_stats,
      .data$league == "college_football_data"
    )
  }
  player_stats <- dplyr::transmute(
    player_stats,
    .data$season,
    conference = .data$recorded_conference
  )

  # Intrinsic checks on the lookup table itself.
  agent_lookup <-
    pointblank::create_agent(tiers, label = "conference_tiers: lookup") |>
    pointblank::col_exists(
      c("season", "conference", "tier", "tier_label")
    ) |>
    pointblank::col_vals_not_null(
      pointblank::vars(season, conference, tier, tier_label)
    ) |>
    pointblank::col_vals_in_set("tier", unname(tier_levels)) |>
    pointblank::col_vals_in_set("tier_label", names(tier_levels)) |>
    pointblank::col_vals_between("season", 2010, 2026) |>
    pointblank::rows_distinct(pointblank::vars(season, conference)) |>
    pointblank::interrogate()

  # Referential coverage: no (season, conference) in player_stats is unmapped.
  coverage <- player_stats |>
    dplyr::distinct(season, conference) |>
    dplyr::left_join(
      dplyr::select(tiers, season, conference, tier),
      by = c("season", "conference")
    ) |>
    dplyr::mutate(has_tier = !is.na(tier))

  agent_coverage <-
    pointblank::create_agent(coverage, label = "conference_tiers: coverage") |>
    pointblank::col_vals_equal("has_tier", TRUE) |>
    pointblank::interrogate()

  if (stop_on_fail) {
    if (!pointblank::all_passed(agent_lookup)) {
      cli::cli_abort(
        "The {.file conference_tiers} lookup failed its data contract."
      )
    }
    if (!pointblank::all_passed(agent_coverage)) {
      missing <- dplyr::filter(coverage, !has_tier)
      examples <- utils::head(paste(missing$season, missing$conference), 3)
      cli::cli_abort(c(
        "The {.file conference_tiers} lookup does not cover all of {.var player_stats}.",
        "x" = "{nrow(missing)} (season, conference) pair{?s} unmapped.",
        "i" = "e.g. {.val {examples}}"
      ))
    }
  }

  invisible(list(lookup = agent_lookup, coverage = agent_coverage))
}

#' Data contract for the person-season unit
#'
#' Asserts [build_person_season()] kept the outcome grain exactly (one row per
#' `(playerId, season)`, no labels carried) and resolved a `person_key` for
#' every row through [build_dimension_identifier()].
#'
#' @param person_season The person-season table (see [build_person_season()]).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param dimension_identifier The identifier dimension
#'   ([build_dimension_identifier()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_person_season(
#'   load_fixture("person_season"),
#'   load_fixture("outcomes"),
#'   load_fixture("dimension_identifier"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_person_season <- function(
  person_season,
  outcomes,
  dimension_identifier,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  n_outcomes <- nrow(dplyr::collect(outcomes))
  athlete_keys <- dplyr::collect(dimension_identifier) |>
    dplyr::filter(.data$namespace == "college_football_data_athlete") |>
    dplyr::distinct(.data$identifier_value, .data$person_key)
  agent <- pointblank::create_agent(person_season, label = "person_season") |>
    pointblank::col_exists(c(
      "playerId",
      "person_identifier",
      "person_key",
      "season",
      "has_stat_line",
      "high_school_graduation_year",
      "years_since_high_school_graduation",
      "draft_year",
      "draft_eligible",
      "eligible_season_index"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(person_key)) |>
    pointblank::col_vals_equal("n", n_outcomes, preconditions = function(x) {
      dplyr::mutate(x, n = nrow(x))
    }) |>
    pointblank::rows_distinct(columns = c("playerId", "season")) |>
    pointblank::col_vals_in_set("person_key", athlete_keys$person_key) |>
    pointblank::interrogate()
  enforce_contract(agent, "person_season", stop_on_fail)
}

#' Data contract for feature and label timing
#'
#' The timing rules of F26 slice 9 (decision 0062), checked against the
#' feature ledger ([read_features()]):
#'
#' 1. **Features look back.** Every `model_table` column beyond the backbone
#'    and context columns is declared in `features.yml` with an epoch of
#'    `pre_enrollment` or `in_career`; no feature's declared inputs include an
#'    NFL or combine table (the tar_network walk that doubles this check lives
#'    in `test-nfl-leakage.R`).
#' 2. **Labels look forward.** Every ledger label has epoch `label` and
#'    out-of-season inputs (draft and NFL-side tables only); no label column
#'    is present in `model_table`.
#' 3. **Open windows stay censored.** In `outcomes`, rows with
#'    `outcome_observed_next_draft = FALSE` carry `NA` labels, never a
#'    fabricated 0.
#' 4. **Tiers are declared** (F17, issue #229): every feature carries a
#'    decision 0058 `feature_tier` (`roster_recruiting_team`, `season_stats`
#'    or `play_level`) and a `training_classes` of `all` or a `YYYY:YYYY`
#'    draft-class range.
#' 5. **Model terms look back too** (decision 0076). Every term the exit model
#'    enters names its components in `model_terms`, and each component is a
#'    declared feature, a declared model column (the eligibility clock on
#'    `outcomes`) or a context column with an in-career-or-earlier epoch. A
#'    term over a label fails, so the forecast cannot read its own answer.
#'
#' @param model_table The feature table ([build_model_table()]).
#' @param features The feature ledger ([read_features()]).
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_timing(
#'   load_fixture("model_table"),
#'   read_features(),
#'   load_fixture("outcomes"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_timing <- function(
  model_table,
  features,
  outcomes,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  # Backbone and context columns: the grain and its descriptors, not features.
  context <- c(
    "playerId",
    "player",
    "season",
    "has_stat_line",
    "team",
    "conference",
    "position",
    "tier",
    "tier_label",
    "weight"
  )
  feature_codes <- features$features$code
  label_codes <- features$labels$code
  undeclared <- setdiff(setdiff(names(model_table), context), feature_codes)
  leaked <- intersect(label_codes, names(model_table))
  forbidden_sources <- c(
    "combine",
    "nfl_draft_picks",
    "nfl_pbp",
    "nfl_participation",
    "nfl_player_stats",
    "nfl_rosters",
    "nfl_rosters_weekly",
    "nfl_snap_counts"
  )
  bad_inputs <- features$features |>
    tidyr::unnest_longer("inputs") |>
    dplyr::filter(.data$inputs %in% forbidden_sources) |>
    dplyr::distinct(.data$code)
  # Labels draw only from outcome-side tables (draft + NFL). The backbone that
  # scopes the population is not a label input: `roster_enrolled`/`player_stats`
  # set eligibility in `build_outcomes()` but never enter a label value.
  label_allowed_sources <- c(
    "picks_nfl",
    "outcomes",
    "declarations",
    "combine",
    "nfl_draft_picks",
    "nfl_pbp",
    "nfl_participation",
    "nfl_player_stats",
    "nfl_rosters",
    "nfl_rosters_weekly",
    "nfl_snap_counts"
  )
  label_bad_inputs <- features$labels |>
    tidyr::unnest_longer("inputs") |>
    dplyr::filter(!.data$inputs %in% label_allowed_sources) |>
    dplyr::distinct(.data$code)

  # Forecast tiers (F17, issue #229): every feature names one of the decision
  # 0058 tiers, and its training_classes is `all` or a "YYYY:YYYY" draft-class
  # range. The play-level tier trains on 2024-2026 (2023 play stats arrive
  # with #95).
  feature_tiers <- c("roster_recruiting_team", "season_stats", "play_level")
  tier_class <- features$features |>
    dplyr::mutate(
      class_ok = .data$training_classes == "all" |
        grepl("^[0-9]{4}:[0-9]{4}$", .data$training_classes)
    )
  bad_tier <- tier_class |>
    dplyr::filter(!.data$feature_tier %in% feature_tiers)
  bad_classes <- tier_class |> dplyr::filter(!.data$class_ok)

  # The exit model's terms (decision 0076): every component resolves to a
  # feature, a declared model column or a context column, and none is a label.
  model_columns <- if (is.null(features$model_columns)) {
    tibble::tibble(
      code = character(),
      source = character(),
      epoch = character()
    )
  } else {
    features$model_columns
  }
  model_terms <- if (is.null(features$model_terms)) {
    tibble::tibble(term = character(), components = list(), form = character())
  } else {
    features$model_terms
  }
  term_components <- model_terms |>
    tidyr::unnest_longer("components")
  model_codes <- c(feature_codes, context, model_columns$code)
  undeclared_term <- term_components |>
    dplyr::filter(!.data$components %in% model_codes)
  label_term <- term_components |>
    dplyr::filter(.data$components %in% label_codes)

  out <- dplyr::collect(outcomes)
  open <- out |>
    dplyr::filter(!.data$outcome_observed_next_draft %in% TRUE)
  labelled_open <- open |>
    dplyr::select(dplyr::any_of(c(
      "outcome_drafted_next_draft",
      "outcome_signed_undrafted_free_agent_next_draft",
      "outcome_national_football_league_entry_next_draft",
      "declared_early"
    ))) |>
    dplyr::summarise(dplyr::across(dplyr::everything(), \(x) sum(!is.na(x))))

  checked <- dplyr::bind_rows(
    # seq_along keeps a zero-length check vector at zero rows (a recycled
    # scalar ok would otherwise emit one bogus failing row)
    tibble::tibble(
      check = paste("feature_declared:", undeclared),
      ok = rep(FALSE, length(undeclared))
    ),
    tibble::tibble(
      check = paste("label_in_model_table:", leaked),
      ok = rep(FALSE, length(leaked))
    ),
    tibble::tibble(
      check = paste("feature_epoch:", features$features$code),
      ok = features$features$epoch %in% c("pre_enrollment", "in_career")
    ),
    tibble::tibble(
      check = paste("label_epoch:", features$labels$code),
      ok = features$labels$epoch == "label"
    ),
    tibble::tibble(
      check = paste("feature_input_forbidden:", bad_inputs$code),
      ok = rep(FALSE, length(bad_inputs$code))
    ),
    tibble::tibble(
      check = paste("label_input_not_outcome_side:", label_bad_inputs$code),
      ok = rep(FALSE, length(label_bad_inputs$code))
    ),
    tibble::tibble(
      check = paste("feature_tier_unknown:", bad_tier$code),
      ok = rep(FALSE, length(bad_tier$code))
    ),
    tibble::tibble(
      check = paste(
        "feature_tier_missing:",
        tier_class$code[is.na(tier_class$feature_tier)]
      ),
      ok = rep(FALSE, sum(is.na(tier_class$feature_tier)))
    ),
    tibble::tibble(
      check = paste("training_classes_invalid:", bad_classes$code),
      ok = rep(FALSE, length(bad_classes$code))
    ),
    tibble::tibble(
      check = paste("model_column_epoch:", model_columns$code),
      ok = model_columns$epoch %in% c("pre_enrollment", "in_career")
    ),
    tibble::tibble(
      check = paste("model_term_undeclared:", undeclared_term$components),
      ok = rep(FALSE, nrow(undeclared_term))
    ),
    tibble::tibble(
      check = paste("model_term_label:", label_term$components),
      ok = rep(FALSE, nrow(label_term))
    ),
    tibble::tibble(
      check = paste(
        "censored_labelled:",
        names(labelled_open)[unlist(labelled_open) > 0]
      ),
      ok = unlist(labelled_open) == 0
    )
  )
  agent <- pointblank::create_agent(checked, label = "timing") |>
    pointblank::col_exists("ok") |>
    pointblank::col_vals_equal("ok", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "timing", stop_on_fail)
}

#' Contract for the place dimension
#'
#' Validates [build_dimension_place()] output: a unique non-null `place_key`,
#' a known `place_type`, every `located_in_place_key` resolving to a row, and
#' coordinates within range. Ambiguous places are reported by the table's
#' `ambiguous_place` flag, not failed.
#'
#' @param place Output of [build_dimension_place()].
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' place <- load_fixture("dimension_place")
#' pointblank::all_passed(contract_dimension_place(place, stop_on_fail = FALSE))
#' }
contract_dimension_place <- function(place, stop_on_fail = TRUE) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the place data contract."
  )
  place <- dplyr::collect(place)
  checked <- place |>
    dplyr::mutate(
      dangling_link = !is.na(.data$located_in_place_key) &
        !.data$located_in_place_key %in% .data$place_key
    )
  agent <- pointblank::create_agent(checked, label = "dimension_place") |>
    pointblank::col_vals_not_null(pointblank::vars(
      place_key,
      place_type,
      place_name,
      ambiguous_place
    )) |>
    pointblank::rows_distinct("place_key") |>
    pointblank::col_vals_in_set(
      "place_type",
      c("hometown", "city", "stadium")
    ) |>
    pointblank::col_vals_equal("dangling_link", FALSE) |>
    pointblank::col_vals_between("latitude", -90, 90, na_pass = TRUE) |>
    pointblank::col_vals_between("longitude", -180, 180, na_pass = TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "dimension_place", stop_on_fail)
}

#' Contract for the organization dimension
#'
#' Validates [build_dimension_organization()] output: a unique non-null
#' `organization_key`, a known type and name, a non-null `game_only` flag set
#' only on college programs, and every place and conference foreign key
#' resolving. Unresolved source strings are counted by
#' [organization_coverage()], not failed here.
#'
#' @param organization Output of [build_dimension_organization()].
#' @param place Optional output of [build_dimension_place()]; when given,
#'   `venue_place_key` and `home_place_key` must resolve in it.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' place <- load_fixture("dimension_place")
#' pointblank::all_passed(
#'   contract_dimension_organization(org, place, stop_on_fail = FALSE)
#' )
#' }
contract_dimension_organization <- function(
  organization,
  place = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the organization data contract."
  )
  organization <- dplyr::collect(organization)
  dangling <- \(key, pool) !is.na(key) & !key %in% pool
  checked <- organization |>
    dplyr::mutate(
      dangling_conference = dangling(
        .data$current_conference_organization_key,
        .data$organization_key
      ),
      dangling_venue = if (is.null(place)) {
        FALSE
      } else {
        dangling(.data$venue_place_key, place$place_key)
      },
      dangling_home = if (is.null(place)) {
        FALSE
      } else {
        dangling(.data$home_place_key, place$place_key)
      },
      game_only_not_program = .data$game_only %in%
        TRUE &
        .data$organization_type != "college_program"
    )
  agent <- pointblank::create_agent(
    checked,
    label = "dimension_organization"
  ) |>
    pointblank::col_exists(dplyr::all_of(organization_columns)) |>
    pointblank::col_vals_not_null(pointblank::vars(
      organization_key,
      organization_type,
      organization_name
    )) |>
    pointblank::rows_distinct("organization_key") |>
    pointblank::col_vals_in_set(
      "organization_type",
      c("college_program", "conference", "national_football_league_club")
    ) |>
    pointblank::col_vals_equal("dangling_conference", FALSE) |>
    pointblank::col_vals_equal("dangling_venue", FALSE) |>
    pointblank::col_vals_equal("dangling_home", FALSE) |>
    pointblank::col_vals_not_null("game_only") |>
    pointblank::col_vals_equal("game_only_not_program", FALSE) |>
    pointblank::interrogate()
  enforce_contract(agent, "dimension_organization", stop_on_fail)
}

#' Contract for the season dimension
#'
#' Validates [build_dimension_season()] output: `(league, season,
#' season_type, week)` is unique (decision 0066), `season_type` is
#' `regular` or `postseason` on every week row and `not_applicable` on every
#' season row (null `week`), the flags are non-null, and every season in
#' `required` (a named list of seasons per league, e.g. those in the published
#' season-keyed tables) has a season row.
#'
#' @param season Output of [build_dimension_season()].
#' @param required Named list (`college`, `national_football_league`) of
#'   seasons that must be present; `NULL` skips the coverage check.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' season <- build_dimension_season(
#'   2025:2026,
#'   2026L,
#'   load_fixture("games"),
#'   membership_nfl_roster_weekly(load_fixture("fact_membership_week"))
#' )
#' contract_dimension_season(season, required = list(college = 2025:2026))
#' }
contract_dimension_season <- function(
  season,
  required = NULL,
  stop_on_fail = TRUE
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the season data contract."
  )
  season <- dplyr::collect(season)
  have <- season[
    is.na(season$week) & season$season_type %in% "not_applicable",
  ]
  missing_seasons <- function(league) {
    setdiff(required[[league]], have$season[have$league == league])
  }
  checked <- season |>
    dplyr::mutate(
      season_key = paste(
        .data$league,
        .data$season,
        .data$season_type,
        .data$week
      ),
      # A week row has a real season type; only the season row does not.
      season_type_matches_week = dplyr::if_else(
        is.na(.data$week),
        .data$season_type %in% "not_applicable",
        .data$season_type %in% c("regular", "postseason")
      )
    )
  agent <- pointblank::create_agent(checked, label = "dimension_season") |>
    pointblank::col_exists(c(
      "league",
      "season",
      "season_type",
      "week",
      "is_current",
      "is_completed"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(
      league,
      season,
      season_type,
      is_current,
      is_completed
    )) |>
    pointblank::col_vals_in_set(
      "league",
      c("college", "national_football_league")
    ) |>
    pointblank::col_vals_in_set("season_type", season_types) |>
    pointblank::col_vals_equal("season_type_matches_week", TRUE) |>
    pointblank::rows_distinct("season_key") |>
    pointblank::interrogate()
  agent <- enforce_contract(agent, "dimension_season", stop_on_fail)
  gaps <- unlist(lapply(names(required), function(league) {
    s <- missing_seasons(league)
    if (length(s)) paste(league, s)
  }))
  if (length(gaps) && stop_on_fail) {
    cli::cli_abort(
      "{.field dimension_season} is missing {length(gaps)} required season{?s}: {.val {gaps}}."
    )
  }
  attr(agent, "missing_seasons") <- gaps
  invisible(agent)
}

#' Contract for the organization-membership fact
#'
#' Validates [build_fact_organization_membership()] output: a unique
#' `(organization_key, season)`, both keys resolving to `organization`, and
#' every season from the earliest present through `last_season` having at
#' least one row (the row-parity rule of the `conference_tiers` coverage
#' contract). Disagreements, null tiers and unresolved names are reported by
#' the table, not failed.
#'
#' @param membership Output of [build_fact_organization_membership()].
#' @param organization Output of [build_dimension_organization()].
#' @param last_season Last season that must be present (the last completed).
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#' @param first_season First season that must be present; defaults to the
#'   earliest in `membership`. Pass the first `conference_tiers` season:
#'   `coaches` reaches back to 1886, so earlier rows exist but carry a null
#'   tier and are not required to be gap-free.
#'
#' @return The interrogated pointblank agent (invisible).
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' season <- load_fixture("fact_membership_season")
#' fact <- build_fact_organization_membership(
#'   org,
#'   load_fixture("tiers"),
#'   membership_coaches(season, org),
#'   load_fixture("statistic_player_season")
#' )
#' contract_fact_organization_membership(fact, org, max(fact$season))
#' }
contract_fact_organization_membership <- function(
  membership,
  organization,
  last_season,
  stop_on_fail = TRUE,
  first_season = NULL
) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the membership data contract."
  )
  unresolved <- attr(membership, "unresolved")
  unresolved_schools <- if (is.null(unresolved)) {
    0L
  } else {
    sum(unresolved$type == "college_program")
  }
  membership <- dplyr::collect(membership)
  organization <- dplyr::collect(organization)
  expected <- seq(first_season %||% min(membership$season), last_season)
  checked <- membership |>
    dplyr::mutate(
      membership_key = paste(.data$organization_key, .data$season),
      program_resolves = .data$organization_key %in%
        organization$organization_key,
      conference_resolves = .data$conference_organization_key %in%
        organization$organization_key,
      season_covered = TRUE
    )
  missing <- setdiff(expected, membership$season)
  if (length(missing)) {
    checked <- dplyr::bind_rows(
      checked,
      tibble::tibble(
        organization_key = NA_character_,
        season = missing,
        membership_key = paste("missing", missing),
        program_resolves = TRUE,
        conference_resolves = TRUE,
        season_covered = FALSE
      )
    )
  }
  checked$no_unresolved_school <- unresolved_schools == 0L
  agent <- pointblank::create_agent(
    checked,
    label = "fact_organization_membership"
  ) |>
    pointblank::col_vals_equal("no_unresolved_school", TRUE) |>
    pointblank::rows_distinct("membership_key") |>
    pointblank::col_vals_equal("program_resolves", TRUE) |>
    pointblank::col_vals_equal("conference_resolves", TRUE) |>
    pointblank::col_vals_equal("season_covered", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_organization_membership", stop_on_fail)
}

#' Validate the season membership fact
#'
#' @param membership Output of [build_fact_membership_season()].
#' @param organization Output of [build_dimension_organization()].
#' @param stop_on_fail Abort when a validation fails.
#' @return An interrogated `pointblank` agent.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' fact <- load_fixture("fact_membership_season")
#' contract_fact_membership_season(fact, org)
#' }
contract_fact_membership_season <- function(
  membership,
  organization,
  stop_on_fail = TRUE
) {
  membership <- dplyr::collect(membership)
  checked <- membership |>
    dplyr::mutate(
      organization_identity = dplyr::coalesce(
        .data$organization_key,
        .data$team_name,
        .data$school_name,
        .data$team_code
      ),
      membership_key = paste(
        .data$identifier_namespace,
        .data$identifier_value,
        .data$organization_identity,
        .data$season,
        .data$role
      ),
      organization_resolves = is.na(.data$organization_key) |
        .data$organization_key %in%
          dplyr::collect(organization)$organization_key,
      source_identifier_present = !is.na(.data$identifier_value),
      namespace_matches = .data$identifier_namespace ==
        dplyr::case_when(
          .data$role == "college_player" ~ "college_football_data_athlete",
          .data$role == "college_head_coach" ~ "college_football_data_coach",
          .data$role == "national_football_league_player" ~
            "national_football_league_game_stats_and_info_service",
          .default = NA_character_
        ),
      roles_present = all(
        c(
          "college_player",
          "college_head_coach",
          "national_football_league_player"
        ) %in%
          .data$role
      ),
      no_person_key = !"person_key" %in% names(membership)
    )
  agent <- pointblank::create_agent(
    checked,
    label = "fact_membership_season"
  ) |>
    pointblank::rows_distinct("membership_key") |>
    pointblank::col_vals_equal("organization_resolves", TRUE) |>
    pointblank::col_vals_equal("source_identifier_present", TRUE) |>
    pointblank::col_vals_equal("namespace_matches", TRUE) |>
    pointblank::col_vals_equal("roles_present", TRUE) |>
    pointblank::col_vals_equal("no_person_key", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_membership_season", stop_on_fail)
}

#' Validate the weekly membership fact
#'
#' @param membership Output of [build_fact_membership_week()].
#' @param organization Output of [build_dimension_organization()].
#' @param stop_on_fail Abort when a validation fails.
#' @return An interrogated `pointblank` agent.
#' @family contracts
#' @keywords internal
#' @examples
#' \dontrun{
#' org <- load_fixture("dimension_organization")
#' fact <- load_fixture("fact_membership_week")
#' contract_fact_membership_week(fact, org)
#' }
contract_fact_membership_week <- function(
  membership,
  organization,
  stop_on_fail = TRUE
) {
  membership <- dplyr::collect(membership)
  checked <- membership |>
    dplyr::mutate(
      organization_identity = dplyr::coalesce(
        .data$organization_key,
        .data$team_code
      ),
      membership_key = paste(
        .data$identifier_namespace,
        .data$identifier_value,
        .data$organization_identity,
        .data$season,
        .data$week
      ),
      organization_resolves = is.na(.data$organization_key) |
        .data$organization_key %in%
          dplyr::collect(organization)$organization_key,
      source_identifier_present = !is.na(.data$identifier_value),
      no_person_key = !"person_key" %in% names(membership)
    )
  agent <- pointblank::create_agent(checked, label = "fact_membership_week") |>
    pointblank::rows_distinct("membership_key") |>
    pointblank::col_vals_equal("organization_resolves", TRUE) |>
    pointblank::col_vals_equal("source_identifier_present", TRUE) |>
    pointblank::col_vals_equal("no_person_key", TRUE) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_membership_week", stop_on_fail)
}

#' Data contract for the player-play statistic table
#'
#' One row per athlete-play-statistic (decision 0067): the key
#' `(play_identifier, identifier_value, statistic_type_number)` is unique,
#' every play is a known play, every statistic type is in the dimension, and
#' the athlete identifier stays in the roster namespace (at least
#' `min_roster_share` of ids are roster `playerId`s). An empty table passes.
#'
#' @param statistics `statistic_player_play` (see [build_statistic_player_play()]).
#' @param fact_play The play fact (the play-id reference set).
#' @param play_stat_types The play-stat type dimension.
#' @param roster Cleaned roster (the athlete-id reference set).
#' @param min_roster_share Smallest share of distinct athlete ids on a roster.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_statistic_player_play(
#'   load_fixture("statistic_player_play"),
#'   load_fixture("fact_play"),
#'   load_fixture("play_stat_types"),
#'   load_fixture("roster"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_statistic_player_play <- function(
  statistics,
  fact_play,
  play_stat_types,
  roster,
  min_roster_share = 0.95,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- statistic_player_play_columns
  statistics <- collect_cols(statistics, cols)
  play_ids <- collect_cols(fact_play, "play_identifier")$play_identifier
  type_ids <- collect_cols(play_stat_types, "id")$id
  agent <- pointblank::create_agent(
    statistics,
    label = "statistic_player_play"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(
        play_identifier,
        identifier_value,
        statistic_type_number,
        statistic,
        statistic_value
      )
    ) |>
    pointblank::rows_distinct(
      pointblank::vars(play_identifier, identifier_value, statistic_type_number)
    ) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::specially(
      fn = function(x) {
        all(x$identifier_namespace == "college_football_data_athlete")
      },
      label = "athlete ids are in the CFBD athlete namespace"
    ) |>
    pointblank::specially(
      fn = function(x) all(x$play_identifier %in% play_ids),
      label = "every play_identifier is in fact_play"
    ) |>
    pointblank::specially(
      fn = function(x) {
        play_game <- collect_cols(
          fact_play,
          c("play_identifier", "game_identifier", "season")
        )
        m <- match(x$play_identifier, play_game$play_identifier)
        all(x$game_identifier == play_game$game_identifier[m], na.rm = TRUE) &&
          all(x$season == play_game$season[m], na.rm = TRUE)
      },
      label = "game_identifier and season equal the play's game"
    ) |>
    pointblank::specially(
      fn = function(x) all(x$statistic_type_number %in% type_ids),
      label = "every statistic_type_number is in play_stat_types"
    ) |>
    pointblank::specially(
      fn = function(x) {
        ids <- unique(x$identifier_value)
        !length(ids) || mean(ids %in% roster$playerId) >= min_roster_share
      },
      label = "athlete ids are in the roster namespace"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "statistic_player_play", stop_on_fail)
}

#' Data contract for the player-game statistic table
#'
#' One row per player-game-statistic pooling CFBD box scores and NFL snap
#' counts (decision 0067): the key is unique, the league separates the
#' vocabularies, college game identifiers are known games, and college
#' athlete ids stay in the roster namespace. An empty table passes.
#'
#' @param statistics `statistic_player_game` (see [build_statistic_player_game()]).
#' @param fact_game The game fact (the college game-id reference set).
#' @param roster Cleaned roster (the college athlete-id reference set).
#' @param min_roster_share Smallest share of distinct college athlete ids on a roster.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_statistic_player_game(
#'   load_fixture("statistic_player_game"),
#'   load_fixture("fact_game"),
#'   load_fixture("roster"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_statistic_player_game <- function(
  statistics,
  fact_game,
  roster,
  min_roster_share = 0.95,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- statistic_player_game_columns
  statistics <- collect_cols(statistics, cols)
  game_ids <- collect_cols(fact_game, "game_identifier")$game_identifier
  game_ids <- as.character(game_ids)
  agent <- pointblank::create_agent(
    statistics,
    label = "statistic_player_game"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(
        league,
        game_identifier,
        identifier_namespace,
        identifier_value,
        statistic,
        statistic_value
      )
    ) |>
    pointblank::rows_distinct(
      pointblank::vars(
        league,
        game_identifier,
        identifier_value,
        statistic_category,
        statistic
      )
    ) |>
    pointblank::col_vals_in_set(
      "league",
      c("college_football_data", "national_football_league")
    ) |>
    pointblank::specially(
      fn = function(x) {
        college <- x[x$league == "college_football_data", ]
        !nrow(college) || all(college$game_identifier %in% game_ids)
      },
      label = "college game identifiers are in fact_game"
    ) |>
    pointblank::specially(
      fn = function(x) {
        college <- x[x$league == "college_football_data", ]
        ids <- unique(college$identifier_value)
        !length(ids) || mean(ids %in% roster$playerId) >= min_roster_share
      },
      label = "college athlete ids are in the roster namespace"
    ) |>
    pointblank::specially(
      fn = function(x) {
        nfl <- x[x$league == "national_football_league", ]
        !nrow(nfl) || all(nfl$season >= nfl_play_min_season, na.rm = TRUE)
      },
      label = "NFL rows start at the NFL play minimum season"
    ) |>
    pointblank::specially(
      fn = function(x) {
        college <- x[x$league == "college_football_data", ]
        game_season <- collect_cols(fact_game, c("game_identifier", "season"))
        game_season$game_identifier <- as.character(game_season$game_identifier)
        m <- match(college$game_identifier, game_season$game_identifier)
        !nrow(college) ||
          all(college$season == game_season$season[m], na.rm = TRUE)
      },
      label = "college seasons equal their game's season"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "statistic_player_game", stop_on_fail)
}

#' Data contract for the team-game statistic table
#'
#' One row per team-game-statistic (decision 0067): the key is unique, every
#' game is known, the organization key is a college program, and the compound
#' strings are gone — no statistic name still carries a raw "x-y" measure.
#'
#' @param statistics `statistic_team_game` (see [build_statistic_team_game()]).
#' @param fact_game The game fact (the game-id reference set).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_statistic_team_game(
#'   load_fixture("statistic_team_game"),
#'   load_fixture("fact_game"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_statistic_team_game <- function(
  statistics,
  fact_game,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- statistic_team_game_columns
  statistics <- collect_cols(statistics, cols)
  game_ids <- as.character(
    collect_cols(fact_game, "game_identifier")$game_identifier
  )
  agent <- pointblank::create_agent(
    statistics,
    label = "statistic_team_game"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(
        game_identifier,
        organization_key,
        statistic,
        statistic_value
      )
    ) |>
    pointblank::rows_distinct(
      pointblank::vars(game_identifier, organization_key, statistic)
    ) |>
    pointblank::col_vals_between("season", 2010L, 2026L) |>
    pointblank::specially(
      fn = function(x) all(x$game_identifier %in% game_ids),
      label = "every game_identifier is in fact_game"
    ) |>
    pointblank::specially(
      fn = function(x) {
        game_season <- collect_cols(fact_game, c("game_identifier", "season"))
        game_season$game_identifier <- as.character(game_season$game_identifier)
        m <- match(x$game_identifier, game_season$game_identifier)
        all(x$season == game_season$season[m], na.rm = TRUE)
      },
      label = "season equals the game's season"
    ) |>
    pointblank::specially(
      fn = function(x) all(startsWith(x$organization_key, "college_program|")),
      label = "organization keys are college programs"
    ) |>
    pointblank::specially(
      fn = function(x) {
        !any(
          x$statistic %in%
            c(
              "thirdDownEff",
              "fourthDownEff",
              "completionAttempts",
              "totalPenaltiesYards",
              "possessionTime"
            )
        )
      },
      label = "compound measures are split into single statistics"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "statistic_team_game", stop_on_fail)
}

#' Data contract for the player-season statistic table
#'
#' One row per player-season-statistic pooling CFBD and NFL season totals
#' (decision 0067): the key is unique, the league separates the
#' vocabularies, and college athlete ids stay in the roster namespace. An
#' empty table passes.
#'
#' @param statistics `statistic_player_season` (see [build_statistic_player_season()]).
#' @param roster Cleaned roster (the college athlete-id reference set).
#' @param min_roster_share Smallest share of distinct college athlete ids on a roster.
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_statistic_player_season(
#'   load_fixture("statistic_player_season"),
#'   load_fixture("roster"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_statistic_player_season <- function(
  statistics,
  roster,
  min_roster_share = 0.95,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- statistic_player_season_columns
  statistics <- collect_cols(statistics, cols)
  agent <- pointblank::create_agent(
    statistics,
    label = "statistic_player_season"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(
      pointblank::vars(
        league,
        season,
        identifier_value,
        statistic,
        statistic_value
      )
    ) |>
    pointblank::rows_distinct(
      pointblank::vars(
        league,
        season,
        identifier_value,
        organization_key,
        statistic_category,
        statistic
      )
    ) |>
    pointblank::col_vals_in_set(
      "league",
      c("college_football_data", "national_football_league")
    ) |>
    pointblank::specially(
      fn = function(x) {
        college <- x[x$league == "college_football_data", ]
        !nrow(college) ||
          all(
            college$season >= current_season() - 16L &
              college$season <= current_season()
          )
      },
      label = "college seasons stay in the 17-season window"
    ) |>
    pointblank::specially(
      fn = function(x) {
        college <- x[x$league == "college_football_data", ]
        ids <- unique(college$identifier_value)
        !length(ids) || mean(ids %in% roster$playerId) >= min_roster_share
      },
      label = "college athlete ids are in the roster namespace"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "statistic_player_season", stop_on_fail)
}

#' Data contract for the team-season statistic table
#'
#' One row per team-season-statistic (decision 0067): the key is unique, the
#' seven measures are the only ones, every organization resolves, and the
#' seasons stay in the stats window.
#'
#' @param statistics `statistic_team_season` (see [build_statistic_team_season()]).
#' @param organization `dimension_organization` (the organization reference set).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_statistic_team_season(
#'   load_fixture("statistic_team_season"),
#'   load_fixture("dimension_organization"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_statistic_team_season <- function(
  statistics,
  organization,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- statistic_team_season_columns
  statistics <- collect_cols(statistics, cols)
  agent <- pointblank::create_agent(
    statistics,
    label = "statistic_team_season"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(pointblank::vars(
      organization_key,
      season,
      statistic,
      statistic_value
    )) |>
    pointblank::rows_distinct(pointblank::vars(
      organization_key,
      season,
      statistic
    )) |>
    pointblank::col_vals_in_set(
      "statistic",
      c(
        "games",
        "wins",
        "losses",
        "simple_rating_system",
        "sp_plus_overall",
        "sp_plus_offense",
        "sp_plus_defense"
      )
    ) |>
    # Coach rows reach back before the 2010 stats window; the coaches
    # endpoint's own history is the bound.
    pointblank::col_vals_between("season", 1886L, current_season()) |>
    pointblank::specially(
      fn = function(x) {
        all(
          x$organization_key %in% dplyr::collect(organization)$organization_key
        )
      },
      label = "every organization_key is in dimension_organization"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "statistic_team_season", stop_on_fail)
}

#' Data contract for the player-career statistic table
#'
#' One row per player-career-statistic melted off `nfl_draft_picks`
#' (decision 0067): the key is unique, ids are gsis, and the measures are the
#' known career block. An empty table passes.
#'
#' @param statistics `statistic_player_career` (see [build_statistic_player_career()]).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_statistic_player_career(
#'   load_fixture("statistic_player_career"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_statistic_player_career <- function(statistics, stop_on_fail = TRUE) {
  rlang::check_installed("pointblank")
  cols <- statistic_player_career_columns
  statistics <- collect_cols(statistics, cols)
  agent <- pointblank::create_agent(
    statistics,
    label = "statistic_player_career"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(pointblank::vars(
      identifier_value,
      statistic,
      statistic_value
    )) |>
    pointblank::rows_distinct(pointblank::vars(identifier_value, statistic)) |>
    pointblank::col_vals_equal(
      "identifier_namespace",
      "national_football_league_game_stats_and_info_service"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "statistic_player_career", stop_on_fail)
}

#' Data contract for the assessment fact
#'
#' One row per assessed value pooling recruiting, combine and pre-draft
#' grades (decision 0068): the key is unique, the evaluator fixes both the
#' measure vocabulary and the epoch, the identifiers are never null, and the
#' row counts tie to the sources. An empty table passes.
#'
#' @param fact_assessment `fact_assessment` (see [build_fact_assessment()]).
#' @param recruiting Cleaned recruiting ratings (the expected
#'   `recruiting_industry` row counts).
#' @param combine Cleaned, linked combine invitees (the expected
#'   `nfl_scouting_combine` row counts; unmatched invitees contribute none).
#' @param picks Cleaned CFBD draft picks (the expected
#'   `college_football_data` row counts).
#' @param stop_on_fail Abort on failure (default `TRUE`)?
#' @return The interrogated pointblank agent, invisibly.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' pointblank::all_passed(contract_fact_assessment(
#'   build_fact_assessment(
#'     load_fixture("recruiting"),
#'     load_fixture("combine"),
#'     load_fixture("picks")
#'   ),
#'   load_fixture("recruiting"),
#'   load_fixture("combine"),
#'   load_fixture("picks"),
#'   stop_on_fail = FALSE
#' ))
#' }
contract_fact_assessment <- function(
  fact_assessment,
  recruiting,
  combine,
  picks,
  stop_on_fail = TRUE
) {
  rlang::check_installed("pointblank")
  cols <- fact_assessment_columns
  fact <- collect_cols(fact_assessment, cols)
  recruiting <- dplyr::collect(recruiting)
  combine <- dplyr::collect(combine)
  picks <- dplyr::collect(picks)
  expected <- c(
    recruiting_industry = sum(
      !is.na(unlist(
        recruiting[c("stars", "rating", "national_rank")]
      ))
    ),
    nfl_scouting_combine = {
      matched <- !is.na(combine$athlete_id) &
        combine$link_method != "unmatched"
      sum(
        !is.na(unlist(combine[
          matched,
          c(
            "height",
            "weight",
            "forty",
            "bench",
            "vertical",
            "broad_jump",
            "cone",
            "shuttle"
          )
        ]))
      )
    },
    college_football_data = sum(vapply(
      c("preDraftRanking", "preDraftPositionRanking", "preDraftGrade"),
      function(col) sum(!is.na(picks[[col]]) & !is.na(picks$playerId)),
      numeric(1)
    ))
  )
  agent <- pointblank::create_agent(
    fact,
    label = "fact_assessment"
  ) |>
    pointblank::col_exists(dplyr::all_of(cols)) |>
    pointblank::col_vals_not_null(pointblank::vars(
      identifier_namespace,
      identifier_value,
      evaluator,
      assessment_year,
      measure,
      measure_value,
      epoch
    )) |>
    pointblank::rows_distinct(pointblank::vars(
      identifier_namespace,
      identifier_value,
      evaluator,
      assessment_year,
      measure
    )) |>
    pointblank::specially(
      fn = function(x) {
        all(
          c("stars", "rating", "national_rank") %in%
            x$measure[x$evaluator == "recruiting_industry"]
        ) &&
          all(
            c(
              "height",
              "weight",
              "forty",
              "bench",
              "vertical",
              "broad_jump",
              "cone",
              "shuttle"
            ) %in%
              x$measure[x$evaluator == "nfl_scouting_combine"]
          ) &&
          all(
            c(
              "pre_draft_ranking",
              "pre_draft_position_ranking",
              "pre_draft_grade"
            ) %in%
              x$measure[x$evaluator == "college_football_data"]
          )
      },
      label = "each evaluator carries its full measure vocabulary"
    ) |>
    pointblank::specially(
      fn = function(x) {
        epoch_of <- c(
          recruiting_industry = "pre_enrollment",
          nfl_scouting_combine = "pre_draft",
          college_football_data = "pre_draft"
        )
        all(x$epoch == unname(epoch_of[x$evaluator]))
      },
      label = "the evaluator fixes the epoch"
    ) |>
    pointblank::specially(
      fn = function(x) {
        namespace_of <- c(
          recruiting_industry = "college_football_data_recruit",
          nfl_scouting_combine = "college_football_data_athlete",
          college_football_data = "college_football_data_athlete"
        )
        all(x$identifier_namespace == unname(namespace_of[x$evaluator]))
      },
      label = "the evaluator fixes the identifier namespace"
    ) |>
    pointblank::specially(
      fn = function(x) {
        all(
          x$measure_value[x$measure == "stars"] >= 2 &
            x$measure_value[x$measure == "stars"] <= 5
        )
      },
      label = "stars stay in the industry 2-5 range"
    ) |>
    pointblank::specially(
      fn = function(x) {
        ratings <- x$measure_value[x$measure == "rating"]
        all(ratings > 0 & ratings <= 1.2)
      },
      label = "ratings stay in the composite range"
    ) |>
    pointblank::specially(
      fn = function(x) {
        all(vapply(
          names(expected),
          function(ev) {
            sum(x$evaluator == ev) == unname(expected[ev])
          },
          logical(1)
        ))
      },
      label = "row counts tie to the sources (unmatched combine rows excluded)"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "fact_assessment", stop_on_fail)
}

#' Contract for the concept dimension
#'
#' Validates `build_dimension_concept()` output: one row per `(scheme, code)`,
#' every label present except the single observed-but-undocumented roster
#' status `E01`, the season statistics' `broader` resolving to a
#' `statistic_phase` row, and the expected schemes all present.
#'
#' @param concepts Output of `build_dimension_concept()`.
#' @param stop_on_fail Abort on failure? `FALSE` records the result for the
#'   audit log instead (the `ok_*` target pattern).
#' @return A pointblank agent.
#' @family contracts
#' @export
#' @examples
#' \dontrun{
#' concepts <- build_dimension_concept(
#'   load_fixture("play_types"),
#'   load_fixture("play_stat_types"),
#'   stat_taxonomy()
#' )
#' pointblank::all_passed(contract_dimension_concept(concepts, stop_on_fail = FALSE))
#' }
contract_dimension_concept <- function(concepts, stop_on_fail = TRUE) {
  rlang::check_installed(
    "pointblank",
    reason = "to run the concept data contract."
  )
  concepts <- dplyr::collect(concepts)
  agent <- pointblank::create_agent(concepts, label = "dimension_concept") |>
    pointblank::col_exists(c(
      "scheme",
      "code",
      "notation",
      "label",
      "broader",
      "definition",
      "source"
    )) |>
    pointblank::col_vals_not_null(pointblank::vars(scheme, code, source)) |>
    pointblank::rows_distinct(pointblank::vars(scheme, code)) |>
    pointblank::col_vals_in_set(
      "scheme",
      c(
        "college_football_data_play_type",
        "college_football_data_play_statistic_type",
        "season_statistic",
        "statistic_phase",
        "conference_tier",
        "position_group",
        "position_code",
        "membership_role",
        "national_football_league_roster_status"
      )
    ) |>
    pointblank::specially(
      fn = function(x) {
        all(x$label[!is.na(x$label)] != "")
      },
      label = "labels are non-blank where present"
    ) |>
    pointblank::specially(
      fn = function(x) {
        unlabeled <- x[is.na(x$label), ]
        nrow(unlabeled) == 1L &&
          unlabeled$code == "E01" &&
          unlabeled$scheme == "national_football_league_roster_status"
      },
      label = "the only unlabeled code is the undocumented status E01"
    ) |>
    pointblank::specially(
      fn = function(x) {
        stats <- x[x$scheme == "season_statistic", ]
        phases <- x$code[x$scheme == "statistic_phase"]
        all(stats$broader %in% phases)
      },
      label = "season statistics resolve their phase inside the table"
    ) |>
    pointblank::interrogate()
  enforce_contract(agent, "dimension_concept", stop_on_fail)
}
