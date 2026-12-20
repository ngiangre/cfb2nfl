# Players tab assets (plans/explorer.md step 4): one row per player-season
# per position group, with the group's headline stats and their percentiles
# already computed, plus each player's NFL outcome. The page only filters and
# draws.

#' Explorer headline stats by position group
#'
#' The stats the Players tab can plot for each position group, first one the
#' default. Offensive linemen have no box-score stats, so they have no row.
#' Rate stats carry a minimum volume (`min_stat_type` in the same category at
#' least `min_value`), so a backup with two attempts doesn't sit at the top.
#' `reverse` marks stats where lower is better (interceptions thrown).
#'
#' @return A tibble, one row per (position group, stat): `pos` (hash code),
#'   `group` (reader-facing label), `key` (column name in the asset),
#'   `category`, `stat_type`, `label`, `format` (`int`, `dec1` or `pct`),
#'   `reverse`, `min_stat_type`, `min_value`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' pos <- explorer_positions()
#' pos[
#'   pos$group == "Running back",
#'   c("key", "label", "format", "min_stat_type", "min_value")
#' ]
#' }
explorer_positions <- function() {
  tibble::tribble(
    ~pos , ~group           , ~key                , ~category       , ~stat_type , ~label                 , ~format , ~reverse , ~min_stat_type , ~min_value ,
    "QB" , "Quarterback"    , "passing_yds"       , "passing"       , "YDS"      , "Passing yards"        , "int"   , FALSE    , NA             , NA         ,
    "QB" , "Quarterback"    , "passing_td"        , "passing"       , "TD"       , "Passing touchdowns"   , "int"   , FALSE    , NA             , NA         ,
    "QB" , "Quarterback"    , "passing_int"       , "passing"       , "INT"      , "Interceptions thrown" , "int"   , TRUE     , "ATT"          ,        100 ,
    "QB" , "Quarterback"    , "passing_ypa"       , "passing"       , "YPA"      , "Yards per attempt"    , "dec1"  , FALSE    , "ATT"          ,        100 ,
    "QB" , "Quarterback"    , "passing_pct"       , "passing"       , "PCT"      , "Completion rate"      , "pct"   , FALSE    , "ATT"          ,        100 ,
    "QB" , "Quarterback"    , "rushing_yds"       , "rushing"       , "YDS"      , "Rushing yards"        , "int"   , FALSE    , NA             , NA         ,
    "RB" , "Running back"   , "rushing_yds"       , "rushing"       , "YDS"      , "Rushing yards"        , "int"   , FALSE    , NA             , NA         ,
    "RB" , "Running back"   , "rushing_td"        , "rushing"       , "TD"       , "Rushing touchdowns"   , "int"   , FALSE    , NA             , NA         ,
    "RB" , "Running back"   , "rushing_ypc"       , "rushing"       , "YPC"      , "Yards per carry"      , "dec1"  , FALSE    , "CAR"          ,         50 ,
    "RB" , "Running back"   , "receiving_yds"     , "receiving"     , "YDS"      , "Receiving yards"      , "int"   , FALSE    , NA             , NA         ,
    "WR" , "Receiver"       , "receiving_yds"     , "receiving"     , "YDS"      , "Receiving yards"      , "int"   , FALSE    , NA             , NA         ,
    "WR" , "Receiver"       , "receiving_rec"     , "receiving"     , "REC"      , "Receptions"           , "int"   , FALSE    , NA             , NA         ,
    "WR" , "Receiver"       , "receiving_td"      , "receiving"     , "TD"       , "Receiving touchdowns" , "int"   , FALSE    , NA             , NA         ,
    "WR" , "Receiver"       , "receiving_ypr"     , "receiving"     , "YPR"      , "Yards per catch"      , "dec1"  , FALSE    , "REC"          ,         15 ,
    "TE" , "Tight end"      , "receiving_yds"     , "receiving"     , "YDS"      , "Receiving yards"      , "int"   , FALSE    , NA             , NA         ,
    "TE" , "Tight end"      , "receiving_rec"     , "receiving"     , "REC"      , "Receptions"           , "int"   , FALSE    , NA             , NA         ,
    "TE" , "Tight end"      , "receiving_td"      , "receiving"     , "TD"       , "Receiving touchdowns" , "int"   , FALSE    , NA             , NA         ,
    "TE" , "Tight end"      , "receiving_ypr"     , "receiving"     , "YPR"      , "Yards per catch"      , "dec1"  , FALSE    , "REC"          ,         10 ,
    "DL" , "Defensive line" , "defense_sacks"     , "defensive"     , "SACKS"    , "Sacks"                , "dec1"  , FALSE    , NA             , NA         ,
    "DL" , "Defensive line" , "defense_tfl"       , "defensive"     , "TFL"      , "Tackles for loss"     , "dec1"  , FALSE    , NA             , NA         ,
    "DL" , "Defensive line" , "defense_hur"       , "defensive"     , "QB HUR"   , "Quarterback hurries"  , "int"   , FALSE    , NA             , NA         ,
    "DL" , "Defensive line" , "defense_tot"       , "defensive"     , "TOT"      , "Total tackles"        , "int"   , FALSE    , NA             , NA         ,
    "LB" , "Linebacker"     , "defense_tot"       , "defensive"     , "TOT"      , "Total tackles"        , "int"   , FALSE    , NA             , NA         ,
    "LB" , "Linebacker"     , "defense_tfl"       , "defensive"     , "TFL"      , "Tackles for loss"     , "dec1"  , FALSE    , NA             , NA         ,
    "LB" , "Linebacker"     , "defense_sacks"     , "defensive"     , "SACKS"    , "Sacks"                , "dec1"  , FALSE    , NA             , NA         ,
    "LB" , "Linebacker"     , "defense_pd"        , "defensive"     , "PD"       , "Passes defended"      , "int"   , FALSE    , NA             , NA         ,
    "DB" , "Defensive back" , "defense_pd"        , "defensive"     , "PD"       , "Passes defended"      , "int"   , FALSE    , NA             , NA         ,
    "DB" , "Defensive back" , "interceptions_int" , "interceptions" , "INT"      , "Interceptions"        , "int"   , FALSE    , NA             , NA         ,
    "DB" , "Defensive back" , "defense_tot"       , "defensive"     , "TOT"      , "Total tackles"        , "int"   , FALSE    , NA             , NA         ,
    "OL" , "Offensive line" , "roster_weight"     , "roster"        , "weight"   , "Weight (lb)"          , "int"   , FALSE    , NA             , NA         ,
    "OL" , "Offensive line" , "roster_height"     , "roster"        , "height"   , "Height (in)"          , "int"   , FALSE    , NA             , NA         ,
    "ST" , "Special teams"  , "kicking_fgm"       , "kicking"       , "FGM"      , "Field goals made"     , "int"   , FALSE    , NA             , NA         ,
    "ST" , "Special teams"  , "kicking_pct"       , "kicking"       , "PCT"      , "Field goal rate"      , "pct"   , FALSE    , "FGA"          ,         10 ,
    "ST" , "Special teams"  , "punting_ypp"       , "punting"       , "YPP"      , "Yards per punt"       , "dec1"  , FALSE    , "NO"           ,         20
  ) |>
    dplyr::mutate(
      min_stat_type = as.character(.data$min_stat_type),
      min_value = as.numeric(.data$min_value)
    )
}

