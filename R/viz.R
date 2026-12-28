# Visualization helpers (decision 0006). R htmlwidgets are the default stack;
# these helpers keep charts themed consistently and traceable to a single
# pipeline target. Observable JS is reserved for bespoke explorables on the site.

#' Shared ggplot2 theme (large, accessible fonts)
#'
#' The canonical project theme. Built on `theme_minimal()` with a large base
#' size and bold, legible titles so figures read well on the site and in talks
#' (figure-styling standard, decision 0006). Use everywhere rather than
#' re-theming per plot.
#'
#' @param base_size Base font size in points (default 16 for accessibility).
#' @param base_family Base font family (default "").
#' @return A ggplot2 theme object.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' yards <- tibble::tibble(
#'   team = c("Alabama", "LSU", "Troy"),
#'   rush_yards = c(187, 98, 140)
#' )
#' ggplot2::ggplot(yards, ggplot2::aes(team, rush_yards)) +
#'   ggplot2::geom_col() +
#'   ggplot2::labs(title = "Rushing yards", x = NULL, y = NULL) +
#'   theme_cfb2nfl()
#' }
theme_cfb2nfl <- function(base_size = 16, base_family = "") {
  rlang::check_installed("ggplot2")
  ggplot2::theme_minimal(base_size = base_size, base_family = base_family) +
    ggplot2::theme(
      # All text bold (figure-styling standard, decision 0006).
      text = ggplot2::element_text(face = "bold"),
      plot.title.position = "plot",
      plot.title = ggplot2::element_text(
        face = "bold",
        size = ggplot2::rel(1.25)
      ),
      plot.subtitle = ggplot2::element_text(
        size = ggplot2::rel(1.0),
        colour = "grey30"
      ),
      axis.title = ggplot2::element_text(size = ggplot2::rel(0.95)),
      axis.text = ggplot2::element_text(size = ggplot2::rel(0.9)),
      legend.position = "top",
      legend.text = ggplot2::element_text(size = ggplot2::rel(0.9)),
      strip.text = ggplot2::element_text(
        face = "bold",
        size = ggplot2::rel(0.95)
      ),
      panel.grid.minor = ggplot2::element_blank()
    )
}

#' Team brand-color values for a discrete color/fill scale
#'
#' Builds a named vector (team -> hex) from the cleaned team dimension
#' ([clean_teams()]), for use with the team scales below. Team colors are
#' **display only** and joined by school name (decision 0008); this covers
#' college programs only, so teams absent from `teams` (e.g. NFL clubs) fall
#' through to the scale's `na.value`.
#'
#' @param teams Cleaned team dimension with `team` and `color` columns.
#' @return A named character vector mapping team name to hex color.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' team_color_values(load_fixture("teams"))
#' }
team_color_values <- function(teams) {
  check_columns(teams, c("team", "color"))
  teams |>
    dplyr::filter(
      !is.na(.data$color),
      .data$color != "#null",
      grepl("^#", .data$color)
    ) |>
    dplyr::distinct(.data$team, .data$color) |>
    tibble::deframe()
}

#' Team brand-color fill scale
#'
#' A `scale_fill_manual()` keyed on team name using each program's brand color.
#' Teams not present in `teams` (e.g. NFL clubs, which are outside the college
#' team dimension) render in `na.value`.
#'
#' @param teams Cleaned team dimension (see [team_color_values()]).
#' @param na.value Fill for teams without a brand color (default neutral grey).
#' @param ... Passed to [ggplot2::scale_fill_manual()].
#' @return A ggplot2 scale.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' yards <- tibble::tibble(
#'   team = c("Alabama", "LSU", "Troy"),
#'   rush_yards = c(187, 98, 140)
#' )
#' ggplot2::ggplot(yards, ggplot2::aes(team, rush_yards, fill = team)) +
#'   ggplot2::geom_col() +
#'   scale_fill_team(load_fixture("teams"), guide = "none") +
#'   theme_cfb2nfl()
#' }
scale_fill_team <- function(teams, na.value = "#6b7280", ...) {
  rlang::check_installed("ggplot2")
  ggplot2::scale_fill_manual(
    values = team_color_values(teams),
    na.value = na.value,
    ...
  )
}

