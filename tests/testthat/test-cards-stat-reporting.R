# Stat-reporting card (feature F25): the DuckDB query behind the player x
# stat heatmaps, checked on a small in-memory database.

stat_reporting_db <- function() {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = parent.frame())
  stats <- tibble::tribble(
    ~season , ~playerId , ~player , ~position , ~team , ~category   , ~statType , ~stat ,
    2020L   , "1"       , "Ann"   , "QB"      , "A"   , "passing"   , "YDS"     , "300" ,
    2020L   , "1"       , "Ann"   , "QB"      , "A"   , "rushing"   , "YDS"     , "50"  ,
    2020L   , "2"       , "Bo"    , "QB"      , "B"   , "passing"   , "YDS"     , "100" ,
    2020L   , "3"       , "Cy"    , "QB"      , "C"   , "passing"   , "YDS"     , "200" ,
    # Listed for two teams: the larger value is kept.
    2020L   , "3"       , "Cy"    , "QB"      , "D"   , "passing"   , "YDS"     , "250" ,
    2020L   , "4"       , "Di"    , "WR"      , "A"   , "receiving" , "YDS"     , "900" ,
    # No position recorded, and no outcomes row: both left out.
    2020L   , "5"       , "Ed"    , "?"       , "A"   , "receiving" , "YDS"     , "10"  ,
    2020L   , "6"       , "Flo"   , "TE"      , "A"   , "receiving" , "YDS"     , "20"
  )
  outcomes <- tibble::tibble(
    playerId = c("1", "2", "3", "4", "5"),
    season = 2020L,
    player = c("Ann", "Bo", "Cy", "Di", "Ed"),
    team = c("A", "B", "C", "A", "A"),
    status_end_of_season = c(
      "drafted",
      "continuing",
      "continuing",
      "signed_undrafted_free_agent",
      "continuing"
    )
  )
  taxonomy <- tibble::tibble(
    category = c("passing", "rushing", "receiving"),
    statType = "YDS",
    label = c("Passing yards", "Rushing yards", "Receiving yards")
  )
  DBI::dbWriteTable(con, "player_stats", stats)
  DBI::dbWriteTable(con, "outcomes", outcomes)
  DBI::dbWriteTable(con, "stat_taxonomy", taxonomy)
  con
}

test_that("stat_reporting_cells crosses each drawn player with every stat", {
  con <- stat_reporting_db()
  cells <- stat_reporting_cells(con)
  expect_setequal(unique(cells$playerId), c("1", "2", "3", "4"))
  expect_equal(nrow(cells), 4L * 3L)
  expect_equal(levels(cells$group), position_group_levels())
  # Stats in the card's category order, the same rows for every player.
  rows <- dplyr::distinct(cells, row, category)
  expect_equal(
    rows$category[order(rows$row)],
    c("passing", "rushing", "receiving")
  )
  ann <- dplyr::filter(cells, playerId == "1")
  expect_equal(ann$n_categories[1], 2L)
  expect_true(is.na(ann$value[ann$category == "receiving"]))
  expect_equal(as.character(ann$outcome[1]), "Drafted")
})

test_that("standard scores are within season, group and stat; duplicates keep the larger value", {
  con <- stat_reporting_db()
  cells <- stat_reporting_cells(con) |>
    dplyr::filter(!is.na(value), category == "passing")
  expect_equal(cells$value[cells$playerId == "3"], 250)
  v <- c(300, 100, 250)
  z <- (v - mean(v)) / stats::sd(v)
  expect_equal(cells$z[match(c("1", "2", "3"), cells$playerId)], z)
  # A lone player in a group-stat has no spread: z is 0, not missing.
  wr <- stat_reporting_cells(con) |>
    dplyr::filter(playerId == "4", category == "receiving")
  expect_equal(wr$z, 0)
})

