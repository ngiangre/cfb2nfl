# Card helpers (feature F25): the release date, the card theme, thumbnails
# and their freshness sidecar.

write_card <- function(
  dir,
  code = "p <- ggplot2::ggplot()",
  front = "title: \"Q?\""
) {
  path <- file.path(dir, "index.qmd")
  writeLines(
    c("---", front, "---", "", "```{r}", code, "```", "", "Some text."),
    path
  )
  path
}

# Hashing reads the R/ sources, which only a checkout has (R CMD check runs
# the tests against the installed package); point card_root() at it.
local_checkout_root <- function(env = parent.frame()) {
  root <- normalizePath(test_path("..", ".."), mustWork = FALSE)
  skip_if_not(dir.exists(file.path(root, "R")), "R/ sources not in this build")
  withr::local_envvar(CFB2NFL_ROOT = root, .local_envir = env)
}

test_that("data_release_date reads the stamp written when the release was downloaded", {
  dir <- withr::local_tempdir()
  write_release_stamp(as.POSIXct("2026-11-25 20:59:20", tz = "UTC"), dir)
  expect_equal(data_release_date(dir), as.Date("2026-11-25"))
})

test_that("data_release_date errors with a pointer when no release was downloaded", {
  dir <- withr::local_tempdir()
  expect_error(data_release_date(dir), "pull-data")
})

test_that("card paths resolve to the card's folder in the checkout, not the render copy", {
  withr::local_envvar(CFB2NFL_ROOT = "/repo")
  expect_equal(card_root(), "/repo")
  card <- file.path("/repo", "vignettes", "cards", "x", "index.qmd")
  expect_equal(card_source("/repo/_quarto/vignettes/cards/x/index.qmd"), card)
  # Quarto knits an intermediate .rmarkdown copy of the .qmd.
  expect_equal(card_source("_quarto/vignettes/cards/x/index.rmarkdown"), card)
  expect_equal(card_path("x"), card)
})

test_that("card_paths lists every card folder with a page, sorted by id", {
  root <- withr::local_tempdir()
  for (id in c("b-card", "a-card", "no-page")) {
    dir.create(file.path(root, "vignettes", "cards", id), recursive = TRUE)
  }
  for (id in c("b-card", "a-card")) {
    writeLines("---", card_path(id, root = root))
  }
  expect_equal(basename(dirname(card_paths(root))), c("a-card", "b-card"))
  expect_length(card_paths(withr::local_tempdir()), 0)
})

test_that("card_caption names the source and the release date", {
  expect_equal(
    card_caption(as.Date("2026-11-25"), source = "CFBD"),
    "Data: CFBD | data release 2026-11-25"
  )
})

test_that("theme_card builds on the project theme with a larger base size", {
  skip_if_not_installed("ggplot2")
  th <- theme_card()
  expect_s3_class(th, "theme")
  expect_gt(th$text$size, theme_cfb2nfl()$text$size)
})

test_that("card_code keeps only the R chunks of a card", {
  dir <- withr::local_tempdir()
  path <- write_card(dir, code = c("x <- 1", "y <- fmt(x)"))
  expect_equal(card_code(path), c("x <- 1", "y <- fmt(x)"))
})

test_that("card_functions finds the package functions a card calls, transitively", {
  local_checkout_root()
  dir <- withr::local_tempdir()
  # scale_fill_team() calls team_color_values(), which the card never names.
  path <- write_card(
    dir,
    code = c("s <- scale_fill_team(teams)", "z <- pct(0.5)")
  )
  fns <- card_functions(path)
  expect_true(all(c("scale_fill_team", "team_color_values", "pct") %in% fns))
  expect_false("ggplot" %in% fns)
})

test_that("card_functions leaves out the card machinery, which does not shape the figure", {
  local_checkout_root()
  dir <- withr::local_tempdir()
  path <- write_card(
    dir,
    code = c(
      "p <- p + theme_card()",
      "card_thumbnail(p, 'x', release = data_release_date())",
      "card_interactive(p)",
      "cat(card_footer())"
    )
  )
  fns <- card_functions(path)
  expect_true(all(c("theme_card", "theme_cfb2nfl") %in% fns))
  expect_length(
    intersect(
      fns,
      c(
        "card_thumbnail",
        "card_hashes",
        "card_footer",
        "data_release_date",
        "card_interactive"
      )
    ),
    0
  )
})

test_that("card_thumbnail saves the PNG and a sidecar of hashes", {
  local_checkout_root()
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ragg")
  dir <- withr::local_tempdir()
  card <- write_card(dir, code = "z <- pct(0.5)")
  p <- ggplot2::ggplot(data.frame(x = 1:3, y = 1:3), ggplot2::aes(x, y)) +
    ggplot2::geom_point()
  out <- card_thumbnail(
    p,
    "test",
    card = card,
    release = as.Date("2026-11-25")
  )
  # The thumbnail and its sidecar sit beside the card.
  expect_equal(out, file.path(dir, "thumb.png"))
  expect_true(file.exists(out))
  side <- jsonlite::read_json(file.path(dir, "thumb.json"))
  expect_equal(side$release, "2026-11-25")
  expect_true(nzchar(side$code_hash))
  expect_true("pct" %in% names(side$functions))
})

