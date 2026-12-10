#' Build the place dimension
#'
#' One row per distinct place, keyed on the normalised
#' `(place_type, country, state, city, place_name)` (plan decision D7), so a
#' city name in two states is two rows and the same hometown from `roster` and
#' `picks` is one. Place types: `hometown` (roster and draft-pick hometowns),
#' `city` (an FBS program's or an NFL club's town), and `stadium` (a program's
#' venue, linked to its town by `located_in_place_key`). Coordinates are an
#' attribute with a `coordinate_source`; when a place's sources give
#' coordinates more than about 10 km apart the place is flagged
#' `ambiguous_place` and its coordinates are left `NA` rather than averaged.
#' Empty and `"NA"` strings are null, never a place.
#'
#' @param teams Cleaned `teams` (`venue`, `city`, `state`, `latitude`,
#'   `longitude`).
#' @param roster Cleaned `roster` (`home_city`, `home_state`).
#' @param picks Cleaned `picks` (`hometownInfo_*`); coordinates may be strings.
#' @param nfl_clubs Optional table of NFL club towns (`city`, `state`).
#'
#' @return A tibble: `place_key`, `place_type`, `place_name`, `city`, `state`,
#'   `country`, `county_fips`, `latitude`, `longitude`, `coordinate_source`,
#'   `located_in_place_key`, `ambiguous_place`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' build_dimension_place(e$teams, e$roster, e$picks)
#' }
build_dimension_place <- function(
  teams,
  roster,
  picks,
  nfl_clubs = NULL
) {
  place_text <- function(x) {
    x <- trimws(as.character(x))
    x[!is.na(x) & toupper(x) %in% c("", "NA")] <- NA_character_
    x
  }

  place_country <- function(country, state) {
    country <- place_text(country)
    us <- !is.na(state) & state %in% c(datasets::state.abb, "DC")
    dplyr::if_else(is.na(country) & us, "USA", country)
  }

  place_key_for <- function(place_type, country, state, city, place_name) {
    part <- \(x) dplyr::coalesce(x, "")
    paste(
      place_type,
      part(country),
      part(state),
      part(city),
      part(place_name),
      sep = "|"
    )
  }

  num <- \(x) suppressWarnings(as.numeric(place_text(x)))
  candidate <- function(type, name, city, state, country, lat, lon, source) {
    n <- length(city)
    state <- place_text(state)
    tibble::tibble(
      place_type = type,
      place_name = place_text(name),
      city = place_text(city),
      state = state,
      country = place_country(country %||% rep(NA_character_, n), state),
      latitude = lat %||% rep(NA_real_, n),
      longitude = lon %||% rep(NA_real_, n),
      coordinate_source = source
    )
  }

  teams <- dplyr::collect(teams)
  roster <- dplyr::collect(roster)
  picks <- dplyr::collect(picks)

  parts <- list(
    candidate(
      "hometown",
      roster$home_city,
      roster$home_city,
      roster$home_state,
      NULL,
      NULL,
      NULL,
      NA_character_
    ),
    candidate(
      "hometown",
      picks$hometownInfo_city,
      picks$hometownInfo_city,
      picks$hometownInfo_state,
      picks$hometownInfo_country,
      num(picks$hometownInfo_latitude),
      num(picks$hometownInfo_longitude),
      "picks"
    ),
    candidate(
      "city",
      teams$city,
      teams$city,
      teams$state,
      NULL,
      NULL,
      NULL,
      NA_character_
    ),
    candidate(
      "stadium",
      teams$venue,
      teams$city,
      teams$state,
      NULL,
      num(teams$latitude),
      num(teams$longitude),
      "teams"
    )
  )
  if (!is.null(nfl_clubs)) {
    nfl_clubs <- dplyr::collect(nfl_clubs)
    parts[[length(parts) + 1L]] <- candidate(
      "city",
      nfl_clubs$city,
      nfl_clubs$city,
      nfl_clubs$state,
      NULL,
      NULL,
      NULL,
      NA_character_
    )
  }

  found <- dplyr::bind_rows(parts) |>
    dplyr::filter(!is.na(.data$place_name)) |>
    dplyr::mutate(
      place_key = place_key_for(
        .data$place_type,
        .data$country,
        .data$state,
        .data$city,
        .data$place_name
      ),
      latitude = dplyr::if_else(
        is.na(.data$latitude) | is.na(.data$longitude),
        NA_real_,
        .data$latitude
      ),
      longitude = dplyr::if_else(
        is.na(.data$latitude),
        NA_real_,
        .data$longitude
      )
    )

  # Stadiums need their town as a row of its own.
  towns <- found |>
    dplyr::filter(.data$place_type == "stadium", !is.na(.data$city)) |>
    dplyr::mutate(
      place_type = "city",
      place_name = .data$city,
      latitude = NA_real_,
      longitude = NA_real_,
      coordinate_source = NA_character_
    ) |>
    dplyr::mutate(
      place_key = place_key_for(
        .data$place_type,
        .data$country,
        .data$state,
        .data$city,
        .data$place_name
      )
    )
  found <- dplyr::bind_rows(found, towns)

  found |>
    dplyr::summarise(
      place_type = dplyr::first(.data$place_type),
      place_name = dplyr::first(.data$place_name),
      city = dplyr::first(.data$city),
      state = dplyr::first(.data$state),
      country = dplyr::first(.data$country),
      coordinate_source = dplyr::first(
        .data$coordinate_source[!is.na(.data$latitude)],
        default = NA_character_
      ),
      distinct_coordinates = dplyr::n_distinct(
        round(.data$latitude[!is.na(.data$latitude)], 1),
        round(.data$longitude[!is.na(.data$latitude)], 1)
      ),
      latitude = if (all(is.na(.data$latitude))) {
        NA_real_
      } else {
        stats::median(.data$latitude, na.rm = TRUE)
      },
      longitude = if (all(is.na(.data$latitude))) {
        NA_real_
      } else {
        stats::median(.data$longitude, na.rm = TRUE)
      },
      .by = "place_key"
    ) |>
    dplyr::mutate(
      ambiguous_place = .data$distinct_coordinates > 1L,
      latitude = dplyr::if_else(
        .data$ambiguous_place,
        NA_real_,
        .data$latitude
      ),
      longitude = dplyr::if_else(
        .data$ambiguous_place,
        NA_real_,
        .data$longitude
      ),
      coordinate_source = dplyr::if_else(
        .data$ambiguous_place,
        NA_character_,
        .data$coordinate_source
      ),
      county_fips = NA_character_,
      located_in_place_key = dplyr::if_else(
        .data$place_type == "stadium" & !is.na(.data$city),
        place_key_for(
          "city",
          .data$country,
          .data$state,
          .data$city,
          .data$city
        ),
        NA_character_
      )
    ) |>
    dplyr::select(
      "place_key",
      "place_type",
      "place_name",
      "city",
      "state",
      "country",
      "county_fips",
      "latitude",
      "longitude",
      "coordinate_source",
      "located_in_place_key",
      "ambiguous_place"
    ) |>
    dplyr::arrange(.data$place_key)
}
