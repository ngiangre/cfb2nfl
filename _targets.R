# cfb2nfl pipeline (decision 0004). Single source of truth for the processing
# graph, lineage/audit (decision 0005), and the rendered process map.
#
# Stages: ingest -> clean -> link -> features -> model -> report.
#
# Ingest targets read the committed raw parquet in data/ so the pipeline runs
# offline. A fresh CFBD pull (the scheduled refresh job) instead calls the
# ingest_*() functions in R/ingest.R.

library(targets)

# Local worker processes: with more than one worker every target is deployed
# to a worker, so independent branches of the graph build at the same time
# (decision 0082). `CFB2NFL_WORKERS=1` runs serially in the main process.
workers <- as.integer(Sys.getenv(
  "CFB2NFL_WORKERS",
  min(4L, max(1L, parallel::detectCores() - 1L))
))

tar_option_set(
  packages = c("dplyr", "arrow", "tibble", "tidyr", "purrr", "pointblank"),
  format = "rds",
  deployment = if (workers > 1L) "worker" else "main",
  # Free each target's dependencies once it is built, so a worker does not
  # hold every table it has touched.
  memory = "transient",
  garbage_collection = TRUE,
  controller = if (workers > 1L) {
    crew::crew_controller_local(workers = workers, seconds_idle = 60)
  }
)

# Load all package functions (R/).
targets::tar_source()

# The refresh switches are read from the environment once, here; every target
# below takes them as arguments (decision 0034).
refresh <- refresh_config()

