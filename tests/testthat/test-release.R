test_that("data_repo names the variable it needs and data_token prefers the data token", {
  withr::local_envvar(CFB2NFL_DATA_REPO = "", CFB2NFL_DATA_TOKEN = "")
  expect_error(data_repo(), "CFB2NFL_DATA_REPO")
  withr::local_envvar(
    CFB2NFL_DATA_REPO = "owner/data",
    CFB2NFL_DATA_TOKEN = "abc"
  )
  expect_equal(data_repo(), "owner/data")
  expect_equal(data_token(), "abc")
})
