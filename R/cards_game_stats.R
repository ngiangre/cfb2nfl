# Game-stat distributions card (feature F25): the per-game values of every
# count stat in the box score, by position group and by conference, season
# by season. Data only: games with no line and recorded zeros are not drawn
# (the zero and participation layer belongs to the model, issue #169).

#' Count stats of the box score, with the card's bin widths
#'
#' One row per count stat in the college rows of `statistic_player_game`.
#' The table already splits composite strings into single measures, so
#' completions and attempts, and field goals and extra points made and
#' attempted, are plain statistics; averages, longest gains,
#' percentages and QBR are left out because they are computed from the
#' counts. Yards are binned 10 or 25 wide, sacks and tackles for loss (which
#' come in halves) 0.5, every other count 1.
#'
#' @return A tibble: `category`, `stat_type`, `stat` (the two pasted, the
#'   key; CFBD's spelling, kept so the card's keys stay stable), reader-facing
#'   `label`, bin `width`, and `statistic_category`/`statistic`, the same stat
#'   as `statistic_player_game` names it (snake case; the six split
#'   measures are `completions`, `attempts`, `field_goals_made`,
#'   `field_goal_attempts`, `extra_points_made`, `extra_point_attempts`).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' cat <- game_stat_catalog()
#' cat[cat$category %in% c("rushing", "defensive"), c("stat", "label", "width")]
#' }
game_stat_catalog <- function() {
  tibble::tribble(
    ~category       , ~stat_type , ~label                            , ~width ,
    "passing"       , "COMP"     , "Passing: completions"            ,  1     ,
    "passing"       , "ATT"      , "Passing: attempts"               ,  1     ,
    "passing"       , "YDS"      , "Passing: yards"                  , 25     ,
    "passing"       , "TD"       , "Passing: touchdowns"             ,  1     ,
    "passing"       , "INT"      , "Passing: interceptions thrown"   ,  1     ,
    "rushing"       , "CAR"      , "Rushing: carries"                ,  1     ,
    "rushing"       , "YDS"      , "Rushing: yards"                  , 10     ,
    "rushing"       , "TD"       , "Rushing: touchdowns"             ,  1     ,
    "receiving"     , "REC"      , "Receiving: catches"              ,  1     ,
    "receiving"     , "YDS"      , "Receiving: yards"                , 10     ,
    "receiving"     , "TD"       , "Receiving: touchdowns"           ,  1     ,
    "defensive"     , "TOT"      , "Defense: total tackles"          ,  1     ,
    "defensive"     , "SOLO"     , "Defense: solo tackles"           ,  1     ,
    "defensive"     , "TFL"      , "Defense: tackles for loss"       ,  0.5   ,
    "defensive"     , "SACKS"    , "Defense: sacks"                  ,  0.5   ,
    "defensive"     , "PD"       , "Defense: passes defended"        ,  1     ,
    "defensive"     , "QB HUR"   , "Defense: quarterback hurries"    ,  1     ,
    "defensive"     , "TD"       , "Defense: touchdowns"             ,  1     ,
    "fumbles"       , "FUM"      , "Fumbles: fumbles"                ,  1     ,
    "fumbles"       , "LOST"     , "Fumbles: fumbles lost"           ,  1     ,
    "fumbles"       , "REC"      , "Fumbles: fumbles recovered"      ,  1     ,
    "interceptions" , "INT"      , "Interceptions: interceptions"    ,  1     ,
    "interceptions" , "YDS"      , "Interceptions: return yards"     , 10     ,
    "interceptions" , "TD"       , "Interceptions: touchdowns"       ,  1     ,
    "kickReturns"   , "NO"       , "Kick returns: returns"           ,  1     ,
    "kickReturns"   , "YDS"      , "Kick returns: yards"             , 10     ,
    "kickReturns"   , "TD"       , "Kick returns: touchdowns"        ,  1     ,
    "puntReturns"   , "NO"       , "Punt returns: returns"           ,  1     ,
    "puntReturns"   , "YDS"      , "Punt returns: yards"             , 10     ,
    "puntReturns"   , "TD"       , "Punt returns: touchdowns"        ,  1     ,
    "punting"       , "NO"       , "Punting: punts"                  ,  1     ,
    "punting"       , "YDS"      , "Punting: yards"                  , 25     ,
    "punting"       , "In 20"    , "Punting: inside the 20"          ,  1     ,
    "punting"       , "TB"       , "Punting: touchbacks"             ,  1     ,
    "kicking"       , "FGM"      , "Kicking: field goals made"       ,  1     ,
    "kicking"       , "FGA"      , "Kicking: field goals attempted"  ,  1     ,
    "kicking"       , "XPM"      , "Kicking: extra points made"      ,  1     ,
    "kicking"       , "XPA"      , "Kicking: extra points attempted" ,  1     ,
    "kicking"       , "PTS"      , "Kicking: points"                 ,  1
  ) |>
    dplyr::mutate(
      stat = paste(.data$category, .data$stat_type),
      statistic_category = statistic_name(.data$category),
      statistic = dplyr::coalesce(
        unname(split_measure[.data$stat]),
        statistic_name(.data$stat_type)
      ),
      .after = 2
    )
}