#' Explorer outcome categories
#'
#' Reader-facing NFL outcome labels for the Players tab, in legend order,
#' with the outcome lane each belongs to and its colour. Colours are the
#' cards' ([ending_palette()], decision 0054): drafted in shades of drafted
#' green by round band ([leaf_palette()]), undrafted purple, No NFL pale
#' grey with a grey `stroke` so a dot shows on a white page. "Still playing"
#' is not an ending, so it takes a sand no card or position uses.
#'
#' @return A tibble: `outcome` (code), `label`, `lane` (an
#'   [explorer_outcome_lanes()] code), `color`, `stroke` (`NA` for none).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_outcome_levels()
#' }
explorer_outcome_levels <- function() {
  ends <- ending_palette()
  rounds <- leaf_palette()[paste("Drafted, round", c(1L, 3L, 6L))]
  tibble::tibble(
    outcome = c(
      "round_1",
      "rounds_2_to_3",
      "rounds_4_to_7",
      "undrafted_free_agent",
      "none",
      "active"
    ),
    label = c(
      "Drafted, round 1",
      "Drafted, rounds 2-3",
      "Drafted, rounds 4-7",
      "Signed as an undrafted free agent",
      "No NFL",
      "Still playing or draft pending"
    ),
    lane = c(
      "drafted",
      "drafted",
      "drafted",
      "undrafted_free_agent",
      "none",
      "active"
    ),
    color = unname(c(
      rounds,
      ends[c("Signed undrafted", "Eligibility ended, undrafted")],
      "#E8C07D"
    )),
    stroke = c(NA, NA, NA, NA, "#6B7280", NA)
  )
}

