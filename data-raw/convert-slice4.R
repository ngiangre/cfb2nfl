# One-time, 0-call converter for F26 slice 4 (decision 0066): builds the three
# game facts from the last published legacy tables, without any API call.
#
#   Rscript data-raw/pull-data.R             # the latest data-latest release
#   Rscript data-raw/convert-slice4.R        # writes the three facts to data/
#
# Reads data/games.parquet and data/plays.parquet and writes
# data/fact_game.parquet, data/fact_team_game.parquet and
# data/fact_play.parquet with the same builders the pipeline uses
# (build_fact_game(), build_fact_team_game(), build_fact_play()). Rows keep
# the legacy order: games in file order (each game's home row, then its away
# row) and plays in file order, never re-sorted by play number.
#
# Nothing is written unless the facts pass their contracts and rebuild the
# legacy tables exactly (games_from_facts(), plays_from_facts()); the legacy
# files are left in place. Publishing the facts alongside them on
# data-latest is a separate, deliberate step (plan f26-slice4, section 4).

if (!exists("build_fact_game", mode = "function")) {
  pkgload::load_all(quiet = TRUE)
}

games_path <- "data/games.parquet"
plays_path <- "data/plays.parquet"
missing <- c(games_path, plays_path)[!file.exists(c(games_path, plays_path))]
if (length(missing)) {
  stop(
    "Missing legacy table(s): ",
    paste(missing, collapse = ", "),
    ". Pull the latest release first (data-raw/pull-data.R).",
    call. = FALSE
  )
}

games <- tibble::as_tibble(arrow::read_parquet(games_path))
plays <- tibble::as_tibble(arrow::read_parquet(plays_path))
cat(
  "Converting ",
  format(nrow(games), big.mark = ","),
  " games and ",
  format(nrow(plays), big.mark = ","),
  " plays (0 CFBD calls).\n",
  sep = ""
)

fact_game <- build_fact_game(games)
fact_team_game <- build_fact_team_game(games)
fact_play <- build_fact_play(plays, fact_game, fact_team_game)

contract_fact_game(fact_game, fact_team_game)
contract_fact_team_game(fact_team_game, fact_game)
contract_fact_play(fact_play, fact_game, fact_team_game)

# Lossless: the facts rebuild the legacy tables value for value, in order.
if (!identical(games_from_facts(fact_game, fact_team_game), games)) {
  stop(
    "fact_game + fact_team_game do not rebuild games exactly.",
    call. = FALSE
  )
}
if (!identical(plays_from_facts(fact_play, fact_game, fact_team_game), plays)) {
  stop("fact_play does not rebuild plays exactly.", call. = FALSE)
}

written <- c(
  fact_game = "data/fact_game.parquet",
  fact_team_game = "data/fact_team_game.parquet",
  fact_play = "data/fact_play.parquet"
)
facts <- list(
  fact_game = fact_game,
  fact_team_game = fact_team_game,
  fact_play = fact_play
)
# Stage every file before replacing any, so a failed write cannot leave one
# fact converted and another stale.
staged <- vapply(
  names(written),
  function(nm) {
    tmp <- paste0(written[[nm]], ".tmp")
    arrow::write_parquet(facts[[nm]], tmp)
    tmp
  },
  character(1)
)
ok <- file.rename(staged, written)
if (!all(ok)) {
  stop(
    "Could not write: ",
    paste(written[!ok], collapse = ", "),
    call. = FALSE
  )
}
for (nm in names(written)) {
  cat(
    "Wrote ",
    written[[nm]],
    " (",
    format(nrow(facts[[nm]]), big.mark = ","),
    " rows, ",
    ncol(facts[[nm]]),
    " columns).\n",
    sep = ""
  )
}
