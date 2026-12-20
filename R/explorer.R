# Explorer assets (plans/explorer.md, decision 0046): slim JSON the OJS page
# fetches at runtime. R computes every derived value; the page only filters
# and draws.

#' Default explorer season
#'
#' The in-progress season: the latest season with a completed game. Before a
#' season's first game this is still the previous season, so the preseason
#' falls back on its own.
#'
#' @param games Cleaned games.
#' @return A single integer: the latest season with a completed game in
#'   `games`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_default_season(load_fixture("games"))
#' }
explorer_default_season <- function(games) {
  done <- games$season[games$completed %in% TRUE]
  if (length(done) == 0L) {
    cli::cli_abort("No completed games.")
  }
  as.integer(max(done))
}

#' Team sides of completed games
#'
#' One row per team per completed game (home and away), the base of the
#' team-season export.
#'
#' @param games Cleaned games.
#' @return A tibble, one row per team per completed game (two per game):
#'   `game_id`, `season`, `start`, `team_id`, `conference`, `classification`,
#'   `points`, `opp_points`, `elo_post`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_game_sides(load_fixture("games"))
#' }
explorer_game_sides <- function(games) {
  done <- dplyr::filter(games, .data$completed %in% TRUE)
  side <- function(us, them) {
    dplyr::transmute(
      done,
      game_id = .data$id,
      season = .data$season,
      start = .data$startDate,
      team_id = .data[[paste0(us, "Id")]],
      conference = .data[[paste0(us, "Conference")]],
      classification = .data[[paste0(us, "Classification")]],
      points = .data[[paste0(us, "Points")]],
      opp_points = .data[[paste0(them, "Points")]],
      elo_post = .data[[paste0(us, "PostgameElo")]]
    )
  }
  dplyr::bind_rows(side("home", "away"), side("away", "home"))
}

#' Explorer team-season table
#'
#' One row per FBS or FCS team per season with a completed game: record,
#' end-of-season Elo (the postgame Elo after the team's last game that has
#' one; FCS teams have none), the season-aware conference tier, and `win_pct`
#' (wins plus half of ties over games).
#'
#' @param games Cleaned games.
#' @param tiers Conference tiers (`season`, `conference`, `tier`, `tier_label`).
#' @return A tibble, one row per FBS or FCS team per season with a completed
#'   game (key `team_id`, `season`): record, points for and against, postgame
#'   Elo, conference and tier.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' build_explorer_team_season(load_fixture("games"), load_fixture("tiers"))
#' }
build_explorer_team_season <- function(games, tiers) {
  explorer_game_sides(games) |>
    dplyr::filter(
      .data$classification %in% c("fbs", "fcs"),
      !is.na(.data$points),
      !is.na(.data$opp_points)
    ) |>
    dplyr::arrange(.data$team_id, .data$season, .data$start) |>
    dplyr::summarise(
      conference = dplyr::last(.data$conference),
      classification = dplyr::last(.data$classification),
      games = dplyr::n(),
      wins = sum(.data$points > .data$opp_points),
      losses = sum(.data$points < .data$opp_points),
      ties = sum(.data$points == .data$opp_points),
      elo_end = as.integer(round(dplyr::last(
        .data$elo_post[!is.na(.data$elo_post)],
        default = NA_real_
      ))),
      .by = c("team_id", "season")
    ) |>
    dplyr::left_join(
      dplyr::select(tiers, "season", "conference", "tier", "tier_label"),
      by = c("season", "conference"),
      relationship = "many-to-one"
    ) |>
    # Tiers come from player_stats, so some FCS conference-seasons are absent;
    # FCS is tier 1 by definition (decision 0003).
    dplyr::mutate(
      fcs_gap = is.na(.data$tier) & .data$classification == "fcs",
      tier = dplyr::if_else(.data$fcs_gap, 1L, as.integer(.data$tier)),
      tier_label = dplyr::if_else(
        .data$fcs_gap,
        "FCS and below",
        .data$tier_label
      )
    ) |>
    dplyr::mutate(
      win_pct = round((.data$wins + 0.5 * .data$ties) / .data$games, 3)
    ) |>
    dplyr::select(
      "team_id",
      "season",
      "conference",
      "classification",
      "tier",
      "tier_label",
      "games",
      "wins",
      "losses",
      "ties",
      "elo_end",
      "win_pct"
    )
}