list(
  # Plain published tables (raw_<name>, <name>_file, <name>) come from their
  # spec in inst/sources.yml (decision 0080); targets accepts the nested list.
  lapply(
    source_specs()[c(
      "picks",
      "teams",
      "player_stats",
      "play_types",
      "play_stat_types",
      "nfl_draft_picks",
      "nfl_player_stats"
    )],
    tar_source_table
  ),
  # ---- ingest (decisions 0017-0018, 0034) -----------------------------------
  # Refresh mode (CFB2NFL_REFRESH=true) pulls each source from CFBD/nflverse in
  # memory; track mode (default, no key) leaves them NULL because the cleaned
  # parquet below is read directly. Season-keyed CFBD sources pull only the
  # seasons CFB2NFL_REFRESH_SEASONS selects (unset = the full window; decision
  # 0034) and the *_file targets splice them into the published table.
  # Whole-table sources (/draft/picks, /coaches, /teams: one call each) and the
  # nflverse tables (no CFBD calls) are always pulled in full. Targets are NOT
  # cued "always": a re-refresh is explicit, via data-raw/refresh*.R or the
  # data workflows, which invalidate the ingest targets before running.
  tar_target(
    raw_coaches,
    if (refresh$enabled) ingest_source(source_spec_list$coaches)
  ),
  tar_target(
    raw_roster,
    if (refresh$enabled) {
      ingest_source(
        source_spec_list$roster,
        refresh_seasons(refresh$seasons, "roster")
      )
    }
  ),
  tar_target(
    raw_recruiting,
    if (refresh$enabled) {
      ingest_source(
        source_spec_list$recruiting,
        refresh_seasons(refresh$seasons, "recruiting")
      )
    }
  ),
  # Game statistics (CFBD /games family). /games/players carries the shared
  # athlete id, so game_player_stats joins the playerId namespace directly.
  # Dynamic branching (decision 0029): each branch is ONE API call, cached
  # separately, so a failed refresh resumes at the first un-ingested week
  # instead of re-pulling the whole sweep. Combines keep the original full-table
  # shapes, so everything downstream is unchanged.
  tar_target(
    games_grid,
    tidyr::expand_grid(
      season = refresh_seasons(refresh$seasons, "games"),
      seasonType = c("regular", "postseason")
    )
  ),
  # The branch targets map one API call per branch; these aggregates consume
  # the full branch value, so a plain bind_rows restores the original
  # full-table shape for everything downstream (decision 0029).
  tar_target(
    raw_games_chunk,
    if (refresh$enabled) {
      ingest_games_chunk(games_grid$season, games_grid$seasonType)
    },
    pattern = map(games_grid)
  ),
  tar_target(
    raw_games,
    if (refresh$enabled) dplyr::bind_rows(raw_games_chunk)
  ),
  # The week grid comes from fact_game (built from the fresh games in refresh
  # mode, the published parquet in track mode), so the stats ingests never re-pull
  # /games to discover weeks and track mode never touches a NULL raw target.
  # Only the selected seasons' weeks with a completed game are pulled, so an
  # in-season run skips the scheduled-but-unplayed weeks.
  tar_target(
    week_grid,
    build_week_grid(fact_game, refresh_seasons(refresh$seasons, "games"))
  ),
  tar_target(
    raw_game_team_stats_chunk,
    if (refresh$enabled) {
      ingest_game_team_stats_chunk(
        week_grid$season,
        week_grid$week,
        week_grid$seasonType
      )
    },
    pattern = map(week_grid)
  ),
  tar_target(
    raw_game_team_stats,
    if (refresh$enabled) dplyr::bind_rows(raw_game_team_stats_chunk)
  ),
  tar_target(
    raw_game_player_stats_chunk,
    if (refresh$enabled) {
      ingest_game_player_stats_chunk(
        week_grid$season,
        week_grid$week,
        week_grid$seasonType
      )
    },
    pattern = map(week_grid)
  ),
  tar_target(
    raw_game_player_stats,
    if (refresh$enabled) dplyr::bind_rows(raw_game_player_stats_chunk)
  ),
  # Play-by-play (decision 0031). /plays is one call per played week, mapped
  # over the same week grid as the game stats; the two dimensions are one call
  # each. /plays/stats is one call per GAME (~1,700 a season), branched by
  # season with the games looped inside the chunk. The current season pulls
  # only new games plus a one-week re-pull (decision 0045); a past season only
  # with CFB2NFL_PLAYS_STATS (see refresh$backfill).
  tar_target(
    raw_plays_chunk,
    if (refresh$enabled) {
      ingest_plays_chunk(week_grid$season, week_grid$week, week_grid$seasonType)
    },
    pattern = map(week_grid)
  ),
  tar_target(
    raw_plays,
    if (refresh$enabled) dplyr::bind_rows(raw_plays_chunk)
  ),
  tar_target(play_stats_grid, refresh_seasons(refresh$seasons, "play_stats")),
  # The games to pull come from fact_play, so only games CFBD has
  # play-by-play for are queried, minus those already published (read from
  # the downloaded play_stats.parquet, decision 0045).
  tar_target(plays_games, play_games(fact_play)),
  tar_target(
    raw_play_stats_chunk,
    if (refresh$enabled) {
      path <- "data/statistic_player_play.parquet"
      published <- if (file.exists(path)) {
        arrow::read_parquet(
          path,
          col_select = "game_identifier"
        )$game_identifier
      }
      ids <- play_stats_games_to_pull(
        play_stats_grid,
        plays_games,
        published_ids = published,
        backfill = refresh$backfill
      )
      if (length(ids)) ingest_play_stats_chunk(ids)
    },
    pattern = map(play_stats_grid)
  ),
  tar_target(
    raw_play_stats,
    if (refresh$enabled) dplyr::bind_rows(raw_play_stats_chunk)
  ),
  # NFL outcomes via nflverse (decision 0014); no CFBD key required to ingest.
  tar_target(
    raw_nfl_rosters,
    if (refresh$enabled) ingest_source(source_spec_list$nfl_rosters)
  ),
  # Play-level NFL tables (feature F23): nflverse, no CFBD calls, 2022 on.
  # They follow the seasons selector inside their own window; a selector with
  # no NFL season in it (a college backfill of 2015) pulls nothing and the
  # published tables are kept (nfl_refresh_seasons()).
  tar_target(
    raw_nfl_pbp,
    if (refresh$enabled) {
      seasons <- nfl_refresh_seasons(refresh$seasons, "nfl_pbp")
      if (length(seasons)) {
        ingest_source(source_spec_list$nfl_pbp, seasons)
      }
    }
  ),
  tar_target(
    raw_nfl_participation,
    if (refresh$enabled) {
      seasons <- nfl_refresh_seasons(refresh$seasons, "nfl_participation")
      if (length(seasons)) {
        ingest_source(source_spec_list$nfl_participation, seasons)
      }
    }
  ),
  tar_target(
    raw_nfl_snap_counts,
    if (refresh$enabled) {
      seasons <- nfl_refresh_seasons(refresh$seasons, "nfl_snap_counts")
      if (length(seasons)) {
        ingest_source(source_spec_list$nfl_snap_counts, seasons)
      }
    }
  ),
  tar_target(
    raw_nfl_rosters_weekly,
    if (refresh$enabled) {
      seasons <- nfl_refresh_seasons(refresh$seasons, "nfl_rosters_weekly")
      if (length(seasons)) {
        ingest_source(source_spec_list$nfl_rosters_weekly, seasons)
      }
    }
  ),
  # The nflverse pfr -> gsis crosswalk: maps snap counts to gsis ids (the
  # nfl_bridge contract) and relabels undrafted combine invitees in the
  # explorer. A static nflreadr download (no API key), needed in both modes.
  tar_target(nfl_players, ingest_nfl_players()),
  # NFL Scouting Combine via nflverse (decision 0043); no CFBD calls.
  tar_target(
    raw_combine,
    if (refresh$enabled) ingest_source(source_spec_list$combine)
  ),

  # ---- clean -> published parquet assets (decision 0018) --------------------
  # Published parquet and DuckDB base tables carry identical schemas. In
  # refresh mode parquet_asset(refresh$enabled, ) cleans the freshly ingested raw and WRITES the
  # parquet; in track mode it tracks the downloaded file (no key, no re-clean).
  # The four `*_cleaned` membership sources are refresh-only intermediates;
  # their legacy-shaped targets are reconstructed from the membership facts.
  # The largest tables (plays, play_stats, game_player_stats, nfl_pbp,
  # nfl_participation) are lazy Arrow datasets instead (format_arrow_lazy(),
  # decision 0053): a reference to the parquet, not a second copy in the
  # store, and each consumer reads only the columns it needs (collect_cols()).
  tar_target(
    coaches_cleaned,
    if (refresh$enabled) clean_coaches(raw_coaches)
  ),
  tar_target(
    coaches,
    membership_coaches(fact_membership_season, dimension_organization)
  ),
  tar_target(
    roster_cleaned,
    if (refresh$enabled) clean_roster(raw_roster)
  ),
  tar_target(
    roster,
    membership_roster(fact_membership_season, dimension_organization)
  ),
  tar_target(
    recruiting_file,
    parquet_asset(refresh$enabled, "data/recruiting.parquet", function() {
      splice_seasons(
        clean_recruiting(raw_recruiting),
        "data/recruiting.parquet",
        "hs_class",
        refresh_seasons(refresh$seasons, "recruiting"),
        full = refresh_is_full(refresh$seasons, "recruiting"),
        dedupe = clean_recruiting_duplicates
      )
    }),
    format = "file"
  ),
  tar_target(recruiting, arrow::read_parquet(recruiting_file)),
  tar_target(
    game_team_stats_file,
    parquet_asset(refresh$enabled, "data/game_team_stats.parquet", function() {
      splice_seasons(
        clean_game_team_stats(raw_game_team_stats),
        "data/game_team_stats.parquet",
        "season",
        refresh_seasons(refresh$seasons, "game_team_stats"),
        full = refresh_is_full(refresh$seasons, "game_team_stats")
      )
    }),
    format = "file"
  ),
  tar_target(game_team_stats, arrow::read_parquet(game_team_stats_file)),
  tar_target(
    game_player_stats_file,
    parquet_asset(
      refresh$enabled,
      "data/game_player_stats.parquet",
      function() {
        splice_seasons(
          clean_game_player_stats(raw_game_player_stats),
          "data/game_player_stats.parquet",
          "season",
          refresh_seasons(refresh$seasons, "game_player_stats"),
          full = refresh_is_full(refresh$seasons, "game_player_stats")
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    game_player_stats,
    arrow::open_dataset(game_player_stats_file),
    format = format_arrow_lazy()
  ),
  # Game, team-game and play facts (F26 slice 4, decision 0066). One target
  # owns both game files so a refresh writes and publishes the pair together;
  # fact_play is lazy like plays (decision 0053). The old games/plays
  # tables are gone (decision 0071).
  tar_target(
    game_facts_file,
    game_facts_asset(
      refresh$enabled,
      c(
        fact_game = "data/fact_game.parquet",
        fact_team_game = "data/fact_team_game.parquet"
      ),
      function() clean_games(raw_games),
      seasons = refresh_seasons(refresh$seasons, "games"),
      full = refresh_is_full(refresh$seasons, "games")
    ),
    format = "file"
  ),
  tar_target(
    fact_game,
    arrow::read_parquet(game_fact_path(game_facts_file, "fact_game"))
  ),
  tar_target(
    fact_team_game,
    arrow::read_parquet(game_fact_path(game_facts_file, "fact_team_game"))
  ),
  tar_target(
    fact_play_file,
    parquet_asset(refresh$enabled, "data/fact_play.parquet", function() {
      splice_fact_play(
        clean_plays(raw_plays, play_types),
        fact_game,
        fact_team_game,
        "data/fact_play.parquet",
        refresh_seasons(refresh$seasons, "plays"),
        full = refresh_is_full(refresh$seasons, "plays")
      )
    }),
    format = "file"
  ),
  tar_target(
    fact_play,
    arrow::open_dataset(fact_play_file),
    format = format_arrow_lazy()
  ),
  # The wide game grain (home and away columns side by side) the feature and
  # explorer builders were written against, joined back from the two game
  # facts; a pipeline step only, not published.
  tar_target(games_joined, games_from_facts(fact_game, fact_team_game)),
  # The pulled games replace their own rows; every other game is kept.
  tar_target(
    play_stats_file,
    parquet_asset(refresh$enabled, "data/play_stats.parquet", function() {
      splice_games(
        raw_play_stats,
        \(x) clean_play_stats(x, play_stat_types),
        "data/play_stats.parquet",
        "gameId"
      )
    }),
    format = "file"
  ),
  tar_target(
    play_stats,
    arrow::open_dataset(play_stats_file),
    format = format_arrow_lazy()
  ),
  tar_target(
    nfl_rosters_cleaned,
    if (refresh$enabled) clean_nfl_rosters(raw_nfl_rosters)
  ),
  tar_target(nfl_rosters, membership_nfl_roster(fact_membership_season)),
  # Play-level NFL tables (feature F23), spliced by season.
  tar_target(
    nfl_pbp_file,
    parquet_asset(
      refresh$enabled,
      "data/national_football_league_play_by_play.parquet",
      function() {
        splice_nfl_play(
          raw_nfl_pbp,
          clean_nfl_pbp,
          "nfl_pbp",
          "data/national_football_league_play_by_play.parquet",
          refresh$seasons
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    nfl_pbp,
    arrow::open_dataset(nfl_pbp_file),
    format = format_arrow_lazy()
  ),
  tar_target(
    nfl_participation_file,
    parquet_asset(
      refresh$enabled,
      "data/national_football_league_participation.parquet",
      function() {
        splice_nfl_play(
          raw_nfl_participation,
          clean_nfl_participation,
          "nfl_participation",
          "data/national_football_league_participation.parquet",
          refresh$seasons
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    nfl_participation,
    arrow::open_dataset(nfl_participation_file),
    format = format_arrow_lazy()
  ),
  tar_target(
    nfl_snap_counts_file,
    parquet_asset(refresh$enabled, "data/nfl_snap_counts.parquet", function() {
      splice_nfl_play(
        raw_nfl_snap_counts,
        clean_nfl_snap_counts,
        "nfl_snap_counts",
        "data/nfl_snap_counts.parquet",
        refresh$seasons
      )
    }),
    format = "file"
  ),
  tar_target(nfl_snap_counts, arrow::read_parquet(nfl_snap_counts_file)),
  # The six statistic tables (F26 slice 5, decision 0067): one long table per
  # bearer and grain, published alongside the legacy tables they are built
  # from until the legacy files retire (slice 10). Rows carry source
  # identifiers, never person_key, and the season column is the splice key.
  tar_target(
    statistic_player_play_file,
    parquet_asset(
      refresh$enabled,
      "data/statistic_player_play.parquet",
      function() {
        splice_games(
          raw_play_stats,
          \(x) {
            build_statistic_player_play(clean_play_stats(x, play_stat_types))
          },
          "data/statistic_player_play.parquet",
          "game_identifier"
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    statistic_player_play,
    arrow::open_dataset(statistic_player_play_file),
    format = format_arrow_lazy()
  ),
  tar_target(
    statistic_team_game_file,
    parquet_asset(
      refresh$enabled,
      "data/statistic_team_game.parquet",
      function() {
        splice_seasons(
          build_statistic_team_game(game_team_stats),
          "data/statistic_team_game.parquet",
          "season",
          refresh_seasons(refresh$seasons, "game_team_stats"),
          full = refresh_is_full(refresh$seasons, "game_team_stats")
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    statistic_team_game,
    arrow::read_parquet(statistic_team_game_file)
  ),
  tar_target(
    statistic_player_game_file,
    parquet_asset(
      refresh$enabled,
      "data/statistic_player_game.parquet",
      function() {
        seasons <- statistic_refresh_seasons(
          refresh$seasons,
          "game_player_stats",
          "nfl_snap_counts"
        )
        splice_seasons(
          build_statistic_player_game_fresh(
            game_player_stats,
            nfl_snap_counts
          ) |>
            dplyr::filter(.data$season %in% seasons),
          "data/statistic_player_game.parquet",
          "season",
          seasons,
          full = refresh_is_full(refresh$seasons, "game_player_stats"),
          within = "league"
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    statistic_player_game,
    arrow::open_dataset(statistic_player_game_file),
    format = format_arrow_lazy()
  ),
  # The college half on its own, so the model path never touches an NFL
  # source in the pipeline graph (decision 0014): build_player_season reads
  # this, not the pooled published table. Track mode reads the published
  # file by path, not by target, to keep the NFL edge out of the graph.
  tar_target(
    statistic_player_season_college,
    if (refresh$enabled) {
      build_statistic_player_season_college(
        player_stats,
        dimension_organization
      )
    } else {
      dplyr::filter(
        arrow::read_parquet("data/statistic_player_season.parquet"),
        .data$league == "college_football_data"
      )
    }
  ),
  tar_target(
    statistic_player_season_file,
    parquet_asset(
      refresh$enabled,
      "data/statistic_player_season.parquet",
      function() {
        seasons <- statistic_refresh_seasons(
          refresh$seasons,
          "player_stats",
          "nfl_player_stats"
        )
        splice_seasons(
          build_statistic_player_season_fresh(
            player_stats,
            nfl_player_stats,
            dimension_organization
          ) |>
            dplyr::filter(.data$season %in% seasons),
          "data/statistic_player_season.parquet",
          "season",
          seasons,
          full = refresh_is_full(refresh$seasons, "player_stats"),
          within = "league"
        )
      }
    ),
    format = "file"
  ),
  tar_target(
    statistic_player_season,
    arrow::read_parquet(statistic_player_season_file)
  ),
  tar_target(
    statistic_team_season_file,
    parquet_asset(
      refresh$enabled,
      "data/statistic_team_season.parquet",
      function() build_statistic_team_season(fact_membership_season)
    ),
    format = "file"
  ),
  tar_target(
    statistic_team_season,
    arrow::read_parquet(statistic_team_season_file)
  ),
  tar_target(
    statistic_player_career_file,
    parquet_asset(
      refresh$enabled,
      "data/statistic_player_career.parquet",
      function() build_statistic_player_career(nfl_draft_picks)
    ),
    format = "file"
  ),
  tar_target(
    statistic_player_career,
    arrow::read_parquet(statistic_player_career_file)
  ),
  # Every evaluator rating and measurement in one long table (F26 slice 6,
  # decision 0068): recruiting ratings by class year, combine measurables
  # and CFBD pre-draft grades by draft year, each tagged with its epoch.
  # Source identifiers, never person_key; unmatched combine invitees stay on
  # the combine source. The sources stay published raw tables.
  tar_target(
    fact_assessment_file,
    parquet_asset(refresh$enabled, "data/fact_assessment.parquet", function() {
      build_fact_assessment(recruiting, combine, picks)
    }),
    format = "file"
  ),
  tar_target(
    fact_assessment,
    arrow::read_parquet(fact_assessment_file)
  ),
  tar_target(
    nfl_rosters_weekly_cleaned,
    if (refresh$enabled) clean_nfl_rosters_weekly(raw_nfl_rosters_weekly)
  ),
  tar_target(
    nfl_rosters_weekly,
    membership_nfl_roster_weekly(fact_membership_week)
  ),
  # Combine measurables linked to CFBD athlete ids (decision 0043). The link
  # runs inside the asset so the published parquet carries athlete_id and
  # link_method (parquet == DuckDB == dict); a link change needs a refresh.
  # Pre-draft information: kept off the in-career model inputs.
  tar_target(
    combine_file,
    parquet_asset(refresh$enabled, "data/combine.parquet", function() {
      link_combine(
        clean_combine(raw_combine),
        picks,
        statistic_player_season,
        fact_membership_season,
        roster,
        nfl_draft_picks,
        reused = reused
      )
    }),
    format = "file"
  ),
  tar_target(combine, arrow::read_parquet(combine_file)),
  # conference_tiers is derived in either mode (decision 0017); its legacy
  # parquet is retired in favour of fact_organization_membership.
  # Conference evidence that precedes the organization dimension: the
  # statistic table resolves teams to organization keys, so feeding it to the
  # org build would be a cycle; the legacy season sheet carries the same
  # (season, team, conference) facts as plain names (decision 0067).
  tar_target(
    college_conference_evidence,
    player_stats |>
      dplyr::transmute(
        league = "college_football_data",
        season,
        recorded_team_name = team,
        recorded_conference = conference
      ) |>
      dplyr::distinct()
  ),
  tar_target(tiers, build_conference_tiers(college_conference_evidence)),
  # Stat-phase taxonomy: hand-authored package data (inst/extdata), read via
  # stat_taxonomy(); makes the long player_stats interpretable (phase + labels).
  # Target is suffixed _tbl to avoid colliding with the stat_taxonomy()
  # function from tar_source() (targets warns on the name clash).
  tar_target(stat_taxonomy_tbl, stat_taxonomy()),

  # ---- contracts (decision 0005): pass/fail feeds the audit log -------------
  # Source specs and the dictionaries the generic contract reads (decision
  # 0080): file targets so an edit to either re-runs the contracts.
  tar_target(sources_file, "inst/sources.yml", format = "file"),
  tar_target(
    dict_files,
    list.files("inst/dict", pattern = "\\.yml$", full.names = TRUE),
    format = "file"
  ),
  tar_target(source_spec_list, {
    dict_files
    source_specs(sources_file)
  }),
  tar_target(
    ok_picks,
    {
      dict_files
      pointblank::all_passed(
        contract_schema(picks, source_spec_list$picks, stop_on_fail = FALSE)
      )
    }
  ),
  tar_target(
    ok_player_stats,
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
  tar_target(
    ok_player_season,
    pointblank::all_passed(
      contract_player_season(player_season, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_coaches,
    pointblank::all_passed(
      contract_coaches(
        membership_coaches(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_roster,
    pointblank::all_passed(
      contract_roster(
        membership_roster(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_recruiting,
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
  # Season-scoped refreshes rewrite only some seasons (decision 0034); no
  # season may go missing from a season-keyed table.
  tar_target(
    ok_season_coverage,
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
  tar_target(
    ok_teams,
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
  tar_target(
    ok_game_team_stats,
    pointblank::all_passed(
      contract_game_team_stats(game_team_stats, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_game_player_stats,
    pointblank::all_passed(
      contract_game_player_stats(game_player_stats, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_play_types,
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
  tar_target(
    ok_play_stat_types,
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
  tar_target(
    ok_fact_game,
    pointblank::all_passed(
      contract_fact_game(
        fact_game,
        fact_team_game,
        dimension_season,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_fact_team_game,
    pointblank::all_passed(
      contract_fact_team_game(
        fact_team_game,
        fact_game,
        dimension_organization,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_fact_play,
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
  tar_target(
    ok_play_stats,
    pointblank::all_passed(
      contract_play_stats(
        play_stats,
        fact_play,
        membership_roster(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_statistic_player_play,
    pointblank::all_passed(contract_statistic_player_play(
      statistic_player_play,
      fact_play,
      play_stat_types,
      membership_roster(fact_membership_season, dimension_organization),
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_statistic_player_game,
    pointblank::all_passed(contract_statistic_player_game(
      statistic_player_game,
      fact_game,
      membership_roster(fact_membership_season, dimension_organization),
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_statistic_team_game,
    pointblank::all_passed(contract_statistic_team_game(
      statistic_team_game,
      fact_game,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_statistic_player_season,
    pointblank::all_passed(contract_statistic_player_season(
      statistic_player_season,
      membership_roster(fact_membership_season, dimension_organization),
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_statistic_team_season,
    pointblank::all_passed(contract_statistic_team_season(
      statistic_team_season,
      dimension_organization,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_statistic_player_career,
    pointblank::all_passed(contract_statistic_player_career(
      statistic_player_career,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_fact_assessment,
    pointblank::all_passed(contract_fact_assessment(
      fact_assessment,
      recruiting,
      combine,
      picks,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_player_game,
    pointblank::all_passed(
      contract_player_game(
        player_game,
        statistic_player_game,
        games_joined,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_player_usage,
    pointblank::all_passed(
      contract_player_usage(
        player_usage,
        player_game,
        games_joined,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_tiers,
    pointblank::all_passed(
      contract_conference_tiers(
        tiers,
        statistic_player_season,
        stop_on_fail = FALSE
      )$coverage
    )
  ),
  tar_target(
    ok_nfl_draft_picks,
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
  tar_target(
    ok_nfl_rosters,
    pointblank::all_passed(
      contract_nfl_rosters(
        membership_nfl_roster(fact_membership_season),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_nfl_player_stats,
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
  tar_target(
    ok_nfl_pbp,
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
  tar_target(
    ok_nfl_participation,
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
  tar_target(
    ok_nfl_snap_counts,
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
  tar_target(
    ok_nfl_rosters_weekly,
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
  tar_target(
    ok_nfl_bridge,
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
  tar_target(
    ok_combine,
    {
      dict_files
      # A refresh must keep every ingested invitee (no row lost in the link).
      pointblank::all_passed(
        contract_schema(combine, source_spec_list$combine, stop_on_fail = FALSE)
      ) &&
        (!refresh$enabled || nrow(combine) == nrow(raw_combine))
    }
  ),
  tar_target(
    ok_nfl_link,
    pointblank::all_passed(
      contract_nfl_link(picks_nfl, picks, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_career,
    pointblank::all_passed(
      contract_career_summary(career, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_position_path,
    pointblank::all_passed(
      contract_position_path(
        position_path,
        n_universe = position_counts$n_universe,
        n_picks_universe = position_counts$n_picks_universe,
        n_recruits_universe = position_counts$n_recruits_universe,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_position_mapping,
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
  tar_target(
    ok_stat_taxonomy,
    pointblank::all_passed(
      contract_stat_taxonomy(
        statistic_player_season,
        stat_taxonomy_tbl,
        stop_on_fail = FALSE
      )$coverage
    )
  ),
  tar_target(
    ok_outcomes,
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
  tar_target(
    ok_transfer_links,
    pointblank::all_passed(
      contract_transfer_links(
        transfer_links,
        outcomes_unlinked,
        picks = picks,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_dimension_identifier,
    pointblank::all_passed(
      contract_dimension_identifier(
        dimension_identifier,
        transfer_links = transfer_links,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_dimension_person,
    pointblank::all_passed(
      contract_dimension_person(
        dimension_person,
        dimension_identifier,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_dimension_concept,
    pointblank::all_passed(
      contract_dimension_concept(
        dimension_concept,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_fact_draft_selection,
    pointblank::all_passed(
      contract_fact_draft_selection(
        fact_draft_selection,
        picks,
        dimension_person,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_dimension_place,
    pointblank::all_passed(
      contract_dimension_place(dimension_place, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_dimension_organization,
    pointblank::all_passed(
      contract_dimension_organization(
        dimension_organization,
        dimension_place,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_dimension_season,
    pointblank::all_passed(
      contract_dimension_season(
        dimension_season,
        required = list(
          college = membership_seasons,
          national_football_league = min(nfl_season_values):max(
            nfl_season_values
          )
        ),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_fact_organization_membership,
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
  tar_target(
    ok_fact_membership_season,
    pointblank::all_passed(
      contract_fact_membership_season(
        fact_membership_season,
        dimension_organization,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_fact_membership_week,
    pointblank::all_passed(
      contract_fact_membership_week(
        fact_membership_week,
        dimension_organization,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_semantic_model,
    pointblank::all_passed(
      contract_semantic_model(read_semantic_model(), stop_on_fail = FALSE)
    )
  ),
  # Foreign keys are checked against the built DuckDB, so this target sits
  # downstream of duckdb_file.
  tar_target(
    ok_foreign_keys,
    pointblank::all_passed(
      contract_foreign_keys(
        duckdb_file,
        read_semantic_model(),
        queries = readLines(file.path(
          "tests",
          "testthat",
          "fixtures",
          "data-model-queries-2026-12-03.sql"
        )),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_team_season,
    pointblank::all_passed(
      contract_team_season(team_season, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_team_draft,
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
  # Contract gate (decision 0023): a FALSE anywhere stops tar_make() (the
  # default error = "stop" aborts the run, so CI never publishes a failing
  # build). NA (steps without a contract yet) is not a failure.
  tar_target(
    contract_gate,
    assert_contracts_pass(list(
      picks = ok_picks,
      player_stats = ok_player_stats,
      player_season = ok_player_season,
      coaches = ok_coaches,
      roster = ok_roster,
      recruiting = ok_recruiting,
      teams = ok_teams,
      season_coverage = ok_season_coverage,
      game_team_stats = ok_game_team_stats,
      game_player_stats = ok_game_player_stats,
      explorer_plays_files = ok_explorer_plays_files,
      play_types = ok_play_types,
      play_stat_types = ok_play_stat_types,
      fact_game = ok_fact_game,
      fact_team_game = ok_fact_team_game,
      fact_play = ok_fact_play,
      play_stats = ok_play_stats,
      statistic_player_play = ok_statistic_player_play,
      statistic_player_game = ok_statistic_player_game,
      statistic_team_game = ok_statistic_team_game,
      statistic_player_season = ok_statistic_player_season,
      statistic_team_season = ok_statistic_team_season,
      statistic_player_career = ok_statistic_player_career,
      fact_assessment = ok_fact_assessment,
      tiers = ok_tiers,
      coach_link = ok_coach_link,
      tier_link = ok_tier_link,
      reused_filter = ok_reused_filter,
      change_features = ok_change,
      roster_weight = ok_weight,
      recruit_link = ok_recruit_link,
      nfl_draft_picks = ok_nfl_draft_picks,
      nfl_rosters = ok_nfl_rosters,
      nfl_player_stats = ok_nfl_player_stats,
      nfl_link = ok_nfl_link,
      nfl_pbp = ok_nfl_pbp,
      nfl_participation = ok_nfl_participation,
      nfl_snap_counts = ok_nfl_snap_counts,
      nfl_rosters_weekly = ok_nfl_rosters_weekly,
      exit_model_scores = ok_exit_scores,
      exit_model_predictions = ok_exit_predictions,
      nfl_bridge = ok_nfl_bridge,
      combine = ok_combine,
      career_summary = ok_career,
      position_mapping = ok_position_mapping,
      position_path = ok_position_path,
      player_game = ok_player_game,
      player_usage = ok_player_usage,
      stat_taxonomy = ok_stat_taxonomy,
      outcomes = ok_outcomes,
      person_season = ok_person_season,
      transfer_links = ok_transfer_links,
      dimension_identifier = ok_dimension_identifier,
      dimension_person = ok_dimension_person,
      dimension_concept = ok_dimension_concept,
      fact_draft_selection = ok_fact_draft_selection,
      dimension_place = ok_dimension_place,
      dimension_organization = ok_dimension_organization,
      dimension_season = ok_dimension_season,
      fact_organization_membership = ok_fact_organization_membership,
      fact_membership_season = ok_fact_membership_season,
      fact_membership_week = ok_fact_membership_week,
      semantic_model = ok_semantic_model,
      foreign_keys = ok_foreign_keys,
      team_season = ok_team_season,
      team_draft = ok_team_draft,
      explorer = ok_explorer,
      explorer_team_games = ok_explorer_team_games,
      explorer_plays = ok_explorer_plays,
      explorer_text_players = ok_explorer_text_players,
      explorer_players = ok_explorer_players,
      explorer_combine = ok_explorer_combine,
      explorer_careers = ok_explorer_careers,
      timing = ok_timing,
      risk_set = ok_risk_set
    ))
  ),
  # ---- link-step contracts (audit-hygiene workstream C) ----------------------
  tar_target(
    ok_coach_link,
    pointblank::all_passed(
      contract_coach_link(
        ps_coach,
        player_season,
        membership_coaches(fact_membership_season, dimension_organization),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_tier_link,
    pointblank::all_passed(
      contract_tier_link(ps_tier, ps_coach, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_reused_filter,
    pointblank::all_passed(
      contract_reused_filter(ps_pop, ps_tier, reused, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    ok_person_season,
    pointblank::all_passed(
      contract_person_season(
        person_season,
        outcomes,
        dimension_identifier,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_change,
    pointblank::all_passed(
      contract_change_features(
        player_season_changes,
        ps_pop,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_weight,
    pointblank::all_passed(
      contract_model_table(
        model_table,
        outcomes_backbone(ps_pop, roster_enrolled, career),
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_timing,
    pointblank::all_passed(
      contract_timing(
        model_table,
        read_features(),
        outcomes,
        stop_on_fail = FALSE
      )
    )
  ),
  tar_target(
    ok_recruit_link,
    pointblank::all_passed(
      contract_recruit_link(ps_recruit, player_season, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    forecast_risk_set,
    build_forecast_risk_set(model_table, person_season, outcomes)
  ),
  tar_target(
    ok_risk_set,
    pointblank::all_passed(
      contract_forecast_risk_set(
        forecast_risk_set,
        model_table,
        person_season,
        outcomes,
        stop_on_fail = FALSE
      )
    )
  ),
  # The stage-1 exit model (decision 0076): one multinomial fit per position
  # group over the five mutually exclusive end-of-season states, scored out of
  # time with bootstrap intervals and published row-level probabilities.
  # One fit per draft class and variant, shared by the scores and the
  # predictions (decision 0082): the fits dominate the cost, and each fold is
  # an independent branch.
  tar_target(exit_classes, 2022:2026),
  tar_target(exit_fold_grid, build_exit_fold_grid(exit_classes)),
  tar_target(
    exit_state_rows,
    build_exit_state_rows(
      forecast_folded_rows(model_table, person_season, outcomes, exit_classes)
    )
  ),
  # One branch per draft class and variant: the fits are the longest chain.
  tar_target(
    exit_fold_probs,
    build_exit_fold_probs(
      exit_state_rows,
      exit_fold_grid$draft_class,
      variants = exit_fold_grid$variant
    ),
    pattern = map(exit_fold_grid)
  ),
  # The bootstrap of each fold is its own branch, aligned with its fit.
  tar_target(
    exit_fold_scores,
    score_exit_fold(
      exit_state_rows,
      exit_fold_grid$draft_class,
      exit_fold_grid$variant,
      exit_fold_probs$probs[[1L]]
    ),
    pattern = map(exit_fold_grid, exit_fold_probs)
  ),
  tar_target(
    exit_model_scores,
    build_exit_model_scores(
      model_table,
      person_season,
      outcomes,
      classes = exit_classes,
      fold_probs = exit_fold_probs,
      fold_scores = exit_fold_scores
    )
  ),
  tar_target(
    ok_exit_scores,
    pointblank::all_passed(
      contract_exit_scores(exit_model_scores, stop_on_fail = FALSE)
    )
  ),
  tar_target(
    exit_model_predictions,
    build_exit_model_predictions(
      model_table,
      person_season,
      outcomes,
      classes = exit_classes,
      fold_probs = exit_fold_probs
    )
  ),
  tar_target(
    ok_exit_predictions,
    pointblank::all_passed(
      contract_exit_predictions(exit_model_predictions, stop_on_fail = FALSE)
    )
  ),

  # ---- link -----------------------------------------------------------------
  tar_target(
    player_season,
    build_player_season(
      statistic_player_season_college,
      fact_membership_season
    )
  ),
  tar_target(
    ps_coach,
    link_coaches(
      player_season,
      membership_coaches(fact_membership_season, dimension_organization)
    )
  ),
  tar_target(ps_tier, link_tiers(ps_coach, tiers)),
  # Exclude CFBD-reused athlete ids (one id spanning >7 roster seasons = multiple
  # real people, decision 0022) from the model population. The draft label is
  # NOT attached on this chain (F26 slice 9): labels live only in `outcomes`.
  tar_target(
    reused,
    reused_ids(membership_roster(
      fact_membership_season,
      dimension_organization
    ))
  ),
  tar_target(ps_pop, dplyr::filter(ps_tier, !.data$playerId %in% reused)),
  # Roster seasons before a name-matched recruiting class are CFBD copies of
  # a later record (issue #114); the career and outcome grain start after them.
  tar_target(
    roster_enrolled,
    compute_derived(
      build_roster_enrolled,
      roster = membership_roster(
        fact_membership_season,
        dimension_organization
      ),
      recruiting = recruiting,
      # College stat lines only, so no NFL table is upstream of the model.
      college_stat_lines = player_stats[c("playerId", "season", "team")]
    )
  ),
  # HS recruiting ratings, name-guarded (decision 0013); kept off the model path.
  tar_target(ps_recruit, link_recruiting(player_season, recruiting)),
  # Early draft declarations (feature F28, decision 0072): the committed
  # per-draft-year lists (no API calls), linked to CFBD ids by the guarded
  # name + school rule. A label source only (declared_early on outcomes);
  # matched rows feed the label, unmatched rows stay off the table.
  tar_target(declarations, read_declarations()),
  tar_target(
    declarations_linked,
    link_declarations(
      declarations,
      dplyr::mutate(
        roster_enrolled,
        player = paste(.data$first_name, .data$last_name)
      ),
      reused
    )
  ),
  # NFL outcomes bridged to CFBD picks by draft slot (decision 0014); an
  # outcome/label source, kept off the model input path. A pipeline step only
  # (decision 0041): read it with tar_read(picks_nfl), it is not in the DuckDB.
  tar_target(picks_nfl, link_nfl_draft(picks, nfl_draft_picks)),
  # Per-player position path, HS -> college -> NFL (issue #49, decision 0021).
  # A contract-checked pipeline step for a single post, not in the DuckDB
  # (decision 0041): read it with tar_read(position_path).
  tar_target(
    position_path,
    build_position_path(
      membership_roster(fact_membership_season, dimension_organization),
      recruiting,
      player_season,
      picks_nfl,
      nfl_draft_picks,
      reused = reused
    )
  ),
  tar_target(
    position_counts,
    build_position_universe_counts(
      membership_roster(fact_membership_season, dimension_organization),
      picks_nfl,
      reused,
      recruiting
    )
  ),

  # ---- features -------------------------------------------------------------
  tar_target(player_season_changes, add_change_features(ps_pop)),
  # The model population is the outcome population (decision 0050): every
  # roster player-season, stat-line features NA where there is no stat line.
  tar_target(
    model_table,
    build_model_table(
      player_season_changes,
      ps_pop,
      roster_enrolled,
      career,
      team_season,
      ps_recruit
    ) |>
      add_season_stat_features(statistic_player_season_college) |>
      add_play_level_features(statistic_player_play)
  ),
  # Career grain (Explore questions 4/5/12). A DERIVED table: bundled into the
  # DuckDB asset and documented in inst/dict like stat_taxonomy, but not
  # published as parquet; it rebuilds from roster in any mode (decision 0021).
  tar_target(
    career,
    compute_derived(build_career_summary, roster = roster_enrolled)
  ),
  # Player x game grain (decision 0035): one row per (playerId, gameId) with a
  # stat line; the shared base for per-game usage and opponent-adjusted
  # performance. Derived like career, not published parquet.
  tar_target(
    player_game,
    build_player_game(
      statistic_player_game,
      games_joined,
      statistic_player_season,
      fact_membership_season
    )
  ),
  # Playing time (issue #50, decision 0038): games appeared out of team games
  # per player-season-team, from player_game. A pipeline step only, not in the
  # DuckDB (decision 0041): read it with tar_read(player_usage).
  tar_target(
    player_usage,
    build_player_usage(
      player_game,
      membership_roster(fact_membership_season, dimension_organization),
      games_joined
    )
  ),
  # Team- and conference-grain derived tables (plans/conferences-teams.md,
  # decision 0033): credit each player's exit to their final pre-draft
  # roster team; derived like career, not published parquet.
  tar_target(
    team_season,
    compute_derived(
      build_team_season,
      roster = roster_enrolled,
      fact_membership_season = fact_membership_season,
      dimension_organization = dimension_organization,
      college_stat_lines = player_stats[c("playerId", "season", "team")],
      fact_game = fact_game,
      fact_team_game = fact_team_game,
      fact_organization_membership = fact_organization_membership
    ) |>
      dplyr::arrange(.data$season, .data$team)
  ),
  tar_target(
    exits,
    compute_derived(
      build_exit_cohort,
      roster = roster_enrolled,
      picks = picks,
      outcomes = outcomes
    ) |>
      dplyr::arrange(.data$playerId)
  ),
  tar_target(
    team_draft,
    compute_derived(build_team_draft, exits = exits, team_season = team_season)
  ),
  # Explorer assets (plans/explorer.md, decision 0046): slim JSON the OJS
  # page fetches at runtime, rebuilt on every tar_make() (including the
  # track-mode site build) so the page follows the weekly refresh.
  tar_target(
    explorer_team_season,
    build_explorer_team_season(games_joined, tiers)
  ),
  tar_target(explorer_teams, build_explorer_teams(teams, explorer_team_season)),
  tar_target(explorer_meta, build_explorer_meta(games_joined)),
  tar_target(
    ok_explorer,
    pointblank::all_passed(contract_explorer_shell(
      explorer_teams,
      explorer_team_season,
      explorer_meta,
      games_joined,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    explorer_shell_files,
    write_explorer_assets(list(
      meta = explorer_meta,
      teams = explorer_teams,
      team_season = explorer_team_season
    )),
    format = "file"
  ),
  # Teams tab (plans/explorer.md step 3): each team's side of each game, and
  # the plays the game timeline draws. explorer_plays is ~3M rows, so it is
  # stored as parquet and read back lazily (format_arrow_lazy()).
  tar_target(
    explorer_team_games,
    build_explorer_team_games(
      games_joined,
      explorer_team_season,
      distinct_values(fact_play, "game_identifier")
    )
  ),
  # Players the play text names that the play-stats log leaves out (mostly
  # tacklers), on the games that have a log; the same matching the game-flow
  # EPA post uses (R/play_involvement.R).
  tar_target(
    explorer_text_players,
    build_play_text_players(
      dplyr::filter(
        collect_play_cols(fact_play, c("id", "gameId", "playText")),
        .data$gameId %in%
          distinct_values(statistic_player_play, "game_identifier")
      ),
      statistic_player_play,
      build_play_mention_directory(
        roster_enrolled,
        dplyr::filter(
          games_joined,
          .data$id %in%
            distinct_values(statistic_player_play, "game_identifier")
        )
      )
    )
  ),
  tar_target(
    athlete_names,
    dplyr::inner_join(
      dplyr::filter(
        collect_cols(
          dimension_identifier,
          c("namespace", "identifier_value", "person_key")
        ),
        .data$namespace == "college_football_data_athlete"
      ),
      collect_cols(dimension_person, c("person_key", "full_name")),
      by = "person_key"
    ) |>
      dplyr::select("identifier_value", "full_name") |>
      dplyr::distinct()
  ),
  tar_target(
    explorer_plays,
    build_explorer_plays(
      fact_play,
      games_joined,
      teams,
      statistic_player_play,
      explorer_player_seasons,
      explorer_text_players,
      athlete_names
    ),
    format = format_arrow_lazy()
  ),
  tar_target(
    ok_explorer_team_games,
    pointblank::all_passed(contract_explorer_team_games(
      explorer_team_games,
      explorer_team_season,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_explorer_text_players,
    pointblank::all_passed(contract_explorer_text_players(
      explorer_text_players,
      fact_play,
      statistic_player_play,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_explorer_plays,
    pointblank::all_passed(contract_explorer_plays(
      explorer_plays,
      fact_play,
      games_joined,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_explorer_plays_files,
    pointblank::all_passed(contract_explorer_plays_files(
      explorer_game_files[!endsWith(explorer_game_files, ".json")],
      explorer_plays,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    explorer_game_files,
    c(
      write_explorer_team_games(explorer_team_games),
      write_explorer_plays(explorer_plays)
    ),
    format = "file"
  ),
  # Players tab (plans/explorer.md step 4): each player's NFL outcome, then
  # every player-season's headline stats and percentiles, one parquet file
  # per position group.
  tar_target(
    explorer_player_outcomes,
    {
      explorer_nfl_rosters <- membership_nfl_roster(fact_membership_season)
      build_explorer_player_outcomes(
        career_end_status(career, outcomes, picks_nfl),
        picks_nfl,
        explorer_meta$default_season,
        udfa_signings = explorer_udfa_signings(
          outcomes,
          explorer_nfl_rosters,
          explorer_nfl_team_cities(picks_nfl, explorer_nfl_rosters)
        )
      )
    }
  ),
  tar_target(
    explorer_player_seasons,
    build_explorer_player_seasons(
      statistic_player_season,
      tiers,
      explorer_teams,
      explorer_player_outcomes,
      membership_roster(fact_membership_season, dimension_organization),
      explorer_meta$default_season
    )
  ),
  tar_target(
    explorer_player_files,
    write_explorer_players(explorer_player_seasons),
    format = "file"
  ),
  # Combine tab (plans/explorer.md step 5): every invitee's measurables and
  # draft outcome as one columnar JSON file. The nflverse player crosswalk
  # (`nfl_players`) relabels undrafted invitees who made an NFL roster.
  tar_target(
    explorer_combine,
    build_explorer_combine(
      combine,
      explorer_player_seasons,
      picks,
      nfl_players
    )
  ),
  tar_target(
    explorer_combine_file,
    write_explorer_combine(explorer_combine),
    format = "file"
  ),
  tar_target(
    ok_explorer_combine,
    pointblank::all_passed(contract_explorer_combine(
      explorer_combine,
      combine,
      explorer_combine_file,
      stop_on_fail = FALSE
    ))
  ),
  # Draft & careers tab (plans/explorer.md step 6): every pick since 2010
  # with its NFL roster seasons, and transfer arrivals by team and season.
  tar_target(
    explorer_careers,
    {
      explorer_nfl_rosters <- membership_nfl_roster(fact_membership_season)
      build_explorer_careers(
        build_explorer_draft(
          picks_nfl,
          explorer_nfl_rosters,
          tiers,
          explorer_teams,
          explorer_player_seasons
        ),
        build_explorer_transfers(player_season_changes, explorer_teams),
        transfer_rate(career),
        explorer_nfl_rosters
      )
    }
  ),
  tar_target(
    explorer_careers_file,
    write_explorer_careers(explorer_careers),
    format = "file"
  ),
  tar_target(
    ok_explorer_careers,
    pointblank::all_passed(contract_explorer_careers(
      explorer_careers,
      picks_nfl,
      player_season_changes,
      min(tiers$season),
      explorer_careers_file,
      stop_on_fail = FALSE
    ))
  ),
  tar_target(
    ok_explorer_players,
    pointblank::all_passed(contract_explorer_players(
      explorer_player_seasons,
      statistic_player_season,
      membership_roster(fact_membership_season, dimension_organization),
      explorer_player_files,
      stop_on_fail = FALSE
    ))
  ),
  # Person-period outcome table (decision 0032): the modeling dependent
  # variables. Derived from cleaned tables (no new API calls), but PUBLISHED
  # as parquet on data-latest per plan (user request), alongside the DuckDB
  # bundle — so models query the label directly from either asset.
  # CFBD gives some transfers a new id at the new school (issue #187): a
  # first pass finds which ids entered the NFL, link_transfer_ids() folds an
  # earlier same-name, same-hometown id into one, and the published table is
  # built per person (decision 0057).
  tar_target(
    outcomes_unlinked,
    build_outcomes(
      ps_pop,
      career,
      recruiting,
      picks_nfl,
      membership_nfl_roster(fact_membership_season),
      statistic_player_season,
      nfl_draft_picks,
      roster = roster_enrolled,
      team_season = team_season
    )
  ),
  tar_target(
    transfer_links,
    link_transfer_ids(outcomes_unlinked, roster_enrolled, picks = picks)
  ),
  # ---- identity dimensions (F26 slice 1, decision 0060) ----------------------
  # One row per published identifier resolved to a person, and the people
  # themselves; derived in track mode from published tables (no new parquet).
  tar_target(
    dimension_identifier,
    build_dimension_identifier(
      tables = list(
        roster = membership_roster(
          fact_membership_season,
          dimension_organization
        ),
        player_stats = player_stats,
        game_player_stats = game_player_stats,
        play_stats = play_stats,
        picks = picks,
        nfl_draft_picks = nfl_draft_picks,
        combine = combine,
        recruiting = recruiting,
        coaches = membership_coaches(
          fact_membership_season,
          dimension_organization
        ),
        nfl_rosters = membership_nfl_roster(fact_membership_season),
        nfl_rosters_weekly = membership_nfl_roster_weekly(fact_membership_week),
        nfl_player_stats = nfl_player_stats,
        nfl_snap_counts = nfl_snap_counts,
        statistic_player_play = statistic_player_play,
        statistic_player_game = statistic_player_game,
        statistic_player_season = statistic_player_season,
        statistic_player_career = statistic_player_career,
        outcomes = outcomes
      ),
      transfer_links = transfer_links
    )
  ),
  tar_target(
    dimension_person,
    build_dimension_person(
      dimension_identifier,
      list(
        roster = membership_roster(
          fact_membership_season,
          dimension_organization
        ),
        player_stats = player_stats,
        game_player_stats = game_player_stats,
        play_stats = play_stats,
        picks = picks,
        nfl_draft_picks = nfl_draft_picks,
        combine = combine,
        recruiting = recruiting,
        coaches = membership_coaches(
          fact_membership_season,
          dimension_organization
        ),
        nfl_rosters = membership_nfl_roster(fact_membership_season),
        nfl_rosters_weekly = membership_nfl_roster_weekly(fact_membership_week),
        nfl_player_stats = nfl_player_stats,
        nfl_snap_counts = nfl_snap_counts,
        outcomes = outcomes
      )
    )
  ),
  tar_target(
    fact_draft_selection,
    build_fact_draft_selection(picks, nfl_draft_picks, dimension_identifier)
  ),
  # ---- concept dimension (F26 slice 7) ---------------------------------------
  # One row per coded value; derived in track mode from the published
  # vocabularies (no new parquet). The three source vocabularies keep their
  # parquet for one release; slice 10 retires them.
  tar_target(
    dimension_concept,
    build_dimension_concept(play_types, play_stat_types, stat_taxonomy_tbl)
  ),
  # ---- season, organization and place dimensions (F26 slice 3a) -------------
  tar_target(membership_seasons, min(tiers$season):current_season()),
  # Organization keys must precede the membership facts. Venue and home-place
  # keys do not depend on roster hometowns, so this base place table breaks the
  # otherwise circular fact -> roster -> place -> organization dependency.
  tar_target(
    dimension_place_base,
    build_dimension_place(
      teams,
      tibble::tibble(home_city = character(), home_state = character()),
      picks,
      nfl_club_crosswalk()
    )
  ),
  tar_target(
    dimension_organization,
    build_dimension_organization(
      teams,
      tiers,
      dimension_place_base,
      fact_team_game = fact_team_game
    )
  ),
  tar_target(
    dimension_place,
    build_dimension_place(teams, roster, picks, nfl_club_crosswalk())
  ),
  tar_target(
    fact_membership_season_file,
    parquet_asset(
      refresh$enabled,
      "data/fact_membership_season.parquet",
      function() {
        build_fact_membership_season(
          roster_cleaned,
          coaches_cleaned,
          nfl_rosters_cleaned,
          dimension_organization
        ) |>
          splice_fact_membership_season(
            "data/fact_membership_season.parquet",
            spec = refresh$seasons
          )
      }
    ),
    format = "file"
  ),
  tar_target(
    fact_membership_season,
    arrow::read_parquet(fact_membership_season_file)
  ),
  tar_target(
    fact_membership_week_file,
    parquet_asset(
      refresh$enabled,
      "data/fact_membership_week.parquet",
      function() {
        if (is.null(nfl_rosters_weekly_cleaned)) {
          return(NULL)
        }
        build_fact_membership_week(
          nfl_rosters_weekly_cleaned,
          dimension_organization
        ) |>
          splice_fact_membership_week(
            "data/fact_membership_week.parquet",
            spec = refresh$seasons
          )
      }
    ),
    format = "file"
  ),
  tar_target(
    fact_membership_week,
    arrow::read_parquet(fact_membership_week_file)
  ),
  tar_target(
    nfl_season_values,
    sort(unique(c(
      membership_nfl_roster_weekly(fact_membership_week)$season,
      membership_nfl_roster(fact_membership_season)$season,
      collect_cols(nfl_player_stats, "season")$season,
      nfl_draft_picks$season
    )))
  ),
  tar_target(
    organization_coverage_report,
    organization_coverage(
      dimension_organization,
      list(
        roster_team = list(
          strings = membership_roster(
            fact_membership_season,
            dimension_organization
          )$team,
          type = "college_program"
        ),
        coaches_school = list(
          strings = membership_coaches(
            fact_membership_season,
            dimension_organization
          )$school,
          type = "college_program"
        ),
        picks_college = list(
          strings = picks$collegeTeam,
          type = "college_program"
        ),
        nfl_rosters_college = list(
          strings = membership_nfl_roster(fact_membership_season)$college,
          type = "college_program",
          split = TRUE
        )
      )
    )
  ),
  tar_target(
    dimension_season,
    build_dimension_season(
      college_seasons = membership_seasons,
      national_football_league_seasons = nfl_season_values,
      games = fact_game,
      nfl_rosters_weekly = membership_nfl_roster_weekly(fact_membership_week) |>
        dplyr::select("season", "week", "game_type")
    )
  ),
  tar_target(
    fact_organization_membership,
    build_fact_organization_membership(
      dimension_organization,
      tiers,
      membership_coaches(fact_membership_season, dimension_organization),
      college_conference_evidence
    )
  ),
  tar_target(
    semantic_map_file,
    {
      dir.create(
        "vignettes/explorer-data",
        showWarnings = FALSE,
        recursive = TRUE
      )
      jsonlite::write_json(
        build_semantic_graph(read_semantic_model()),
        "vignettes/explorer-data/semantic-map.json",
        auto_unbox = TRUE,
        pretty = TRUE,
        na = "null"
      )
      "vignettes/explorer-data/semantic-map.json"
    },
    format = "file"
  ),
  tar_target(
    ontology_ttl,
    {
      write_ontology_ttl(read_semantic_model(), "inst/ontology/cfb.ttl")
      "inst/ontology/cfb.ttl"
    },
    format = "file"
  ),
  tar_target(
    outcomes_file,
    parquet_asset(refresh$enabled, "data/outcomes.parquet", function() {
      build_outcomes(
        ps_pop,
        career,
        recruiting,
        picks_nfl,
        membership_nfl_roster(fact_membership_season),
        statistic_player_season,
        nfl_draft_picks,
        roster = roster_enrolled,
        team_season = team_season,
        id_links = transfer_links,
        declarations = declarations_linked
      )
    }),
    format = "file"
  ),
  tar_target(outcomes, arrow::read_parquet(outcomes_file)),
  # The modeling unit (F26 slice 9): outcomes without the labels, plus the
  # person key resolved through dimension_identifier. Derived in track mode;
  # bundled into the DuckDB, not published as parquet.
  tar_target(
    person_season,
    build_person_season(outcomes, dimension_identifier)
  ),

  # ---- model + report (placeholders) ----------------------------------------
  tar_target(model_fit, fit_draft_model(model_table, outcomes)),

  # ---- package: bundle cleaned tables into a queryable DuckDB asset ----------
  # One SQL-queryable file carrying the cleaned, contract-checked tables (the
  # schemas in inst/dict/*.yml), published alongside the parquet on the
  # data-latest release (decision 0016). format = "file" so targets tracks it.
  tar_target(
    duckdb_file,
    build_duckdb(
      list(
        picks = picks,
        recruiting = recruiting,
        fact_game = fact_game,
        fact_team_game = fact_team_game,
        fact_play = fact_play,
        statistic_player_play = statistic_player_play,
        statistic_player_game = statistic_player_game,
        statistic_team_game = statistic_team_game,
        statistic_player_season = statistic_player_season,
        statistic_team_season = statistic_team_season,
        statistic_player_career = statistic_player_career,
        fact_assessment = fact_assessment,
        nfl_draft_picks = nfl_draft_picks,
        national_football_league_play_by_play = nfl_pbp,
        national_football_league_participation = nfl_participation,
        nfl_snap_counts = nfl_snap_counts,
        combine = combine,
        dimension_concept = dimension_concept,
        player_season_changes = player_season_changes,
        person_season = person_season,
        exit_model_scores = exit_model_scores,
        exit_model_predictions = exit_model_predictions,
        player_game = player_game,
        outcomes = outcomes,
        dimension_identifier = dimension_identifier,
        dimension_person = dimension_person,
        fact_draft_selection = fact_draft_selection,
        dimension_place = dimension_place,
        dimension_organization = dimension_organization,
        dimension_season = dimension_season,
        fact_organization_membership = fact_organization_membership,
        fact_membership_season = fact_membership_season,
        fact_membership_week = fact_membership_week,
        audit_log = db_audit_log
      ),
      "data/cfb2nfl.duckdb",
      views = semantic_views(),
      allow_missing_view_inputs = FALSE
    ),
    format = "file"
  ),

  # ---- audit log (decision 0005): one uniform row per tracked step ----------
  tar_target(
    audit_log,
    dplyr::bind_rows(
      audit_picks,
      audit_player_stats,
      audit_teams,
      audit_play_types,
      audit_play_stat_types,
      audit_nfl_draft_picks,
      audit_nfl_player_stats,
      audit_step(
        coaches,
        "clean_coaches",
        "clean",
        raw_coaches,
        keys = c("coach_id", "season"),
        contract_passed = ok_coaches
      ),
      audit_step(
        roster,
        "clean_roster",
        "clean",
        raw_roster,
        keys = c("playerId", "season"),
        contract_passed = ok_roster
      ),
      audit_step(
        recruiting,
        "clean_recruiting",
        "clean",
        raw_recruiting,
        keys = "playerId",
        contract_passed = ok_recruiting
      ),
      audit_step(
        game_team_stats,
        "clean_game_team_stats",
        "clean",
        raw_game_team_stats,
        keys = c("gameId", "team", "category"),
        contract_passed = ok_game_team_stats
      ),
      audit_step(
        game_player_stats,
        "clean_game_player_stats",
        "clean",
        raw_game_player_stats,
        keys = c("gameId", "playerId", "category", "statType"),
        contract_passed = ok_game_player_stats
      ),
      audit_step(
        play_stats,
        "clean_play_stats",
        "clean",
        raw_play_stats,
        keys = c("playId", "athleteId", "statTypeId"),
        contract_passed = ok_play_stats
      ),
      audit_step(
        player_season,
        "build_player_season",
        "link",
        player_stats,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_player_season
      ),
      audit_step(
        ps_coach,
        "link_coaches",
        "link",
        player_season,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_coach_link
      ),
      audit_step(
        ps_tier,
        "link_tiers",
        "link",
        ps_coach,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_tier_link
      ),
      audit_step(
        ps_pop,
        "filter_reused_ids",
        "link",
        ps_tier,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_reused_filter
      ),
      audit_step(
        person_season,
        "person_season",
        "outcomes",
        outcomes,
        keys = c("playerId", "season"),
        contract_passed = ok_person_season
      ),
      audit_step(
        player_season_changes,
        "add_change_features",
        "features",
        ps_pop,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_change
      ),
      audit_step(
        roster_enrolled,
        "build_roster_enrolled",
        "link",
        membership_roster(fact_membership_season, dimension_organization),
        keys = c("playerId", "season"),
        contract_passed = ok_outcomes
      ),
      audit_step(
        career,
        "career_summary",
        "features",
        roster_enrolled,
        keys = "playerId",
        contract_passed = ok_career
      ),
      audit_step(
        position_path,
        "position_path",
        "features",
        membership_roster(fact_membership_season, dimension_organization),
        keys = "playerId",
        contract_passed = ok_position_path
      ),
      audit_step(
        player_game,
        "build_player_game",
        "features",
        game_player_stats,
        keys = c("playerId", "gameId"),
        contract_passed = ok_player_game
      ),
      audit_step(
        player_usage,
        "build_player_usage",
        "features",
        player_game,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_player_usage
      ),
      audit_step(
        model_table,
        "build_model_table",
        "features",
        player_season_changes,
        keys = c("playerId", "season"),
        contract_passed = ok_weight
      ),
      audit_step(
        ps_recruit,
        "link_recruiting",
        "link",
        player_season,
        keys = c("playerId", "season", "team"),
        contract_passed = ok_recruit_link
      ),
      audit_step(
        nfl_rosters,
        "clean_nfl_rosters",
        "clean",
        raw_nfl_rosters,
        keys = c("gsis_id", "season"),
        contract_passed = ok_nfl_rosters
      ),
      audit_step(
        statistic_player_play,
        "build_statistic_player_play",
        "link",
        raw_play_stats,
        keys = c(
          "play_identifier",
          "identifier_value",
          "statistic_type_number"
        ),
        contract_passed = ok_statistic_player_play
      ),
      audit_step(
        statistic_player_game,
        "build_statistic_player_game",
        "link",
        raw_game_player_stats,
        keys = c("league", "game_identifier", "identifier_value", "statistic"),
        contract_passed = ok_statistic_player_game
      ),
      audit_step(
        statistic_team_game,
        "build_statistic_team_game",
        "link",
        raw_game_team_stats,
        keys = c("game_identifier", "organization_key", "statistic"),
        contract_passed = ok_statistic_team_game
      ),
      audit_step(
        statistic_player_season,
        "build_statistic_player_season",
        "link",
        raw_player_stats,
        keys = c("league", "season", "identifier_value", "statistic"),
        contract_passed = ok_statistic_player_season
      ),
      audit_step(
        statistic_team_season,
        "build_statistic_team_season",
        "link",
        raw_coaches,
        keys = c("organization_key", "season", "statistic"),
        contract_passed = ok_statistic_team_season
      ),
      audit_step(
        statistic_player_career,
        "build_statistic_player_career",
        "link",
        raw_nfl_draft_picks,
        keys = c("identifier_value", "statistic"),
        contract_passed = ok_statistic_player_career
      ),
      audit_step(
        fact_assessment,
        "build_fact_assessment",
        "link",
        raw_recruiting,
        keys = c("identifier_value", "measure"),
        contract_passed = ok_fact_assessment
      ),
      audit_step(
        nfl_pbp,
        "clean_nfl_pbp",
        "clean",
        raw_nfl_pbp,
        keys = c("game_id", "play_id"),
        contract_passed = ok_nfl_pbp
      ),
      audit_step(
        nfl_participation,
        "clean_nfl_participation",
        "clean",
        raw_nfl_participation,
        keys = c("nflverse_game_id", "play_id"),
        contract_passed = ok_nfl_participation
      ),
      audit_step(
        nfl_snap_counts,
        "clean_nfl_snap_counts",
        "clean",
        raw_nfl_snap_counts,
        keys = c("game_id", "pfr_player_id"),
        contract_passed = ok_nfl_snap_counts
      ),
      audit_step(
        nfl_rosters_weekly,
        "clean_nfl_rosters_weekly",
        "clean",
        raw_nfl_rosters_weekly,
        keys = c("season", "week", "team", "gsis_id"),
        contract_passed = ok_nfl_rosters_weekly
      ),
      audit_step(
        picks_nfl,
        "link_nfl_draft",
        "link",
        picks,
        keys = "playerId",
        contract_passed = ok_nfl_link
      ),
      audit_step(
        combine,
        "link_combine",
        "link",
        raw_combine,
        keys = c("season", "player_name", "school", "pos"),
        contract_passed = ok_combine,
        linked = !is.na(combine$athlete_id)
      ),
      audit_step(
        stat_taxonomy_tbl,
        "stat_taxonomy",
        "clean",
        keys = c("category", "statType"),
        contract_passed = ok_stat_taxonomy
      ),
      audit_step(
        dimension_concept,
        "build_dimension_concept",
        "link",
        keys = c("scheme", "code"),
        contract_passed = ok_dimension_concept
      ),
      # One row per transfer id folded into an NFL id: n_rows_out is the count.
      audit_step(
        transfer_links,
        "link_transfer_ids",
        "link",
        keys = "playerId",
        contract_passed = ok_transfer_links
      ),
      audit_step(
        outcomes,
        "build_outcomes",
        "features",
        ps_pop,
        keys = c("playerId", "season"),
        contract_passed = ok_outcomes
      ),
      audit_step(
        dimension_identifier,
        "build_dimension_identifier",
        "link",
        keys = c("namespace", "identifier_value"),
        contract_passed = ok_dimension_identifier
      ),
      audit_step(
        dimension_person,
        "build_dimension_person",
        "link",
        dimension_identifier,
        keys = "person_key",
        contract_passed = ok_dimension_person
      ),
      audit_step(
        fact_draft_selection,
        "build_fact_draft_selection",
        "link",
        picks,
        keys = c("draft_year", "round", "pick_in_round"),
        contract_passed = ok_fact_draft_selection
      ),
      audit_step(
        dimension_place,
        "build_dimension_place",
        "link",
        teams,
        keys = "place_key",
        contract_passed = ok_dimension_place
      ),
      audit_step(
        dimension_organization,
        "build_dimension_organization",
        "link",
        teams,
        keys = "organization_key",
        contract_passed = ok_dimension_organization
      ),
      audit_step(
        dimension_season,
        "build_dimension_season",
        "link",
        keys = c("league", "season", "season_type", "week"),
        contract_passed = ok_dimension_season
      ),
      audit_step(
        fact_game,
        "build_fact_game",
        "link",
        raw_games,
        keys = "game_identifier",
        contract_passed = ok_fact_game
      ),
      audit_step(
        fact_team_game,
        "build_fact_team_game",
        "link",
        raw_games,
        keys = c("game_identifier", "side"),
        contract_passed = ok_fact_team_game
      ),
      audit_step(
        fact_play,
        "build_fact_play",
        "link",
        raw_plays,
        keys = "play_identifier",
        contract_passed = ok_fact_play
      ),
      audit_step(
        fact_organization_membership,
        "build_fact_organization_membership",
        "link",
        dimension_organization,
        keys = c("organization_key", "season"),
        contract_passed = ok_fact_organization_membership
      ),
      audit_step(
        fact_membership_season,
        "build_fact_membership_season",
        "link",
        keys = c(
          "identifier_namespace",
          "identifier_value",
          "organization_key",
          "season",
          "role"
        ),
        contract_passed = ok_fact_membership_season
      ),
      audit_step(
        fact_membership_week,
        "build_fact_membership_week",
        "link",
        keys = c(
          "identifier_namespace",
          "identifier_value",
          "organization_key",
          "season",
          "week"
        ),
        contract_passed = ok_fact_membership_week
      ),
      audit_step(
        team_season,
        "build_team_season",
        "features",
        roster_enrolled,
        keys = c("team", "season"),
        contract_passed = ok_team_season
      ),
      audit_step(
        team_draft,
        "build_team_draft",
        "features",
        exits,
        keys = c("team", "season", "position_group"),
        contract_passed = ok_team_draft
      ),
      audit_step(
        explorer_team_season,
        "build_explorer_team_season",
        "features",
        games_joined,
        keys = c("team_id", "season"),
        contract_passed = ok_explorer
      ),
      audit_step(
        explorer_team_games,
        "build_explorer_team_games",
        "features",
        games_joined,
        keys = c("team_id", "game_id"),
        contract_passed = ok_explorer_team_games
      ),
      audit_step(
        explorer_plays,
        "build_explorer_plays",
        "features",
        fact_play,
        keys = "play_id",
        contract_passed = ok_explorer_plays
      ),
      audit_step(
        explorer_player_seasons,
        "build_explorer_player_seasons",
        "features",
        player_stats,
        keys = c("pos", "player_id", "season", "team"),
        contract_passed = ok_explorer_players
      ),
      audit_step(
        explorer_combine,
        "build_explorer_combine",
        "features",
        combine,
        keys = c("season", "name", "school", "combine_pos"),
        contract_passed = ok_explorer_combine
      ),
      audit_step(
        explorer_careers$draft,
        "build_explorer_draft",
        "features",
        picks_nfl,
        keys = c("year", "overall"),
        contract_passed = ok_explorer_careers
      )
    )
  ),
  # Slimmed lineage log bundled into the DuckDB asset (decision 0027): drops
  # the nested na_by_col list column so it is flat SQL.
  tar_target(db_audit_log, slim_audit_log(audit_log)),

  # ---- schema history: schema_hash across refreshes (audit-hygiene D) -------
  # Refresh mode appends this run's hashes to data/audit_history.csv (seeded
  # from the data-latest release asset by data-refresh.yaml); track mode just
  # reads the file if it's present.
  tar_target(
    schema_history,
    {
      path <- "data/audit_history.csv"
      if (refresh$enabled) {
        update_schema_history(audit_log, path)
      } else if (file.exists(path)) {
        tibble::as_tibble(utils::read.csv(path))
      }
    }
  )
)
