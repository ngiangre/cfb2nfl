# One concept table for every coded value (F26 slice 7): `dimension_concept`
# gathers the vocabularies the published tables key on — CFBD's play types
# and play-stat types, the season-statistic taxonomy, conference tiers,
# harmonized positions and NFL roster statuses — into one (scheme, code)
# grain so the semantic layer can resolve any coded value to its label.

#' Build the concept dimension
#'
#' One row per coded value, keyed `(scheme, code)`. The CFBD play types and
#' play-stat types come from their cleaned dimensions, the season statistics
#' from [read_stat_taxonomy()], and the conference-tier, position, membership-role
#' and NFL roster-status codes from the static vocabularies in
#' `conference_tier_levels()`, `position_code_map()`,
#' `harmonized_position_levels()` and `roster_status_concepts()`.
#'
#' `statistic_phase` is its own scheme so a season statistic's `broader`
#' resolves inside the table. `kind` (`scoring` / `volume` / `rate`) stays on
#' the taxonomy, which is a property of how a statistic is used, not of the
#' vocabulary entry.
#'
#' @param play_types Cleaned play types ([clean_source()]).
#' @param play_stat_types Cleaned play-stat types ([clean_source()]).
#' @param stat_taxonomy_tbl The stat taxonomy ([read_stat_taxonomy()]).
#' @return A tibble, one row per `(scheme, code)`, with `notation`, `label`,
#'   `broader`, `definition` and `source`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' concepts <- build_dimension_concept(
#'   load_fixture("play_types"),
#'   load_fixture("play_stat_types"),
#'   read_stat_taxonomy()
#' )
#' dplyr::count(concepts, scheme)
#' }
build_dimension_concept <- function(
  play_types,
  play_stat_types,
  stat_taxonomy_tbl
) {
  check_columns(play_types, c("id", "text", "abbreviation"))
  check_columns(play_stat_types, c("id", "name"))
  check_columns(
    stat_taxonomy_tbl,
    c(
      "statistic_category",
      "statistic",
      "statType",
      "label",
      "phase",
      "description"
    )
  )
  play_types <- dplyr::collect(play_types)
  play_stat_types <- dplyr::collect(play_stat_types)
  taxonomy <- dplyr::collect(stat_taxonomy_tbl)

  dplyr::bind_rows(
    # CFBD play types: /plays names the type by text, fact_play carries both
    # the id and the text, so the id is the code and the text the label.
    dplyr::transmute(
      play_types,
      scheme = "college_football_data_play_type",
      code = as.character(.data$id),
      notation = .data$abbreviation,
      label = .data$text,
      broader = NA_character_,
      definition = NA_character_,
      source = "college_football_data"
    ),
    dplyr::transmute(
      play_stat_types,
      scheme = "college_football_data_play_statistic_type",
      code = as.character(.data$id),
      notation = NA_character_,
      label = .data$name,
      broader = NA_character_,
      definition = NA_character_,
      source = "college_football_data"
    ),
    dplyr::transmute(
      taxonomy,
      scheme = "season_statistic",
      code = paste(.data$statistic_category, .data$statistic, sep = "_"),
      notation = .data$statType,
      label = .data$label,
      broader = .data$phase,
      definition = .data$description,
      source = "college_football_data"
    ),
    tibble::tribble(
      ~code           , ~label          ,
      "offense"       , "Offense"       ,
      "defense"       , "Defense"       ,
      "special_teams" , "Special teams"
    ) |>
      dplyr::mutate(
        scheme = "statistic_phase",
        notation = NA_character_,
        broader = NA_character_,
        definition = paste(
          "The phase of the game a season statistic belongs to:",
          .data$label
        ),
        source = "derived (stat_taxonomy)"
      ),
    dplyr::mutate(
      roster_status_concepts(),
      scheme = "national_football_league_roster_status",
      notation = NA_character_,
      broader = NA_character_
    ),
    dplyr::mutate(
      conference_tier_concepts(),
      scheme = "conference_tier",
      notation = NA_character_,
      broader = NA_character_
    ),
    dplyr::mutate(
      position_group_concepts(),
      scheme = "position_group",
      notation = NA_character_,
      broader = NA_character_
    ),
    position_code_concepts(),
    dplyr::mutate(
      membership_role_concepts(),
      scheme = "membership_role",
      notation = NA_character_,
      broader = NA_character_
    )
  ) |>
    dplyr::arrange(.data$scheme, .data$code)
}