#' Explorer team dimension
#'
#' Display fields for every team in the team-season export, stored once so
#' `team_season.json` carries ids only (decision 0046). Colors go through the
#' shared valid-hex filter, falling back to the shared grey. The home-stadium
#' location places each team on the Teams map (decision 0047).
#'
#' @param teams Cleaned teams.
#' @param team_season Output of [build_explorer_team_season()].
#' @return A tibble, one row per team in `team_season` (key `team_id`):
#'   display name, abbreviation, colors and logo.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' build_explorer_teams(load_fixture("teams"), load_fixture("explorer_team_season"))
#' }
build_explorer_teams <- function(teams, team_season) {
  valid <- team_color_values(teams)
  teams |>
    dplyr::filter(.data$team_id %in% team_season$team_id) |>
    dplyr::transmute(
      team_id = .data$team_id,
      team = .data$team,
      mascot = .data$mascot,
      abbreviation = .data$abbreviation,
      color = dplyr::coalesce(unname(valid[.data$team]), "#6b7280"),
      alt_color = dplyr::if_else(
        grepl("^#[0-9A-Fa-f]{6}$", .data$alt_color),
        .data$alt_color,
        NA_character_
      ),
      logo = .data$logo_light,
      # Home stadium, for the Teams map (#48); a few FCS programs have none.
      latitude = round(.data$latitude, 3),
      longitude = round(.data$longitude, 3),
      city = .data$city,
      state = .data$state,
      venue = .data$venue
    ) |>
    dplyr::arrange(.data$team)
}

#' Source tables behind each explorer visual
#'
#' The page prints these as a "Data:" line linking to each table on the Data
#' page, so readers can look up where a chart comes from.
#'
#' @return A named list: one element per explorer visual, each a character
#'   vector of the source tables it reads.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' str(explorer_sources()[1:3])
#' }
explorer_sources <- function() {
  list(
    teams_landscape = c(
      "fact_game",
      "dimension_organization",
      "fact_organization_membership"
    ),
    team_view = c(
      "fact_game",
      "dimension_organization",
      "fact_organization_membership"
    ),
    team_season = c("fact_game", "dimension_organization"),
    game_timeline = c("fact_play", "fact_game", "statistic_player_play"),
    players = c(
      "statistic_player_season",
      "fact_membership_season",
      "dimension_organization",
      "fact_organization_membership",
      "outcomes",
      "picks"
    ),
    combine = c("combine", "statistic_player_season"),
    careers_draft = c(
      "picks",
      "dimension_organization",
      "fact_organization_membership"
    ),
    careers_nfl = c("picks", "nfl_draft_picks", "fact_membership_season"),
    careers_transfers = c(
      "statistic_player_season",
      "fact_membership_season",
      "fact_organization_membership"
    ),
    teams_map = c("dimension_organization", "fact_game")
  )
}

#' Explorer page metadata
#'
#' @param games Cleaned games.
#' @return A list: `default_season`, `seasons`, `default_team` (Texas, CFBD
#'   team id 251), `sources`, `positions` (the Players tab's stats, from
#'   [explorer_positions()], with a reader-facing `qualifier`), `outcomes`
#'   ([explorer_outcome_levels()]), `outcome_lanes`
#'   ([explorer_outcome_lanes()]), and the Combine tab's `combine_groups`,
#'   `combine_measures` and `combine_outcomes`.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' meta <- build_explorer_meta(load_fixture("games"))
#' meta$default_season
#' names(meta)
#' }
build_explorer_meta <- function(games) {
  done <- games$season[games$completed %in% TRUE]
  volume <- c(
    ATT = "pass attempts",
    CAR = "carries",
    REC = "catches",
    FGA = "field goal attempts",
    NO = "punts"
  )
  positions <- explorer_positions() |>
    dplyr::mutate(
      qualifier = dplyr::if_else(
        is.na(.data$min_stat_type),
        NA_character_,
        sprintf(
          "At least %d %s",
          as.integer(.data$min_value),
          volume[.data$min_stat_type]
        )
      )
    ) |>
    dplyr::select(
      "pos",
      "group",
      "key",
      "label",
      "format",
      "reverse",
      "qualifier"
    )
  list(
    default_season = explorer_default_season(games),
    seasons = sort(unique(as.integer(done))),
    default_team = 251L,
    sources = explorer_sources(),
    positions = positions,
    outcomes = explorer_outcome_levels(),
    outcome_lanes = explorer_outcome_lanes(),
    combine_groups = explorer_combine_groups(),
    combine_measures = explorer_combine_measures(),
    combine_outcomes = explorer_combine_outcome_levels()
  )
}

