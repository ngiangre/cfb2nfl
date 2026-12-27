# The builders take lazy tables; these helpers run them on small data frames.
run_exits <- function(roster, picks, udfa = character()) {
  outcomes <- tibble::tibble(
    playerId = c("0", udfa),
    outcome_signed_undrafted_free_agent_next_draft = c(
      FALSE,
      rep(TRUE, length(udfa))
    )
  )
  compute_derived(
    build_exit_cohort,
    roster = roster,
    picks = picks,
    outcomes = outcomes
  )
}

# Fact-shaped tables from simple per-test specs: `games` has one row per game
# (homeTeam ... awayPoints), `tiers` (season, conference, tier), `stat_players`
# (playerId, season, team) and `coaches` (school, season, srs, sp_overall).
run_team_season <- function(f) {
  conferences <- unique(f$tiers$conference)
  org <- tibble::tibble(
    organization_key = paste0("c", seq_along(conferences)),
    organization_name = conferences
  )
  n <- nrow(f$games)
  game <- tibble::tibble(
    game_identifier = seq_len(n),
    season = f$games$season,
    completed = f$games$completed
  )
  team_game <- dplyr::bind_rows(
    tibble::tibble(
      game_identifier = seq_len(n),
      side = "home",
      recorded_team_name = f$games$homeTeam,
      recorded_conference = f$games$homeConference,
      recorded_classification = f$games$homeClassification,
      points = f$games$homePoints
    ),
    tibble::tibble(
      game_identifier = seq_len(n),
      side = "away",
      recorded_team_name = f$games$awayTeam,
      recorded_conference = f$games$awayConference,
      recorded_classification = f$games$awayClassification,
      points = f$games$awayPoints
    )
  )
  tier_rows <- tibble::tibble(
    conference_organization_key = org$organization_key[match(
      f$tiers$conference,
      org$organization_name
    )],
    season = f$tiers$season,
    tier = f$tiers$tier
  )
  coach_rows <- tibble::tibble(
    organization_key = NA_character_,
    role = "college_head_coach",
    team_name = f$coaches$school,
    school_name = f$coaches$school,
    season = f$coaches$season,
    simple_rating_system = as.double(f$coaches$srs),
    sp_plus_overall = as.double(f$coaches$sp_overall)
  )
  stats <- tibble::tibble(
    league = "college_football_data",
    season = f$player_season$season,
    identifier_value = f$player_season$playerId,
    recorded_team_name = f$player_season$team
  )
  compute_derived(
    build_team_season,
    roster = f$roster,
    fact_membership_season = coach_rows,
    dimension_organization = org,
    statistic_player_season = stats,
    fact_game = game,
    fact_team_game = team_game,
    fact_organization_membership = tier_rows
  ) |>
    dplyr::arrange(.data$season, .data$team)
}
