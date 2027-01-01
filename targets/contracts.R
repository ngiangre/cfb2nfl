# Contract targets (decision 0023, F30 close-out): one `ok_<id>` target per
# contract, expanded from this table by tar_map() instead of 75 hand-written
# tar_target() calls. Each entry is the target's command; the targets package
# reads its dependencies from the symbols in it. `contract_gate` aborts the
# run when any result is FALSE (NA, a step without a contract, is not a
# failure). Sourced by _targets.R, so the objects below land there.

contract_commands <- list(
  picks = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(picks, source_spec_list$picks, stop_on_fail = FALSE)
      )
    }
  ),
  player_stats = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          player_stats,
          source_spec_list$player_stats,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  player_season = quote(
    pointblank::all_passed(
      contract_player_season(player_season, stop_on_fail = FALSE)
    )
  ),
  coaches = quote(
    pointblank::all_passed(
      contract_coaches(
        membership_coaches(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  roster = quote(
    pointblank::all_passed(
      contract_roster(
        membership_roster(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  recruiting = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          recruiting,
          source_spec_list$recruiting,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  season_coverage = quote(
    pointblank::all_passed(
      contract_season_coverage(
        list(
          player_stats = player_stats$season,
          roster = membership_roster(
            fact_membership_season,
            dimension_organization
          )$season,
          recruiting = recruiting$hs_class,
          games = fact_game$season,
          game_team_stats = game_team_stats$season,
          game_player_stats = distinct_values(game_player_stats, "season"),
          plays = distinct_values(fact_play, "season"),
          nfl_pbp = distinct_values(nfl_pbp, "season"),
          nfl_snap_counts = nfl_snap_counts$season,
          nfl_rosters_weekly = membership_nfl_roster_weekly(
            fact_membership_week
          )$season,
          nfl_participation = distinct_values(nfl_participation, "season"),
          statistic_player_play = distinct_values(
            statistic_player_play,
            "season"
          ),
          statistic_team_game = statistic_team_game$season,
          statistic_player_game = distinct_values(
            statistic_player_game,
            "season"
          ),
          statistic_player_season = statistic_player_season$season,
          statistic_team_season = statistic_team_season$season
        ),
        required = c(
          required_seasons(c(
            "player_stats",
            "roster",
            "recruiting",
            "games",
            "game_team_stats",
            "game_player_stats",
            "plays"
          )),
          required_seasons(
            c("nfl_pbp", "nfl_snap_counts", "nfl_rosters_weekly"),
            min_season = nfl_play_min_season
          ),
          # nflverse publishes participation some time after a season ends,
          # so the last completed season may not be there yet.
          list(
            nfl_participation = seq.int(
              nfl_play_min_season,
              refresh_season_for("nfl_participation") - 2L
            )
          )
        ),
        stop_on_fail = FALSE
      )
    )
  ),
  teams = quote(
    {
      dict_files
      pointblank::all_passed(contract_schema(
        teams,
        source_spec_list$teams,
        stop_on_fail = FALSE
      )) &&
        pointblank::all_passed(
          contract_team_coverage(teams, player_season, stop_on_fail = FALSE)
        )
    }
  ),
  game_team_stats = quote(
    pointblank::all_passed(
      contract_game_team_stats(game_team_stats, stop_on_fail = FALSE)
    )
  ),
  game_player_stats = quote(
    pointblank::all_passed(
      contract_game_player_stats(game_player_stats, stop_on_fail = FALSE)
    )
  ),
  play_types = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          play_types,
          source_spec_list$play_types,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  play_stat_types = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          play_stat_types,
          source_spec_list$play_stat_types,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  fact_game = quote(
    pointblank::all_passed(
      contract_fact_game(
        fact_game,
        fact_team_game,
        dimension_season,
        stop_on_fail = FALSE
      )
    )
  ),
  fact_team_game = quote(
    pointblank::all_passed(
      contract_fact_team_game(
        fact_team_game,
        fact_game,
        dimension_organization,
        stop_on_fail = FALSE
      )
    )
  ),
  fact_play = quote(
    pointblank::all_passed(
      contract_fact_play(
        fact_play,
        fact_game,
        fact_team_game,
        cover_weeks = TRUE,
        stop_on_fail = FALSE
      )
    )
  ),
  play_stats = quote(
    pointblank::all_passed(
      contract_play_stats(
        play_stats,
        fact_play,
        membership_roster(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  statistic_player_play = quote(
    pointblank::all_passed(contract_statistic_player_play(
      statistic_player_play,
      fact_play,
      play_stat_types,
      membership_roster(fact_membership_season, dimension_organization),
      stop_on_fail = FALSE
    ))
  ),
  statistic_player_game = quote(
    pointblank::all_passed(contract_statistic_player_game(
      statistic_player_game,
      fact_game,
      membership_roster(fact_membership_season, dimension_organization),
      stop_on_fail = FALSE
    ))
  ),
  statistic_team_game = quote(
    pointblank::all_passed(contract_statistic_team_game(
      statistic_team_game,
      fact_game,
      stop_on_fail = FALSE
    ))
  ),
  statistic_player_season = quote(
    pointblank::all_passed(contract_statistic_player_season(
      statistic_player_season,
      membership_roster(fact_membership_season, dimension_organization),
      stop_on_fail = FALSE
    ))
  ),
  statistic_team_season = quote(
    pointblank::all_passed(contract_statistic_team_season(
      statistic_team_season,
      dimension_organization,
      stop_on_fail = FALSE
    ))
  ),
  statistic_player_career = quote(
    pointblank::all_passed(contract_statistic_player_career(
      statistic_player_career,
      stop_on_fail = FALSE
    ))
  ),
  fact_assessment = quote(
    pointblank::all_passed(contract_fact_assessment(
      fact_assessment,
      recruiting,
      combine,
      picks,
      stop_on_fail = FALSE
    ))
  ),
  player_game = quote(
    pointblank::all_passed(
      contract_player_game(
        player_game,
        statistic_player_game,
        games_joined,
        stop_on_fail = FALSE
      )
    )
  ),
  player_usage = quote(
    pointblank::all_passed(
      contract_player_usage(
        player_usage,
        player_game,
        games_joined,
        stop_on_fail = FALSE
      )
    )
  ),
  tiers = quote(
    pointblank::all_passed(
      contract_conference_tiers(
        tiers,
        statistic_player_season,
        stop_on_fail = FALSE
      )$coverage
    )
  ),
  nfl_draft_picks = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          nfl_draft_picks,
          source_spec_list$nfl_draft_picks,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  nfl_rosters = quote(
    pointblank::all_passed(
      contract_nfl_rosters(
        membership_nfl_roster(fact_membership_season),
        stop_on_fail = FALSE
      )
    )
  ),
  nfl_player_stats = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          nfl_player_stats,
          source_spec_list$nfl_player_stats,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  nfl_pbp = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          nfl_pbp,
          source_spec_list$nfl_pbp,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  nfl_participation = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          nfl_participation,
          source_spec_list$nfl_participation,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  nfl_snap_counts = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          nfl_snap_counts,
          source_spec_list$nfl_snap_counts,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  nfl_rosters_weekly = quote(
    {
      dict_files
      pointblank::all_passed(
        contract_schema(
          membership_nfl_roster_weekly(fact_membership_week),
          source_spec_list$nfl_rosters_weekly,
          stop_on_fail = FALSE
        )
      )
    }
  ),
  nfl_bridge = quote(
    pointblank::all_passed(
      contract_nfl_bridge(
        outcomes,
        membership_nfl_roster_weekly(fact_membership_week),
        nfl_snap_counts,
        nfl_players,
        stop_on_fail = FALSE
      )
    )
  ),
  combine = quote(
    {
      dict_files
      # A refresh must keep every ingested invitee (no row lost in the link).
      pointblank::all_passed(
        contract_schema(combine, source_spec_list$combine, stop_on_fail = FALSE)
      ) &&
        (!refresh$enabled || nrow(combine) == nrow(raw_combine))
    }
  ),
  nfl_link = quote(
    pointblank::all_passed(
      contract_nfl_link(picks_nfl, picks, stop_on_fail = FALSE)
    )
  ),
  career = quote(
    pointblank::all_passed(
      contract_career_summary(career, stop_on_fail = FALSE)
    )
  ),
  position_path = quote(
    pointblank::all_passed(
      {
        position_counts <- build_position_universe_counts(
          membership_roster(fact_membership_season, dimension_organization),
          picks_nfl,
          reused,
          recruiting
        )
        contract_position_path(
          position_path,
          n_universe = position_counts$n_universe,
          n_picks_universe = position_counts$n_picks_universe,
          n_recruits_universe = position_counts$n_recruits_universe,
          stop_on_fail = FALSE
        )
      }
    )
  ),
  position_mapping = quote(
    pointblank::all_passed(
      contract_position_mapping(
        list(
          recruiting = recruiting$recruit_position,
          roster = membership_roster(
            fact_membership_season,
            dimension_organization
          )$position,
          picks = picks$position,
          nfl_draft = nfl_draft_picks$position,
          nfl_roster = membership_nfl_roster(fact_membership_season)$position
        ),
        stop_on_fail = FALSE
      )
    )
  ),
  stat_taxonomy = quote(
    pointblank::all_passed(
      contract_stat_taxonomy(
        statistic_player_season,
        stat_taxonomy_tbl,
        stop_on_fail = FALSE
      )$coverage
    )
  ),
  outcomes = quote(
    pointblank::all_passed(
      contract_outcomes(
        outcomes,
        ps_pop,
        picks_nfl,
        nfl_draft_picks,
        roster = roster_enrolled,
        career = career,
        declarations = declarations_linked,
        id_links = transfer_links,
        stop_on_fail = FALSE
      )
    )
  ),
  transfer_links = quote(
    pointblank::all_passed(
      contract_transfer_links(
        transfer_links,
        outcomes_unlinked,
        picks = picks,
        stop_on_fail = FALSE
      )
    )
  ),
  dimension_identifier = quote(
    pointblank::all_passed(
      contract_dimension_identifier(
        dimension_identifier,
        transfer_links = transfer_links,
        stop_on_fail = FALSE
      )
    )
  ),
  dimension_person = quote(
    pointblank::all_passed(
      contract_dimension_person(
        dimension_person,
        dimension_identifier,
        stop_on_fail = FALSE
      )
    )
  ),
  dimension_concept = quote(
    pointblank::all_passed(
      contract_dimension_concept(
        dimension_concept,
        stop_on_fail = FALSE
      )
    )
  ),
  fact_draft_selection = quote(
    pointblank::all_passed(
      contract_fact_draft_selection(
        fact_draft_selection,
        picks,
        dimension_person,
        stop_on_fail = FALSE
      )
    )
  ),
  dimension_place = quote(
    pointblank::all_passed(
      contract_dimension_place(dimension_place, stop_on_fail = FALSE)
    )
  ),
  dimension_organization = quote(
    pointblank::all_passed(
      contract_dimension_organization(
        dimension_organization,
        dimension_place,
        stop_on_fail = FALSE
      )
    )
  ),
  dimension_season = quote(
    pointblank::all_passed(
      contract_dimension_season(
        dimension_season,
        required = list(
          college = min(tiers$season):current_season(),
          national_football_league = min(nfl_season_values):max(
            nfl_season_values
          )
        ),
        stop_on_fail = FALSE
      )
    )
  ),
  fact_organization_membership = quote(
    pointblank::all_passed(
      contract_fact_organization_membership(
        fact_organization_membership,
        dimension_organization,
        last_season = last_complete_cfb_season(),
        first_season = min(tiers$season),
        stop_on_fail = FALSE
      )
    )
  ),
  fact_membership_season = quote(
    pointblank::all_passed(
      contract_fact_membership_season(
        fact_membership_season,
        dimension_organization,
        stop_on_fail = FALSE
      )
    )
  ),
  fact_membership_week = quote(
    pointblank::all_passed(
      contract_fact_membership_week(
        fact_membership_week,
        dimension_organization,
        stop_on_fail = FALSE
      )
    )
  ),
  semantic_model = quote(
    pointblank::all_passed(
      contract_semantic_model(read_semantic_model(), stop_on_fail = FALSE)
    )
  ),
  foreign_keys = quote(
    (\() {
      con <- open_duckdb(duckdb_file, read_only = TRUE)
      pointblank::all_passed(contract_foreign_keys(
        con,
        read_semantic_model(),
        queries = readLines(file.path(
          "tests",
          "testthat",
          "fixtures",
          "data-model-queries-2026-12-03.sql"
        )),
        stop_on_fail = FALSE
      ))
    })()
  ),
  team_season = quote(
    pointblank::all_passed(
      contract_team_season(team_season, stop_on_fail = FALSE)
    )
  ),
  team_draft = quote(
    pointblank::all_passed(
      contract_team_draft(
        team_draft,
        exits,
        picks,
        reused,
        stop_on_fail = FALSE
      )
    )
  ),
  coach_link = quote(
    pointblank::all_passed(
      contract_coach_link(
        ps_coach,
        player_season,
        membership_coaches(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  tier_link = quote(
    pointblank::all_passed(
      contract_tier_link(ps_tier, ps_coach, stop_on_fail = FALSE)
    )
  ),
  reused_filter = quote(
    pointblank::all_passed(
      contract_reused_filter(ps_pop, ps_tier, reused, stop_on_fail = FALSE)
    )
  ),
  person_season = quote(
    pointblank::all_passed(
      contract_person_season(
        person_season,
        outcomes,
        dimension_identifier,
        stop_on_fail = FALSE
      )
    )
  ),
  change = quote(
    pointblank::all_passed(
      contract_change_features(
        player_season_changes,
        ps_pop,
        stop_on_fail = FALSE
      )
    )
  ),
  weight = quote(
    pointblank::all_passed(
      contract_model_table(
        model_table,
        outcomes_backbone(ps_pop, roster_enrolled, career),
        stop_on_fail = FALSE
      )
    )
  ),
  timing = quote(
    pointblank::all_passed(
      contract_timing(
        model_table,
        read_features(),
        outcomes,
        stop_on_fail = FALSE
      )
    )
  ),
  recruit_link = quote(
    pointblank::all_passed(
      contract_recruit_link(ps_recruit, player_season, stop_on_fail = FALSE)
    )
  ),
  risk_set = quote(
    pointblank::all_passed(
      contract_forecast_risk_set(
        build_forecast_risk_set(model_table, person_season, outcomes),
        model_table,
        person_season,
        outcomes,
        stop_on_fail = FALSE
      )
    )
  ),
  exit_scores = quote(
    pointblank::all_passed(
      contract_exit_scores(exit_model_scores, stop_on_fail = FALSE)
    )
  ),
  exit_predictions = quote(
    pointblank::all_passed(
      contract_exit_predictions(exit_model_predictions, stop_on_fail = FALSE)
    )
  ),
  leaderboard_pairing = quote(
    pointblank::all_passed(
      contract_leaderboard_pairing(
        forecast_leaderboard_draws,
        exit_forecast_task$folds,
        stop_on_fail = FALSE
      )
    )
  ),
  forecast_leaderboard = quote(
    pointblank::all_passed(
      contract_forecast_leaderboard(
        forecast_leaderboard,
        forecast_selection,
        stop_on_fail = FALSE
      )
    )
  ),
  explorer = quote(
    pointblank::all_passed(contract_explorer_shell(
      explorer_teams,
      explorer_team_season,
      explorer_meta,
      games_joined,
      stop_on_fail = FALSE
    ))
  ),
  explorer_team_games = quote(
    pointblank::all_passed(contract_explorer_team_games(
      explorer_team_games,
      explorer_team_season,
      stop_on_fail = FALSE
    ))
  ),
  explorer_text_players = quote(
    pointblank::all_passed(contract_explorer_text_players(
      explorer_text_players,
      fact_play,
      statistic_player_play,
      stop_on_fail = FALSE
    ))
  ),
  explorer_plays = quote(
    pointblank::all_passed(contract_explorer_plays(
      explorer_plays,
      fact_play,
      games_joined,
      stop_on_fail = FALSE
    ))
  ),
  explorer_plays_files = quote(
    pointblank::all_passed(contract_explorer_plays_files(
      read_file_sizes(
        explorer_game_files[!endsWith(explorer_game_files, ".json")]
      ),
      explorer_plays,
      stop_on_fail = FALSE
    ))
  ),
  explorer_combine = quote(
    pointblank::all_passed(contract_explorer_combine(
      explorer_combine,
      combine,
      explorer_combine_file,
      stop_on_fail = FALSE
    ))
  ),
  explorer_careers = quote(
    pointblank::all_passed(contract_explorer_careers(
      explorer_careers,
      picks_nfl,
      player_season_changes,
      min(tiers$season),
      explorer_careers_file,
      stop_on_fail = FALSE
    ))
  ),
  explorer_players = quote(
    pointblank::all_passed(contract_explorer_players(
      explorer_player_seasons,
      statistic_player_season,
      membership_roster(fact_membership_season, dimension_organization),
      explorer_player_files,
      stop_on_fail = FALSE
    ))
  )
)

contract_targets <- tar_map(
  values = tibble::tibble(
    id = names(contract_commands),
    command = unname(contract_commands)
  ),
  names = "id",
  tar_target(ok, command)
)
