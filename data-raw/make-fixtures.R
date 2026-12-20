# Build the fixtures from the published tables in data/ (F30 slice 1, #274).
#
#   Rscript data-raw/make-fixtures.R
#
# The fixtures are the real rows for the `running_cast()` players. nflverse
# tables are openly licensed and committed under inst/extdata/fixtures/nflverse/.
# CFBD tables are NOT redistributed (CFBD terms, section 5): they are written
# to inst/extdata/fixtures/cfbd/, which is gitignored, and every machine builds
# them from its own copy of data/ (or CFB2NFL_FIXTURE_DATA). 0 CFBD calls.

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

cast <- running_cast()
ids <- unname(cast)
names_cast <- names(cast)

# CFBD (gitignored)
picks <- read("picks") |> dplyr::filter(as.character(collegeAthleteId) %in% ids)
member <- read("fact_membership_season") |>
  dplyr::filter(identifier_value %in% ids)
stat_game <- read("statistic_player_game") |>
  dplyr::filter(identifier_value %in% ids)
games <- unique(stat_game$game_identifier)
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
write(member, "cfbd", "fact_membership_season")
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
gsis <- stats::na.omit(draft$gsis_id)
pfr <- stats::na.omit(draft$pfr_player_id)
write(draft, "nflverse", "nfl_draft_picks")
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
