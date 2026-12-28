# Position paths (issue #49): each player's position as recruiting, the
# roster, the draft and the NFL roster record it, harmonized through the
# shared code table in position.R.

#' Build the per-player position path (HS -> college -> NFL)
#'
#' One row per college athlete id (decision 0021 recipe), chaining the three
#' harmonized positions:
#' - **HS** is taken from the id-joined recruit only when a guard passes
#'   ([recruit_link_method()], decisions 0013 and 0036): exact name agreement,
#'   or a name variant plus a school + class year match, or (when no college
#'   name is on file) the school + class year match alone. The college name is
#'   the stat-line name where one exists, else the draft-listed name.
#'   `hs_link_method` records which guard passed.
#' - **College** groups come from the roster position in each season, ignoring
#'   blanks. The first, last, and modal (most seasons, then most recent) groups
#'   are kept, plus a flag for any in-college change of group.
#' - **NFL** is the nflverse draft position of the slot-linked pick
#'   (decision 0014). A player with more than one CFBD pick (id reuse,
#'   decision 0022) is not linked.
#'
#' Reused athlete ids are excluded from the universe (decision 0022).
#'
#' @param roster Cleaned roster (`playerId`, `season`, `team`, `position`).
#' @param recruiting Cleaned recruiting table (one row per `playerId`).
#' @param player_season Player-season backbone; supplies the college name.
#' @param picks_nfl Output of [link_nfl_draft()] (`playerId`, `gsis_id`,
#'   `nfl_matched`, `name`).
#' @param nfl_draft_picks Cleaned nflverse draft picks (`gsis_id`, `position`).
#' @param reused Athlete ids to exclude (see [reused_ids()]).
#' @return A tibble, one row per non-reused college athlete id: the linked
#'   recruit's position group and `hs_link_method`, the first, last and modal
#'   college groups and an in-college change flag, and the drafted player's
#'   nflverse position group.
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' path <- build_position_path(
#'   load_fixture("roster"),
#'   load_fixture("recruiting"),
#'   load_fixture("player_season"),
#'   load_fixture("picks_nfl"),
#'   load_fixture("nfl_draft_picks")
#' )
#' # Hollis's recruiting record is someone else's, so no high-school link; Brooks
#' # is drafted, but his id is on two CFBD picks (2026 and 1985), so no NFL link.
#' path[c(
#'   "playerId",
#'   "hs_link_method",
#'   "hs_group",
#'   "college_modal_group",
#'   "drafted",
#'   "nfl_linked"
#' )]
#' }
build_position_path <- function(
  roster,
  recruiting,
  player_season,
  picks_nfl,
  nfl_draft_picks,
  reused = character()
) {
  check_columns(roster, c("playerId", "season", "team", "position"))
  check_columns(
    recruiting,
    c(
      "playerId",
      "recruit_name",
      "committed_to",
      "hs_class",
      "recruit_position"
    )
  )
  check_columns(player_season, c("playerId", "player"))
  check_columns(picks_nfl, c("playerId", "name", "gsis_id", "nfl_matched"))
  check_columns(nfl_draft_picks, c("gsis_id", "position"))
  stopifnot(is.character(reused))
  universe <- roster |>
    dplyr::filter(!is.na(.data$playerId), !.data$playerId %in% reused) |>
    dplyr::distinct(.data$playerId)

  names_tbl <- dplyr::bind_rows(
    player_season |>
      dplyr::transmute(playerId = .data$playerId, player = .data$player),
    picks_nfl |>
      dplyr::filter(!is.na(.data$playerId)) |>
      dplyr::transmute(playerId = .data$playerId, player = .data$name)
  ) |>
    dplyr::filter(!is.na(.data$player)) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE)

  # HS: the guard decides which id-joined recruit row is trusted (decision
  # 0036 extends 0013's name guard with school + class year); the position is
  # read from that same recruit only when a guard passes.
  early <- roster |>
    dplyr::semi_join(universe, by = "playerId") |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      first_season = min(.data$season),
      early_teams = list(unique(.data$team[
        .data$season <= min(.data$season) + 1L
      ])),
      .groups = "drop"
    )
  hs <- universe |>
    dplyr::inner_join(recruiting, by = "playerId") |>
    dplyr::left_join(names_tbl, by = "playerId") |>
    dplyr::left_join(early, by = "playerId") |>
    dplyr::mutate(
      hs_link_method = recruit_link_method(
        .data$player,
        .data$recruit_name,
        .data$committed_to,
        .data$hs_class,
        .data$first_season,
        .data$early_teams
      ),
      hs_linked = !is.na(.data$hs_link_method),
      hs_class = dplyr::if_else(.data$hs_linked, .data$hs_class, NA_integer_),
      hs_group = dplyr::if_else(
        .data$hs_linked,
        harmonize_position(.data$recruit_position, "recruiting"),
        NA_character_
      )
    ) |>
    dplyr::select(
      "playerId",
      "hs_linked",
      "hs_link_method",
      "hs_class",
      "hs_group"
    )

  # College: recorded roster positions only, one row per player-season-group.
  college_obs <- roster |>
    dplyr::semi_join(universe, by = "playerId") |>
    dplyr::transmute(
      playerId = .data$playerId,
      season = .data$season,
      group = harmonize_position(.data$position, "roster")
    ) |>
    dplyr::filter(.data$group != "Position not recorded") |>
    dplyr::distinct() |>
    dplyr::arrange(.data$playerId, .data$season, .data$group)

  first_grp <- college_obs |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::select("playerId", college_first_group = "group")
  last_grp <- college_obs |>
    dplyr::arrange(.data$playerId, dplyr::desc(.data$season), .data$group) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::select("playerId", college_last_group = "group")
  modal_grp <- college_obs |>
    dplyr::group_by(.data$playerId, .data$group) |>
    dplyr::summarise(
      n_seasons = dplyr::n_distinct(.data$season),
      last_season = max(.data$season),
      .groups = "drop"
    ) |>
    dplyr::arrange(
      .data$playerId,
      dplyr::desc(.data$n_seasons),
      dplyr::desc(.data$last_season)
    ) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::select("playerId", college_modal_group = "group")
  college <- college_obs |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      college_seasons = dplyr::n_distinct(.data$season),
      college_groups = dplyr::n_distinct(.data$group),
      .groups = "drop"
    ) |>
    dplyr::left_join(first_grp, by = "playerId") |>
    dplyr::left_join(last_grp, by = "playerId") |>
    dplyr::left_join(modal_grp, by = "playerId")

  # NFL: one CFBD pick per id, slot-linked, then the nflverse draft position.
  # Null gsis ids are dropped from the lookup: dplyr matches NA to NA by
  # default, which would fan a null-id pick out to every null-id draftee.
  nfl_pos <- nfl_draft_picks |>
    dplyr::filter(!is.na(.data$gsis_id)) |>
    dplyr::transmute(gsis_id = .data$gsis_id, nfl_position = .data$position)
  nfl <- picks_nfl |>
    dplyr::filter(
      !is.na(.data$playerId),
      .data$playerId %in% universe$playerId
    ) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      n_picks = dplyr::n(),
      gsis_id = dplyr::first(.data$gsis_id),
      nfl_matched = dplyr::first(.data$nfl_matched),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      drafted = TRUE,
      nfl_linked = .data$n_picks == 1L &
        dplyr::coalesce(.data$nfl_matched, FALSE)
    ) |>
    dplyr::left_join(nfl_pos, by = "gsis_id") |>
    dplyr::mutate(
      nfl_group = dplyr::if_else(
        .data$nfl_linked,
        harmonize_position(.data$nfl_position, "nfl_draft"),
        NA_character_
      )
    ) |>
    dplyr::select("playerId", "drafted", "nfl_linked", "nfl_group")

  universe |>
    dplyr::left_join(hs, by = "playerId") |>
    dplyr::left_join(college, by = "playerId") |>
    dplyr::left_join(nfl, by = "playerId") |>
    dplyr::mutate(
      hs_linked = dplyr::coalesce(.data$hs_linked, FALSE),
      college_seasons = dplyr::coalesce(.data$college_seasons, 0L),
      college_groups = dplyr::coalesce(.data$college_groups, 0L),
      college_changed = .data$college_groups > 1L,
      drafted = dplyr::coalesce(.data$drafted, FALSE),
      nfl_linked = dplyr::coalesce(.data$nfl_linked, FALSE)
    ) |>
    dplyr::select(
      "playerId",
      "hs_linked",
      "hs_link_method",
      "hs_class",
      "hs_group",
      "college_seasons",
      "college_groups",
      "college_first_group",
      "college_last_group",
      "college_modal_group",
      "college_changed",
      "drafted",
      "nfl_linked",
      "nfl_group"
    )
}