# Catalog stats the long table names differently from CFBD's abbreviation
# (the composite strings it split into single measures).
split_measure <- c(
  `passing COMP` = "completions",
  `passing ATT` = "attempts",
  `kicking FGM` = "field_goals_made",
  `kicking FGA` = "field_goal_attempts",
  `kicking XPM` = "extra_points_made",
  `kicking XPA` = "extra_point_attempts"
)

#' Per-game values of every count stat, from the long box score
#'
#' Regular-season college rows through `through`, derived stats dropped, and
#' only recorded, non-zero values kept: a recorded zero (a defender with
#' tackles but no pass defended) is not drawn, and neither is a game with no
#' line. Negative yards are kept. The long table carries no team, conference
#' or season type, so those come from the player-game table.
#'
#' @param statistic_player_game Long player-game statistics
#'   (`statistic_player_game`; a data frame or the lazy dataset). Only college
#'   rows are read.
#' @param player_game Output of [build_player_game()]: `playerId`, `gameId`,
#'   `seasonType`, `team` and `team_conference`. A line whose player-game has
#'   no resolved team keeps `NA` team and conference.
#' @param through Last season kept (the last complete one, so the season in
#'   progress does not change the shapes).
#' @return A tibble: `playerId`, `gameId`, `season`, `team`, `conference`,
#'   `stat` (see [game_stat_catalog()]) and numeric `value`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' gps <- load_fixture("statistic_player_game")
#' pg <- load_fixture("player_game")
#' values <- game_stat_values(gps, pg, through = 2025L)
#' values
#' }
game_stat_values <- function(statistic_player_game, player_game, through) {
  check_columns(
    statistic_player_game,
    c(
      "league",
      "game_identifier",
      "identifier_value",
      "season",
      "statistic_category",
      "statistic",
      "statistic_value"
    )
  )
  check_columns(
    player_game,
    c("playerId", "gameId", "seasonType", "team", "team_conference")
  )
  stopifnot("`through` must be a number." = is.numeric(through))
  cols <- c(
    "league",
    "game_identifier",
    "identifier_value",
    "season",
    "statistic_category",
    "statistic",
    "statistic_value"
  )
  long <- collect_cols(statistic_player_game, cols) |>
    dplyr::select(dplyr::all_of(cols)) |>
    dplyr::filter(
      .data$league == "college_football_data",
      .data$season <= through,
      !is.na(.data$statistic_value),
      .data$statistic_value != 0
    ) |>
    dplyr::mutate(
      playerId = as.character(.data$identifier_value),
      gameId = as.integer(.data$game_identifier)
    )
  lines <- collect_cols(
    player_game,
    c("playerId", "gameId", "seasonType", "team", "team_conference")
  ) |>
    dplyr::transmute(
      playerId = as.character(.data$playerId),
      gameId = as.integer(.data$gameId),
      .data$seasonType,
      .data$team,
      conference = .data$team_conference
    )
  long |>
    dplyr::inner_join(
      game_stat_catalog() |>
        dplyr::select("stat", "statistic_category", "statistic"),
      by = c("statistic_category", "statistic")
    ) |>
    dplyr::inner_join(
      lines,
      by = c("playerId", "gameId"),
      relationship = "many-to-one"
    ) |>
    dplyr::filter(.data$seasonType == "regular") |>
    dplyr::transmute(
      .data$playerId,
      .data$gameId,
      .data$season,
      .data$team,
      .data$conference,
      .data$stat,
      value = .data$statistic_value
    ) |>
    dplyr::arrange(.data$stat, .data$season, .data$gameId, .data$playerId)
}

