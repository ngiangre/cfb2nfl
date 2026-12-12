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

  num <- function(x) {
    if (is.numeric(x)) {
      return(as.numeric(x))
    }
    suppressWarnings(as.numeric(place_text(x)))
  }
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
      # Unambiguous places keep the source coordinate bit-for-bit; ambiguous
      # ones are nulled below, so a median would only add floating-point error.
      latitude = dplyr::first(
        .data$latitude[!is.na(.data$latitude)],
        default = NA_real_
      ),
      longitude = dplyr::first(
        .data$longitude[!is.na(.data$latitude)],
        default = NA_real_
      ),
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

#' NFL club crosswalk
#'
#' A static table with one row per club abbreviation seen in nflverse,
#' current or historical. `current_abbreviation` points a relocated or
#' re-spelled abbreviation (`OAK`, `SD`, `STL`, `LAR`, `WSH`...) at its club's
#' current one, so a relocation is one organization (plan decision D8). `city`
#' and `state` are where that abbreviation's club played; they feed
#' [build_dimension_place()] as `nfl_clubs`.
#'
#' @return A tibble: `nfl_abbreviation`, `current_abbreviation`, `club_name`,
#'   `city`, `state`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' nfl_club_crosswalk()
#' }
nfl_club_crosswalk <- function() {
  current <- tibble::tribble(
    ~nfl_abbreviation , ~club_name              , ~city             , ~state ,
    "ARI"             , "Arizona Cardinals"     , "Glendale"        , "AZ"   ,
    "ATL"             , "Atlanta Falcons"       , "Atlanta"         , "GA"   ,
    "BAL"             , "Baltimore Ravens"      , "Baltimore"       , "MD"   ,
    "BUF"             , "Buffalo Bills"         , "Orchard Park"    , "NY"   ,
    "CAR"             , "Carolina Panthers"     , "Charlotte"       , "NC"   ,
    "CHI"             , "Chicago Bears"         , "Chicago"         , "IL"   ,
    "CIN"             , "Cincinnati Bengals"    , "Cincinnati"      , "OH"   ,
    "CLE"             , "Cleveland Browns"      , "Cleveland"       , "OH"   ,
    "DAL"             , "Dallas Cowboys"        , "Arlington"       , "TX"   ,
    "DEN"             , "Denver Broncos"        , "Denver"          , "CO"   ,
    "DET"             , "Detroit Lions"         , "Detroit"         , "MI"   ,
    "GB"              , "Green Bay Packers"     , "Green Bay"       , "WI"   ,
    "HOU"             , "Houston Texans"        , "Houston"         , "TX"   ,
    "IND"             , "Indianapolis Colts"    , "Indianapolis"    , "IN"   ,
    "JAX"             , "Jacksonville Jaguars"  , "Jacksonville"    , "FL"   ,
    "KC"              , "Kansas City Chiefs"    , "Kansas City"     , "MO"   ,
    "LA"              , "Los Angeles Rams"      , "Inglewood"       , "CA"   ,
    "LAC"             , "Los Angeles Chargers"  , "Inglewood"       , "CA"   ,
    "LV"              , "Las Vegas Raiders"     , "Las Vegas"       , "NV"   ,
    "MIA"             , "Miami Dolphins"        , "Miami Gardens"   , "FL"   ,
    "MIN"             , "Minnesota Vikings"     , "Minneapolis"     , "MN"   ,
    "NE"              , "New England Patriots"  , "Foxborough"      , "MA"   ,
    "NO"              , "New Orleans Saints"    , "New Orleans"     , "LA"   ,
    "NYG"             , "New York Giants"       , "East Rutherford" , "NJ"   ,
    "NYJ"             , "New York Jets"         , "East Rutherford" , "NJ"   ,
    "PHI"             , "Philadelphia Eagles"   , "Philadelphia"    , "PA"   ,
    "PIT"             , "Pittsburgh Steelers"   , "Pittsburgh"      , "PA"   ,
    "SEA"             , "Seattle Seahawks"      , "Seattle"         , "WA"   ,
    "SF"              , "San Francisco 49ers"   , "Santa Clara"     , "CA"   ,
    "TB"              , "Tampa Bay Buccaneers"  , "Tampa"           , "FL"   ,
    "TEN"             , "Tennessee Titans"      , "Nashville"       , "TN"   ,
    "WAS"             , "Washington Commanders" , "Landover"        , "MD"
  ) |>
    dplyr::mutate(current_abbreviation = .data$nfl_abbreviation)

  # Alternate spellings share the club's city; relocations keep their own.
  alias <- tibble::tribble(
    ~nfl_abbreviation , ~current_abbreviation , ~city       , ~state ,
    "ARZ"             , "ARI"                 , NA          , NA     ,
    "BLT"             , "BAL"                 , NA          , NA     ,
    "CLV"             , "CLE"                 , NA          , NA     ,
    "HST"             , "HOU"                 , NA          , NA     ,
    "JAC"             , "JAX"                 , NA          , NA     ,
    "LAR"             , "LA"                  , NA          , NA     ,
    "LVR"             , "LV"                  , NA          , NA     ,
    "WSH"             , "WAS"                 , NA          , NA     ,
    "OAK"             , "LV"                  , "Oakland"   , "CA"   ,
    "SD"              , "LAC"                 , "San Diego" , "CA"   ,
    "STL"             , "LA"                  , "St. Louis" , "MO"   ,
    "SL"              , "LA"                  , "St. Louis" , "MO"
  ) |>
    dplyr::left_join(
      current |>
        dplyr::select(
          "current_abbreviation",
          "club_name",
          current_city = "city",
          current_state = "state"
        ),
      by = "current_abbreviation"
    ) |>
    dplyr::mutate(
      city = dplyr::coalesce(.data$city, .data$current_city),
      state = dplyr::coalesce(.data$state, .data$current_state)
    ) |>
    dplyr::select(-"current_city", -"current_state")

  dplyr::bind_rows(current, alias) |>
    dplyr::select(
      "nfl_abbreviation",
      "current_abbreviation",
      "club_name",
      "city",
      "state"
    )
}