test_that("each outcome fills its own fixed block of columns", {
  con <- stat_reporting_db()
  cells <- stat_reporting_cells(con, per_outcome = 1L)
  qb <- dplyr::distinct(
    dplyr::filter(cells, group == "Quarterback"),
    playerId,
    outcome,
    col
  )
  # One player per outcome: drafted in block 1, still playing in block 3.
  expect_equal(nrow(qb), 2L)
  expect_equal(qb$col[qb$outcome == "Drafted"], 1L)
  expect_equal(qb$col[qb$outcome == "Still playing next season"], 5L)
  expect_equal(
    levels(cells$outcome),
    c(
      "Drafted",
      "Signed as an undrafted free agent",
      "Still playing next season"
    )
  )
  # Outcomes outside the three are not drawn.
  only <- stat_reporting_cells(con, outcomes = "drafted")
  expect_setequal(unique(only$playerId), "1")
})

test_that("stat_reporting_plotly builds one frame per season with two traces per group", {
  skip_if_not_installed("plotly")
  con <- stat_reporting_db()
  cells <- stat_reporting_cells(con)
  fig <- stat_reporting_plotly(cells, title = "t", subtitle = "s")
  expect_s3_class(fig, "plotly")
  expect_length(fig$x$frames, 1L)
  expect_length(fig$x$data, 2L * 2L)
  expect_equal(fig$x$frames[[1]]$name, "2020")
})

test_that("the outcome palette covers every outcome label", {
  expect_setequal(
    names(reporting_outcome_palette()),
    reporting_outcome_labels()
  )
})

test_that("seriate_reported_stats shares one stat order and orders groups down it", {
  con <- stat_reporting_db()
  ranked <- seriate_reported_stats(stat_reporting_cells(con))
  cells <- stat_reporting_cells(con)
  expect_equal(nrow(ranked), nrow(cells))
  # The same rank for a stat in every group.
  per_stat <- dplyr::summarise(
    ranked,
    n = dplyr::n_distinct(rank),
    .by = c(category, statType)
  )
  expect_true(all(per_stat$n == 1L))
  order <- dplyr::distinct(ranked, category, rank) |> dplyr::arrange(rank)
  expect_equal(order$category, c("passing", "rushing", "receiving"))
  # Quarterbacks (passing) before receivers (receiving).
  expect_equal(levels(ranked$group), c("Quarterback", "Receiver"))
})

test_that("the animated figure lays the groups out in a grid and sets its height", {
  skip_if_not_installed("plotly")
  con <- stat_reporting_db()
  fig <- stat_reporting_plotly(stat_reporting_cells(con), "t", "s")
  expect_true(fig$height > 2 * 3 * 9)
  fig1 <- stat_reporting_plotly(stat_reporting_cells(con), "t", "s", ncol = 1L)
  lay <- fig1$x$layout
  expect_true(lay$yaxis$domain[1] > lay$yaxis2$domain[2])
  expect_equal(lay$yaxis2$ticktext[[2]], "Passing yards")
  # Side by side, only the first column carries the stat labels.
  expect_false(fig$x$layout$yaxis2$showticklabels)
})

test_that("the slider starts on the latest season unless told otherwise", {
  skip_if_not_installed("plotly")
  con <- stat_reporting_db()
  cells <- stat_reporting_cells(con)
  cells <- dplyr::bind_rows(cells, dplyr::mutate(cells, season = 2021L))
  fig <- stat_reporting_plotly(cells, "t", "s")
  expect_equal(fig$x$layout$sliders[[1]]$active, 1L)
  expect_identical(fig$x$data, fig$x$frames[[2]]$data)
  first <- stat_reporting_plotly(cells, "t", "s", start = 2020L)
  expect_equal(first$x$layout$sliders[[1]]$active, 0L)
})

test_that("a figure for some panels keeps the shared stat order", {
  skip_if_not_installed("plotly")
  con <- stat_reporting_db()
  cells <- stat_reporting_cells(con)
  wr <- stat_reporting_plotly(cells, panels = "Receiver")
  expect_length(wr$x$data, 2L)
  lay <- wr$x$layout
  expect_equal(
    unlist(lay$yaxis$ticktext)[-1],
    c("Passing yards", "Rushing yards", "Receiving yards")
  )
  expect_equal(lay$title$text, "")
  expect_error(stat_reporting_plotly(cells, panels = "Kicker"))
})

test_that("seriate_reported_stats keeps its columns on zero rows", {
  cells <- stat_reporting_cells(stat_reporting_db())
  full <- seriate_reported_stats(cells)
  empty <- seriate_reported_stats(cells[0, ])
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})
