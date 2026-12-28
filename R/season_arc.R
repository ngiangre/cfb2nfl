# Season arcs (issue #47, plans/explore-questions.md question 6): one stat per
# player, one row per season, indexed by the player's career season. Built on
# the fly from the statistic_player_season where an investigation needs it, not
# bundled into the DuckDB asset (decision 0041).

# The (category, statType) stats carried by the season-arc table. Each is a
# count or yardage that a fan can read as "how much did he do this year".
season_arc_stat_map <- tibble::tribble(
  ~category   , ~statType , ~label            ,
  "passing"   , "YDS"     , "Passing yards"   ,
  "rushing"   , "YDS"     , "Rushing yards"   ,
  "receiving" , "YDS"     , "Receiving yards" ,
  "defensive" , "TOT"     , "Tackles"
)

#' Season arc for one stat
#'
#' Pivots one `(category, statType)` stat of the long `statistic_player_season` into one
#' row per player-season. A player on two teams in one season (27 player-seasons
#' in the data, all transfers) is summed across the team rows, so the value is
#' the season total. `season_index` is the player's career season: `1` for the
#' first season with any stat line in `statistic_player_season`, counted over all stats so
#' an index means the same season in every arc. The data starts in 2010, so a
#' player who began earlier has index 1 at his first season in the data.
#'
#' @param statistic_player_season Long player-season statistics
#'   (`statistic_player_season`; college rows are used).
#' @param category,stat_type A `category` and `statType` pair as CFBD spells
#'   them, e.g. `"passing"` and `"YDS"`; matched to the table's snake-case
#'   `statistic_category`/`statistic`, and echoed in the output.
#'
#' @return One row per `(playerId, season)` with the stat line, with columns
#'   `playerId`, `season`, `season_index`, `team` (the team with the
#'   larger share of the season), `category`, `statType`, `value`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' arc <- season_arc(load_fixture("statistic_player_season"), "rushing", "YDS")
#' arc[c("playerId", "season", "season_index", "team", "value")]
#' }
season_arc <- function(statistic_player_season, category, stat_type) {
  check_columns(
    statistic_player_season,
    c(
      "identifier_value",
      "season",
      "recorded_team_name",
      "statistic_category",
      "statistic",
      "statistic_value"
    )
  )
  stopifnot(
    "`category` must be a single string." = is.character(category) &&
      length(category) == 1L,
    "`stat_type` must be a single string." = is.character(stat_type) &&
      length(stat_type) == 1L
  )
  stats <- college_player_season(statistic_player_season) |>
    dplyr::mutate(
      playerId = .data$identifier_value,
      team = .data$recorded_team_name
    )
  career_index <- stats |>
    dplyr::distinct(.data$playerId, .data$season) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::mutate(season_index = as.integer(dplyr::dense_rank(.data$season))) |>
    dplyr::ungroup()

  # Callers name the stat as CFBD spells it ("YDS"); the table spells it out.
  per_team <- stats |>
    dplyr::filter(
      .data$statistic_category == statistic_name(.env$category),
      .data$statistic == statistic_name(.env$stat_type),
      !is.na(.data$statistic_value)
    ) |>
    dplyr::summarise(
      value = sum(.data$statistic_value),
      .by = c("playerId", "season", "team")
    )

  per_team |>
    dplyr::group_by(.data$playerId, .data$season) |>
    dplyr::summarise(
      team = .data$team[which.max(.data$value)],
      value = sum(.data$value),
      .groups = "drop"
    ) |>
    dplyr::left_join(career_index, by = c("playerId", "season")) |>
    dplyr::mutate(
      category = .env$category,
      statType = .env$stat_type
    ) |>
    dplyr::select(
      "playerId",
      "season",
      "season_index",
      "team",
      "category",
      "statType",
      "value"
    ) |>
    dplyr::arrange(.data$playerId, .data$season)
}

#' Season arcs for the headline stats
#'
#' Binds [season_arc()] over `stat_map` (by default the headline stat table
#' defined at the top of this file) into one
#' long table keyed by `(playerId, season, category, statType)`.
#'
#' @param statistic_player_season Long player-season statistics
#'   (`statistic_player_season`).
#' @param stat_map A table with `category` and `statType` columns.
#' @return A tibble, one row per `(playerId, season, category, statType)` for
#'   each stat in `stat_map` the player logged: the [season_arc()] rows
#'   stacked, with `season_index` and `value`.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' arcs <- build_season_arcs(load_fixture("statistic_player_season"))
#' dplyr::count(arcs, category, statType)
#' }
build_season_arcs <- function(
  statistic_player_season,
  stat_map = season_arc_stat_map
) {
  check_columns(stat_map, c("category", "statType"))
  arcs <- lapply(seq_len(nrow(stat_map)), function(i) {
    season_arc(
      statistic_player_season,
      stat_map$category[[i]],
      stat_map$statType[[i]]
    )
  })
  dplyr::bind_rows(arcs)
}
