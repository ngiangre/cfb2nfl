specs <- read_source_specs()
cmd <- \(t) paste(deparse(t$command$expr), collapse = " ")

test_that("a plain source gets raw, file and table targets with stable names", {
  tars <- tar_source_table(specs$picks)
  expect_identical(
    vapply(tars, \(t) t$settings$name, ""),
    c("raw_picks", "picks_file", "picks", "audit_picks")
  )
  expect_match(cmd(tars[[1]]), "ingest_source")
  expect_match(cmd(tars[[2]]), "clean_source")
  expect_no_match(cmd(tars[[2]]), "splice_seasons")
  expect_identical(tars[[2]]$settings$format, "file")
})

test_that("a season-keyed source splices by its season column", {
  file_cmd <- cmd(tar_source_table(specs$player_stats)[[2]])
  expect_match(file_cmd, "splice_seasons")
  expect_match(
    file_cmd,
    "refresh_seasons\\(refresh\\$seasons,\\s+\"player_stats\"\\)"
  )
})

test_that("a source with no file has no table targets", {
  expect_error(tar_source_table(specs$coaches), "publishes no file")
})

test_that("a lazy source reads as an Arrow dataset", {
  spec <- specs$nfl_pbp
  expect_match(cmd(tar_source_table(spec)[[3]]), "open_dataset")
})
