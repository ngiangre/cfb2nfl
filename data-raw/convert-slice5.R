# One-time conversion to the F26 slice 5 statistic tables (decision 0067):
# build the six statistic_*.parquet from the published legacy tables. No CFBD
# calls; run before a track-mode tar_make() so the new *_file targets find
# their files.
#
#   Rscript data-raw/convert-slice5.R

pkgload::load_all(quiet = TRUE)

db <- duckdb::dbConnect(
  duckdb::duckdb(),
  "data/cfb2nfl.duckdb",
  read_only = TRUE
)
org <- DBI::dbGetQuery(
  db,
  "SELECT organization_key, organization_type, organization_name
   FROM dimension_organization"
) |>
  tibble::as_tibble()
duckdb::dbDisconnect(db)

statistic_team_game <- build_statistic_team_game(
  arrow::open_dataset("data/game_team_stats.parquet")
)
statistic_player_game <- build_statistic_player_game(
  arrow::open_dataset("data/game_player_stats.parquet"),
  arrow::open_dataset("data/nfl_snap_counts.parquet")
)
statistic_player_play <- build_statistic_player_play(
  arrow::open_dataset("data/play_stats.parquet")
)
statistic_player_season <- build_statistic_player_season(
  arrow::open_dataset("data/player_stats.parquet"),
  arrow::open_dataset("data/nfl_player_stats.parquet"),
  org
)
statistic_team_season <- build_statistic_team_season(
  arrow::open_dataset("data/fact_membership_season.parquet")
)
statistic_player_career <- build_statistic_player_career(
  arrow::open_dataset("data/nfl_draft_picks.parquet")
)

tables <- list(
  statistic_team_game = statistic_team_game,
  statistic_player_game = statistic_player_game,
  statistic_player_play = statistic_player_play,
  statistic_player_season = statistic_player_season,
  statistic_team_season = statistic_team_season,
  statistic_player_career = statistic_player_career
)

# The contracts are the gate: nothing is written until every table passes.
results <- list(
  statistic_team_game = contract_statistic_team_game(
    statistic_team_game,
    arrow::open_dataset("data/fact_game.parquet"),
    stop_on_fail = FALSE
  ),
  statistic_player_game = contract_statistic_player_game(
    statistic_player_game,
    arrow::open_dataset("data/fact_game.parquet"),
    membership_roster(
      arrow::open_dataset("data/fact_membership_season.parquet"),
      org
    ),
    stop_on_fail = FALSE
  ),
  statistic_player_play = contract_statistic_player_play(
    statistic_player_play,
    arrow::open_dataset("data/fact_play.parquet"),
    arrow::open_dataset("data/play_stat_types.parquet"),
    membership_roster(
      arrow::open_dataset("data/fact_membership_season.parquet"),
      org
    ),
    stop_on_fail = FALSE
  ),
  statistic_player_season = contract_statistic_player_season(
    statistic_player_season,
    membership_roster(
      arrow::open_dataset("data/fact_membership_season.parquet"),
      org
    ),
    stop_on_fail = FALSE
  ),
  statistic_team_season = contract_statistic_team_season(
    statistic_team_season,
    org,
    stop_on_fail = FALSE
  ),
  statistic_player_career = contract_statistic_player_career(
    statistic_player_career,
    stop_on_fail = FALSE
  )
)
failed <- names(results)[!vapply(results, pointblank::all_passed, logical(1))]
if (length(failed)) {
  stop("Contracts failed for: ", paste(failed, collapse = ", "))
}

for (name in names(tables)) {
  path <- file.path("data", paste0(name, ".parquet"))
  arrow::write_parquet(tables[[name]], path)
  cat(sprintf("wrote %s (%d rows)\n", path, nrow(tables[[name]])))
}