#' Explorer outcome lanes
#'
#' The Players tab's outcome rows ("By outcome" layout) and its Show filter,
#' in display order. Each [explorer_outcome_levels()] code belongs to one.
#'
#' @return A tibble: `lane` (code), `label`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_outcome_lanes()
#' }
explorer_outcome_lanes <- function() {
  tibble::tibble(
    lane = c("drafted", "undrafted_free_agent", "none", "active"),
    label = c(
      "Drafted",
      "Undrafted free agent",
      "No NFL",
      "Still playing or draft pending"
    )
  )
}

#' City of each NFL roster team abbreviation
#'
#' nflverse rosters name teams by abbreviation (spelled more than one way
#' across seasons, e.g. `BAL`/`BLT`); CFBD picks name them by city. Pairing
#' each drafted player's pick with his draft-year roster gives every
#' abbreviation its city from the data, the most common pairing winning.
#'
#' @param picks_nfl CFBD picks bridged to nflverse (see [link_nfl_draft()]):
#'   `gsis_id`, `year`, `nflTeam`.
#' @param nfl_rosters nflverse season rosters: `gsis_id`, `season`,
#'   `nfl_team`.
#' @return A tibble, one row per `nfl_team` abbreviation: `nfl_team`, `city`.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' explorer_nfl_team_cities(
#'   load_fixture("picks_nfl"),
#'   membership_nfl_roster(load_fixture("fact_membership_season"))
#' )
#' }
explorer_nfl_team_cities <- function(picks_nfl, nfl_rosters) {
  picks_nfl |>
    dplyr::filter(!is.na(.data$gsis_id), !is.na(.data$nflTeam)) |>
    dplyr::distinct(.data$gsis_id, season = .data$year, .data$nflTeam) |>
    dplyr::inner_join(
      nfl_rosters |>
        dplyr::filter(!is.na(.data$nfl_team)) |>
        dplyr::distinct(.data$gsis_id, .data$season, .data$nfl_team),
      by = c("gsis_id", "season"),
      relationship = "many-to-many"
    ) |>
    dplyr::count(.data$nfl_team, city = .data$nflTeam) |>
    dplyr::arrange(.data$nfl_team, dplyr::desc(.data$n), .data$city) |>
    dplyr::distinct(.data$nfl_team, .keep_all = TRUE) |>
    dplyr::select("nfl_team", "city")
}

#' When and where each undrafted free agent signed
#'
#' A player flagged `outcome_signed_undrafted_free_agent_next_draft` in `outcomes` is dated by his
#' first season on an NFL roster, and named by that season's team (its city
#' from `team_cities`, else the abbreviation).
#'
#' @param outcomes The `outcomes` table: `playerId`, `gsis_id`,
#'   `outcome_signed_undrafted_free_agent_next_draft`.
#' @param nfl_rosters nflverse season rosters: `gsis_id`, `season`,
#'   `nfl_team`.
#' @param team_cities Output of [explorer_nfl_team_cities()].
#' @return A tibble, one row per signed player: `playerId`, `udfa_season`,
#'   `udfa_team`.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' explorer_udfa_signings(
#'   load_fixture("outcomes"),
#'   membership_nfl_roster(load_fixture("fact_membership_season")),
#'   tibble::tibble(nfl_team = character(), city = character())
#' )
#' }
explorer_udfa_signings <- function(outcomes, nfl_rosters, team_cities) {
  outcomes |>
    dplyr::filter(
      .data$outcome_signed_undrafted_free_agent_next_draft %in% TRUE,
      !is.na(.data$gsis_id)
    ) |>
    dplyr::distinct(.data$playerId, .data$gsis_id) |>
    dplyr::inner_join(
      nfl_rosters |>
        dplyr::filter(!is.na(.data$gsis_id)) |>
        dplyr::distinct(.data$gsis_id, .data$season, .data$nfl_team) |>
        dplyr::arrange(.data$gsis_id, .data$season) |>
        dplyr::distinct(.data$gsis_id, .keep_all = TRUE),
      by = "gsis_id",
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      team_cities,
      by = "nfl_team",
      relationship = "many-to-one"
    ) |>
    dplyr::arrange(.data$playerId, .data$season) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::transmute(
      .data$playerId,
      udfa_season = as.integer(.data$season),
      udfa_team = dplyr::coalesce(.data$city, .data$nfl_team)
    )
}

