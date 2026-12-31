# Stat-phase taxonomy: turn the long player statistics (category / statType / stat)
# into something interpretable — which phase of the game a stat belongs to
# (offense / defense / special teams) and a plain-language label. Keyed at
# (category, statType) grain because a category alone can be phase-ambiguous:
# `fumbles/FUM` and `fumbles/LOST` are offense but `fumbles/REC` is defense.
# The canonical mapping is hand-authored data in inst/extdata/stat_taxonomy.csv.

#' Stat-phase taxonomy
#'
#' Reads the canonical `(category, statType) -> phase / label` mapping shipped
#' with the package (`inst/extdata/stat_taxonomy.csv`). This is the single
#' source of truth for making the long `statistic_player_season` interpretable: it assigns
#' each stat a game **phase** (`offense` / `defense` / `special_teams`), a
#' plain-language `label` (so a bare `"TD"` becomes e.g. "Defensive touchdowns"
#' vs "Passing touchdowns"), and a `kind` (`scoring` / `volume` / `rate`).
#'
#' The table also carries `statistic_category` and `statistic`, the snake-case
#' spelling of `category` and `statType` that the `statistic_*` tables use, so
#' either vocabulary joins.
#'
#' Coverage of every `(category, statType)` pair present in the statistics is
#' enforced by [contract_stat_taxonomy()], so a new stat appearing in a refresh
#' fails fast rather than going silently unlabeled.
#'
#' @return A tibble, one row per `(category, statType)` pair, with
#'   `statistic_category`, `statistic`, `phase`
#'   (offense, defense, special_teams), `label`, `kind` (scoring, volume, rate)
#'   and `description`.
#' @family clean stage
#' @export
#'
#' @examples
#' \dontrun{
#' tax <- read_stat_taxonomy()
#' dplyr::count(tax, phase)
#' # The same statType means different things in different categories.
#' dplyr::filter(tax, statType == "TD")[c("category", "label")]
#' }
read_stat_taxonomy <- function() {
  rlang::check_installed("tibble")
  path <- app_sys("extdata", "stat_taxonomy.csv")
  if (!nzchar(path)) {
    cli::cli_abort(
      "{.file stat_taxonomy.csv} not found; is the package installed?"
    )
  }
  utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE) |>
    tibble::as_tibble() |>
    dplyr::mutate(
      statistic_category = statistic_name(.data$category),
      statistic = statistic_name(.data$statType),
      .after = "statType"
    )
}
