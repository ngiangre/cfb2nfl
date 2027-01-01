# Build the fixtures from the published tables in data/ (F30 slice 1, #274).
#
#   Rscript data-raw/make-fixtures.R
#
# The fixtures are the real rows for the `running_cast()` players. nflverse
# tables are openly licensed and committed under inst/extdata/fixtures/nflverse/.
# CFBD tables are NOT redistributed (CFBD terms, section 5): they are written
# to inst/extdata/fixtures/cfbd/, which is gitignored, and every machine builds
# them from its own copy of data/ (or CFB2NFL_FIXTURE_DATA). 0 CFBD calls.
#
# The derived tables below are cut from the local `_targets/` store, which CI
# does not have, so CFBD fixtures ship as ONE asset (`fixtures-cfbd.tar.gz`) on
# the private data release, and check.yaml downloads it
# (`restore_cfbd_fixtures()`). Republish it whenever this script changes:
#
#   Rscript data-raw/make-fixtures.R
#   Rscript data-raw/publish-fixtures.R --yes --publish

pkgload::load_all(quiet = TRUE)

root <- file.path("inst", "extdata", "fixtures")
# CI downloads just the needed tables into a scratch directory; locally this
# is data/.
data_dir <- Sys.getenv("CFB2NFL_FIXTURE_DATA", "data")
read <- function(name) {
  arrow::read_parquet(file.path(data_dir, paste0(name, ".parquet")))
}
write <- function(x, source, name) {
  dir.create(file.path(root, source), recursive = TRUE, showWarnings = FALSE)
  arrow::write_parquet(x, file.path(root, source, paste0(name, ".parquet")))
  cat(sprintf("%-8s %-26s %6d rows\n", source, name, nrow(x)))
}

# The cast, widened for the builders `running_cast()` alone feeds no rows:
# 2024 Miami teammates of Cam Ward. Restrepo and George signed as undrafted
# free agents (`explorer_udfa_signings`); with Martinez and Fletcher they are
# named in the 2024 play-stats log and play text, which the game and season
# involvement builders read (the play log starts in 2024, and only 2024 text
# uses CFBD's `#<jersey> <I.Surname>` style).
fixture_cast_extra <- c(
  "Xavier Restrepo" = "4431353",
  "Jacolby George" = "4567784",
  "Damien Martinez" = "4808830",
  "Mark Fletcher" = "4870736"
)
cast <- c(running_cast(), fixture_cast_extra)
ids <- unname(cast)
names_cast <- c(names(cast), "Mark Fletcher Jr.")

# CFBD (gitignored)
picks <- read("picks") |> dplyr::filter(as.character(collegeAthleteId) %in% ids)
member_all <- read("fact_membership_season")
member <- member_all |> dplyr::filter(identifier_value %in% ids)
# The head coaches of the cast's teams in the cast's seasons ride along, so
# the coach-side builders have rows to read.
coach_rows <- member_all |>
  dplyr::filter(
    role == "college_head_coach",
    organization_key %in% member$organization_key,
    season %in% member$season
  )
stat_game <- read("statistic_player_game") |>
  dplyr::filter(identifier_value %in% ids)
# Games: the cast's stat lines plus every game whose play log names the cast.
play_log_games <- read("statistic_player_play") |>
  dplyr::filter(identifier_value %in% ids) |>
  dplyr::pull(game_identifier) |>
  unique()
games <- union(unique(stat_game$game_identifier), play_log_games)
orgs <- unique(member$organization_key)

write(picks, "cfbd", "picks")
write(
  read("player_stats") |> dplyr::filter(playerId %in% ids),
  "cfbd",
  "player_stats"
)
write(
  read("recruiting") |> dplyr::filter(recruit_name %in% names_cast),
  "cfbd",
  "recruiting"
)
write(read("outcomes") |> dplyr::filter(playerId %in% ids), "cfbd", "outcomes")
write(stat_game, "cfbd", "statistic_player_game")
for (t in c("statistic_player_season", "fact_assessment")) {
  write(read(t) |> dplyr::filter(identifier_value %in% ids), "cfbd", t)
}
write(
  read("fact_game") |> dplyr::filter(game_identifier %in% games),
  "cfbd",
  "fact_game"
)
write(
  read("fact_team_game") |> dplyr::filter(game_identifier %in% games),
  "cfbd",
  "fact_team_game"
)
write(
  read("combine") |> dplyr::filter(as.character(athlete_id) %in% ids),
  "cfbd",
  "combine"
)
write(
  read("teams") |> dplyr::filter(team %in% unique(member$team_name)),
  "cfbd",
  "teams"
)

# nflverse (committed): the cast's draft slots, through the picks bridge
slots <- picks |> dplyr::transmute(season = year, round, pick)
draft <- read("nfl_draft_picks") |>
  dplyr::semi_join(slots, by = c("season", "round", "pick"))
# Undrafted free agents of the cast carry their NFL ids from `outcomes`.
udfa_gsis <- read("outcomes") |>
  dplyr::filter(playerId %in% ids, !is.na(gsis_id)) |>
  dplyr::pull(gsis_id)
gsis <- union(stats::na.omit(draft$gsis_id), udfa_gsis)
pfr <- stats::na.omit(draft$pfr_player_id)
write(draft, "nflverse", "nfl_draft_picks")
# The cast's NFL roster seasons (gsis ids) join the college rows.
nfl_rows <- member_all |>
  dplyr::filter(
    role == "national_football_league_player",
    identifier_value %in% gsis
  )