#' Fixed histogram bins for each stat, from the pooled values
#'
#' Decided once over every season, conference and group, so every panel and
#' every slider frame shares its bars. Bins start at the lowest value,
#' floored to the [game_stat_catalog()] width (with an edge at 0), and the
#' last bin is open, from the 99.5th percentile rounded up to the width, so
#' a few implausible games (100 carries) do not stretch the axis.
#'
#' @param values Output of [game_stat_values()] (at least `stat`, `value`).
#' @return A tibble: `stat`, `width`, `lo` (first bin edge) and `top` (the
#'   start of the open last bin).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' gps <- load_fixture("statistic_player_game")
#' pg <- load_fixture("player_game")
#' values <- game_stat_values(gps, pg, through = 2025L)
#' game_stat_bins(values)
#' }
game_stat_bins <- function(values) {
  check_columns(values, c("stat", "value"))
  values |>
    dplyr::inner_join(
      game_stat_catalog() |> dplyr::select("stat", "width"),
      by = "stat"
    ) |>
    dplyr::summarise(
      lo = min(floor(min(.data$value) / .data$width[1]) * .data$width[1], 0),
      top = ceiling(
        stats::quantile(.data$value, 0.995, names = FALSE) / .data$width[1]
      ) *
        .data$width[1],
      .by = c("stat", "width")
    ) |>
    dplyr::mutate(top = pmax(.data$top, .data$lo + .data$width))
}

#' Count values into the fixed bins
#'
#' @param values Output of [game_stat_values()], plus any grouping columns.
#' @param bins Output of [game_stat_bins()].
#' @param .by Grouping columns kept beside `stat` (e.g. season, group).
#' @return A tibble: `stat`, the `.by` columns, `bin` (its lower edge; the
#'   open last bin is `top`), `lo`, `width`, `top` and `games`. The games add
#'   up to the rows of `values`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' gps <- load_fixture("statistic_player_game")
#' pg <- load_fixture("player_game")
#' values <- game_stat_values(gps, pg, through = 2025L)
#' binned <- bin_game_stats(values, game_stat_bins(values), .by = "team")
#' binned
#' sum(binned$games) == nrow(values) # every value lands in one bin
#' }
bin_game_stats <- function(values, bins, .by = NULL) {
  check_columns(values, c("stat", "value", .by))
  check_columns(bins, c("stat", "lo", "width", "top"))
  values |>
    dplyr::inner_join(bins, by = "stat") |>
    dplyr::mutate(
      bin = pmin(
        .data$lo + floor((.data$value - .data$lo) / .data$width) * .data$width,
        .data$top
      )
    ) |>
    dplyr::count(
      .data$stat,
      dplyr::across(dplyr::all_of(.by)),
      .data$bin,
      .data$lo,
      .data$width,
      .data$top,
      name = "games"
    ) |>
    dplyr::relocate("lo", "width", "top", .after = "bin")
}

#' Reader-facing label of a bin
#'
#' @param bin Lower edge of the bin.
#' @param width Bin width.
#' @param top Start of the open last bin.
#' @return Character: the value for one-value bins, "0 to 9" for wider
#'   ones, "450 or more" for the last.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' game_stat_bin_label(bin = c(3, 0, 450), width = c(1, 10, 10), top = 450)
#' }
game_stat_bin_label <- function(bin, width, top) {
  stopifnot(
    "`bin`, `width` and `top` must be numeric." = is.numeric(bin) &&
      is.numeric(width) &&
      is.numeric(top)
  )
  dplyr::case_when(
    bin >= top ~ paste(format(top, trim = TRUE), "or more"),
    width <= 1 ~ format(bin, trim = TRUE, drop0trailing = TRUE),
    .default = paste(
      format(bin, trim = TRUE),
      "to",
      format(bin + width - 1, trim = TRUE)
    )
  )
}

#' Where a bin's bar sits on the value axis
#'
#' A one-value bin (width 1, or 0.5 for half sacks) is centred on its value,
#' so a median of 2 lines up with the bar for 2; a wider bin (yards) spans
#' its range.
#'
#' @inheritParams game_stat_bin_label
#' @return A tibble: bar `xmin`, `xmax` and `centre`.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' game_stat_bar(bin = c(0, 10, 20), width = 10)
#' }
game_stat_bar <- function(bin, width) {
  stopifnot(
    "`bin` and `width` must be numeric." = is.numeric(bin) && is.numeric(width)
  )
  width <- rep_len(width, length(bin))
  xmin <- dplyr::if_else(width <= 1, bin - width / 2, bin)
  tibble::tibble(xmin = xmin, xmax = xmin + width, centre = xmin + width / 2)
}