#' Split a multi-school college string
#'
#' nflverse records a player's college as one string, sometimes several
#' schools joined by `;` ("Old Dominion; Penn State"). Splits on `;`, trims,
#' and drops empty and `"NA"` pieces.
#'
#' @param x A character vector.
#' @return A list the length of `x` of character vectors (`character()` for a
#'   missing or empty string).
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' split_school_names(c("Old Dominion; Penn State", NA))
#' }
split_school_names <- function(x) {
  lapply(as.character(x), function(s) {
    if (is.na(s)) {
      return(character())
    }
    pieces <- trimws(strsplit(s, ";", fixed = TRUE)[[1]])
    pieces[nzchar(pieces) & toupper(pieces) != "NA"]
  })
}

#' Build the organization dimension
#'
#' One row per college program (a `teams` row), per conference and per NFL
#' club (plan decisions D6 and D8). A conference is an organization, named
#' from `conference_tiers` and `teams`; an NFL club is one row per
#' `current_abbreviation` of [nfl_club_crosswalk()], so a relocation is one
#' key. Programs carry their venue and home town as keys into `place`.
#' Colors and logos are display-only (decision 0008).
#'
#' A CFBD team id that a game records but `teams` lacks becomes a minimal
#' game-only program (decision 0066): key `college_program|<id>`, the id as
#' its team number, its most often recorded name (ties alphabetical), and
#' `game_only = TRUE`. Its key is built from the id, exactly as
#' [build_fact_team_game()] builds it, so the dimension never has two keys for
#' one id and the fact and dimension do not depend on each other. Pass the
#' published, spliced `fact_team_game` so a narrow refresh selector cannot
#' drop a historical game-only team. Game-only rows never resolve a name
#' ([organization_key_for()]) and are not in the legacy `teams` view.
#'
#' @param teams Cleaned `teams`.
#' @param conference_tiers Cleaned `conference_tiers` (`conference`).
#' @param place Output of [build_dimension_place()].
#' @param nfl_clubs A club crosswalk; defaults to [nfl_club_crosswalk()].
#' @param fact_team_game Optional output of [build_fact_team_game()]
#'   (`organization_key`, `recorded_team_name`); `NULL` adds no game-only
#'   rows.
#'
#' @return A tibble: `organization_key`, `organization_type`
#'   (`college_program`, `conference`, `national_football_league_club`),
#'   `organization_name`, `mascot`, `abbreviation`, `classification`,
#'   `college_football_data_team_number`, `primary_color`,
#'   `alternate_color`, `logo_light`, `logo_dark`, `venue_place_key`,
#'   `home_place_key`, `current_conference_organization_key`, `game_only`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_game_edge()
#' place <- build_dimension_place(e$teams, example_roster(), example_picks())
#' build_dimension_organization(
#'   e$teams,
#'   tibble::tibble(conference = "Coastal"),
#'   place,
#'   fact_team_game = build_fact_team_game(e$games)
#' )
#' }
build_dimension_organization <- function(
  teams,
  conference_tiers,
  place,
  nfl_clubs = nfl_club_crosswalk(),
  fact_team_game = NULL
) {
  teams <- dplyr::collect(teams)
  conference_tiers <- dplyr::collect(conference_tiers)
  place <- dplyr::collect(place)
  blank <- \(x) {
    x <- trimws(as.character(x))
    x[!is.na(x) & toupper(x) %in% c("", "NA")] <- NA_character_
    x
  }
  conference_key <- \(x) {
    ifelse(is.na(blank(x)), NA_character_, paste0("conference|", blank(x)))
  }
  place_lookup <- function(type, name, city, state) {
    hit <- place |>
      dplyr::filter(.data$place_type == type) |>
      dplyr::distinct(
        .data$place_name,
        .data$city,
        .data$state,
        .keep_all = TRUE
      )
    idx <- match(
      paste(name, city, state, sep = "\r"),
      paste(hit$place_name, hit$city, hit$state, sep = "\r")
    )
    hit$place_key[idx]
  }

  programs <- tibble::tibble(
    organization_key = paste0("college_program|", teams$team_id),
    organization_type = "college_program",
    organization_name = teams$team,
    mascot = teams$mascot,
    abbreviation = teams$abbreviation,
    classification = teams$classification,
    college_football_data_team_number = as.character(teams$team_id),
    primary_color = teams$color,
    alternate_color = teams$alt_color,
    logo_light = teams$logo_light,
    logo_dark = teams$logo_dark,
    venue_place_key = place_lookup(
      "stadium",
      blank(teams$venue),
      blank(teams$city),
      blank(teams$state)
    ),
    home_place_key = place_lookup(
      "city",
      blank(teams$city),
      blank(teams$city),
      blank(teams$state)
    ),
    current_conference_organization_key = conference_key(teams$conference)
  )

  conference_names <- sort(unique(stats::na.omit(blank(c(
    conference_tiers$conference,
    teams$conference
  )))))
  conferences <- tibble::tibble(
    organization_key = conference_key(conference_names),
    organization_type = "conference",
    organization_name = conference_names
  )

  clubs <- nfl_clubs |>
    dplyr::filter(.data$nfl_abbreviation == .data$current_abbreviation) |>
    dplyr::transmute(
      organization_key = paste0(
        "national_football_league_club|",
        .data$current_abbreviation
      ),
      organization_type = "national_football_league_club",
      organization_name = .data$club_name,
      abbreviation = .data$current_abbreviation,
      home_place_key = place_lookup(
        "city",
        .data$city,
        .data$city,
        .data$state
      )
    )

  game_only <- game_only_programs(fact_team_game, programs$organization_key)

  dplyr::bind_rows(programs, game_only, conferences, clubs) |>
    dplyr::mutate(
      game_only = .data$organization_key %in% game_only$organization_key
    ) |>
    dplyr::select(dplyr::all_of(organization_columns))
}

