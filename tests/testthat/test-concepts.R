# The concept dimension (F26 slice 7): one row per coded value, keyed
# (scheme, code), built from the published vocabularies and the static
# scheme helpers.

test_that("build_dimension_concept keys one row per scheme and code", {
  skip_if_not("play_types" %in% fixture_names(), "CFBD fixtures not built")
  concepts <- build_dimension_concept(
    load_fixture("play_types"),
    load_fixture("play_stat_types"),
    read_stat_taxonomy()
  )
  expect_equal(nrow(concepts), nrow(dplyr::distinct(concepts, scheme, code)))
  expect_setequal(
    unique(concepts$scheme),
    c(
      "college_football_data_play_type",
      "college_football_data_play_statistic_type",
      "season_statistic",
      "statistic_phase",
      "conference_tier",
      "position_group",
      "position_code",
      "membership_role",
      "national_football_league_roster_status"
    )
  )
  expect_s3_class(concepts, "tbl_df")
})

test_that("the play schemes carry the source ids and labels", {
  skip_if_not("play_types" %in% fixture_names(), "CFBD fixtures not built")
  play_types <- load_fixture("play_types")
  play_stat_types <- load_fixture("play_stat_types")
  concepts <- build_dimension_concept(
    play_types,
    play_stat_types,
    read_stat_taxonomy()
  )
  types <- dplyr::filter(
    concepts,
    scheme == "college_football_data_play_type"
  )
  expect_setequal(types$code, as.character(play_types$id))
  expect_setequal(types$label, play_types$text)
  expect_setequal(types$notation, play_types$abbreviation)

  stat_types <- dplyr::filter(
    concepts,
    scheme == "college_football_data_play_statistic_type"
  )
  expect_setequal(stat_types$code, as.character(play_stat_types$id))
  expect_setequal(stat_types$label, play_stat_types$name)
})

test_that("season statistics resolve their phase inside the table", {
  skip_if_not("play_types" %in% fixture_names(), "CFBD fixtures not built")
  concepts <- build_dimension_concept(
    load_fixture("play_types"),
    load_fixture("play_stat_types"),
    read_stat_taxonomy()
  )
  phases <- concepts$code[concepts$scheme == "statistic_phase"]
  stats <- dplyr::filter(concepts, scheme == "season_statistic")
  expect_true(all(stats$broader %in% phases))
  expect_true(all(stats$label %in% read_stat_taxonomy()$label))
})

test_that("the taxonomy label fixes reach the concepts", {
  skip_if_not("play_types" %in% fixture_names(), "CFBD fixtures not built")
  concepts <- build_dimension_concept(
    load_fixture("play_types"),
    load_fixture("play_stat_types"),
    read_stat_taxonomy()
  )
  hurries <- dplyr::filter(concepts, grepl("hurries", label))
  expect_equal(nrow(hurries), 1L)
  expect_equal(hurries$label, "Quarterback hurries")
  expect_false(any(grepl("\\(yds\\)", concepts$label)))
})

test_that("the static schemes are complete and sourced", {
  status <- roster_status_concepts()
  expect_setequal(
    status$code,
    c(
      "ACT",
      "CUT",
      "DEV",
      "E01",
      "E14",
      "EXE",
      "INA",
      "NWT",
      "PUP",
      "RES",
      "RET",
      "RFA",
      "RSN",
      "RSR",
      "SUS",
      "TRC",
      "TRD",
      "TRL",
      "TRT",
      "UFA"
    )
  )
  # Only E01, which the nflverse dictionary does not define, is unlabeled.
  expect_equal(status$code[is.na(status$label)], "E01")

  tiers <- conference_tier_concepts()
  expect_setequal(
    tiers$code,
    c(
      "football_championship_subdivision_and_below",
      "group_of_five",
      "power"
    )
  )

  groups <- position_group_concepts()
  expect_setequal(groups$code, harmonized_position_levels())

  codes <- position_code_concepts()
  expect_setequal(codes$scheme, "position_code")
  expect_setequal(names(position_code_map()), codes$code)
  expect_true(all(codes$broader %in% groups$code))

  roles <- membership_role_concepts()
  expect_setequal(
    roles$code,
    c(
      "college_player",
      "college_head_coach",
      "national_football_league_player"
    )
  )
})

test_that("the contract passes the built table and catches a bad one", {
  skip_if_not("play_types" %in% fixture_names(), "CFBD fixtures not built")
  concepts <- build_dimension_concept(
    load_fixture("play_types"),
    load_fixture("play_stat_types"),
    read_stat_taxonomy()
  )
  expect_true(pointblank::all_passed(
    contract_dimension_concept(concepts, stop_on_fail = FALSE)
  ))

  broken <- dplyr::filter(
    concepts,
    !(scheme == "statistic_phase" &
      code == "offense")
  )
  expect_false(pointblank::all_passed(
    contract_dimension_concept(broken, stop_on_fail = FALSE)
  ))
})

test_that("build_dimension_concept keeps its columns on zero rows", {
  play_types <- tibble::tibble(
    id = 1:2,
    text = c("Rush", "Pass"),
    abbreviation = c("RUSH", "PASS")
  )
  play_stat_types <- tibble::tibble(id = 1:2, name = c("Carry", "Reception"))
  taxonomy <- read_stat_taxonomy()
  full <- build_dimension_concept(play_types, play_stat_types, taxonomy)
  empty <- build_dimension_concept(
    play_types[0, ],
    play_stat_types[0, ],
    taxonomy[0, ]
  )
  # The static scheme helpers (membership roles, positions, ...) keep their
  # rows by design; every vocabulary-derived scheme empties.
  expect_identical(names(empty), names(full))
  expect_false(any(
    c(
      "college_football_data_play_type",
      "college_football_data_play_statistic_type",
      "season_statistic"
    ) %in%
      empty$scheme
  ))
  expect_lt(nrow(empty), nrow(full))
})
