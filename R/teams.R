# Team- and conference-grain derived tables (plans/conferences-teams.md).
# A draftee is credited to the team of their final roster season before the
# draft (decision 0033); rates divide by players whose college career ended
# at that team, so offensive linemen (who have almost no stat lines) count.

#' Most frequent non-missing value
#'
#' Ties go to the alphabetically first value. Used by [team_record()]
#' for the one team-season `games` lists under two conferences.
#'
#' @param x A character vector.
#' @return A single string, or `NA` when `x` has no non-missing value.
#' @family features stage
#' @keywords internal
#' @examples
#' \dontrun{
#' mode_chr(c("SEC", "Sun Belt", "SEC", NA))
#' mode_chr(c("Big 12", "Pac-12"))
#' mode_chr(NA_character_)
#' }
mode_chr <- function(x) {
  x <- x[!is.na(x)]
  if (length(x) == 0L) {
    return(NA_character_)
  }
  tab <- table(x)
  names(tab)[tab == max(tab)][1L]
}

#' Season win-loss record for every team in the games table
#'
#' Stacks home and away sides so every team that appears in `games` (all
#' divisions) gets one row per season. Conference and classification come
#' from every listed game; the record counts completed games with scores
#' only, so an in-progress season has a partial record. A tie counts as half
#' a win in `win_pct`.
#'
#' @param games Cleaned games ([clean_games()]).
#' @return One row per `(season, team)`: `conference`, `classification`,
#'   `games_played`, `wins`, `losses`, `ties`, `win_pct`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' team_record(load_fixture("games"))[c(
#'   "season",
#'   "team",
#'   "games_played",
#'   "wins",
#'   "losses",
#'   "win_pct"
#' )]
#' }
team_record <- function(games) {
  check_columns(
    games,
    c(
      "season",
      "completed",
      "homeTeam",
      "homeConference",
      "homeClassification",
      "homePoints",
      "awayTeam",
      "awayConference",
      "awayClassification",
      "awayPoints"
    )
  )
  side <- function(team, conf, class, pf, pa) {
    tibble::tibble(
      season = games$season,
      team = games[[team]],
      conference = games[[conf]],
      classification = games[[class]],
      done = games$completed & !is.na(games[[pf]]) & !is.na(games[[pa]]),
      pf = games[[pf]],
      pa = games[[pa]]
    )
  }
  dplyr::bind_rows(
    side(
      "homeTeam",
      "homeConference",
      "homeClassification",
      "homePoints",
      "awayPoints"
    ),
    side(
      "awayTeam",
      "awayConference",
      "awayClassification",
      "awayPoints",
      "homePoints"
    )
  ) |>
    dplyr::group_by(.data$season, .data$team) |>
    dplyr::summarise(
      conference = mode_chr(.data$conference),
      classification = mode_chr(.data$classification),
      games_played = sum(.data$done),
      wins = sum(.data$done & .data$pf > .data$pa),
      losses = sum(.data$done & .data$pf < .data$pa),
      ties = sum(.data$done & .data$pf == .data$pa),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      dplyr::across(c("games_played", "wins", "losses", "ties"), as.integer),
      win_pct = dplyr::if_else(
        .data$games_played > 0L,
        (.data$wins + 0.5 * .data$ties) / .data$games_played,
        NA_real_
      )
    )
}