#' Game-only college programs
#'
#' The minimal organization rows [build_dimension_organization()] adds for
#' CFBD team ids that games record but `teams` lacks (decision 0066): the
#' key as [build_fact_team_game()] built it, the id as the team number, and
#' the most often recorded name (ties alphabetical).
#'
#' @param fact_team_game Output of [build_fact_team_game()], or `NULL`.
#' @param known_keys Organization keys already in the dimension.
#' @return A tibble of `organization_key`, `organization_type`,
#'   `organization_name`, `college_football_data_team_number`; `NULL` when
#'   `fact_team_game` is.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' team_game <- build_fact_team_game(example_game_edge()$games)
#' game_only_programs(team_game, "college_program|7001")
#' }
game_only_programs <- function(fact_team_game, known_keys) {
  if (is.null(fact_team_game)) {
    return(NULL)
  }
  team <- collect_cols(
    fact_team_game,
    c("organization_key", "recorded_team_name")
  )
  team |>
    dplyr::filter(
      !is.na(.data$organization_key),
      !.data$organization_key %in% known_keys
    ) |>
    dplyr::count(.data$organization_key, .data$recorded_team_name) |>
    dplyr::arrange(
      .data$organization_key,
      dplyr::desc(.data$n),
      .data$recorded_team_name
    ) |>
    dplyr::distinct(.data$organization_key, .keep_all = TRUE) |>
    dplyr::transmute(
      organization_key = .data$organization_key,
      organization_type = "college_program",
      organization_name = .data$recorded_team_name,
      college_football_data_team_number = sub(
        "^college_program\\|",
        "",
        .data$organization_key
      )
    )
}