#' Team brand-color colour scale
#'
#' Colour counterpart to [scale_fill_team()].
#'
#' @param teams Cleaned team dimension (see [team_color_values()]).
#' @param na.value Colour for teams without a brand color (default neutral grey).
#' @param ... Passed to [ggplot2::scale_colour_manual()].
#' @return A ggplot2 scale.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' yards <- tibble::tibble(
#'   team = c("Alabama", "LSU", "Troy"),
#'   rush_yards = c(187, 98, 140)
#' )
#' ggplot2::ggplot(yards, ggplot2::aes(team, rush_yards, colour = team)) +
#'   ggplot2::geom_point(size = 6) +
#'   scale_color_team(load_fixture("teams"), guide = "none") +
#'   theme_cfb2nfl()
#' }
scale_color_team <- function(teams, na.value = "#6b7280", ...) {
  rlang::check_installed("ggplot2")
  ggplot2::scale_colour_manual(
    values = team_color_values(teams),
    na.value = na.value,
    ...
  )
}

#' Caption line for a card figure
#'
#' @param release The data release date ([data_release_date()]).
#' @param source Who the data comes from.
#' @return One string for `labs(caption = )`.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' card_caption(as.Date("2026-11-29"))
#' card_caption(as.Date("2026-11-29"), source = "CFBD")
#' }
card_caption <- function(release, source = "CFBD, nflverse") {
  stopifnot(length(release) == 1, is.character(source))
  paste0("Data: ", source, " | data release ", format(release, "%Y-%m-%d"))
}

#' Theme for card figures
#'
#' [theme_cfb2nfl()] at a larger base size, so a thumbnail about 400 px wide
#' on the Investigations wall stays legible, with the caption (source and
#' release date) set small and left.
#'
#' @param base_size Base font size in points.
#' @return A ggplot2 theme object.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' yards <- tibble::tibble(
#'   team = c("Alabama", "LSU", "Troy"),
#'   rush_yards = c(187, 98, 140)
#' )
#' ggplot2::ggplot(yards, ggplot2::aes(team, rush_yards)) +
#'   ggplot2::geom_col() +
#'   ggplot2::labs(
#'     title = "Rushing yards",
#'     x = NULL,
#'     y = NULL,
#'     caption = card_caption(as.Date("2026-11-29"))
#'   ) +
#'   theme_card()
#' }
theme_card <- function(base_size = 20) {
  theme_cfb2nfl(base_size = base_size) +
    ggplot2::theme(
      plot.caption.position = "plot",
      plot.caption = ggplot2::element_text(
        hjust = 0,
        face = "plain",
        colour = "grey40",
        size = ggplot2::rel(0.7)
      )
    )
}

#' One colour per position group
#'
#' Shared by every figure split by position group so a group keeps its colour
#' from card to card. Quarterbacks are orange, the highlight the cards use for
#' them; no group takes drafted green or undrafted purple, which belong to the
#' outcomes.
#'
#' @return A named character vector, group to hex colour, in
#'   [position_group_levels()] order.
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' position_palette()[c("Quarterback", "Running back", "Linebacker")]
#' }
position_palette <- function() {
  c(
    "Quarterback" = "#D95F02",
    "Running back" = "#1F77B4",
    "Receiver" = "#8C564B",
    "Tight end" = "#17BECF",
    "Offensive line" = "#4B5563",
    "Defensive line" = "#B8A000",
    "Linebacker" = "#E377C2",
    "Defensive back" = "#0B3C6E",
    "Special teams" = "#9CA3AF"
  )
}

#' Position-group colour scale
#'
#' @param ... Passed to [ggplot2::scale_colour_manual()].
#' @return A ggplot2 scale using [position_palette()].
#' @family shared helpers
#' @export
#' @examples
#' \dontrun{
#' groups <- tibble::tibble(
#'   group = c("Quarterback", "Running back", "Linebacker"),
#'   drafted_pct = c(4.1, 3.2, 2.7)
#' )
#' ggplot2::ggplot(groups, ggplot2::aes(group, drafted_pct, colour = group)) +
#'   ggplot2::geom_point(size = 6) +
#'   scale_colour_position(guide = "none") +
#'   theme_cfb2nfl()
#' }
scale_colour_position <- function(...) {
  rlang::check_installed("ggplot2")
  ggplot2::scale_colour_manual(values = position_palette(), ...)
}