#' Build the team-season table
#'
#' One row per team per season across every division: conference and tier,
#' win-loss record, FBS ratings (SRS, SP+ from the head-coach rows), roster
#' size, and how many players carry a stat line. The universe is every team in
#' `fact_game` plus any roster team without games, so the landscape counts
#' teams that played, not only teams with stats. Conferences missing from the
#' tier lookup (Division II/III and others that never appear in player stats)
#' fall back to tier 1 when the team is not FBS. Roster-only team-seasons
#' (no games) borrow conference and classification from the nearest season.
#'
#' One dbplyr implementation (decision 0081): the pipeline runs it with
#' [compute_derived()] and the DuckDB view renders it with
#' [dbplyr::sql_render()]. Every argument is a lazy table.
#'
#' @param roster The enrolled roster ([build_roster_enrolled()]).
#' @param fact_membership_season Season membership fact (head-coach rows carry
#'   the ratings).
#' @param dimension_organization Organization dimension.
#' @param college_stat_lines College player-season stat lines with `playerId`,
#'   `season` and `team` (the pipeline passes `player_stats`, so no NFL table
#'   is upstream).
#' @param fact_game Game fact.
#' @param fact_team_game Team-in-game fact.
#' @param fact_organization_membership Conference membership fact (the tier
#'   lookup).
#' @return A lazy table with one row per `(team, season)` (unordered; sort
#'   after collecting).
#'   `conference_filled` is TRUE where the conference came from the team's
#'   nearest season with games.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' compute_derived(
#'   build_team_season,
#'   roster = load_fixture("roster"),
#'   fact_membership_season = load_fixture("fact_membership_season"),
#'   dimension_organization = load_fixture("dimension_organization"),
#'   college_stat_lines = load_fixture("player_stats"),
#'   fact_game = load_fixture("fact_game"),
#'   fact_team_game = load_fixture("fact_team_game"),
#'   fact_organization_membership = load_fixture("fact_organization_membership")
#' )
#' }
build_team_season <- function(
  roster,
  fact_membership_season,
  dimension_organization,
  college_stat_lines,
  fact_game,
  fact_team_game,
  fact_organization_membership
) {
  check_columns(roster, c("playerId", "season", "team"))
  check_columns(
    fact_membership_season,
    c(
      "role",
      "season",
      "organization_key",
      "team_name",
      "school_name",
      "simple_rating_system",
      "sp_plus_overall"
    )
  )
  check_columns(
    dimension_organization,
    c("organization_key", "organization_name")
  )
  check_columns(college_stat_lines, c("playerId", "season", "team"))
  check_columns(fact_game, c("game_identifier", "season", "completed"))
  check_columns(
    fact_team_game,
    c(
      "game_identifier",
      "side",
      "recorded_team_name",
      "recorded_conference",
      "recorded_classification",
      "points"
    )
  )
  check_columns(
    fact_organization_membership,
    c("season", "tier", "conference_organization_key")
  )
  organization <- dimension_organization |>
    dplyr::select("organization_key", "organization_name")

  tiers <- fact_organization_membership |>
    dplyr::filter(!is.na(.data$tier)) |>
    dplyr::inner_join(
      dplyr::rename(
        organization,
        conference_organization_key = "organization_key",
        conference = "organization_name"
      ),
      by = "conference_organization_key"
    ) |>
    dplyr::transmute(
      season = as.integer(.data$season),
      .data$conference,
      tier0 = as.integer(.data$tier)
    ) |>
    dplyr::distinct()

  # Mid-season coaching changes repeat a (school, season); ratings are team
  # properties, so min() takes the one non-missing value.
  rating <- fact_membership_season |>
    dplyr::filter(.data$role == "college_head_coach") |>
    dplyr::left_join(organization, by = "organization_key") |>
    dplyr::transmute(
      team = dplyr::coalesce(
        .data$team_name,
        .data$school_name,
        .data$organization_name
      ),
      season = as.integer(.data$season),
      srs = .data$simple_rating_system,
      sp_overall = .data$sp_plus_overall
    ) |>
    dplyr::group_by(.data$team, .data$season) |>
    dplyr::summarise(
      srs = min(.data$srs, na.rm = TRUE),
      sp_overall = min(.data$sp_overall, na.rm = TRUE),
      .groups = "drop"
    )

  side <- function(which) {
    fact_team_game |>
      dplyr::filter(.data$side == .env$which) |>
      dplyr::select(
        "game_identifier",
        team = "recorded_team_name",
        conference = "recorded_conference",
        classification = "recorded_classification",
        points = "points"
      )
  }
  games <- fact_game |>
    dplyr::select("game_identifier", "season", "completed") |>
    dplyr::left_join(side("home"), by = "game_identifier") |>
    dplyr::left_join(
      dplyr::rename_with(side("away"), \(x) paste0("opp_", x), -1L),
      by = "game_identifier"
    )
  # A team's side of each game, home and away stacked.
  sides <- dplyr::union_all(
    games |>
      dplyr::transmute(
        season = as.integer(.data$season),
        .data$team,
        .data$conference,
        .data$classification,
        pf = .data$points,
        pa = .data$opp_points,
        done = dplyr::coalesce(.data$completed, FALSE) &
          !is.na(.data$points) &
          !is.na(.data$opp_points)
      ),
    games |>
      dplyr::transmute(
        season = as.integer(.data$season),
        team = .data$opp_team,
        conference = .data$opp_conference,
        classification = .data$opp_classification,
        pf = .data$opp_points,
        pa = .data$points,
        done = dplyr::coalesce(.data$completed, FALSE) &
          !is.na(.data$points) &
          !is.na(.data$opp_points)
      )
  )

  # Most frequent non-missing value per team-season, ties to the first by name.
  mode_by_team_season <- function(column) {
    column <- rlang::sym(column)
    sides |>
      dplyr::filter(!is.na(!!column)) |>
      dplyr::count(.data$season, .data$team, !!column) |>
      dplyr::group_by(.data$season, .data$team) |>
      dbplyr::window_order(dplyr::desc(.data$n), !!column) |>
      dplyr::mutate(rank = dplyr::row_number()) |>
      dplyr::filter(.data$rank == 1L) |>
      dplyr::ungroup() |>
      dplyr::select("season", "team", !!column)
  }
  record <- sides |>
    dplyr::select("season", "team", "pf", "pa", "done") |>
    dplyr::left_join(
      mode_by_team_season("conference"),
      by = c("season", "team"),
      na_matches = "na"
    ) |>
    dplyr::left_join(
      mode_by_team_season("classification"),
      by = c("season", "team"),
      na_matches = "na"
    ) |>
    dplyr::group_by(
      .data$season,
      .data$team,
      .data$conference,
      .data$classification
    ) |>
    dplyr::summarise(
      games_played = as.integer(sum(
        dplyr::if_else(.data$done, 1L, 0L),
        na.rm = TRUE
      )),
      wins = as.integer(sum(
        dplyr::if_else(
          .data$done & .data$pf > .data$pa,
          1L,
          0L
        ),
        na.rm = TRUE
      )),
      losses = as.integer(sum(
        dplyr::if_else(
          .data$done & .data$pf < .data$pa,
          1L,
          0L
        ),
        na.rm = TRUE
      )),
      ties = as.integer(sum(
        dplyr::if_else(
          .data$done & .data$pf == .data$pa,
          1L,
          0L
        ),
        na.rm = TRUE
      )),
      .groups = "drop"
    )

  roster_size <- roster |>
    dplyr::filter(!is.na(.data$team)) |>
    dplyr::group_by(.data$season, .data$team) |>
    dplyr::summarise(
      n_roster = as.integer(dplyr::n_distinct(.data$playerId)),
      .groups = "drop"
    )
  stat_players <- college_stat_lines |>
    dplyr::group_by(season = as.integer(.data$season), team = .data$team) |>
    dplyr::summarise(
      n_stat_players = as.integer(dplyr::n_distinct(.data$playerId)),
      .groups = "drop"
    )

  record |>
    dplyr::full_join(
      roster_size,
      by = c("season", "team"),
      na_matches = "na"
    ) |>
    dplyr::mutate(
      filled = is.na(.data$conference) &
        dplyr::coalesce(.data$games_played, 0L) == 0L,
      conf_near = .data$conference,
      class_near = .data$classification
    ) |>
    # Previous non-missing value, else the next one.
    dplyr::group_by(.data$team) |>
    dbplyr::window_order(.data$season) |>
    tidyr::fill("conf_near", "class_near", .direction = "downup") |>
    dplyr::ungroup() |>
    dplyr::transmute(
      .data$team,
      .data$season,
      conference = dplyr::if_else(
        .data$filled,
        .data$conf_near,
        .data$conference
      ),
      classification = dplyr::if_else(
        .data$filled,
        .data$class_near,
        .data$classification
      ),
      .data$filled,
      games_played = dplyr::coalesce(.data$games_played, 0L),
      wins = dplyr::coalesce(.data$wins, 0L),
      losses = dplyr::coalesce(.data$losses, 0L),
      ties = dplyr::coalesce(.data$ties, 0L),
      n_roster = dplyr::coalesce(.data$n_roster, 0L),
      win_pct = dplyr::if_else(
        dplyr::coalesce(.data$games_played, 0L) > 0L,
        (dplyr::coalesce(.data$wins, 0L) +
          0.5 * dplyr::coalesce(.data$ties, 0L)) /
          .data$games_played,
        NA_real_
      )
    ) |>
    dplyr::left_join(
      stat_players,
      by = c("season", "team"),
      na_matches = "na"
    ) |>
    dplyr::left_join(rating, by = c("season", "team"), na_matches = "na") |>
    dplyr::left_join(tiers, by = c("season", "conference")) |>
    dplyr::mutate(
      conference_filled = .data$filled & !is.na(.data$conference),
      n_stat_players = dplyr::coalesce(.data$n_stat_players, 0L),
      # Notre Dame plays as an independent but is a Power program (decision
      # 0003); other non-FBS teams missing from the lookup fall to tier 1.
      tier = dplyr::case_when(
        .data$team == "Notre Dame" &
          .data$conference == "FBS Independents" ~ 3L,
        is.na(.data$tier0) &
          ((!is.na(.data$classification) & .data$classification != "fbs") |
            (is.na(.data$classification) & .data$games_played > 0L)) ~ 1L,
        .default = .data$tier0
      ),
      tier_label = dplyr::case_when(
        .data$tier == 1L ~ "FCS and below",
        .data$tier == 2L ~ "Group of 5",
        .data$tier == 3L ~ "Power"
      ),
      has_stat_lines = .data$n_stat_players > 0L
    ) |>
    dplyr::select(
      "team",
      "season",
      "conference",
      "classification",
      "conference_filled",
      "tier",
      "tier_label",
      "games_played",
      "wins",
      "losses",
      "ties",
      "win_pct",
      "srs",
      "sp_overall",
      "n_roster",
      "n_stat_players",
      "has_stat_lines"
    )
}