#' Outcome code for a draft round
#'
#' Shared by the Players and Combine tabs: round 1, rounds 2-3, rounds
#' 4-7, as the codes in [explorer_outcome_levels()].
#'
#' @param round Integer draft rounds (`NA` for an undrafted player).
#' @return A character vector of outcome codes, `NA` where `round` is `NA`.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' explorer_round_outcome(c(1L, 2L, 5L, NA))
#' }
explorer_round_outcome <- function(round) {
  dplyr::case_when(
    round == 1L ~ "round_1",
    round %in% 2:3 ~ "rounds_2_to_3",
    round >= 4L ~ "rounds_4_to_7"
  )
}

#' Explorer player outcomes
#'
#' One row per player: the outcome chip at the end of a career. Drafted wins,
#' then a signed undrafted free agent, then a player still on a current-season
#' roster ("Still playing") or whose next draft is not in the data yet
#' (`right_censored`, "Draft pending"); everyone else is "No NFL". The draft detail is
#' the player's first pick after their first roster season, the same rule as
#' [career_end_status()]. A split transfer's earlier id (decision 0057) shows
#' his person's pick.
#'
#' @param career_end Output of [career_end_status()].
#' @param picks_nfl CFBD picks bridged to nflverse (see [link_nfl_draft()]).
#' @param current_season The in-progress season ([explorer_default_season()]).
#' @param udfa_signings Output of [explorer_udfa_signings()], to date and
#'   name each undrafted signing in its label, or `NULL` for the route alone.
#' @return A tibble, one row per career in `career_end` (key `playerId`),
#'   with the `person_identifier` it belongs to, `outcome` (an
#'   [explorer_outcome_levels()] code) and its `outcome_label` (e.g.
#'   "Drafted 2023, round 2, pick 40 (Chicago)").
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' load_fixture("explorer_player_outcomes")
#' }
build_explorer_player_outcomes <- function(
  career_end,
  picks_nfl,
  current_season,
  udfa_signings = NULL
) {
  draft <- picks_nfl |>
    dplyr::filter(!is.na(.data$playerId)) |>
    dplyr::inner_join(
      dplyr::select(career_end, "playerId", "first_season"),
      by = "playerId",
      relationship = "many-to-one"
    ) |>
    dplyr::filter(.data$year > .data$first_season) |>
    dplyr::arrange(.data$playerId, .data$year, .data$overall) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::select(
      person_identifier = "playerId",
      draft_year = "year",
      "round",
      "overall",
      "nflTeam"
    )
  if (is.null(udfa_signings)) {
    udfa_signings <- tibble::tibble(
      playerId = character(),
      udfa_season = integer(),
      udfa_team = character()
    )
  }
  # A career whose next draft is not in the data yet is pending, never No
  # NFL (career_end_status()'s right_censored; absent in older inputs).
  career_end$censored <- if ("right_censored" %in% names(career_end)) {
    career_end$right_censored %in% TRUE
  } else {
    FALSE
  }
  # The pick and the signing sit on the person's own id; a split
  # transfer's earlier id shows them too (decision 0057).
  with_person_id(career_end) |>
    dplyr::left_join(
      draft,
      by = "person_identifier",
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      dplyr::rename(udfa_signings, person_identifier = "playerId"),
      by = "person_identifier",
      relationship = "many-to-one"
    ) |>
    dplyr::mutate(
      drafted = .data$drafted & !is.na(.data$round),
      outcome = dplyr::case_when(
        .data$drafted ~ explorer_round_outcome(as.integer(.data$round)),
        .data$signed_undrafted_free_agent ~ "undrafted_free_agent",
        .data$last_season >= current_season ~ "active",
        .data$censored ~ "active",
        TRUE ~ "none"
      ),
      outcome_label = dplyr::case_when(
        .data$drafted ~ sprintf(
          "Drafted %d, round %d, pick %d (%s)",
          as.integer(.data$draft_year),
          as.integer(.data$round),
          as.integer(.data$overall),
          .data$nflTeam
        ),
        .data$outcome == "undrafted_free_agent" &
          !is.na(.data$udfa_season) ~ sprintf(
          "Signed as an undrafted free agent, %d (%s)",
          .data$udfa_season,
          .data$udfa_team
        ),
        .data$outcome ==
          "undrafted_free_agent" ~ "Signed as an undrafted free agent",
        .data$outcome == "active" & .data$last_season >= current_season ~
          "Still playing",
        .data$outcome == "active" ~ "Draft pending",
        TRUE ~ "No NFL"
      )
    ) |>
    dplyr::select("playerId", "person_identifier", "outcome", "outcome_label")
}

