# Stat-reporting card (feature F25): which player_stats rows CFBD records for
# each position group, season by season. The heavy work (position groups,
# standard scores, the outcome join, the player draw and the player x stat
# grid) runs in DuckDB so only the drawn players leave the database.

#' Stat categories in the order the stat-reporting card stacks them
#'
#' Offense, returns, defense, then the kicking game, so a position group's
#' own stats sit together; the starting order of [seriate_reported_stats()].
#'
#' @return A named character vector, CFBD `category` to reader-facing label.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' head(stat_category_order())
#' }
stat_category_order <- function() {
  c(
    passing = "Passing",
    rushing = "Rushing",
    receiving = "Receiving",
    kickReturns = "Kick returns",
    puntReturns = "Punt returns",
    fumbles = "Fumbles",
    defensive = "Defense",
    interceptions = "Interceptions",
    punting = "Punting",
    kicking = "Kicking"
  )
}

#' What happened after a season, as the stat-reporting card labels it
#'
#' `outcomes.status_end_of_season` to the glossary labels of the
#' end-of-season statuses, plus the seasons whose next draft has not
#' happened yet.
#'
#' @return A named character vector, status to label, in strip order.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' reporting_outcome_labels()
#' }
reporting_outcome_labels <- function() {
  c(
    drafted = "Drafted",
    signed_undrafted_free_agent = "Signed as an undrafted free agent",
    final_roster_season_without_national_football_league_entry = "Last college season, undrafted",
    left_data = "Gone the next season, reason unknown",
    continuing = "Still playing next season",
    censored = "Next draft still to come"
  )
}

#' Colours of [reporting_outcome_labels()]
#'
#' The [ending_palette()] colour of the same ending, plus white for a next
#' draft still to come.
#'
#' @return A named character vector, label to hex colour.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' reporting_outcome_palette()
#' }
reporting_outcome_palette <- function() {
  ends <- ending_palette()
  stats::setNames(
    c(
      ends[["Drafted"]],
      ends[["Signed undrafted"]],
      ends[["Eligibility ended, undrafted"]],
      ends[["Left the data"]],
      ends[["Still playing"]],
      "#FFFFFF"
    ),
    reporting_outcome_labels()
  )
}