organization_columns <- c(
  "organization_key",
  "organization_type",
  "organization_name",
  "mascot",
  "abbreviation",
  "classification",
  "college_football_data_team_number",
  "primary_color",
  "alternate_color",
  "logo_light",
  "logo_dark",
  "venue_place_key",
  "home_place_key",
  "current_conference_organization_key",
  "game_only"
)

#' Resolve source names to organization keys
#'
#' The crosswalk slices 4 and 5 reuse. A college program resolves by exact
#' name, then by [link_school_key()] (so "Texas-El Paso" finds UTEP) when that
#' is unambiguous; a conference by exact name; an NFL club by any abbreviation
#' in [nfl_club_crosswalk()]. A missing, blank, `"NA"`, `;`-joined or
#' unmatched name is `NA`, never a guess. Game-only programs (decision 0066)
#' are never candidates, so a game-only namesake cannot make a name
#' ambiguous.
#'
#' @param name Character vector of source names.
#' @param organization Output of [build_dimension_organization()].
#' @param type One of `"college_program"`, `"conference"`,
#'   `"national_football_league_club"`.
#'
#' @return A character vector of `organization_key`, `NA` when unresolved.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' organization_key_for(c("Texas-El Paso", "Nowhere"), org, "college_program")
#' }
organization_key_for <- function(
  name,
  organization,
  type = c(
    "college_program",
    "conference",
    "national_football_league_club"
  )
) {
  type <- match.arg(type)
  name <- trimws(as.character(name))
  name[!is.na(name) & (toupper(name) == "NA" | grepl(";", name))] <- NA
  name[!is.na(name) & !nzchar(name)] <- NA
  org <- dplyr::collect(organization) |>
    dplyr::filter(.data$organization_type == type)
  if ("game_only" %in% names(org)) {
    org <- org[!org$game_only %in% TRUE, ]
  }

  if (type == "national_football_league_club") {
    xw <- nfl_club_crosswalk()
    key <- paste0(type, "|", xw$current_abbreviation)
    key[!key %in% org$organization_key] <- NA_character_
    return(key[match(toupper(name), xw$nfl_abbreviation)])
  }

  exact <- org$organization_key[match(name, org$organization_name)]
  if (type == "conference") {
    return(exact)
  }
  school <- link_school_key(org$organization_name)
  unique_school <- school[
    !(duplicated(school) | duplicated(school, fromLast = TRUE))
  ]
  by_school <- org$organization_key[match(
    link_school_key(name),
    school
  )]
  by_school[!link_school_key(name) %in% unique_school] <- NA_character_
  dplyr::coalesce(exact, by_school)
}

#' Count team strings that do not resolve to an organization
#'
#' The silent-row-loss guard for the organization dimension: for each source,
#' the number of distinct non-null strings and how many do not resolve through
#' [organization_key_for()].
#'
#' @param organization Output of [build_dimension_organization()].
#' @param sources A named list; each element is a list with `strings` (the
#'   source's team column), `type` (an organization type) and optionally
#'   `split = TRUE` to split `;`-joined schools first
#'   ([split_school_names()]).
#'
#' @return A tibble: `source`, `type`, `distinct_strings`,
#'   `unresolved_strings`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' organization_coverage(
#'   org,
#'   list(roster = list(strings = e$roster$team, type = "college_program"))
#' )
#' }
organization_coverage <- function(organization, sources) {
  rows <- lapply(names(sources), function(nm) {
    s <- sources[[nm]]
    strings <- as.character(s$strings)
    if (isTRUE(s$split)) {
      strings <- unlist(split_school_names(strings))
    }
    strings <- unique(trimws(strings))
    strings <- strings[
      !is.na(strings) & nzchar(strings) & toupper(strings) != "NA"
    ]
    keys <- organization_key_for(strings, organization, s$type)
    tibble::tibble(
      source = nm,
      type = s$type,
      distinct_strings = length(strings),
      unresolved_strings = sum(is.na(keys))
    )
  })
  dplyr::bind_rows(rows)
}