test_that("card_freshness reports fresh, then stale code, R and data changes", {
  local_checkout_root()
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ragg")
  dir <- withr::local_tempdir()
  card <- write_card(dir, code = "z <- pct(0.5)")
  p <- ggplot2::ggplot()
  rel <- as.Date("2026-11-25")
  card_thumbnail(p, "test", card = card, release = rel)

  expect_equal(card_freshness(card)$status, "fresh")
  expect_equal(
    card_freshness(card, release = rel)$status,
    "fresh"
  )
  expect_equal(
    card_freshness(card, release = rel + 7)$status,
    "stale_data"
  )

  # Front matter and prose edits do not stale the thumbnail; code edits do.
  write_card(dir, code = "z <- pct(0.5)", front = "title: \"New question?\"")
  expect_equal(card_freshness(card)$status, "fresh")
  write_card(dir, code = "z <- pct(0.25)")
  expect_equal(card_freshness(card)$status, "stale_code")
})

test_that("card_freshness flags a changed R function and a missing thumbnail", {
  local_checkout_root()
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ragg")
  dir <- withr::local_tempdir()
  card <- write_card(dir, code = "z <- pct(0.5)")
  expect_equal(card_freshness(card)$status, "missing")

  card_thumbnail(ggplot2::ggplot(), "test", card = card)
  side_path <- file.path(dir, "thumb.json")
  side <- jsonlite::read_json(side_path)
  side$functions$pct <- "an-older-hash"
  jsonlite::write_json(side, side_path, auto_unbox = TRUE)
  res <- card_freshness(card)
  expect_equal(res$status, "stale_r")
  expect_equal(res$changed, "pct")
})

test_that("a file listed under depends: stales the thumbnail when it changes", {
  local_checkout_root()
  skip_if_not_installed("ggplot2")
  skip_if_not_installed("ragg")
  # A root of its own, with the checkout's R/ linked in, so the test can edit
  # the depended-on file.
  root <- withr::local_tempdir()
  file.symlink(file.path(Sys.getenv("CFB2NFL_ROOT"), "R"), file.path(root, "R"))
  writeLines("candidates: []", file.path(root, "registry.yml"))
  dir <- file.path(root, "card")
  dir.create(dir)
  card <- write_card(dir, front = c("title: \"Q?\"", "depends: [registry.yml]"))
  card_thumbnail(ggplot2::ggplot(), "test", card = card, root = root)
  side <- jsonlite::read_json(file.path(dir, "thumb.json"))
  expect_named(side$inputs, "registry.yml")
  expect_equal(card_freshness(card, root = root)$status, "fresh")
  writeLines("candidates: [a]", file.path(root, "registry.yml"))
  res <- card_freshness(card, root = root)
  expect_equal(res$status, "stale_inputs")
  expect_equal(res$changed, "registry.yml")
  expect_match(card_thumbnail_violation(res)$message, "registry.yml")
  # A card without depends: records no inputs.
  plain <- write_card(file.path(withr::local_tempdir()))
  expect_null(card_hashes(plain, root = root)$inputs)
  # A missing file fails loudly.
  unlink(file.path(root, "registry.yml"))
  expect_error(card_hashes(card, root = root), "registry.yml")
})

test_that("card_interactive wraps the same plot in a girafe widget", {
  skip_if_not_installed("ggiraph")
  w <- card_interactive(ggplot2::ggplot())
  expect_s3_class(w, "girafe")
})

test_that("card_interactive passes a plotly widget through", {
  skip_if_not_installed("plotly")
  w <- plotly::plot_ly()
  expect_identical(card_interactive(w), w)
})

test_that("card_label_wrap breaks long figure titles to fit the thumbnail", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::ggplot() +
    ggplot2::labs(
      title = "Share of eligible seasons ending in each NFL outcome, every class",
      subtitle = "Short"
    )
  w <- card_label_wrap(p)
  expect_match(w$labels$title, "\n", fixed = TRUE)
  expect_equal(w$labels$subtitle, "Short")
})

test_that("a card project copy holds one real card and passes all but the thumbnail rule", {
  local_checkout_root()
  root <- write_card_project("naive-baseline")
  card <- card_path("naive-baseline", root = root)
  expect_true(file.exists(card))
  expect_equal(check_card_style(card, root = root)$rule, "thumbnail")
  expect_true(length(card_functions(card, root = root)) > 0L)
})

test_that("read_thumb_sidecar is NULL until both thumbnail files exist", {
  dir <- withr::local_tempdir()
  expect_null(read_thumb_sidecar(dir))
  jsonlite::write_json(
    list(release = "2026-12-01"),
    file.path(dir, "thumb.json")
  )
  expect_null(read_thumb_sidecar(dir))
  file.create(file.path(dir, "thumb.png"))
  expect_equal(read_thumb_sidecar(dir)$release[[1]], "2026-12-01")
})

test_that("read_card_ledger lists published ids, or none without a ledger", {
  root <- withr::local_tempdir()
  expect_identical(read_card_ledger(root), character())
  dir.create(file.path(root, "inst", "cards"), recursive = TRUE)
  yaml::write_yaml(
    list(list(card = "a"), list(card = "b"), list(card = "a")),
    file.path(root, "inst", "cards", "migration.yml")
  )
  expect_identical(read_card_ledger(root), c("a", "b"))
})