#' Player x stat grid of standard scores, for a draw of players
#'
#' Everything runs as one DuckDB query: each stat line gets its position
#' group (from [position_group()] on the stat-line position), a standard score
#' within its season, group and stat across **every** player in the group,
#' and the player's end-of-season status from `outcomes`. Then up to
#' `per_outcome` players per season, group and outcome are drawn from the
#' `outcomes` kept (a seeded hash, so the draw is the same every render),
#' and crossed with every stat in `stat_taxonomy`, so a stat the player has
#' no line for is a row with `value` NA.
#'
#' Players without a recorded position and stat-line seasons with no
#' `outcomes` row (recycled ids, decision 0022) are left out. The few
#' players listed for two teams in one season keep the larger value.
#'
#' @param con A DuckDB connection to `cfb2nfl.duckdb`.
#' @param per_outcome Most players drawn per season, group and outcome.
#' @param outcomes The `status_end_of_season` values to draw from, in
#'   column order (names of [reporting_outcome_labels()]).
#' @return A tibble, one row per drawn player-season x stat: `season`,
#'   `group`, `playerId`, `player`, `team`, `status`, `n_categories` (stat
#'   categories with a line), `col` (column within season and group: outcome
#'   `i` fills columns `(i - 1) * (per_outcome + 1) + 1` onward, most
#'   categories first), `category`, `statType`, `label`,
#'   `row` (stat order), `value` and `z` (`NA` when not recorded; 0 when
#'   every player in the group has the same value).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' cells <- stat_reporting_cells(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' # One row per drawn player-season and stat; `value` is NA where the stat is
#' # not reported.
#' head(cells[c("season", "player", "outcome", "label", "value", "z")])
#' }
stat_reporting_cells <- function(
  con,
  per_outcome = 10L,
  outcomes = c("drafted", "signed_undrafted_free_agent", "continuing")
) {
  stopifnot(all(outcomes %in% names(reporting_outcome_labels())))
  # Each outcome owns a fixed block of columns, one blank column apart, so
  # the blocks line up across panels and seasons.
  slot <- as.integer(per_outcome) + 1L
  register_game_readers(con, c("player_stats", "stat_taxonomy"))
  positions <- DBI::dbGetQuery(
    con,
    "SELECT DISTINCT position FROM player_stats WHERE position IS NOT NULL"
  )$position
  # An empty VALUES list is a syntax error: no positions, a typed empty CTE.
  pos_values <- if (length(positions)) {
    paste0(
      "VALUES ",
      paste0(
        "(",
        DBI::dbQuoteString(con, positions),
        ", ",
        DBI::dbQuoteString(con, position_group(positions)),
        ")",
        collapse = ", "
      )
    )
  } else {
    "SELECT CAST(NULL AS VARCHAR), CAST(NULL AS VARCHAR) WHERE FALSE"
  }
  values_of <- function(x) {
    paste0(
      "(",
      DBI::dbQuoteString(con, names(x)),
      ", ",
      seq_along(x),
      ")",
      collapse = ", "
    )
  }
  sql <- paste0(
    "WITH pos(position, grp) AS (",
    pos_values,
    "),
    cat_order(category, cat_rank) AS (VALUES ",
    values_of(stat_category_order()),
    "),
    status_order(status, status_rank) AS (VALUES ",
    values_of(reporting_outcome_labels()[outcomes]),
    "),
    lines AS (
      SELECT s.season, s.playerId, p.grp, s.category, s.statType,
        MAX(CAST(s.stat AS DOUBLE)) AS value
      FROM player_stats s JOIN pos p ON s.position = p.position
      WHERE p.grp <> 'Position not recorded'
      GROUP BY ALL
    ),
    scored AS (
      SELECT *,
        COALESCE(
          (value - AVG(value) OVER w) / NULLIF(STDDEV_SAMP(value) OVER w, 0),
          0
        ) AS z
      FROM lines
      WINDOW w AS (PARTITION BY season, grp, category, statType)
    ),
    players AS (
      SELECT l.season, l.grp, l.playerId,
        COUNT(DISTINCT l.category) AS n_categories,
        o.player, o.team, o.status_end_of_season AS status
      FROM lines l
      JOIN outcomes o ON o.playerId = l.playerId AND o.season = l.season
      GROUP BY l.season, l.grp, l.playerId, o.player, o.team,
        o.status_end_of_season
    ),
    drawn AS (
      SELECT p.*, so.status_rank,
        ROW_NUMBER() OVER (
          PARTITION BY p.season, p.grp, p.status
          ORDER BY hash(p.playerId || '-' || p.season)
        ) AS draw
      FROM players p JOIN status_order so USING (status)
    ),
    kept AS (
      SELECT *,
        (status_rank - 1) * ",
    slot,
    " + ROW_NUMBER() OVER (
          PARTITION BY season, grp, status
          ORDER BY n_categories DESC, draw
        ) AS col
      FROM drawn
      WHERE draw <= ",
    as.integer(per_outcome),
    "
    ),
    stats AS (
      SELECT t.category, t.statType, t.label,
        ROW_NUMBER() OVER (ORDER BY c.cat_rank, t.statType) AS row
      FROM stat_taxonomy t JOIN cat_order c USING (category)
    )
    SELECT k.season, k.grp AS \"group\", k.playerId, k.player, k.team,
      k.status, k.n_categories, k.col,
      st.category, st.statType, st.label, st.row, sc.value, sc.z
    FROM kept k
    CROSS JOIN stats st
    LEFT JOIN scored sc
      ON sc.season = k.season AND sc.playerId = k.playerId
      AND sc.grp = k.grp AND sc.category = st.category
      AND sc.statType = st.statType
    ORDER BY k.season, k.grp, k.col, st.row"
  )
  tibble::as_tibble(DBI::dbGetQuery(con, sql)) |>
    dplyr::mutate(
      season = as.integer(.data$season),
      col = as.integer(.data$col),
      row = as.integer(.data$row),
      n_categories = as.integer(.data$n_categories),
      outcome = factor(
        unname(reporting_outcome_labels()[.data$status]),
        unname(reporting_outcome_labels()[outcomes])
      ),
      group = factor(.data$group, position_group_levels())
    )
}

#' Colours of the standard-score scale
#'
#' Blue below the position group's average, pale at it, dark red above,
#' kept clear of the quarterback orange and the outcome colours.
#' @return A character vector of three hex colours: low, middle, high.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' reporting_z_colours()
#' }
reporting_z_colours <- function() c("#2166AC", "#F2E6B1", "#67001F")

#' Hover text for one cell of the stat-reporting heatmap
#'
#' Who the player is, the stat, its value and its standard score within
#' the position group.
#'
#' @param player,team The player's name and team.
#' @param label The stat's reader-facing label.
#' @param value The stat's value (`NA` when not recorded).
#' @param z Its standard score.
#' @return A character vector of HTML hover strings, one per element.
#' @family card helpers
#' @keywords internal
#' @examples
#' \dontrun{
#' reporting_hover("Avery Brooks", "Alabama", "Rushing yards", 1204, 1.8)
#' }
reporting_hover <- function(player, team, label, value, z) {
  ifelse(
    is.na(value),
    "",
    sprintf(
      "%s, %s<br>%s: %s<br>Standard score %+.1f",
      player,
      team,
      label,
      prettyNum(round(value, 1), big.mark = ","),
      z
    )
  )
}

#' Order the stats and position groups so the recorded data runs diagonally
#'
#' One stat order shared by every panel, and a group order that follows it.
#' A stat's density in a group is the share of the group's drawn
#' player-seasons with a line for it. Starting from the card's category
#' order (offense, returns, defense, kicking), each round places every group
#' at the density-weighted average position of its stats, then every stat
#' at the density-weighted average position of the groups that record it
#' (ties keep the previous order), so the quarterbacks' passing and rushing
#' come first and the group with the most kicking data comes last. Stats no
#' group records go to the bottom.
#'
#' @param cells Output of [stat_reporting_cells()].
#' @param rounds Rounds of re-ordering.
#' @return `cells` with `group` re-levelled in the new group order and
#'   `rank`, the stat's shared row (1 at the top).
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' cells <- stat_reporting_cells(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' ordered <- seriate_reported_stats(cells)
#' levels(ordered$group)
#' }
seriate_reported_stats <- function(cells, rounds = 3L) {
  dens <- cells |>
    dplyr::summarise(
      d = mean(!is.na(.data$value)),
      .by = c("group", "row")
    ) |>
    dplyr::mutate(
      group = as.character(.data$group),
      row = as.character(.data$row)
    )
  # Weighted mean of `pos` by density; NA when nothing is recorded.
  centre <- function(d, pos) if (sum(d) > 0) sum(d * pos) / sum(d) else NA_real_
  stat_pos <- stats::setNames(
    seq_along(unique(dens$row)),
    sort(as.integer(unique(dens$row)))
  )
  group_pos <- NULL
  for (r in seq_len(rounds)) {
    g <- dens |>
      dplyr::summarise(
        pos = centre(.data$d, stat_pos[.data$row]),
        .by = "group"
      ) |>
      dplyr::arrange(.data$pos, .data$group)
    group_pos <- stats::setNames(seq_len(nrow(g)), g$group)
    st <- dens |>
      dplyr::summarise(
        pos = centre(.data$d, group_pos[.data$group]),
        .by = "row"
      ) |>
      dplyr::mutate(prev = stat_pos[.data$row]) |>
      dplyr::arrange(is.na(.data$pos), .data$pos, .data$prev)
    stat_pos <- stats::setNames(seq_len(nrow(st)), st$row)
  }
  out <- cells |>
    dplyr::mutate(
      rank = unname(stat_pos[as.character(.data$row)]),
      group = factor(as.character(.data$group), names(group_pos))
    )
  stopifnot(nrow(out) == nrow(cells), !anyNA(out$rank))
  out
}

#' Animated player x stat heatmaps, one panel per position group
#'
#' A `plotly` figure with a frame per season, stepped through by a play
#' button and slider above the panels, under the colour keys. The panels
#' fill `ncol` columns, row by row, one per position group in the order of
#' [seriate_reported_stats()]: a column per drawn player, a row per stat in
#' the shared order,
#' coloured by standard score (clipped to plus or minus `z_cap`) and blank
#' where the player has no line; a strip above shows what happened after
#' the season.
#'
#' @param cells Output of [stat_reporting_cells()].
#' @param title,subtitle Figure title and subtitle (HTML allowed); `NULL`
#'   for none.
#' @param z_cap Standard scores beyond plus or minus this share the end
#'   colour.
#' @param row_px Height of one stat row, in pixels.
#' @param ncol Panels per row; the stat labels show on the first column.
#' @param panels The position groups to draw (default all). The stat and
#'   group order still come from every group in `cells`, so figures drawn
#'   for different `panels` share their rows and read as one sequence.
#' @param start The season shown first (default the latest); Play runs
#'   from the earliest season.
#' @return A `plotly` htmlwidget, its height set to fit the panels.
#' @family card helpers
#' @export
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' cells <- stat_reporting_cells(con)
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' fig <- stat_reporting_plotly(
#'   seriate_reported_stats(cells),
#'   title = "Toy players"
#' )
#' class(fig)
#' }
stat_reporting_plotly <- function(
  cells,
  title = NULL,
  subtitle = NULL,
  z_cap = 3,
  row_px = 9,
  ncol = 3L,
  start = NULL,
  panels = NULL
) {
  rlang::check_installed("plotly")
  cells <- seriate_reported_stats(cells)
  # One stat order, shared by every panel.
  stats <- cells[!duplicated(cells$rank), c("rank", "label")]
  stats <- stats[order(stats$rank), ]
  seasons <- sort(unique(cells$season))
  n_row <- max(cells$row)
  n_col <- max(cells$col)
  groups <- levels(droplevels(cells$group))
  if (!is.null(panels)) {
    stopifnot(all(panels %in% groups))
    groups <- groups[groups %in% panels]
    cells <- cells[cells$group %in% groups, ]
  }
  outcomes <- levels(cells$outcome)
  pal <- unname(reporting_outcome_palette()[outcomes])
  k <- length(outcomes)
  # A stepped colour scale: outcome code i (1..k) fills its own band.
  steps <- seq(0, 1, length.out = k + 1)
  strip_scale <- lapply(seq_len(k), \(i) {
    list(list(steps[i], pal[i]), list(steps[i + 1], pal[i]))
  }) |>
    unlist(recursive = FALSE)
  z_cols <- reporting_z_colours()

  # Pixel layout: title, keys and slider in the top margin; panels below,
  # each the stat rows plus the strip, with room for its name between them.
  # The title block's height grows with its lines; no title, no block.
  title_px <- if (is.null(title)) {
    0
  } else {
    30 + 26 * (lengths(regmatches(subtitle, gregexpr("<br>", subtitle))) + 1)
  }
  top_px <- title_px + 290
  bottom_px <- 30
  gap_px <- 45
  panel_px <- (n_row + 3) * row_px
  n_grid <- ceiling(length(groups) / ncol)
  plot_px <- n_grid * panel_px + (n_grid - 1) * gap_px
  height <- plot_px + top_px + bottom_px
  # Paper y of a point `px` pixels above the top panel.
  above <- function(px) 1 + px / plot_px
  h <- panel_px / plot_px
  gap <- gap_px / plot_px
  gap_x <- 0.015
  w <- (1 - gap_x * (ncol - 1)) / ncol

  # z goes out in tenths as integers: plotly writes doubles at full
  # precision, and the hover text carries the value.
  panel_traces <- function(s) {
    lapply(seq_along(groups), \(i) {
      g <- cells[cells$season == s & cells$group == groups[i], ]
      # Every column slot, filled or not: a heatmap stretches its cells over
      # missing x values, which would break the fixed outcome blocks.
      cols <- seq_len(n_col)
      z <- matrix(NA_integer_, n_row, length(cols))
      txt <- matrix("", n_row, length(cols))
      at <- cbind(g$rank, match(g$col, cols))
      z[at] <- as.integer(round(10 * pmax(pmin(g$z, z_cap), -z_cap)))
      txt[at] <- reporting_hover(g$player, g$team, g$label, g$value, g$z)
      who <- g[!duplicated(g$col), ]
      who <- who[match(cols, who$col), ]
      ax <- if (i == 1L) "" else i
      list(
        list(
          type = "heatmap",
          x = as.list(cols),
          y = as.list(seq_len(n_row)),
          z = z,
          text = txt,
          coloraxis = "coloraxis",
          hoverongaps = FALSE,
          hovertemplate = "%{text}<extra></extra>",
          xgap = 1,
          ygap = 1,
          xaxis = paste0("x", ax),
          yaxis = paste0("y", ax)
        ),
        list(
          type = "heatmap",
          x = as.list(cols),
          # Two rows tall, so the pale endings read as bands.
          y0 = -1.1,
          dy = 2,
          z = matrix(as.integer(who$outcome), nrow = 1),
          text = matrix(
            ifelse(
              is.na(who$col),
              "",
              sprintf(
                "%s, %s<br>%d stat categories recorded<br>After the season: %s",
                who$player,
                who$team,
                who$n_categories,
                who$outcome
              )
            ),
            nrow = 1
          ),
          zmin = 0.5,
          zmax = k + 0.5,
          colorscale = strip_scale,
          showscale = FALSE,
          hovertemplate = "%{text}<extra></extra>",
          hoverongaps = FALSE,
          xgap = 1,
          xaxis = paste0("x", ax),
          yaxis = paste0("y", ax)
        )
      )
    }) |>
      unlist(recursive = FALSE)
  }

  start_i <- match(start %||% max(seasons), seasons)
  stopifnot(!is.na(start_i))
  frames <- lapply(seasons, \(s) {
    list(name = as.character(s), data = panel_traces(s))
  })

  # The near-white endings key as an outlined square, as they read on the strip.
  pale <- pal %in% c("#FFFFFF", "#F3F4F6")
  outcome_key <- paste0(
    "<b>After the season</b><br>",
    paste0(
      "<span style='color:",
      ifelse(pale, "#9CA3AF", pal),
      "'>",
      ifelse(pale, "&#9633;", "&#9632;"),
      "</span> ",
      outcomes,
      # Two endings to a line, so the key fits a narrow page.
      c(rep_len(c("   ", "<br>"), length(outcomes) - 1), ""),
      collapse = ""
    )
  )
  # From the top: title, the standard-score bar (right), the outcome key,
  # then the slider and play button just above the first panel.
  bar_y <- above(255)
  key_y <- above(160)
  slider_y <- above(35)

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
      y = 1 - 30 / height,
      yref = "container",
      yanchor = "top",
      font = list(size = 20)
    ),
    font = list(size = 13),
    margin = list(t = top_px, b = bottom_px, l = 230, r = 80),
    plot_bgcolor = "#FFFFFF",
    coloraxis = list(
      cmin = -10 * z_cap,
      cmax = 10 * z_cap,
      colorscale = list(
        list(0, z_cols[1]),
        list(0.5, z_cols[2]),
        list(1, z_cols[3])
      ),
      colorbar = list(
        title = list(text = "<b>Standard score</b>", side = "top"),
        orientation = "h",
        x = 1,
        xanchor = "right",
        y = bar_y,
        yanchor = "middle",
        len = 0.3,
        thickness = 12,
        tickvals = c(-10 * z_cap, 0, 10 * z_cap),
        ticktext = c(
          paste0("-", z_cap, " or below"),
          "Group average",
          paste0("+", z_cap, " or above")
        )
      )
    ),
    annotations = list(list(
      text = outcome_key,
      align = "left",
      x = 0,
      y = key_y,
      xref = "paper",
      yref = "paper",
      xanchor = "left",
      yanchor = "middle",
      showarrow = FALSE,
      font = list(size = 13)
    )),
    sliders = list(list(
      active = start_i - 1L,
      x = 0.06,
      len = 0.94,
      y = slider_y,
      yanchor = "bottom",
      currentvalue = list(prefix = "Season ", font = list(size = 18)),
      pad = list(t = 0, b = 10),
      steps = lapply(seasons, \(s) {
        list(
          label = as.character(s),
          method = "animate",
          args = list(
            list(as.character(s)),
            list(
              mode = "immediate",
              frame = list(duration = 0, redraw = TRUE),
              transition = list(duration = 0)
            )
          )
        )
      })
    )),
    updatemenus = list(list(
      type = "buttons",
      showactive = FALSE,
      x = 0,
      y = slider_y,
      xanchor = "left",
      yanchor = "bottom",
      pad = list(t = 0, b = 25),
      buttons = list(list(
        label = "Play",
        method = "animate",
        args = list(
          NULL,
          list(
            # From the earliest season, whichever season is showing.
            fromcurrent = FALSE,
            frame = list(duration = 900, redraw = TRUE),
            transition = list(duration = 0)
          )
        )
      ))
    ))
  )
  for (i in seq_along(groups)) {
    cc <- (i - 1L) %% ncol
    x0 <- cc * (w + gap_x)
    y1 <- 1 - ((i - 1L) %/% ncol) * (h + gap)
    ax <- if (i == 1L) "" else i
    layout[[paste0("xaxis", ax)]] <- list(
      domain = c(x0, x0 + w),
      range = c(0.5, n_col + 0.5),
      showticklabels = FALSE,
      ticks = "",
      showgrid = FALSE,
      zeroline = FALSE,
      fixedrange = TRUE,
      anchor = paste0("y", ax)
    )
    layout[[paste0("yaxis", ax)]] <- list(
      domain = c(max(y1 - h, 0), y1),
      range = c(n_row + 0.5, -2.1),
      tickvals = as.list(c(-1.1, stats$rank)),
      ticktext = as.list(c("<b>After the season</b>", stats$label)),
      showticklabels = cc == 0L,
      ticks = "",
      tickfont = list(size = 10),
      showgrid = FALSE,
      zeroline = FALSE,
      fixedrange = TRUE,
      anchor = paste0("x", ax)
    )
    layout$annotations[[i + 1L]] <- list(
      text = paste0("<b>", groups[i], "</b>"),
      x = x0,
      y = y1,
      xref = "paper",
      yref = "paper",
      xanchor = "left",
      yanchor = "bottom",
      showarrow = FALSE,
      font = list(size = 15)
    )
  }
  fig <- list(
    data = frames[[start_i]]$data,
    layout = layout,
    frames = frames,
    config = list(displaylogo = FALSE, responsive = TRUE)
  )
  w <- plotly::as_widget(fig)
  w$height <- height
  w
}
