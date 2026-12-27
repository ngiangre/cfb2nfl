# The assessment fact (F26 slice 6, decision 0068): one long table pooling
# every assessed value about a person from `recruiting`, `combine` and the
# `preDraft*` columns of `picks`. Rows carry source identifiers
# (`identifier_namespace`/`identifier_value`), never `person_key` — the
# recruiting feed is season-spliced in-season (decision 0034) and must not
# depend on the identity build — and each row carries an `epoch` so the
# in-career/pre-draft boundary is data. The three sources stay published raw
# tables (their name-guard, commitment and PFR context exists nowhere else);
# this fact is their assessment-only view.

fact_assessment_columns <- c(
  "identifier_namespace",
  "identifier_value",
  "evaluator",
  "assessment_year",
  "measure",
  "measure_value",
  "epoch"
)

#' Build the assessment fact
#'
#' One row per assessed value (decision 0068): recruiting ratings by class
#' year, combine measurables by combine year, and CFBD pre-draft grades by
#' draft year. Rows carry the source's identifier for the assessed person —
#' the untrusted `college_football_data_recruit` namespace for recruiting
#' (decision 0013), the shared athlete namespace for combine and picks — and
#' an `epoch` (`pre_enrollment` or `pre_draft`) so downstream timing checks
#' read the boundary from data. Combine invitees with no CFBD athlete id
#' (`link_method = "unmatched"`, decision 0043) contribute no rows: no
#' identifier, no guessed link. A measure with a missing value contributes
#' no row.
#'
#' @param recruiting Cleaned recruiting ratings from [clean_recruiting()].
#' @param combine Cleaned, linked combine invitees from [link_combine()].
#' @param picks Cleaned CFBD draft picks from [clean_source()].
#'
#' @return A tibble with the columns of `inst/dict/fact_assessment.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_fact_assessment(
#'   load_fixture("recruiting"),
#'   load_fixture("combine"),
#'   load_fixture("picks")
#' )
#' }
build_fact_assessment <- function(recruiting, combine, picks) {
  dplyr::bind_rows(
    build_fact_assessment_recruiting(recruiting),
    build_fact_assessment_combine(combine),
    build_fact_assessment_picks(picks)
  ) |>
    dplyr::select(dplyr::all_of(fact_assessment_columns))
}

#' The recruiting half of `fact_assessment`
#'
#' Industry ratings for each high-school recruit, keyed on the recruit
#' namespace. The `athleteId` collides across people (decision 0013), so the
#' rows keep exactly the id the source recorded; the name guard lives in
#' [link_recruiting()].
#'
#' @param recruiting Cleaned recruiting ratings from [clean_recruiting()].
#'
#' @return A tibble with the columns of `inst/dict/fact_assessment.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_fact_assessment_recruiting(load_fixture("recruiting"))
#' }
build_fact_assessment_recruiting <- function(recruiting) {
  measures <- c(
    stars = "stars",
    rating = "rating",
    national_rank = "national_rank"
  )
  recruiting |>
    dplyr::collect() |>
    tidyr::pivot_longer(
      dplyr::all_of(names(measures)),
      names_to = "source_measure",
      values_to = "measure_value"
    ) |>
    dplyr::filter(!is.na(.data$measure_value)) |>
    dplyr::transmute(
      identifier_namespace = identifier_namespaces[["recruit"]],
      identifier_value = as.character(.data$playerId),
      evaluator = "recruiting_industry",
      assessment_year = as.integer(.data$hs_class),
      measure = unname(measures[.data$source_measure]),
      .data$measure_value,
      epoch = "pre_enrollment"
    )
}

#' The combine half of `fact_assessment`
#'
#' Scouting Combine measurables for invitees the pipeline linked to a CFBD
#' athlete id (decision 0043). Unmatched invitees contribute nothing: their
#' assessments stay on the `combine` source.
#'
#' @param combine Cleaned, linked combine invitees from [link_combine()].
#'
#' @return A tibble with the columns of `inst/dict/fact_assessment.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_fact_assessment_combine(load_fixture("combine"))
#' }
build_fact_assessment_combine <- function(combine) {
  measures <- c(
    height = "height",
    weight = "weight",
    forty = "forty",
    bench = "bench",
    vertical = "vertical",
    broad_jump = "broad_jump",
    cone = "cone",
    shuttle = "shuttle"
  )
  combine |>
    dplyr::collect() |>
    dplyr::filter(
      !is.na(.data$athlete_id),
      .data$link_method != "unmatched"
    ) |>
    tidyr::pivot_longer(
      dplyr::all_of(names(measures)),
      names_to = "source_measure",
      values_to = "measure_value"
    ) |>
    dplyr::filter(!is.na(.data$measure_value)) |>
    dplyr::transmute(
      identifier_namespace = identifier_namespaces[["athlete"]],
      identifier_value = as.character(.data$athlete_id),
      evaluator = "nfl_scouting_combine",
      assessment_year = as.integer(.data$season),
      measure = unname(measures[.data$source_measure]),
      .data$measure_value,
      epoch = "pre_draft"
    )
}

#' The picks half of `fact_assessment`
#'
#' CFBD's pre-draft grades and rankings for each drafted player, keyed on the
#' shared athlete namespace. The columns are sparse before ~2004, so only
#' non-NA values contribute rows.
#'
#' @param picks Cleaned CFBD draft picks from [clean_source()].
#'
#' @return A tibble with the columns of `inst/dict/fact_assessment.yml`.
#' @family link
#' @keywords internal
#' @examples
#' \dontrun{
#' build_fact_assessment_picks(load_fixture("picks"))
#' }
build_fact_assessment_picks <- function(picks) {
  measures <- c(
    preDraftRanking = "pre_draft_ranking",
    preDraftPositionRanking = "pre_draft_position_ranking",
    preDraftGrade = "pre_draft_grade"
  )
  picks |>
    dplyr::collect() |>
    dplyr::filter(!is.na(.data$playerId)) |>
    tidyr::pivot_longer(
      dplyr::all_of(names(measures)),
      names_to = "source_measure",
      values_to = "measure_value"
    ) |>
    dplyr::filter(!is.na(.data$measure_value)) |>
    dplyr::transmute(
      identifier_namespace = identifier_namespaces[["athlete"]],
      identifier_value = as.character(.data$playerId),
      evaluator = "college_football_data",
      assessment_year = as.integer(.data$year),
      measure = unname(measures[.data$source_measure]),
      .data$measure_value,
      epoch = "pre_draft"
    )
}
