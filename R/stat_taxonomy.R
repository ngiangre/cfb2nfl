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
#' tax <- stat_taxonomy()
#' dplyr::count(tax, phase)
#' # The same statType means different things in different categories.
#' dplyr::filter(tax, statType == "TD")[c("category", "label")]
#' }
stat_taxonomy <- function() {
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

#' Attach phase and plain-language labels to long player stats
#'
#' Left-joins [stat_taxonomy()] onto a long statistics slice, attaching
#' `phase`, `label`, and `kind`. A `statistic_*` slice (with
#' `statistic_category` and `statistic`) joins on those; a legacy slice with
#' `category` and `statType` joins on those. The reusable "make the stats
#' interpretable" helper used by [player_dossier()] and any phase-aware
#' figure. Unmatched pairs get `NA` phase/label; the pipeline's
#' [contract_stat_taxonomy()] guards against that at the population level.
#'
#' @param stats A long `statistic_player_season`-shaped table with
#'   `statistic_category` and `statistic` columns, or a legacy slice with
#'   `category` and `statType`.
#' @param taxonomy The taxonomy lookup; defaults to [stat_taxonomy()].
#'
#' @return `stats` with `phase`, `label`, and `kind` attached. Same row count.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' stats <- example_target("statistic_player_season")
#' label_stats(stats)[c(
#'   "identifier_value",
#'   "season",
#'   "statistic_category",
#'   "statistic",
#'   "phase",
#'   "label"
#' )]
#' }
label_stats <- function(stats, taxonomy = stat_taxonomy()) {
  by <- if ("statistic" %in% names(stats)) {
    c("statistic_category", "statistic")
  } else {
    c("category", "statType")
  }
  stats |>
    dplyr::left_join(
      dplyr::select(taxonomy, dplyr::all_of(by), "phase", "label", "kind"),
      by = by
    )
}
