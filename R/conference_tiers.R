#' Conference tier levels
#'
#' The ordinal tiers used to classify a program's competitive level when
#' measuring transfer *direction* (decision 0003). Higher is stronger, so a
#' move from a smaller level to a larger one is "up".
#'
#' @return A named integer vector: `FCS and below` = 1, `Group of 5` = 2,
#'   `Power` = 3.
#' @family clean stage
#' @export
#'
#' @examples
#' \dontrun{
#' conference_tier_levels()
#' }
conference_tier_levels <- function() {
  c("FCS and below" = 1L, "Group of 5" = 2L, "Power" = 3L)
}

#' Build the season x conference -> tier lookup
#'
#' Derives the season-aware competitive tier for every `(season, conference)`
#' pair observed in `statistic_player_season` (decision 0003), so the lookup refreshes as a
#' pure function of the ingested stats (decision 0017). A conference not in the
#' Power or Group-of-5 sets defaults to tier 1 (FCS and below) rather than being
#' dropped; `contract_conference_tiers()` then enforces full coverage.
#'
#' Season-awareness handles realignment over 2010-2026 (the Pac-12 collapse to
#' tier 2 from 2024, Western Athletic dropping FBS football after 2012). Note:
#' "FBS Independents" is tier 2 here, but Notre Dame is Power-level — apply that
#' team-level override in the transfer-direction feature step, not here.
#'
#' @param statistic_player_season Long player-season statistics with `season`
#'   and `recorded_conference` (college rows carry the conference; NFL rows
#'   have none and drop out).
#'
#' @return A tibble, one row per `(season, conference)` seen in
#'   `statistic_player_season`, with integer `tier` and `tier_label`, sorted by season,
#'   then tier (strongest first), then conference.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' build_conference_tiers(example_target("statistic_player_season"))
#' # Realignment: the Pac-12 stops being a Power conference in 2024.
#' build_conference_tiers(tibble::tibble(
#'   season = c(2023L, 2024L),
#'   recorded_conference = "Pac-12"
#' ))
#' }
build_conference_tiers <- function(statistic_player_season) {
  rlang::check_installed("dplyr")
  tier_levels <- conference_tier_levels()
  power <- c("ACC", "SEC", "Big Ten", "Big 12", "Pac-12", "Pac-10", "Big East")
  g5 <- c(
    "American Athletic",
    "Mountain West",
    "Mid-American",
    "Sun Belt",
    "Conference USA",
    "FBS Independents",
    "Western Athletic"
  )
  dplyr::collect(statistic_player_season) |>
    dplyr::filter(!is.na(.data$recorded_conference)) |>
    dplyr::distinct(.data$season, conference = .data$recorded_conference) |>
    dplyr::mutate(
      tier = dplyr::case_when(
        .data$conference %in% power ~ 3L,
        .data$conference %in% g5 ~ 2L,
        .default = 1L
      ),
      # Pac-12 collapses to two teams in 2024-2025 -> no longer Power.
      tier = dplyr::if_else(
        .data$conference == "Pac-12" & .data$season >= 2024,
        2L,
        .data$tier
      ),
      # Western Athletic dropped FBS football after 2012 -> FCS thereafter.
      tier = dplyr::if_else(
        .data$conference == "Western Athletic" & .data$season >= 2013,
        1L,
        .data$tier
      ),
      tier_label = names(tier_levels)[match(.data$tier, unname(tier_levels))]
    ) |>
    dplyr::arrange(.data$season, dplyr::desc(.data$tier), .data$conference)
}
