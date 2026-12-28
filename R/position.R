# Position harmonization across the four player-position vocabularies (issue
# #49): recruiting (247-style codes), CFBD roster / picks (roster codes and
# long-form names), and nflverse draft picks / rosters (PFR-style codes).
# One code table, so a post or contract that groups positions cannot disagree
# with another about what "EDGE" or "IOL" means.

#' Harmonized position groups, in display order
#'
#' Shared by every harmonized position table. "Athlete" is its own category
#' because a recruit or college player listed as ATH has no position group to
#' transfer from; "Position not recorded" covers blanks and CFBD's `?`.
#'
#' @return A character vector of the eleven group labels.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' harmonized_position_levels()
#' }
harmonized_position_levels <- function() {
  c(
    "Quarterback",
    "Running back",
    "Receiver",
    "Tight end",
    "Offensive line",
    "Defensive line",
    "Linebacker",
    "Defensive back",
    "Special teams",
    "Athlete",
    "Position not recorded"
  )
}

#' Feeds whose position vocabularies are harmonized
#'
#' @return The five source names accepted by [harmonize_position()].
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' position_sources()
#' }
position_sources <- function() {
  c("recruiting", "roster", "picks", "nfl_draft", "nfl_roster")
}

#' Raw position code to harmonized group
#'
#' Every raw value observed in the five position feeds (recruiting, CFBD
#' roster and picks, nflverse draft picks and rosters) mapped to one of
#' [harmonized_position_levels()]. A new raw value that is not listed is
#' reported by [unmapped_positions()] and the position contract, never
#' silently grouped.
#' @return A named character vector: raw code (or long-form name) to group
#'   label.
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' map <- position_code_map()
#' map[c("EDGE", "IOL", "Cornerback", "ATH")]
#' }
position_code_map <- function() {
  quarterback <- c("QB", "PRO", "DUAL", "Quarterback")
  running_back <- c("RB", "FB", "APB", "Running Back", "Fullback")
  receiver <- c("WR", "Wide Receiver")
  tight_end <- c("TE", "Tight End")
  offensive_line <- c(
    "OL",
    "OT",
    "T",
    "G",
    "OG",
    "C",
    "OC",
    "IOL",
    "Offensive Tackle",
    "Offensive Guard",
    "Center"
  )
  defensive_line <- c(
    "DL",
    "DE",
    "DT",
    "NT",
    "EDGE",
    "SDE",
    "WDE",
    "Defensive End",
    "Defensive Tackle",
    "Defensive Edge"
  )
  linebacker <- c(
    "LB",
    "ILB",
    "OLB",
    "MLB",
    "Linebacker",
    "Inside Linebacker",
    "Outside Linebacker"
  )
  defensive_back <- c(
    "DB",
    "CB",
    "S",
    "SS",
    "FS",
    "SAF",
    "Defensive Back",
    "Cornerback",
    "Safety"
  )
  special_teams <- c(
    "K",
    "PK",
    "P",
    "LS",
    "PR",
    "KR",
    "Place Kicker",
    "Punter",
    "Long Snapper",
    "Kick Returner"
  )
  c(
    stats::setNames(rep("Quarterback", length(quarterback)), quarterback),
    stats::setNames(rep("Running back", length(running_back)), running_back),
    stats::setNames(rep("Receiver", length(receiver)), receiver),
    stats::setNames(rep("Tight end", length(tight_end)), tight_end),
    stats::setNames(
      rep("Offensive line", length(offensive_line)),
      offensive_line
    ),
    stats::setNames(
      rep("Defensive line", length(defensive_line)),
      defensive_line
    ),
    stats::setNames(rep("Linebacker", length(linebacker)), linebacker),
    stats::setNames(
      rep("Defensive back", length(defensive_back)),
      defensive_back
    ),
    stats::setNames(rep("Special teams", length(special_teams)), special_teams),
    ATH = "Athlete",
    `?` = "Position not recorded"
  )
}

#' Harmonize a raw position value into a shared position group
#'
#' Blank (`NA`) positions become "Position not recorded"; a raw value with no
#' mapping returns `NA` so callers and the contract can see it. `source` names
#' the feed the value came from and is validated, so a typo cannot silently
#' select the wrong vocabulary.
#'
#' @param position Character vector of raw position codes.
#' @param source One of [position_sources()].
#' @return Character vector of harmonized group labels (see
#'   [harmonized_position_levels()]); `NA` only for unmapped raw values.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' harmonize_position(c("QB", "OLB", "ATH", NA, "XYZ"), "recruiting")
#' harmonize_position(c("Running Back", "Linebacker"), "picks")
#' }
harmonize_position <- function(position, source) {
  source <- match.arg(source, position_sources())
  map <- position_code_map()
  position <- as.character(position)
  out <- unname(map[position])
  out[is.na(position)] <- "Position not recorded"
  out
}

#' Raw position values that the harmonization map does not cover
#'
#' The mapping-completeness check: every distinct non-blank raw value in each
#' feed must be listed in the code map.
#'
#' @param position Character vector of raw position codes from one feed.
#' @param source One of [position_sources()].
#' @return A character vector of the distinct non-blank raw values in
#'   `position` that the map does not cover (empty when all are mapped).
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' unmapped_positions(c("QB", "WR", "WILDCAT", NA), "roster")
#' }
unmapped_positions <- function(position, source) {
  source <- match.arg(source, position_sources())
  raw <- unique(stats::na.omit(as.character(position)))
  raw[is.na(harmonize_position(raw, source))]
}

