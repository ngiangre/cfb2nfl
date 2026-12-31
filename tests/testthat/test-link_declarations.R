test_that("link_declarations matches name + final-season school and leaves ambiguity unmatched", {
  rosters <- tibble::tibble(
    playerId = c("1", "2", "3"),
    season = c(2024L, 2025L, 2025L),
    team = c("Ohio State", "Ohio State", "Ohio State"),
    player = c("Caleb Downs", "Caleb Downs", "Other Caleb Downs")
  )
  declarations <- tibble::tibble(
    draft_year = 2026L,
    name = c("Caleb Downs", "Nobody Matching"),
    school = c("Ohio State", "Ohio State")
  )
  out <- link_declarations(declarations, rosters)
  expect_identical(
    names(link_declarations(declarations[0, ], rosters)),
    names(out)
  )
  # Two same-name, same-school candidates near the draft: no link is guessed.
  expect_equal(out$playerId[out$name == "Caleb Downs"], NA_character_)
  expect_equal(out$link_method, c("unmatched", "unmatched"))
})

test_that("one name + one school near the draft links", {
  rosters <- tibble::tibble(
    playerId = "2",
    season = 2025L,
    team = "Ohio State",
    player = "Caleb Downs"
  )
  declarations <- tibble::tibble(
    draft_year = 2026L,
    name = "Caleb Downs",
    school = "Ohio State"
  )
  out <- link_declarations(declarations, rosters)
  expect_equal(out$playerId, "2")
  expect_equal(out$link_method, "name_school")
})

test_that("a school mismatch on the final pre-draft season blocks the link", {
  rosters <- tibble::tibble(
    playerId = "10",
    season = 2025L,
    team = "Michigan",
    player = "Some Guy"
  )
  declarations <- tibble::tibble(
    draft_year = 2026L,
    name = "Some Guy",
    school = "Ohio State"
  )
  out <- link_declarations(declarations, rosters)
  expect_equal(out$link_method, "unmatched")
  expect_true(is.na(out$playerId))
})

test_that("a final pre-draft season too far back blocks the link", {
  rosters <- tibble::tibble(
    playerId = "10",
    season = 2020L,
    team = "Ohio State",
    player = "Some Guy"
  )
  declarations <- tibble::tibble(
    draft_year = 2026L,
    name = "Some Guy",
    school = "Ohio State"
  )
  out <- link_declarations(declarations, rosters)
  expect_equal(out$link_method, "unmatched")
})

test_that("reused ids only link with a plausible season near the draft", {
  rosters <- tibble::tibble(
    playerId = "10",
    season = c(2012L, 2025L),
    team = c("Ohio State", "Ohio State"),
    player = c("Some Guy", "Some Guy")
  )
  declarations <- tibble::tibble(
    draft_year = 2026L,
    name = "Some Guy",
    school = "Ohio State"
  )
  ok <- link_declarations(declarations, rosters, reused = "10")
  # The 2025 season is within three years of the draft: the id is trusted.
  expect_equal(ok$playerId, "10")
  far <- rosters |> dplyr::filter(season == 2012L)
  not_ok <- link_declarations(declarations, far, reused = "10")
  expect_equal(not_ok$playerId, NA_character_)
})

test_that("school keys match across spellings", {
  rosters <- tibble::tibble(
    playerId = "10",
    season = 2025L,
    team = "Miami",
    player = "Some Guy"
  )
  declarations <- tibble::tibble(
    draft_year = 2026L,
    name = "Some Guy",
    school = "Miami (FL)"
  )
  out <- link_declarations(declarations, rosters)
  expect_equal(out$link_method, "name_school")
})