#' Position group per player-season
#'
#' The position comes from the season's stat line (the season's roster
#' position). A season with no recorded position takes the group, and the
#' position code shown beside the player's name, from the player's nearest
#' season that has one (the earlier season on a tie).
#'
#' @param roster Season roster (the membership view), for the season's
#'   recorded position.
#' @return A tibble keyed by `(playerId, season)`: `group`, `position` (the
#'   roster code, e.g. `"CB"`; `NA` when no season records one).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_player_groups(load_fixture("roster"))
#' }
explorer_player_groups <- function(roster) {
  seasons <- roster |>
    dplyr::distinct(.data$playerId, .data$season, .data$position) |>
    dplyr::mutate(group = position_group(.data$position)) |>
    dplyr::summarise(
      position = dplyr::first(
        .data$position[.data$group != "Position not recorded"],
        default = NA_character_
      ),
      group = dplyr::first(
        .data$group[.data$group != "Position not recorded"],
        default = "Position not recorded"
      ),
      .by = c("playerId", "season")
    )
  known <- dplyr::filter(seasons, .data$group != "Position not recorded")
  filled <- seasons |>
    dplyr::filter(.data$group == "Position not recorded") |>
    dplyr::select("playerId", "season") |>
    dplyr::inner_join(
      dplyr::rename(
        known,
        near = "season",
        near_group = "group",
        near_position = "position"
      ),
      by = "playerId",
      relationship = "many-to-many"
    ) |>
    dplyr::arrange(abs(.data$near - .data$season), .data$near) |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE) |>
    dplyr::select(
      "playerId",
      "season",
      fill = "near_group",
      fill_position = "near_position"
    )
  seasons |>
    dplyr::left_join(
      filled,
      by = c("playerId", "season"),
      relationship = "one-to-one"
    ) |>
    dplyr::mutate(
      filled = .data$group == "Position not recorded" & !is.na(.data$fill),
      group = dplyr::if_else(.data$filled, .data$fill, .data$group),
      position = dplyr::if_else(
        .data$filled,
        .data$fill_position,
        .data$position
      )
    ) |>
    dplyr::select("playerId", "season", "group", "position")
}

#' Percentile among the non-missing values
#'
#' 0 to 100, ties sharing the lower rank; a lone player sits at 100. With
#' `reverse = TRUE` a smaller value ranks higher (interceptions thrown).
#'
#' @param x A numeric vector.
#' @param reverse Rank smaller values higher?
#' @return A numeric vector the length of `x`: percentiles, `NA` where `x` is
#'   `NA`.
#' @family explorer assets
#' @keywords internal
#' @examples
#' \dontrun{
#' explorer_percentile(c(402, 911, 1204, NA))
#' explorer_percentile(c(3, 9, 12), reverse = TRUE)
#' }
explorer_percentile <- function(x, reverse = FALSE) {
  if (reverse) {
    x <- -x
  }
  n <- sum(!is.na(x))
  if (n <= 1L) {
    return(ifelse(is.na(x), NA_integer_, 100L))
  }
  as.integer(round(100 * dplyr::percent_rank(x)))
}