#' Position-group labels, in display order
#'
#' @return A character vector of the nine reader-facing position groups.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' position_group_levels()
#' }
position_group_levels <- function() {
  c(
    "Quarterback",
    "Running back",
    "Receiver",
    "Tight end",
    "Offensive line",
    "Defensive line",
    "Linebacker",
    "Defensive back",
    "Special teams"
  )
}

# The one code -> group map; position_group() and position_group_case() read it.
position_group_codes <- c(
  QB = "Quarterback",
  RB = "Running back",
  FB = "Running back",
  WR = "Receiver",
  TE = "Tight end",
  T = "Offensive line",
  G = "Offensive line",
  C = "Offensive line",
  OL = "Offensive line",
  OT = "Offensive line",
  DL = "Defensive line",
  DE = "Defensive line",
  DT = "Defensive line",
  NT = "Defensive line",
  EDGE = "Defensive line",
  LB = "Linebacker",
  ILB = "Linebacker",
  OLB = "Linebacker",
  DB = "Defensive back",
  S = "Defensive back",
  CB = "Defensive back",
  PK = "Special teams",
  P = "Special teams",
  LS = "Special teams",
  PR = "Special teams",
  KR = "Special teams"
)

#' Map roster position codes to reader-facing position groups
#'
#' One map shared by every post and table, so numerators and denominators
#' group positions identically. Unknown codes (`?`, `ATH`, `NA`, anything
#' new) become "Position not recorded" rather than being dropped.
#'
#' @param position Character vector of CFBD roster position codes.
#' @return Character vector of group labels (see [position_group_levels()]).
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' roster <- load_fixture("roster")
#' dplyr::distinct(roster, position) |>
#'   dplyr::mutate(group = position_group(position))
#' position_group(c("EDGE", "ATH", NA))
#' }
position_group <- function(position) {
  stopifnot(is.character(position) || all(is.na(position)))
  map <- position_group_codes
  out <- unname(map[position])
  out[is.na(out)] <- "Position not recorded"
  out
}

#' Attach each eligible season's position group
#'
#' Joins the roster position listed for the player in that season (one row
#' per player-season: a mid-season move repeats the same position) and maps
#' it to its group with [position_group()].
#'
#' @param risk The risk set ([eligible_risk_set()]).
#' @param roster The `roster` table (`playerId`, `season`, `position`).
#' @return `risk` with `position` and `group`; no rows added or dropped.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' # Two eligible seasons, as from eligible_risk_set().
#' risk <- tibble::tibble(playerId = c("101", "201"), season = 2025L)
#' add_position_group(risk, load_fixture("roster"))
#' }
add_position_group <- function(risk, roster) {
  pos <- roster |>
    dplyr::distinct(.data$playerId, .data$season, .data$position) |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE)
  out <- risk |>
    dplyr::left_join(pos, by = c("playerId", "season")) |>
    dplyr::mutate(group = position_group(.data$position))
  stopifnot(nrow(out) == nrow(risk))
  out
}

#' Map combine position codes to reader-facing position groups
#'
#' The combine (nflverse, Pro Football Reference codes) labels positions its
#' own way (`OT`, `OG`, `EDGE`, `OLB`, `SAF`, ...). This maps them onto the
#' same groups as [position_group()], so combine and CFBD views group
#' positions identically. Unknown codes become "Position not recorded".
#'
#' @param pos Character vector of combine `pos` codes.
#' @return Character vector of group labels (see [position_group_levels()]).
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' cmb <- load_fixture("combine")
#' tibble::tibble(pos = cmb$pos, group = combine_position_group(cmb$pos))
#' combine_position_group(c("SAF", "OG", "CB/WR"))
#' }
combine_position_group <- function(pos) {
  stopifnot(is.character(pos) || all(is.na(pos)))
  map <- c(
    QB = "Quarterback",
    RB = "Running back",
    FB = "Running back",
    WR = "Receiver",
    TE = "Tight end",
    OT = "Offensive line",
    OG = "Offensive line",
    G = "Offensive line",
    C = "Offensive line",
    OL = "Offensive line",
    DE = "Defensive line",
    DT = "Defensive line",
    DL = "Defensive line",
    EDGE = "Defensive line",
    LB = "Linebacker",
    ILB = "Linebacker",
    OLB = "Linebacker",
    CB = "Defensive back",
    S = "Defensive back",
    SAF = "Defensive back",
    DB = "Defensive back",
    "CB/WR" = "Defensive back",
    K = "Special teams",
    P = "Special teams",
    LS = "Special teams"
  )
  out <- unname(map[pos])
  out[is.na(out)] <- "Position not recorded"
  out
}

#' The position-group mapping as a dbplyr expression
#'
#' [position_group()] for lazy tables: a `case_when()` over the same code map,
#' to splice into `mutate()` with `!!` (decision 0081).
#'
#' @param column Column name or symbol holding CFBD position codes.
#' @return A `case_when()` call; unknown codes give "Position not recorded".
#' @family shared helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' compute_derived(
#'   \(x) dplyr::mutate(x, group = !!position_group_case(position)),
#'   x = tibble::tibble(position = c("QB", "OT"))
#' )
#' }
position_group_case <- function(column) {
  column <- rlang::ensym(column)
  groups <- split(names(position_group_codes), unname(position_group_codes))
  branches <- lapply(
    names(groups),
    \(group) rlang::expr(!!column %in% !!groups[[group]] ~ !!group)
  )
  rlang::expr(
    dplyr::case_when(!!!branches, .default = "Position not recorded")
  )
}