#' Each player's college exit: the team that gets credit and the outcome
#'
#' A drafted player is credited to the team of their final roster season
#' before the draft year (one pick per player: the most recent pick inside
#' `draft_window`, decision 0011, since CFBD ids are reused by decades-old
#' picks);
#' an undrafted player to their final roster season, feeding the next draft
#' class. Undrafted players still on the latest roster are excluded (their
#' outcome is not yet known). "Eligible" is a roster-based proxy for the NFL's
#' three-years-out-of-high-school rule: three or more roster seasons, or
#' drafted, or signed as a UDFA. The proxy is left-truncated for players whose
#' careers began before the 2010 roster window, so use draft classes 2014 and
#' later for rates. Roster coverage jumps (2022 lists 307 teams versus about
#' 225 earlier) create one-season listings that look like exits.
#'
#' One dbplyr implementation (decision 0081), like [build_team_season()].
#'
#' @param roster Lazy roster with `playerId`, `season`, `team`, `position`.
#' @param picks Lazy picks with `playerId`, `year`, `round`.
#' @param outcomes Lazy outcomes; its UDFA signings count as eligible.
#' @param draft_window Plausible draft years; picks outside it are ignored.
#' @param max_span Longest plausible career in seasons; ids that span more are
#'   recycled ([reused_players()]) and excluded.
#' @return A lazy table, unordered, with one row per player: `playerId`, `team`,
#'   `last_season`, `first_season`, `seasons`, `position`, `position_group`,
#'   `draft_class`, `drafted`, `draft_round`, `undrafted_free_agent`,
#'   `eligible`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' exits <- compute_derived(
#'   build_exit_cohort,
#'   roster = load_fixture("roster"),
#'   picks = load_fixture("picks"),
#'   outcomes = load_fixture("outcomes")
#' )
#' # Players still in college have no exit yet.
#' exits[c("playerId", "team", "last_season", "drafted", "eligible")]
#' }
build_exit_cohort <- function(
  roster,
  picks,
  outcomes,
  draft_window = 2010:2027,
  max_span = 7L
) {
  check_columns(roster, c("playerId", "season", "team", "position"))
  check_columns(picks, c("playerId", "year", "round"))
  check_columns(
    outcomes,
    c("playerId", "outcome_signed_undrafted_free_agent_next_draft")
  )
  stopifnot(is.numeric(draft_window), is.numeric(max_span))
  reused <- reused_players(roster, max_span)
  signed <- outcomes |>
    dplyr::filter(.data$outcome_signed_undrafted_free_agent_next_draft) |>
    dplyr::distinct(.data$playerId) |>
    dplyr::mutate(signed = TRUE)
  pick <- picks |>
    dplyr::filter(!is.na(.data$playerId), .data$year %in% .env$draft_window) |>
    dplyr::anti_join(reused, by = "playerId") |>
    dplyr::group_by(.data$playerId) |>
    dbplyr::window_order(dplyr::desc(.data$year), .data$round) |>
    dplyr::mutate(rank = dplyr::row_number()) |>
    dplyr::filter(.data$rank == 1L) |>
    dplyr::ungroup() |>
    dplyr::select("playerId", draft_year = "year", draft_round = "round")

  roster |>
    dplyr::mutate(last_roster_season = max(.data$season, na.rm = TRUE)) |>
    dplyr::filter(!is.na(.data$team)) |>
    dplyr::anti_join(reused, by = "playerId") |>
    # One team per player-season; alphabetical tie-break for the rare
    # same-season duplicate.
    dplyr::group_by(.data$playerId, .data$season) |>
    dbplyr::window_order(.data$team, .data$position) |>
    dplyr::mutate(rank = dplyr::row_number()) |>
    dplyr::filter(.data$rank == 1L) |>
    dplyr::ungroup() |>
    dplyr::left_join(pick, by = "playerId") |>
    dplyr::filter(is.na(.data$draft_year) | .data$season < .data$draft_year) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::mutate(
      seasons = as.integer(dplyr::n()),
      first_season = min(.data$season, na.rm = TRUE)
    ) |>
    dbplyr::window_order(dplyr::desc(.data$season)) |>
    dplyr::mutate(rank = dplyr::row_number()) |>
    dplyr::filter(.data$rank == 1L) |>
    dplyr::ungroup() |>
    dplyr::left_join(signed, by = "playerId") |>
    dplyr::mutate(
      last_season = .data$season,
      drafted = !is.na(.data$draft_year),
      undrafted_free_agent = is.na(.data$draft_year) & !is.na(.data$signed),
      draft_class = dplyr::if_else(
        !is.na(.data$draft_year),
        .data$draft_year,
        .data$season + 1L
      ),
      eligible = !is.na(.data$draft_year) |
        !is.na(.data$signed) |
        .data$seasons >= 3L,
      position_group = !!position_group_case(position)
    ) |>
    dplyr::filter(
      .data$drafted | .data$last_season < .data$last_roster_season
    ) |>
    dplyr::select(
      "playerId",
      "team",
      "last_season",
      "first_season",
      "seasons",
      "position",
      "position_group",
      "draft_class",
      "drafted",
      "draft_round",
      "undrafted_free_agent",
      "eligible"
    )
}