#' Build the season dimension
#'
#' One row per `(league, season, season_type, week)` (plan decision D11,
#' amended by decision 0066). Leagues are `college` and
#' `national_football_league`. A season row, with `week` null and
#' `season_type` `not_applicable`, exists for every season passed in or seen
#' in a source with weeks; week rows exist only where a source has them
#' (college games, NFL `nfl_rosters_weekly`). College regular and postseason
#' weeks share numbers, so a week row carries its season type: college weeks
#' take the game's season type, and NFL weeks map `REG` to `regular` and `WC`,
#' `DIV`, `CON` and `SB` to `postseason`. Any other season type or NFL game
#' type stops the build rather than guessing. `is_current` and
#' `is_completed` come from the existing calendar helpers
#' ([current_season()], [last_complete_cfb_season()]); no new rule is added,
#' so the NFL season uses the college calendar (an approximation, since its
#' playoffs end in February). Week rows inherit their season's flags.
#'
#' @param college_seasons,national_football_league_seasons Integer vectors of
#'   seasons present in any published season-keyed table of that league.
#' @param games College games with `season`, `week` and a season type:
#'   cleaned `games` (`seasonType`) or [build_fact_game()] output
#'   (`season_type`).
#' @param nfl_rosters_weekly Cleaned `nfl_rosters_weekly` (`season`, `week`,
#'   `game_type`).
#' @param as_of Reference date for the flags.
#'
#' @return A tibble: `league`, `season`, `season_type`, `week`, `is_current`,
#'   `is_completed`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_dimension_season(
#'   college_seasons = 2025:2026,
#'   national_football_league_seasons = 2026L,
#'   games = example_games(),
#'   nfl_rosters_weekly = example_nfl_rosters_weekly()
#' )
#' }
build_dimension_season <- function(
  college_seasons,
  national_football_league_seasons,
  games,
  nfl_rosters_weekly,
  as_of = Sys.Date()
) {
  games <- dplyr::collect(games)
  nfl_rosters_weekly <- dplyr::collect(nfl_rosters_weekly)
  college_type <- if ("season_type" %in% names(games)) {
    games$season_type
  } else {
    games$seasonType
  }
  nfl_type <- nfl_season_type(
    nfl_rosters_weekly$game_type %||% rep(NA, nrow(nfl_rosters_weekly))
  )
  pairs <- function(league, data, season_type) {
    tibble::tibble(
      league = league,
      season = as.integer(data$season),
      season_type = as.character(season_type),
      week = as.integer(data$week)
    ) |>
      dplyr::filter(!is.na(.data$season), !is.na(.data$week)) |>
      dplyr::distinct()
  }
  weeks <- dplyr::bind_rows(
    pairs("college", games, college_type %||% rep(NA, nrow(games))),
    pairs("national_football_league", nfl_rosters_weekly, nfl_type)
  )
  bad <- weeks[!weeks$season_type %in% c("regular", "postseason"), ]
  if (nrow(bad)) {
    cli::cli_abort(c(
      "{nrow(bad)} week{?s} ha{?s/ve} no regular or postseason season type.",
      "i" = "First: {.val {paste(bad$league, bad$season, bad$week)[1]}}."
    ))
  }
  seasons <- dplyr::bind_rows(
    tibble::tibble(
      league = "college",
      season = as.integer(college_seasons)
    ),
    tibble::tibble(
      league = "national_football_league",
      season = as.integer(national_football_league_seasons)
    ),
    dplyr::distinct(weeks, .data$league, .data$season)
  ) |>
    dplyr::distinct() |>
    dplyr::mutate(season_type = "not_applicable", week = NA_integer_)

  current <- current_season(as_of)
  complete <- last_complete_cfb_season(as_of)
  dplyr::bind_rows(seasons, weeks) |>
    dplyr::mutate(
      is_current = .data$season == current,
      is_completed = .data$season <= complete
    ) |>
    dplyr::arrange(
      .data$league != "college",
      .data$season,
      match(.data$season_type, season_types),
      .data$week
    )
}