#' Serialize an explorer asset
#'
#' Data frames become arrays of row objects with `null` for NA; length-1
#' vectors become scalars, so `meta.json` reads naturally in JS.
#'
#' @param x A data frame or list.
#' @return A `json` string: data frames as arrays of row objects with `null`
#'   for `NA`, length-1 vectors as scalars.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_json(tibble::tibble(team = c("LSU", "Troy"), wins = c(9L, NA)))
#' explorer_json(list(default_season = 2025L, seasons = 2024:2025))
#' }
explorer_json <- function(x) {
  jsonlite::toJSON(
    x,
    dataframe = "rows",
    na = "null",
    auto_unbox = TRUE,
    digits = NA
  )
}

#' Gzipped size of an explorer asset
#'
#' Approximates what GitHub Pages transfers (`memCompress()` returns a zlib
#' stream, a few bytes off true gzip); the first-view budget is set in these
#' bytes (decision 0046).
#'
#' @param x A data frame or list.
#' @return A single integer: the zlib-compressed byte size of the asset's
#'   JSON, close to what GitHub Pages transfers.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_json_gzip_bytes(load_fixture("explorer_team_season"))
#' }
explorer_json_gzip_bytes <- function(x) {
  length(memCompress(charToRaw(explorer_json(x)), "gzip"))
}

#' Write explorer assets
#'
#' @param assets Named list of data frames / lists; names become file names.
#' @param dir Output directory (created if missing).
#' @return A character vector of the written paths, `<dir>/<name>.json` for
#'   each element of `assets`, for a `format = "file"` target.
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' dir <- tempfile()
#' paths <- write_explorer_assets(
#'   list(
#'     meta = build_explorer_meta(load_fixture("games")),
#'     teams = load_fixture("explorer_teams")
#'   ),
#'   dir = dir
#' )
#' basename(paths)
#' }
write_explorer_assets <- function(assets, dir = "vignettes/explorer-data") {
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  paths <- file.path(dir, paste0(names(assets), ".json"))
  for (i in seq_along(assets)) {
    writeLines(
      enc2utf8(explorer_json(assets[[i]])),
      paths[[i]],
      useBytes = TRUE
    )
  }
  paths
}

#' Link to a player's page on the site's Explorer
#'
#' The Players tab loads one position group at a time, so the link carries
#' the group's stat code. Offensive linemen have no stat page, so their link
#' is `NA`.
#'
#' @param player_id CFBD athlete id.
#' @param group Position group (see [position_group()]).
#' @param page The Explorer page, relative to the post.
#' @return Character vector of URLs (`NA` where the group has no page).
#' @family explorer assets
#' @export
#' @examples
#' \dontrun{
#' explorer_player_url(c("101", "201"), c("Running back", "Linebacker"))
#' explorer_player_url("999", "Position not recorded") # no Players page
#' }
explorer_player_url <- function(player_id, group, page = "explorer.html") {
  pos <- c(
    Quarterback = "QB",
    `Running back` = "RB",
    Receiver = "WR",
    `Tight end` = "TE",
    `Defensive line` = "DL",
    Linebacker = "LB",
    `Defensive back` = "DB",
    `Special teams` = "ST"
  )[group]
  dplyr::if_else(
    is.na(pos),
    NA_character_,
    sprintf("%s#tab=players&pos=%s&player=%s", page, pos, player_id)
  )
}
