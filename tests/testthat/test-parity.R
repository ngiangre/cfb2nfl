make_project <- function(env = parent.frame()) {
  root <- withr::local_tempdir(.local_envir = env)
  dir.create(file.path(root, "vignettes", "explorer-data"), recursive = TRUE)
  writeLines(
    "{\"teams\": 10}",
    file.path(root, "vignettes", "explorer-data", "meta.json")
  )
  frozen <- file.path(
    root,
    "_quarto",
    "_freeze",
    "vignettes",
    "cards",
    "demo",
    "index",
    "execute-results"
  )
  dir.create(frozen, recursive = TRUE)
  jsonlite::write_json(
    list(result = list(markdown = "Figure text | 42")),
    file.path(frozen, "html.json"),
    auto_unbox = TRUE
  )
  root
}

make_audit <- function(rows = 100L) {
  audit_step(
    tibble::tibble(id = seq_len(rows), v = rows),
    "clean_roster",
    "clean"
  )
}

snap <- function(root, ok = TRUE, rows = 100L, outcomes_n = 7L) {
  parity_snapshot(
    surfaces = read_parity_surfaces(root),
    contracts = list(ok_roster = ok, ok_picks = TRUE),
    audit_log = make_audit(rows),
    outcomes = tibble::tibble(person_identifier = seq_len(outcomes_n))
  )
}

test_that("parity_snapshot records every surface as section, id and value", {
  root <- make_project(environment())
  s <- snap(root)
  expect_named(s, c("section", "id", "value"))
  expect_setequal(
    unique(s$section),
    c("contract", "audit", "explorer", "outcomes", "card")
  )
  expect_equal(
    s$value[s$section == "contract" & s$id == "ok_roster"],
    "TRUE"
  )
  expect_equal(s$value[s$section == "outcomes"], "7")
  expect_true(any(
    s$section == "explorer" & s$id == "vignettes/explorer-data/meta.json"
  ))
  expect_true(any(s$section == "card" & s$id == "demo"))
})

test_that("an identical snapshot diffs to nothing", {
  root <- make_project(environment())
  d <- parity_diff(snap(root), snap(root))
  expect_equal(nrow(d), 0L)
  expect_named(d, c("section", "id", "status", "before", "after"))
})

test_that("a changed contract, audit row and outcomes count are reported as changed", {
  root <- make_project(environment())
  d <- parity_diff(
    snap(root),
    snap(root, ok = FALSE, rows = 99L, outcomes_n = 8L)
  )
  changed <- d[d$status == "changed", ]
  expect_true(all(d$status == "changed"))
  expect_true(all(c("contract", "audit", "outcomes") %in% changed$section))
  row <- changed[changed$section == "contract", ]
  expect_equal(row$before, "TRUE")
  expect_equal(row$after, "FALSE")
})

test_that("new rows are listed as added and missing rows as removed, not changed", {
  root <- make_project(environment())
  before <- snap(root)
  after <- before
  after <- rbind(
    after,
    tibble::tibble(section = "contract", id = "ok_new", value = "TRUE")
  )
  after <- after[!(after$section == "card"), ]
  d <- parity_diff(before, after)
  expect_equal(d$status[d$id == "ok_new"], "added")
  expect_equal(
    d$status[d$section == "card"],
    rep("removed", sum(before$section == "card"))
  )
  expect_false(any(d$status == "changed"))
})

test_that("explorer hashes change when an asset file changes", {
  root <- make_project(environment())
  before <- snap(root)
  writeLines(
    "{\"teams\": 11}",
    file.path(root, "vignettes", "explorer-data", "meta.json")
  )
  d <- parity_diff(before, snap(root))
  expect_equal(d$section[d$status == "changed"], "explorer")
})

test_that("card text changes are reported as changed", {
  root <- make_project(environment())
  before <- snap(root)
  jsonlite::write_json(
    list(result = list(markdown = "Figure text | 43")),
    file.path(
      root,
      "_quarto",
      "_freeze",
      "vignettes",
      "cards",
      "demo",
      "index",
      "execute-results",
      "html.json"
    ),
    auto_unbox = TRUE
  )
  d <- parity_diff(before, snap(root))
  expect_equal(d$section[d$status == "changed"], "card")
})

test_that("a missing optional surface is skipped, not an error", {
  root <- withr::local_tempdir()
  s <- parity_snapshot(
    contracts = list(ok_a = TRUE),
    surfaces = read_parity_surfaces(root)
  )
  expect_equal(unique(s$section), "contract")
})