# The season-type vocabulary of dimension_season, in calendar order.
season_types <- c("regular", "postseason", "not_applicable")

#' NFL game types as season types
#'
#' Maps nflverse `game_type` to the season type of [build_dimension_season()]
#' (decision 0066): `REG` is `regular`; `WC`, `DIV`, `CON` and `SB` are
#' `postseason`. Anything else, including `NA`, is `NA`, which
#' [build_dimension_season()] refuses rather than guessing.
#'
#' @param game_type Character vector of nflverse game types.
#' @return A character vector of season types, `NA` where unmapped.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' nfl_season_type(c("REG", "WC", "SB", "PRE"))
#' }
nfl_season_type <- function(game_type) {
  map <- c(
    REG = "regular",
    WC = "postseason",
    DIV = "postseason",
    CON = "postseason",
    SB = "postseason"
  )
  unname(map[as.character(game_type)])
}

#' Build the organization-membership fact
#'
#' One row per `(organization_key, season)`: the conference organization a
#' college program belonged to that season, with that conference-season's
#' `tier` and a spelled-out `tier_label`. It replaces the copied conference
#' columns and the `conference_tiers` lookup as the place a program's
#' conference lives.
#'
#' Evidence is `statistic_player_season` (team, conference, season) and `coaches`
#' (school, conference, season). **`statistic_player_season` wins a disagreement**, because
#' `conference_tiers` is derived from it, so tiers stay what they are today;
#' `coaches` fills program-seasons with no stat line. Each row records
#' `conference_source` and `source_disagreement` (both sources resolved and
#' named different conferences). A school or conference that does not resolve
#' through [organization_key_for()] gets no row and is returned in
#' `attr(, "unresolved")` (`source`, `name`, `season`, `type`), never dropped
#' silently. Only seasons from the first `conference_tiers` season are kept
#' (`coaches` reaches back to 1886, but no tier or stat line exists before
#' 2010), so every row has a tier unless its conference-season is missing from
#' `conference_tiers`, which keeps the row with a null tier.
#'
#' @param organization Output of [build_dimension_organization()].
#' @param conference_tiers Cleaned `conference_tiers`.
#' @param coaches Cleaned `coaches` (`school`, `conference`, `season`).
#' @param statistic_player_season Cleaned `statistic_player_season`
#'   (`recorded_team_name`, `recorded_conference`, `season`, `league`); only
#'   the college rows and those columns are read.
#'
#' @return A tibble: `organization_key`, `season`,
#'   `conference_organization_key`, `tier`, `tier_label`, `conference_source`,
#'   `source_disagreement`, with the `unresolved` attribute.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' e <- example_membership_edge()
#' place <- build_dimension_place(e$teams, e$roster, e$picks)
#' org <- build_dimension_organization(e$teams, e$conference_tiers, place)
#' build_fact_organization_membership(
#'   org,
#'   e$conference_tiers,
#'   e$coaches,
#'   tibble::tibble(
#'     season = 2022L,
#'     recorded_team_name = "Oregon",
#'     recorded_conference = "Pac-12"
#'   )
#' )
#' }
build_fact_organization_membership <- function(
  organization,
  conference_tiers,
  coaches,
  statistic_player_season
) {
  organization <- dplyr::collect(organization)
  conference_tiers <- dplyr::collect(conference_tiers)
  first_season <- min(conference_tiers$season)
  evidence <- function(data, team, source) {
    data <- dplyr::collect(data[c("season", team, "conference")])
    names(data) <- c("season", "team_name", "conference_name")
    data |>
      dplyr::distinct() |>
      dplyr::filter(!is.na(.data$season), .data$season >= first_season) |>
      dplyr::mutate(
        season = as.integer(.data$season),
        source = source,
        organization_key = organization_key_for(
          .data$team_name,
          organization,
          "college_program"
        ),
        conference_organization_key = organization_key_for(
          .data$conference_name,
          organization,
          "conference"
        )
      )
  }
  stats <- evidence(
    dplyr::distinct(
      college_player_season(dplyr::select(
        statistic_player_season,
        dplyr::any_of("league"),
        "season",
        "recorded_team_name",
        "recorded_conference"
      ))[c("season", "recorded_team_name", "recorded_conference")]
    ) |>
      dplyr::rename(
        team = "recorded_team_name",
        conference = "recorded_conference"
      ),
    "team",
    "player_stats"
  )
  coach <- evidence(coaches, "school", "coaches")
  both <- dplyr::bind_rows(stats, coach)

  unresolved <- dplyr::bind_rows(
    both |>
      dplyr::filter(is.na(.data$organization_key)) |>
      dplyr::transmute(
        source = .data$source,
        name = .data$team_name,
        season = .data$season,
        type = "college_program"
      ),
    both |>
      dplyr::filter(
        !is.na(.data$organization_key),
        is.na(.data$conference_organization_key)
      ) |>
      dplyr::transmute(
        source = .data$source,
        name = .data$conference_name,
        season = .data$season,
        type = "conference"
      )
  ) |>
    dplyr::distinct()

  usable <- both |>
    dplyr::filter(
      !is.na(.data$organization_key),
      !is.na(.data$conference_organization_key)
    ) |>
    dplyr::arrange(.data$source != "player_stats", .data$conference_name)
  disagree <- usable |>
    dplyr::summarise(
      source_disagreement = dplyr::n_distinct(
        .data$conference_organization_key
      ) >
        1L &&
        dplyr::n_distinct(.data$source) > 1L,
      .by = c("organization_key", "season")
    )
  tier_levels <- conference_tier_levels()
  tiers <- conference_tiers |>
    dplyr::transmute(
      season = as.integer(.data$season),
      conference_name = .data$conference,
      tier = as.integer(.data$tier)
    ) |>
    dplyr::distinct(.data$season, .data$conference_name, .keep_all = TRUE)

  fact <- usable |>
    dplyr::slice(1L, .by = c("organization_key", "season")) |>
    dplyr::left_join(tiers, by = c("season", "conference_name")) |>
    dplyr::left_join(disagree, by = c("organization_key", "season")) |>
    dplyr::mutate(
      tier_label = c(
        "football_championship_subdivision_and_below",
        "group_of_five",
        "power"
      )[match(.data$tier, unname(tier_levels))]
    ) |>
    dplyr::transmute(
      organization_key = .data$organization_key,
      season = .data$season,
      conference_organization_key = .data$conference_organization_key,
      tier = .data$tier,
      tier_label = .data$tier_label,
      conference_source = .data$source,
      source_disagreement = .data$source_disagreement
    ) |>
    dplyr::arrange(.data$organization_key, .data$season)
  attr(fact, "unresolved") <- unresolved
  fact
}