#' Draft output per team, final college season, and position group
#'
#' Aggregates [build_exit_cohort()] to the team whose roster the player left, in
#' the season they left it, with that season's conference and tier from
#' [build_team_season()]. Rates are `n_drafted / n_eligible`. One dbplyr
#' implementation (decision 0081).
#'
#' @param exits Lazy output of [build_exit_cohort()].
#' @param team_season Lazy output of [build_team_season()].
#' @return A lazy table, one row per `(team, season, position_group)` where a
#'   player's college career ended, with the team's conference and tier and the
#'   counts `n_exits`, `n_eligible`, `n_drafted`, `n_round1` and `n_udfa`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' compute_derived(
#'   build_team_draft,
#'   exits = load_fixture("exits"),
#'   team_season = load_fixture("team_season")
#' )
#' }
build_team_draft <- function(exits, team_season) {
  check_columns(
    exits,
    c(
      "team",
      "last_season",
      "position_group",
      "eligible",
      "drafted",
      "draft_round",
      "undrafted_free_agent"
    )
  )
  check_columns(
    team_season,
    c("team", "season", "conference", "tier", "tier_label")
  )
  count_if <- function(condition) {
    rlang::expr(as.integer(sum(
      dplyr::if_else(!!condition, 1L, 0L),
      na.rm = TRUE
    )))
  }
  exits |>
    dplyr::group_by(
      .data$team,
      season = .data$last_season,
      .data$position_group
    ) |>
    dplyr::summarise(
      n_exits = as.integer(dplyr::n()),
      n_eligible = !!count_if(quote(eligible)),
      n_drafted = !!count_if(quote(drafted)),
      n_round1 = !!count_if(quote(dplyr::coalesce(draft_round, 0L) == 1L)),
      n_udfa = !!count_if(quote(undrafted_free_agent)),
      .groups = "drop"
    ) |>
    dplyr::left_join(
      dplyr::select(
        team_season,
        "team",
        "season",
        "conference",
        "tier",
        "tier_label"
      ),
      by = c("team", "season")
    ) |>
    dplyr::relocate("conference", "tier", "tier_label", .after = "season") |>
    dplyr::arrange(.data$team, .data$season, .data$position_group)
}