#' Explorer player-season table
#'
#' One row per player-season-team in a position group with a headline stat
#' (see [explorer_positions()]). Each stat has a value column (`<key>`) and a
#' percentile column (`<key>_pct`, 0-100) ranked within position group and
#' season among every player with the stat, across all tiers. A rate stat
#' below its minimum volume keeps its value but has no percentile, and a
#' lower-is-better stat is reversed so a higher percentile is always better.
#' Keys not in the row's group are `NA`.
#'
#' @param statistic_player_season Cleaned `statistic_player_season`
#'   (decision 0067); only the college rows carry recorded team/conference.
#' @param tiers Conference tiers.
#' @param teams Explorer teams ([build_explorer_teams()]): FBS and FCS names
#'   to `team_id`. Lower-division teams keep their name and have no id.
#' @param player_outcomes Output of [build_explorer_player_outcomes()]. Its
#'   `person_identifier` (decision 0057) keys a split transfer's seasons as one
#'   career; without it every id is its own person.
#' @param roster Cleaned roster, for the season's jersey number (display
#'   only). A player-team-season row is matched first, then any jersey the
#'   player wore that season (transfers).
#' @param current_season The in-progress season, for players with no
#'   outcome row (no roster career).
#' @return A tibble, one row per player-season with a stat line, plus the
#'   roster-only seasons of NFL entrants: `pos` (the Players-tab position
#'   code), `player_id` (the season's CFBD id), `person_identifier` (the career
#'   key), `name`, roster `position`, `jersey`, `season`, `team`,
#'   `team_id`, `conference`, `tier`, `outcome`, `outcome_label`, then each
#'   position's headline stat columns and their within-position percentiles
#'   (`<stat>_pct`).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' ps <- load_fixture("explorer_player_seasons")
#' ps[c("pos", "player_id", "name", "season", "team", "tier", "outcome")]
#' }
build_explorer_player_seasons <- function(
  statistic_player_season,
  tiers,
  teams,
  player_outcomes,
  roster,
  current_season
) {
  defs <- explorer_positions()
  # The defs table keeps the source statType spellings; the statistic table
  # stores snake-cased names (decision 0067), so the wanted keys are mapped.
  def_key <- function(category, stat_type) paste(category, stat_type)
  snake_key <- function(category, stat_type) {
    paste(category, statistic_name(stat_type))
  }
  wanted <- unique(c(
    snake_key(defs$category, defs$stat_type),
    snake_key(defs$category, defs$min_stat_type)[!is.na(defs$min_stat_type)]
  ))
  # The volume gates (min_stat_type, e.g. passing ATT) have no def row of
  # their own but their wide column still needs the def-key spelling.
  snake_keys <- wanted
  def_keys <- unique(c(
    def_key(defs$category, defs$stat_type),
    paste(defs$category, defs$min_stat_type)[!is.na(defs$min_stat_type)]
  ))
  college <- statistic_player_season |>
    dplyr::filter(.data$league == "college_football_data") |>
    dplyr::collect()
  wide <- college |>
    dplyr::filter(
      paste(.data$statistic_category, .data$statistic) %in% wanted
    ) |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      .data$season,
      team = .data$recorded_team_name,
      conference = .data$recorded_conference,
      col = paste(.data$statistic_category, .data$statistic),
      value = .data$statistic_value
    ) |>
    tidyr::pivot_wider(
      id_cols = c("playerId", "season", "team", "conference"),
      names_from = "col",
      values_from = "value",
      values_fn = sum
    ) |>
    dplyr::rename_with(
      ~ def_keys[match(.x, snake_keys)],
      dplyr::any_of(snake_keys)
    )
  names_by_id <- roster |>
    dplyr::distinct(
      .data$playerId,
      .data$season,
      .data$first_name,
      .data$last_name
    ) |>
    dplyr::mutate(
      player = dplyr::if_else(
        is.na(.data$first_name) | is.na(.data$last_name),
        NA_character_,
        paste(.data$first_name, .data$last_name)
      )
    ) |>
    # The name is static per player (decision 0009), and a player's only
    # surviving row can be a season with no roster row (FCS rosters start
    # later than CFBD's stats), so the lookup is per player, not per season.
    dplyr::filter(!is.na(.data$player)) |>
    dplyr::summarise(name = dplyr::last(.data$player), .by = "playerId")
  groups <- dplyr::distinct(defs, .data$pos, .data$group)
  base <- wide |>
    dplyr::left_join(
      explorer_player_groups(roster),
      by = c("playerId", "season"),
      relationship = "many-to-one"
    ) |>
    # A stat season whose roster row is missing (CFBD roster gaps) still
    # lists: the player's nearby roster position decides his group.
    dplyr::group_by(.data$playerId) |>
    tidyr::fill(.data$group, .data$position, .direction = "downup") |>
    dplyr::ungroup() |>
    dplyr::inner_join(groups, by = "group", relationship = "many-to-one")

  out <- lapply(split(base, base$pos), function(d) {
    pos_defs <- dplyr::filter(defs, .data$pos == d$pos[[1]])
    for (i in seq_len(nrow(pos_defs))) {
      def <- pos_defs[i, ]
      col <- paste(def$category, def$stat_type)
      v <- if (col %in% names(d)) d[[col]] else rep(NA_real_, nrow(d))
      d[[def$key]] <- v
      ok <- !is.na(v)
      if (!is.na(def$min_stat_type)) {
        vol_col <- paste(def$category, def$min_stat_type)
        vol <- if (vol_col %in% names(d)) {
          d[[vol_col]]
        } else {
          rep(NA_real_, nrow(d))
        }
        ok <- ok & !is.na(vol) & vol >= def$min_value
      }
      d[[paste0(def$key, "_pct")]] <- stats::ave(
        ifelse(ok, v, NA_real_),
        d$season,
        FUN = function(x) explorer_percentile(x, def$reverse)
      )
    }
    # A row needs at least one of its group's headline stats.
    d[rowSums(!is.na(d[pos_defs$key])) > 0, , drop = FALSE]
  })
  keys <- unique(defs$key)
  all <- dplyr::bind_rows(out)
  # A player who reached the NFL is findable whatever his stat sheet
  # (decision 0050): his roster seasons without a stat row are added with no
  # stats, and offensive linemen, who have no box-score stat, are listed on
  # roster weight and height, ranked among the NFL linemen of their season.
  # Only NFL entrants, to keep each group's file small.
  entrants <- player_outcomes$playerId[
    player_outcomes$outcome %in%
      c("round_1", "rounds_2_to_3", "rounds_4_to_7", "undrafted_free_agent")
  ]
  roster_defs <- dplyr::filter(defs, .data$category == "roster")
  ros <- roster |>
    dplyr::filter(.data$playerId %in% entrants) |>
    dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE) |>
    dplyr::mutate(group = position_group(.data$position)) |>
    dplyr::inner_join(groups, by = "group", relationship = "many-to-one") |>
    dplyr::anti_join(all, by = c("playerId", "season")) |>
    dplyr::left_join(
      college |>
        dplyr::distinct(
          team = .data$recorded_team_name,
          .data$season,
          conference = .data$recorded_conference
        ) |>
        dplyr::distinct(.data$team, .data$season, .keep_all = TRUE),
      by = c("team", "season"),
      relationship = "many-to-one"
    )
  if (nrow(ros) > 0) {
    ros$roster_name <- if (all(c("first_name", "last_name") %in% names(ros))) {
      dplyr::if_else(
        is.na(ros$first_name) | is.na(ros$last_name),
        NA_character_,
        paste(ros$first_name, ros$last_name)
      )
    } else {
      NA_character_
    }
    for (i in seq_len(nrow(roster_defs))) {
      def <- roster_defs[i, ]
      v <- if (def$stat_type %in% names(ros)) {
        as.numeric(ros[[def$stat_type]])
      } else {
        rep(NA_real_, nrow(ros))
      }
      v[ros$pos != def$pos] <- NA_real_
      ros[[def$key]] <- v
      ros[[paste0(def$key, "_pct")]] <- stats::ave(
        v,
        ros$season,
        FUN = function(x) explorer_percentile(x, def$reverse)
      )
    }
    ros <- dplyr::select(
      ros,
      "playerId",
      "season",
      "team",
      "conference",
      "group",
      "position",
      "pos",
      "roster_name",
      dplyr::any_of(c(roster_defs$key, paste0(roster_defs$key, "_pct")))
    )
    all <- dplyr::bind_rows(all, ros)
  }
  # Groups absent from the input still get their (empty) stat columns.
  for (col in setdiff(
    c(keys, paste0(keys, "_pct"), "roster_name"),
    names(all)
  )) {
    all[[col]] <- if (endsWith(col, "_pct")) {
      NA_integer_
    } else if (col == "roster_name") {
      NA_character_
    } else {
      NA_real_
    }
  }
  all |>
    # Jersey number for the season (display only): the roster row for the
    # same player-team-season wins, then any jersey the player wore that
    # season (a transfer's two teams can disagree).
    dplyr::left_join(
      roster |>
        dplyr::filter(!is.na(.data$jersey)) |>
        dplyr::summarise(
          jersey = dplyr::first(.data$jersey),
          .by = c("playerId", "season", "team")
        ),
      by = c("playerId", "season", "team"),
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      roster |>
        dplyr::filter(!is.na(.data$jersey)) |>
        dplyr::summarise(
          jersey_any = dplyr::first(.data$jersey),
          .by = c("playerId", "season")
        ),
      by = c("playerId", "season"),
      relationship = "many-to-one"
    ) |>
    dplyr::mutate(jersey = dplyr::coalesce(.data$jersey, .data$jersey_any)) |>
    dplyr::select(-"jersey_any") |>
    dplyr::left_join(
      names_by_id,
      by = "playerId",
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      dplyr::select(tiers, "season", "conference", "tier"),
      by = c("season", "conference"),
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      dplyr::select(teams, "team", "team_id"),
      by = "team",
      relationship = "many-to-one"
    ) |>
    dplyr::left_join(
      with_person_id(player_outcomes),
      by = "playerId",
      relationship = "many-to-one"
    ) |>
    dplyr::mutate(
      person_identifier = dplyr::coalesce(
        .data$person_identifier,
        .data$playerId
      ),
      last_stat_season = max(.data$season),
      .by = "playerId"
    ) |>
    dplyr::mutate(
      tier = as.integer(dplyr::coalesce(.data$tier, 1L)),
      no_row = is.na(.data$outcome),
      outcome = dplyr::case_when(
        !.data$no_row ~ .data$outcome,
        .data$last_stat_season >= current_season ~ "active",
        TRUE ~ "none"
      ),
      outcome_label = dplyr::case_when(
        !.data$no_row ~ .data$outcome_label,
        .data$outcome == "active" ~ "Still playing",
        TRUE ~ "No NFL"
      ),
      name = dplyr::coalesce(.data$name, .data$roster_name),
      dplyr::across(dplyr::ends_with("_pct"), as.integer)
    ) |>
    dplyr::select(
      "pos",
      player_id = "playerId",
      "person_identifier",
      "name",
      "position",
      "jersey",
      "season",
      "team",
      "team_id",
      "conference",
      "tier",
      "outcome",
      "outcome_label",
      dplyr::all_of(c(keys, paste0(keys, "_pct")))
    ) |>
    dplyr::arrange(.data$pos, .data$season, .data$player_id)
}