#' Display attributes for college programs, from the dimensions
#'
#' The legacy `teams` shape (decision 0065 retired the compatibility view):
#' one row per college program with the display-only brand and venue
#' attributes (decision 0008), rebuilt from `dimension_organization` and
#' `dimension_place`. Cards read this instead of the retired view.
#'
#' @param con A DuckDB connection containing the organization and place
#'   dimensions.
#'
#' @return A tibble: `team`, `team_id`, `mascot`, `abbreviation`,
#'   `conference`, `classification`, `color`, `alt_color`, `logo_light`,
#'   `logo_dark`, `venue`, `city`, `state`, `latitude`, `longitude`.
#' @family link
#' @examples
#' \dontrun{
#' if (file.exists("data/cfb2nfl.duckdb")) { # Needs the published data bundle.
#'   con <- DBI::dbConnect(
#'     duckdb::duckdb(), "data/cfb2nfl.duckdb", read_only = TRUE
#'   )
#'   head(team_display(con))
#'   DBI::dbDisconnect(con, shutdown = TRUE)
#' }
#' }
team_display <- function(con) {
  query <- paste(
    "SELECT o.organization_name AS team,",
    "CAST(o.college_football_data_team_number AS INTEGER) AS team_id,",
    "o.mascot, o.abbreviation,",
    "c.organization_name AS conference, o.classification,",
    "o.primary_color AS color, o.alternate_color AS alt_color,",
    "o.logo_light, o.logo_dark,",
    "p.place_name AS venue, p.city, p.state, p.latitude, p.longitude",
    "FROM dimension_organization o",
    "LEFT JOIN dimension_organization c",
    "ON o.current_conference_organization_key = c.organization_key",
    "LEFT JOIN dimension_place p ON o.venue_place_key = p.place_key",
    "WHERE o.organization_type = 'college_program' AND NOT o.game_only"
  )
  tibble::as_tibble(DBI::dbGetQuery(con, query))
}
