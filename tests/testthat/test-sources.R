test_that("new_source_spec builds a classed spec", {
  spec <- new_source_spec("picks", "cfbd", endpoint = "/draft/picks")
  expect_s3_class(spec, c("cfb2nfl_source_cfbd", "cfb2nfl_source"))
  expect_equal(spec$name, "picks")

  nfl <- new_source_spec("combine", "nflverse", loader = "load_combine")
  expect_s3_class(nfl, "cfb2nfl_source_nflverse")
})

test_that("validate_source_spec names the broken field", {
  expect_error(
    new_source_spec("picks", "cfbd"),
    class = "cfb2nfl_error_spec"
  )
  expect_error(
    new_source_spec("combine", "nflverse", endpoint = "/x", loader = "l"),
    class = "cfb2nfl_error_spec"
  )
  expect_error(
    new_source_spec("x", "cfbd", endpoint = "/x", season_keyed = TRUE),
    "season_column",
    class = "cfb2nfl_error_spec"
  )
  expect_error(
    new_source_spec("x", "cfbd", endpoint = "/x", path = "data/x.parquet"),
    "dict",
    class = "cfb2nfl_error_spec"
  )
})

test_that("an unknown provider is rejected", {
  expect_error(
    new_source_spec("x", "espn", endpoint = "/x"),
    "provider",
    class = "cfb2nfl_error_spec"
  )
  expect_error(
    new_source_spec("", "cfbd", endpoint = "/x"),
    class = "cfb2nfl_error_spec"
  )
})

test_that("validate_source_spec returns its input invisibly", {
  spec <- unclass(new_source_spec("picks", "cfbd", endpoint = "/draft/picks"))
  expect_invisible(validate_source_spec(spec))
})

test_that("read_source_specs reads the shipped sources.yml", {
  specs <- read_source_specs()
  expect_true(all(vapply(specs, inherits, logical(1), "cfb2nfl_source")))
  expect_equal(names(specs), unname(vapply(specs, \(s) s$name, character(1))))
  expect_true(all(c("picks", "nfl_pbp", "roster") %in% names(specs)))
  expect_true(specs$nfl_pbp$lazy)
  expect_null(specs$roster$path)
})

test_that("read_source_specs rejects duplicates, unknown keys and missing dicts", {
  write_yml <- function(x) {
    f <- withr::local_tempfile(fileext = ".yml", .local_envir = parent.frame())
    yaml::write_yaml(x, f)
    f
  }
  pick <- list(name = "picks", provider = "cfbd", endpoint = "/draft/picks")

  expect_error(
    read_source_specs(write_yml(list(pick, pick))),
    "Duplicate",
    class = "cfb2nfl_error_spec"
  )
  expect_error(
    read_source_specs(write_yml(list(c(pick, list(endpont = "/x"))))),
    "endpont",
    class = "cfb2nfl_error_spec"
  )
  withdict <- c(pick, list(path = "data/p.parquet", dict = "no_such_dict"))
  expect_error(
    read_source_specs(write_yml(list(withdict))),
    "not found",
    class = "cfb2nfl_error_spec"
  )
})

test_that("read_dict reads a dictionary and fails on an unknown one", {
  expect_equal(read_dict("picks")$key_columns, c("year", "round", "pick"))
  expect_error(read_dict("no_such_dict"), class = "cfb2nfl_error_spec")
})
