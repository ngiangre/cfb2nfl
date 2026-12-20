skip_if_not(
  all(c("recruiting", "combine", "picks") %in% fixture_names()),
  "CFBD fixtures not built"
)

# The assessment fact (F26 slice 6, decision 0068): one long row per
# assessed value, source identifiers, epoch per evaluator, and no
# identifier-less rows.

test_that("build_fact_assessment pools the three sources with epochs", {
  built <- build_fact_assessment(
    load_fixture("recruiting"),
    load_fixture("combine"),
    load_fixture("picks")
  )
  expect_setequal(names(built), fact_assessment_columns)
  expect_true(all(!is.na(built$identifier_value)))
  expect_true(all(
    built$evaluator %in%
      c("recruiting_industry", "nfl_scouting_combine", "college_football_data")
  ))
  # The evaluator fixes the epoch and the namespace.
  expect_true(all(
    (built$evaluator == "recruiting_industry") ==
      (built$epoch == "pre_enrollment")
  ))
  expect_true(all(
    (built$evaluator == "recruiting_industry") ==
      (built$identifier_namespace == "college_football_data_recruit")
  ))
  expect_true(all(
    (built$evaluator != "recruiting_industry") == (built$epoch == "pre_draft")
  ))
})

test_that("recruiting rows keep the untrusted recruit id and class year", {
  built <- build_fact_assessment_recruiting(load_fixture("recruiting"))
  src <- load_fixture("recruiting")
  expect_setequal(built$identifier_value, as.character(src$playerId))
  expect_setequal(built$assessment_year, as.integer(src$hs_class))
  expect_true(all(built$measure %in% c("stars", "rating", "national_rank")))
  one <- built[built$identifier_value == as.character(src$playerId[1]), ]
  expect_setequal(
    one$measure_value,
    unlist(src[
      1,
      c(
        "stars",
        "rating",
        "national_rank"
      )
    ])
  )
})

test_that("combine rows are matched only, keyed on the athlete id", {
  built <- build_fact_assessment_combine(load_fixture("combine"))
  src <- load_fixture("combine")
  matched <- !is.na(src$athlete_id) & src$link_method != "unmatched"
  expect_true(all(built$identifier_value %in% as.character(src$athlete_id)))
  expect_setequal(
    built$identifier_value,
    as.character(src$athlete_id[matched])
  )
  expect_true(all(
    built$measure %in%
      c(
        "height",
        "weight",
        "forty",
        "bench",
        "vertical",
        "broad_jump",
        "cone",
        "shuttle"
      )
  ))
})

test_that("picks rows carry only non-NA grades on non-null ids", {
  built <- build_fact_assessment_picks(load_fixture("picks"))
  src <- load_fixture("picks")
  expect_true(all(
    built$measure %in%
      c("pre_draft_ranking", "pre_draft_position_ranking", "pre_draft_grade")
  ))
  # Every row's value equals the source cell it melted from.
  mapped <- c(
    pre_draft_ranking = "preDraftRanking",
    pre_draft_position_ranking = "preDraftPositionRanking",
    pre_draft_grade = "preDraftGrade"
  )
  for (i in seq_len(nrow(built))) {
    row <- src[
      src$playerId == built$identifier_value[i] &
        src$year == built$assessment_year[i],
    ]
    expect_equal(built$measure_value[i], row[[mapped[built$measure[i]]]])
  }
})

# The fixture invitees were measured on height and weight only; the contract
# wants every combine measure present, so fill the drills with plain values.
full_combine <- function() {
  combine <- load_fixture("combine")
  for (col in c(
    "forty",
    "bench",
    "vertical",
    "broad_jump",
    "cone",
    "shuttle"
  )) {
    combine[[col]] <- dplyr::coalesce(combine[[col]], 5)
  }
  combine
}

test_that("the fact passes its contract", {
  agent <- contract_fact_assessment(
    build_fact_assessment(
      load_fixture("recruiting"),
      full_combine(),
      load_fixture("picks")
    ),
    load_fixture("recruiting"),
    full_combine(),
    load_fixture("picks"),
    stop_on_fail = FALSE
  )
  expect_true(pointblank::all_passed(agent))
})

test_that("a doubled recruiting row breaks the grain contract", {
  doubled <- dplyr::bind_rows(
    load_fixture("recruiting"),
    load_fixture("recruiting")
  )
  built <- build_fact_assessment_recruiting(doubled)
  agent <- contract_fact_assessment(
    built,
    doubled,
    full_combine(),
    load_fixture("picks"),
    stop_on_fail = FALSE
  )
  expect_false(pointblank::all_passed(agent))
})