#' Write the Players tab assets
#'
#' One parquet file per position group, `players/<pos>.parquet`, carrying
#' only that group's stat columns, sorted by season. The team name is kept
#' only for teams without an id (the page reads names from `teams.json`), and
#' the `person_identifier` only where it differs from `player_id` (a split transfer's
#' earlier id; the page falls back to `player_id`).
#' Files are uncompressed because GitHub Pages gzips them in transit, which
#' beats snappy plus gzip. The directory is cleared first so a dropped group
#' leaves no stale file.
#'
#' @param player_seasons Output of [build_explorer_player_seasons()].
#' @param dir Output directory.
#' @return The written paths.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' paths <- write_explorer_players(
#'   load_fixture("explorer_player_seasons"),
#'   dir = tempfile()
#' )
#' basename(paths)
#' }
write_explorer_players <- function(
  player_seasons,
  dir = "vignettes/explorer-data"
) {
  out_dir <- file.path(dir, "players")
  unlink(out_dir, recursive = TRUE)
  dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
  defs <- explorer_positions()
  common <- c(
    "player_id",
    "person_identifier",
    "name",
    "position",
    "jersey",
    "season",
    "team",
    "team_id",
    "tier",
    "outcome",
    "outcome_label"
  )
  paths <- character()
  for (p in unique(defs$pos)) {
    keys <- defs$key[defs$pos == p]
    d <- player_seasons |>
      dplyr::filter(.data$pos == p) |>
      dplyr::select(dplyr::all_of(c(common, keys, paste0(keys, "_pct")))) |>
      dplyr::mutate(
        season = as.integer(.data$season),
        jersey = as.integer(.data$jersey),
        team_id = as.integer(.data$team_id),
        team = dplyr::if_else(is.na(.data$team_id), .data$team, NA_character_),
        person_identifier = dplyr::if_else(
          .data$person_identifier == .data$player_id,
          NA_character_,
          .data$person_identifier
        )
      ) |>
      dplyr::arrange(.data$season, .data$player_id)
    path <- file.path(out_dir, paste0(p, ".parquet"))
    arrow::write_parquet(d, path, compression = "uncompressed")
    paths <- c(paths, path)
  }
  paths
}