#' Conference facet of a team-season
#'
#' FBS conferences (tier 2 or 3 in `conference_tiers`) keep their name, the
#' Pac-10 under its later name Pac-12 (the glossary does not count the
#' rename as a change); everything else, and conferences with no tier,
#' pools as "FCS and below".
#'
#' @param conference Conference of the team that season.
#' @param tier Its `conference_tiers` tier (1 to 3, or `NA`).
#' @return Character facet label.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' game_stat_conference(
#'   c("SEC", "Pac-10", "Sun Belt", "Big Sky"),
#'   tier = c(3L, 3L, 2L, 1L)
#' )
#' }
game_stat_conference <- function(conference, tier) {
  stopifnot(
    "`conference` must be a character vector." = is.character(conference) ||
      is.factor(conference) ||
      all(is.na(conference))
  )
  stopifnot("`tier` must be numeric." = is.numeric(tier) || all(is.na(tier)))
  out <- dplyr::if_else(!is.na(tier) & tier >= 2, conference, "FCS and below")
  dplyr::if_else(out == "Pac-10", "Pac-12", out)
}

#' Interactive histograms with a stat dropdown and a season slider
#'
#' One bar panel per `panels` entry. Every stat x season pair is a frame;
#' the dropdown and the slider both jump to the frame of the current pair
#' (a small `onRender` handler keeps the pair). Bars are shares of the
#' panel's games, so panels of different sizes compare; each frame resets
#' the x range to the stat's bins.
#'
#' @param binned Output of [bin_game_stats()] with `season` (character, may
#'   include "All seasons") and `panel` columns.
#' @param panels Panel names, in order.
#' @param colours Named bar colours, one per panel.
#' @param stat_colours Optional named bar colours, one per stat, used instead
#'   of `colours` (for panels that all show one stat's position group).
#' @param stat_labels Optional named dropdown labels, one per stat,
#'   replacing the [game_stat_catalog()] label.
#' @param title,subtitle Figure title and subtitle (HTML allowed).
#' @param ncol Panels per row.
#' @param panel_px Height of one panel row, in pixels.
#' @return A `plotly` htmlwidget.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' gps <- load_fixture("statistic_player_game")
#' pg <- load_fixture("player_game")
#' values <- game_stat_values(gps, pg, through = 2025L)
#' binned <- bin_game_stats(values, game_stat_bins(values), .by = "team")
#' binned$season <- "All seasons"
#' binned$panel <- binned$team
#' fig <- game_stat_plotly(
#'   binned,
#'   panels = c("Alabama", "LSU"),
#'   colours = team_color_values(load_fixture("teams"))[c("Alabama", "LSU")],
#'   title = "Toy box score",
#'   subtitle = "One game"
#' )
#' class(fig)
#' }
game_stat_plotly <- function(
  binned,
  panels,
  colours = NULL,
  stat_colours = NULL,
  stat_labels = NULL,
  title = NULL,
  subtitle = NULL,
  ncol = 3L,
  panel_px = 210
) {
  rlang::check_installed("plotly")
  catalog <- game_stat_catalog()
  stats <- catalog$stat[catalog$stat %in% binned$stat]
  labels <- stats::setNames(catalog$label, catalog$stat)[stats]
  if (!is.null(stat_labels)) {
    labels[names(stat_labels)] <- stat_labels
  }
  seasons <- unique(binned$season)
  seasons <- c(
    intersect("All seasons", seasons),
    sort(setdiff(seasons, "All seasons"))
  )
  n_grid <- ceiling(length(panels) / ncol)
  title_px <- if (is.null(title)) 0 else 90
  top_px <- title_px + 110
  plot_px <- n_grid * panel_px
  height <- plot_px + top_px + 50
  gap_x <- 0.04
  gap_y <- 0.18 / n_grid
  w <- (1 - gap_x * (ncol - 1)) / ncol
  h <- (1 - gap_y * (n_grid - 1)) / n_grid
  ax <- function(i) if (i == 1L) "" else i

  frame_of <- function(s, season) {
    d <- binned[binned$stat == s & binned$season == season, ]
    rng <- binned[binned$stat == s, c("lo", "width", "top")][1, ]
    traces <- lapply(seq_along(panels), \(i) {
      g <- d[d$panel == panels[i], ]
      share <- 100 * g$games / sum(g$games)
      list(
        type = "bar",
        x = as.list(game_stat_bar(g$bin, g$width)$centre),
        y = as.list(round(share, 2)),
        width = g$width[1],
        marker = list(
          color = unname(
            if (is.null(stat_colours)) colours[panels[i]] else stat_colours[s]
          )
        ),
        # The bar's own values only; the rest of the hover is per trace,
        # which keeps the page small over hundreds of frames.
        text = as.list(game_stat_bin_label(g$bin, g$width, g$top)),
        customdata = as.list(g$games),
        hovertemplate = paste0(
          "<b>",
          panels[i],
          "</b>, ",
          season,
          "<br>",
          labels[[s]],
          ": %{text}<br>%{customdata:,} games, %{y:.1f}% of the panel's",
          " games<extra></extra>"
        ),
        xaxis = paste0("x", ax(i)),
        yaxis = paste0("y", ax(i))
      )
    })
    lay <- list()
    for (i in seq_along(panels)) {
      lay[[paste0("xaxis", ax(i))]] <- list(
        range = range(unlist(game_stat_bar(c(rng$lo, rng$top), rng$width)[
          c("xmin", "xmax")
        ]))
      )
      lay[[paste0("yaxis", ax(i))]] <- list(autorange = TRUE)
    }
    list(name = paste(s, season, sep = "|"), data = traces, layout = lay)
  }
  frames <- unlist(
    lapply(stats, \(s) lapply(seasons, \(season) frame_of(s, season))),
    recursive = FALSE
  )
  start <- frames[[1]]

  layout <- list(
    title = list(
      text = if (is.null(title)) {
        ""
      } else {
        paste0(
          "<b>",
          title,
          "</b><br><span style='font-size:15px;color:#4B5563'>",
          subtitle,
          "</span>"
        )
      },
      x = 0.01,
      y = 1 - 20 / height,
      yref = "container",
      yanchor = "top",
      font = list(size = 20)
    ),
    font = list(size = 13),
    margin = list(t = top_px, b = 50, l = 60, r = 30),
    showlegend = FALSE,
    bargap = 0.05,
    plot_bgcolor = "#FFFFFF",
    annotations = list(),
    updatemenus = list(list(
      type = "dropdown",
      active = 0L,
      x = 0,
      y = 1 + 95 / plot_px,
      xanchor = "left",
      yanchor = "top",
      buttons = lapply(stats, \(s) {
        list(label = labels[[s]], method = "skip", args = list())
      })
    )),
    sliders = list(list(
      active = 0L,
      x = 0.32,
      len = 0.68,
      y = 1 + 100 / plot_px,
      yanchor = "top",
      currentvalue = list(prefix = "Season: ", font = list(size = 15)),
      pad = list(t = 0, b = 0),
      steps = lapply(seasons, \(season) {
        list(label = season, method = "skip", args = list())
      })
    ))
  )
  for (i in seq_along(panels)) {
    cc <- (i - 1L) %% ncol
    rr <- (i - 1L) %/% ncol
    x0 <- cc * (w + gap_x)
    y1 <- 1 - rr * (h + gap_y)
    layout[[paste0("xaxis", ax(i))]] <- c(
      list(
        domain = c(x0, x0 + w),
        anchor = paste0("y", ax(i)),
        zeroline = FALSE,
        fixedrange = TRUE
      ),
      start$layout[[paste0("xaxis", ax(i))]]
    )
    layout[[paste0("yaxis", ax(i))]] <- list(
      domain = c(max(y1 - h, 0), y1),
      anchor = paste0("x", ax(i)),
      ticksuffix = "%",
      autorange = TRUE,
      fixedrange = TRUE
    )
    layout$annotations[[i]] <- list(
      text = paste0("<b>", panels[i], "</b>"),
      x = x0,
      y = y1,
      xref = "paper",
      yref = "paper",
      xanchor = "left",
      yanchor = "bottom",
      showarrow = FALSE,
      font = list(size = 14)
    )
  }
  fig <- list(
    data = start$data,
    layout = layout,
    frames = frames,
    config = list(displaylogo = FALSE, responsive = TRUE)
  )
  out <- plotly::as_widget(fig)
  out$height <- height
  # The dropdown and slider only report; this keeps the stat x season pair
  # and jumps to its frame.
  htmlwidgets::onRender(
    out,
    "function(el, x, data) {
      var state = {stat: data.stats[0], season: data.seasons[0]};
      function go() {
        Plotly.animate(el, [state.stat + '|' + state.season], {
          mode: 'immediate',
          frame: {duration: 0, redraw: true},
          transition: {duration: 0}
        });
      }
      el.on('plotly_buttonclicked', function(e) {
        var k = data.keys[e.button.label];
        if (k) { state.stat = k; go(); }
      });
      el.on('plotly_sliderchange', function(e) {
        state.season = e.step.label; go();
      });
    }",
    data = list(
      stats = as.list(stats),
      seasons = as.list(seasons),
      keys = as.list(stats::setNames(stats, labels))
    )
  )
}
