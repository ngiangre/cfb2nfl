# Every new name in the semantic model splits on `_` into listed words
# (inst/ontology/words.txt); a sourced concept joins the list from slice 2.

test_that("every model name splits into listed words", {
  model <- read_semantic_model()
  names <- c(
    model$classes$code,
    model$properties$code,
    model$tables$name,
    model$columns$name
  )
  tokens <- unique(unlist(strsplit(names, "_")))
  words <- readLines(system.file("ontology", "words.txt", package = "cfb2nfl"))
  missing <- setdiff(tokens, words)
  expect_length(missing, 0L)
  # The vocabulary itself is clean: every listed word is lowercase a-z.
  expect_true(all(grepl("^[a-z0-9]+$", words)))
})

test_that("a bad name fails the token check", {
  # Simulate a model that adds a misspelled column, the way a reviewer would
  # see it: the word list is the gate, so the test checks the mechanism.
  words <- readLines(system.file("ontology", "words.txt", package = "cfb2nfl"))
  tokens <- strsplit("selctee_person_key", "_")[[1]]
  expect_true("selctee" %in% setdiff(tokens, words))
})
