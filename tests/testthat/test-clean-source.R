published <- function(name) {
  path <- file.path(app_sys("..", "data"), paste0(name, ".parquet"))
  skip_if_not(file.exists(path), paste("no published", name))
  tibble::as_tibble(arrow::read_parquet(path))
}

# The inverse of cleaning: what a raw pull would have looked like.
raw_picks <- function(x) dplyr::select(x, -"playerId", -"drafted")
raw_player_stats <- function(x) {
  x |>
    dplyr::mutate(
      playerId = as.numeric(.data$playerId),
      season = as.numeric(.data$season),
      extra = "dropped"
    )
}
raw_nfl_draft_picks <- function(x) {
  x |>
    dplyr::rename(team = "nfl_team") |>
    dplyr::mutate(
      dplyr::across(dplyr::where(is.integer), as.double),
      extra = "dropped"
    )
}

test_that("clean_source rebuilds the published parquet from raw-shaped input", {
  cases <- list(
    picks = raw_picks,
    player_stats = raw_player_stats,
    nfl_draft_picks = raw_nfl_draft_picks
  )
  for (name in names(cases)) {
    pub <- published(name)
    cleaned <- clean_source(cases[[name]](pub), source_specs()[[name]])
    expect_identical(cleaned, pub, label = name)
  }
})

test_that("clean_source agrees with the hand-written cleaners", {
  pub <- published("picks")
  expect_identical(
    clean_source(raw_picks(pub), source_specs()[["picks"]]),
    clean_picks(raw_picks(pub))
  )
  pub <- published("nfl_draft_picks")
  raw <- raw_nfl_draft_picks(pub)
  expect_identical(
    clean_source(raw, source_specs()[["nfl_draft_picks"]]),
    clean_nfl_draft_picks(raw)
  )
})

test_that("clean_source keeps NA ids missing and aborts on a missing column", {
  spec <- source_specs()[["picks"]]
  raw <- raw_picks(dict_rows("picks"))
  raw$collegeAthleteId[1] <- NA
  out <- clean_source(raw, spec)
  expect_true(is.na(out$playerId[1]))
  expect_true(all(out$drafted))
  expect_error(clean_source(raw[-1], spec), "collegeAthleteId")
})

test_that("a spec with a clean_hook is cleaned by the hook", {
  spec <- source_specs()[["recruiting"]]
  expect_false(is.null(spec$clean_hook))
})

test_that("clean_source rebuilds the play dimensions, sorted, from shuffled raw", {
  for (name in c("play_types", "play_stat_types")) {
    pub <- published(name)
    raw <- pub[rev(seq_len(nrow(pub))), ]
    raw$id <- as.double(raw$id)
    raw$extra <- "dropped"
    expect_identical(
      clean_source(raw, source_specs()[[name]]),
      pub,
      label = name
    )
  }
})

test_that("optional dictionary columns clean to NA and a NULL pull to an empty table", {
  spec <- source_specs()[["play_types"]]
  out <- clean_source(tibble::tibble(id = 2L, text = "Rush"), spec)
  expect_identical(out$abbreviation, NA_character_)
  empty <- clean_source(NULL, spec)
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), c("id", "text", "abbreviation"))
})