write(
  dplyr::bind_rows(member, coach_rows, nfl_rows),
  "cfbd",
  "fact_membership_season"
)
write(
  read("statistic_player_career") |> dplyr::filter(identifier_value %in% gsis),
  "nflverse",
  "statistic_player_career"
)
write(
  read("nfl_player_stats") |> dplyr::filter(gsis_id %in% gsis),
  "nflverse",
  "nfl_player_stats"
)
write(
  read("nfl_snap_counts") |> dplyr::filter(pfr_player_id %in% pfr),
  "nflverse",
  "nfl_snap_counts"
)

# Derived tables (CFBD, gitignored): the pipeline's intermediate targets the
# package's examples and tests read, taken from the local targets store
# (`_targets/`, built in track mode from data/ with 0 CFBD calls) and cut to
# the cast's rows. Skipped when no store is present.
derived_names <- c(
  "athlete_names",
  "career",
  "combine_linked",
  "dimension_identifier",
  "dimension_organization",
  "dimension_person",
  "dimension_place",
  "dimension_place_base",
  "dimension_season",
  "exit_model_predictions",
  "exit_model_scores",
  "exits",
  "explorer_combine",
  "explorer_player_outcomes",
  "explorer_player_seasons",
  "explorer_plays",
  "explorer_team_games",
  "explorer_team_season",
  "explorer_teams",
  "explorer_text_players",
  "fact_play",
  "forecast_leaderboard",
  "forecast_risk_set",
  "forecast_selection",
  "game_player_stats",
  "game_team_stats",
  "games",
  "games_joined",
  "model_table",
  "nfl_players",
  "outcomes_unlinked",
  "person_season",
  "picks_nfl",
  "play_stat_types",
  "play_stats",
  "play_types",
  "player_game",
  "player_season",
  "player_season_changes",
  "player_usage",
  "ps_coach",
  "ps_pop",
  "ps_recruit",
  "ps_tier",
  "roster",
  "roster_enrolled",
  "statistic_player_play",
  "statistic_team_game",
  "statistic_team_season",
  "team_draft",
  "team_season",
  "tiers",
  "transfer_links",
  "fact_membership_week"
)
if (dir.exists("_targets")) {
  outcome_fx <- arrow::read_parquet(file.path(root, "cfbd", "outcomes.parquet"))
  people <- unique(outcome_fx$person_identifier)
  team_names <- unique(member$team_name)
  small <- 6000L
  # (column, values): the first column a table has decides its cut
  rules <- list(
    list("playerId", ids),
    list("person_identifier", people),
    list("player_id", c(ids, gsis)),
    list("identifier_value", c(ids, gsis)),
    list("gsis_id", gsis),
    list("game_identifier", games),
    list("game_id", games),
    list("gameId", games),
    list("id", games),
    list("organization_key", orgs),
    list("team", team_names)
  )
  cut_cast <- function(x) {
    for (rule in rules) {
      if (rule[[1]] %in% names(x)) {
        keep <- dplyr::filter(x, .data[[rule[[1]]]] %in% rule[[2]])
        if (inherits(keep, c("ArrowTabular", "arrow_dplyr_query"))) {
          keep <- dplyr::collect(keep)
        }
        if (nrow(keep) > 0L) {
          return(keep)
        }
      }
    }
    if (inherits(x, c("ArrowTabular", "arrow_dplyr_query", "Dataset"))) {
      x <- dplyr::collect(dplyr::slice_head(x, n = small))
    }
    x
  }
  for (name in derived_names) {
    x <- tryCatch(targets::tar_read_raw(name), error = \(e) NULL)
    if (is.null(x)) {
      cat(sprintf("skip %s: not in the store\n", name))
      next
    }
    keep <- tibble::as_tibble(
      if (name %in% c("dimension_organization", "dimension_place")) {
        x
      } else {
        cut_cast(x)
      }
    )
    if (name == "dimension_person") {
      keep <- dplyr::semi_join(
        tibble::as_tibble(x),
        arrow::read_parquet(file.path(
          root,
          "cfbd",
          "dimension_identifier.parquet"
        )),
        by = "person_key"
      )
    }
    # A long table keeps the play-log games' rows first, so the cut never
    # drops the plays the involvement builders read.
    game_col <- intersect(
      c("game_identifier", "gameId", "game_id"),
      names(keep)
    )
    if (nrow(keep) > 20000L && length(game_col)) {
      in_log <- keep[[game_col[[1]]]] %in% play_log_games
      keep <- keep[order(!in_log), ]
      n_keep <- small + sum(in_log)
    } else {
      n_keep <- small
    }
    write(
      if (nrow(keep) > 20000L) utils::head(keep, n_keep) else keep,
      "cfbd",
      name
    )
  }
}

# The game facts follow the derived `games` order, which the fact builders keep.
games_path <- file.path(root, "cfbd", "games.parquet")
if (file.exists(games_path)) {
  game_order <- arrow::read_parquet(games_path)$id
  for (t in c("fact_game", "fact_team_game")) {
    fx <- arrow::read_parquet(file.path(root, "cfbd", paste0(t, ".parquet")))
    write(
      fx[order(match(fx$game_identifier, game_order)), ],
      "cfbd",
      t
    )
  }
}

# NFL play-level tables (nflverse, committed): one game's first plays, so the
# examples have a real play and its participation to read.
pbp <- arrow::open_dataset(file.path(
  data_dir,
  "national_football_league_play_by_play.parquet"
))
game <- dplyr::collect(utils::head(pbp, 1))$game_id
write(
  dplyr::collect(dplyr::filter(pbp, game_id == game)) |> utils::head(40),
  "nflverse",
  "national_football_league_play_by_play"
)
part <- arrow::open_dataset(file.path(
  data_dir,
  "national_football_league_participation.parquet"
))
write(
  dplyr::collect(dplyr::filter(part, nflverse_game_id == game)) |>
    utils::head(40),
  "nflverse",
  "national_football_league_participation"
)
