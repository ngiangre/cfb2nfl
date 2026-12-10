# Every new name in the semantic model splits on `_` into listed words
# (inst/ontology/words.txt); a sourced concept joins the list from slice 2.

test_that("every model name splits into listed words", {
  model <- read_semantic_model()
  # A source-named table keeps its source's own table and column names
  # (CFBD, nflverse); its properties are still spelled out and checked.
  ours <- model$tables$name[!model$tables$source_named]
  names <- c(
    model$classes$code,
    model$properties$code,
    ours,
    model$columns$name[model$columns$table %in% ours]
  )
  tokens <- unique(unlist(strsplit(names, "_")))
  words <- readLines(system.file("ontology", "words.txt", package = "cfb2nfl"))
  # A sourced concept's notation is a sourced word ("nfl" for the league).
  notations <- tolower(unlist(model$concepts$notation))
  missing <- setdiff(tokens, c(words, notations))
  expect_length(missing, 0L)
  expect_true("nfl" %in% notations)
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
