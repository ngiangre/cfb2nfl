# The feature ledger's forecast tiers (F17, issue #229) and contract_timing's
# checks on them.

test_that("read_features carries feature_tier and training_classes for features only", {
  f <- read_features()
  expect_true(all(c("feature_tier", "training_classes") %in% names(f$features)))
  expect_false(any(c("feature_tier", "training_classes") %in% names(f$labels)))
  expect_setequal(
    unique(f$features$feature_tier),
    c("roster_recruiting_team", "season_stats", "play_level")
  )
  play <- f$features[f$features$feature_tier == "play_level", ]
  expect_true(all(play$training_classes == "2024:2026"))
  expect_true(all(
    f$features$training_classes[f$features$feature_tier != "play_level"] ==
      "all"
  ))
})

test_that("contract_timing checks the declared tiers and training classes", {
  skip_if_not_installed("pointblank")
  led <- read_features()
  model_table <- tibble::tibble(
    playerId = "1",
    player = "One",
    season = 2025L,
    has_stat_line = TRUE,
    team = "Ohio State",
    conference = "Big Ten",
    position = "QB",
    tier = 3L,
    tier_label = "Power",
    weight = 210
  )
  outcomes <- tibble::tibble(
    playerId = "1",
    season = 2025L,
    outcome_observed_next_draft = TRUE
  )
  run <- function(features) {
    pointblank::all_passed(contract_timing(
      model_table,
      features,
      outcomes,
      stop_on_fail = FALSE
    ))
  }
  expect_true(run(led))

  bad <- led$features
  bad$feature_tier[1] <- "combine"
  expect_false(run(list(features = bad, labels = led$labels)))

  bad <- led$features
  bad$feature_tier[1] <- NA_character_
  expect_false(run(list(features = bad, labels = led$labels)))

  bad <- led$features
  bad$training_classes[1] <- "2020-2026"
  expect_false(run(list(features = bad, labels = led$labels)))

  # A class range is valid; the failing case above is the separator.
  ok <- led$features
  ok$training_classes[
    ok$feature_tier == "roster_recruiting_team"
  ] <- "2022:2026"
  expect_true(run(list(features = ok, labels = led$labels)))
})