#' Expected sizes for the position-path contract
#'
#' The universe is the non-reused roster athlete ids. The coverage denominator
#' is 2010+ draft picks whose id is in that universe and is not shared by
#' another pick (an id shared by two picks is not slot-linked, decision 0022).
#'
#' @param roster Cleaned roster.
#' @param picks_nfl Output of [link_nfl_draft()].
#' @param reused Reused athlete ids (see [reused_ids()]).
#' @param recruiting Cleaned recruiting table; `NULL` leaves
#'   `n_recruits_universe` as `NULL`.
#' @return A list with `n_universe`, `n_picks_universe`, and
#'   `n_recruits_universe` (recruit ids in the universe).
#' @family features stage
#' @export
#' @examples
#' \dontrun{
#' # Four non-reused ids; Brooks's pick is not counted because id 101 is on two picks.
#' build_position_universe_counts(
#'   load_fixture("roster"),
#'   load_fixture("picks_nfl"),
#'   recruiting = load_fixture("recruiting")
#' )
#' }
build_position_universe_counts <- function(
  roster,
  picks_nfl,
  reused = character(),
  recruiting = NULL
) {
  check_columns(roster, c("playerId"))
  check_columns(picks_nfl, c("playerId", "year"))
  stopifnot(is.character(reused))
  if (!is.null(recruiting)) {
    check_columns(recruiting, "playerId")
  }
  ids <- unique(roster$playerId[
    !is.na(roster$playerId) & !roster$playerId %in% reused
  ])
  shared <- picks_nfl$playerId[
    !is.na(picks_nfl$playerId) & duplicated(picks_nfl$playerId)
  ]
  in_universe <- !is.na(picks_nfl$playerId) &
    picks_nfl$playerId %in% ids &
    !picks_nfl$playerId %in% shared &
    picks_nfl$year >= 2010L
  list(
    n_universe = length(ids),
    n_picks_universe = sum(in_universe),
    n_recruits_universe = if (!is.null(recruiting)) {
      sum(unique(recruiting$playerId) %in% ids)
    }
  )
}