#' NFL roster-status concepts
#'
#' The roster status codes nflverse documents in its roster-status dictionary
#' (nflreadr `dictionary_roster_status`), with the dictionary's descriptions
#' as labels. `E01` is observed in the weekly rosters but absent from the
#' dictionary, so it stays with an `NA` label rather than a guessed one; the
#' contract for [build_dimension_concept()] expects exactly that row.
#'
#' @return A tibble with `code`, `label`, `definition`, `source`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' roster_status_concepts()
#' }
roster_status_concepts <- function() {
  tibble::tribble(
    ~code                                                                              , ~label                                                  ,
    "ACT"                                                                              , "On the active roster"                                  ,
    "CUT"                                                                              , "Cut from the team's roster"                            ,
    "DEV"                                                                              , "On the practice squad"                                 ,
    "E01"                                                                              , NA_character_                                           ,
    "E14"                                                                              ,
    "On the roster as an exempt international player"                                  ,
    "EXE"                                                                              , "On the commissioner's exempt list"                     ,
    "INA"                                                                              , "Under contract but not on the active roster, inactive" ,
    "NWT"                                                                              , "Rarely used; tends to indicate a waived player"        ,
    "PUP"                                                                              , "On the physically unable to perform list"              ,
    "RES"                                                                              , "On the reserve list"                                   ,
    "RET"                                                                              , "On the retired from football list"                     ,
    "RFA"                                                                              ,
    "Rarely used; tends to indicate a cut player who is a restricted free agent"       ,
    "RSN"                                                                              ,
    "Rarely used; tends to indicate a player on the non-football injured reserve list" ,
    "RSR"                                                                              ,
    "Rarely used; tends to indicate a player released from the injured reserve list"   ,
    "SUS"                                                                              , "Suspended from the NFL"                                ,
    "TRC"                                                                              , "Released from the practice squad"                      ,
    "TRD"                                                                              , "Released from the practice squad"                      ,
    "TRL"                                                                              ,
    "Rarely used and only for a brief period in the 1960s; meaning undetermined"       ,
    "TRT"                                                                              , "Released from the practice squad"                      ,
    "UFA"                                                                              , "Released and an unrestricted free agent"
  ) |>
    dplyr::mutate(
      definition = dplyr::if_else(
        is.na(.data$label),
        paste(
          "Observed in fact_membership_week but absent from the nflverse",
          "roster-status dictionary; left unlabeled rather than guessed."
        ),
        paste("NFL roster status:", .data$label)
      ),
      source = "nflverse roster-status dictionary"
    )
}

#' Conference-tier concepts
#'
#' The three tier codes [build_fact_organization_membership()] writes to
#' `fact_organization_membership.tier_label`, with the display labels the
#' compatibility views print.
#'
#' @return A tibble with `code`, `label`, `definition`, `source`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' conference_tier_concepts()
#' }
conference_tier_concepts <- function() {
  tibble::tribble(
    ~code                                         , ~label          ,
    "football_championship_subdivision_and_below" , "FCS and below" ,
    "group_of_five"                               , "Group of 5"    ,
    "power"                                       , "Power"
  ) |>
    dplyr::mutate(
      definition = paste(
        "Competition tier of a college conference in a season:",
        .data$label
      ),
      source = "derived (build_conference_tiers)"
    )
}

#' Position-group concepts
#'
#' The harmonized position groups [harmonize_position()] assigns.
#'
#' @return A tibble with `code`, `label`, `definition`, `source`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' position_group_concepts()
#' }
position_group_concepts <- function() {
  tibble::tibble(
    code = harmonized_position_levels(),
    label = harmonized_position_levels()
  ) |>
    dplyr::mutate(
      definition = paste(
        "Harmonized position group a source position code resolves to:",
        .data$label
      ),
      source = "derived (harmonize_position, issue #49)"
    )
}

#' Raw position-code concepts
#'
#' Every source position code [position_code_map()] knows, with the
#' harmonized group it resolves to as `broader`.
#'
#' @return A tibble with `code`, `notation`, `label`, `broader`,
#'   `definition`, `source`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' position_code_concepts()[1:5, ]
#' }
position_code_concepts <- function() {
  map <- position_code_map()
  tibble::tibble(
    scheme = "position_code",
    code = names(map),
    broader = unname(map)
  ) |>
    dplyr::mutate(
      notation = NA_character_,
      label = .data$code,
      definition = paste(
        "Position code as a source feed records it, harmonized to the",
        .data$broader,
        "group."
      ),
      source = "derived (position_code_map)"
    )
}

#' Membership-role concepts
#'
#' The role codes the membership facts key on.
#'
#' @return A tibble with `code`, `label`, `definition`, `source`.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' membership_role_concepts()
#' }
membership_role_concepts <- function() {
  tibble::tribble(
    ~code                             , ~label                            ,
    "college_player"                  , "College player"                  ,
    "college_head_coach"              , "College head coach"              ,
    "national_football_league_player" , "National Football League player"
  ) |>
    dplyr::mutate(
      definition = paste(
        "Role a person bears in an organization for a season:",
        .data$label
      ),
      source = "derived (build_fact_membership_season)"
    )
}
