# Game-stat distributions card Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `vignettes/card-game-stat-distributions.qmd`: per-game distributions of every count stat, by position group and by conference, over seasons. Data only.

**Architecture:** A small `R/cards_game_stats.R` holds the logic, with tests: a stat catalog with fixed bin widths, value extraction from the long box score (composites split, derived and zero values dropped), pooled per-stat bins, binning, the conference facet label, and a plotly builder whose stat dropdown and season slider drive frames through a small `htmlwidgets::onRender()` handler. The card reads `cfb2nfl.duckdb`, pre-filters in SQL, joins roster position and conference tier, then calls those functions.

**Tech Stack:** R, dplyr, tidyr, DuckDB, ggplot2 (thumbnail), plotly + htmlwidgets (page), testthat.

Spec: [`game-stat-distributions-card.md`](game-stat-distributions-card.md).

---

## File structure

- Create `R/cards_game_stats.R`: `game_stat_catalog()`, `game_stat_values()`, `game_stat_bins()`, `bin_game_stats()`, `game_stat_bin_label()`, `game_stat_conference()`, `game_stat_plotly()`.
- Create `tests/testthat/test-cards-game-stats.R`.
- Create `vignettes/card-game-stat-distributions.qmd` (via `new_card()`).
- Modify `inst/cards/terms.yml`: add `per-game-value`.
- Create `vignettes/card-thumbs/game-stat-distributions.{png,json}` (render).
- Modify `NEWS.md`.

## Task 1: stat catalog

- [ ] **Step 1: failing test** in `tests/testthat/test-cards-game-stats.R`:

```r
# Game-stat distributions card (feature F25): per-game values of every count
# stat. Synthetic box-score rows, so the rules are checked without the data.

test_that("the catalog lists count stats once, with positive bin widths", {
  cat <- game_stat_catalog()
  expect_false(anyDuplicated(cat$stat) > 0)
  expect_true(all(cat$width > 0))
  # Derived stats are functions of the counts, so they are not listed.
  expect_false(any(cat$stat_type %in% c("AVG", "LONG", "PCT", "QBR", "C/ATT")))
  expect_equal(cat$width[cat$stat == "passing YDS"], 25)
  expect_equal(cat$width[cat$stat == "defensive SACKS"], 0.5)
})
```

- [ ] **Step 2:** `Rscript -e 'devtools::test(filter = "cards-game-stats")'` → FAIL (function not found).
- [ ] **Step 3: implement** `game_stat_catalog()` in `R/cards_game_stats.R`: a tribble of `category`, `stat_type`, `label`, `width` with 40 rows (passing COMP, ATT, YDS 25, TD, INT; rushing CAR, YDS 10, TD; receiving REC, YDS 10, TD; defensive TOT, SOLO, TFL 0.5, SACKS 0.5, PD, QB HUR, TD; fumbles FUM, LOST, REC; interceptions INT, YDS 10, TD; kickReturns NO, YDS 10, TD; puntReturns NO, YDS 10, TD; punting NO, YDS 25, In 20, TB; kicking FGM, FGA, XPM, XPA, PTS; every other width 1), plus `stat = paste(category, stat_type)`.
- [ ] **Step 4:** test passes.
- [ ] **Step 5:** commit `feat(cards): game stat catalog with fixed bin widths (F25)`.

## Task 2: values from the long box score

- [ ] **Step 1: failing tests**

```r
gps_fixture <- function() {
  tibble::tibble(
    gameId = 1L,
    season = c(2020L, 2020L, 2020L, 2020L, 2020L, 2020L, 2020L, 2026L),
    seasonType = c(rep("regular", 6), "postseason", "regular"),
    team = "Alpha",
    conference = "SEC",
    playerId = c("q", "q", "q", "d", "r", "k", "q", "q"),
    category = c("passing", "passing", "passing", "defensive", "rushing", "kicking", "passing", "passing"),
    statType = c("C/ATT", "YDS", "AVG", "PD", "YDS", "FG", "YDS", "YDS"),
    stat = c("20/31", "250", "8.1", "0", "-4", "0/2", "300", "100")
  )
}

test_that("values split composites, drop derived stats, zeros and other seasons", {
  v <- game_stat_values(gps_fixture(), through = 2025L)
  got <- stats::setNames(v$value, v$stat)
  expect_equal(
    got[order(names(got))],
    c(`kicking FGA` = 2, `passing ATT` = 31, `passing COMP` = 20,
      `passing YDS` = 250, `rushing YDS` = -4)
  )
  # FGM 0 and PD 0 are recorded zeros: not plotted.
  expect_false(any(v$value == 0))
})

test_that("values read a lazy dataset the same as a data frame", {
  expect_equal(
    game_stat_values(as_lazy(gps_fixture()), through = 2025L),
    game_stat_values(gps_fixture(), through = 2025L)
  )
})
```

- [ ] **Step 2:** FAIL.
- [ ] **Step 3: implement** `game_stat_values(gps, through)`: `collect_cols()` the nine columns; keep `seasonType == "regular"`, `season <= through`; rows with `statType` in `C/ATT`, `FG`, `XP` become two rows (`COMP`/`ATT`, `FGM`/`FGA`, `XPM`/`XPA`) from `"a/b"`; others `value = suppressWarnings(as.numeric(stat))`; `inner_join` the catalog on `category`, `stat_type`; drop `NA` and `0`. Return `playerId, gameId, season, team, conference, stat, value`, arranged by `stat, season, gameId, playerId`.
- [ ] **Step 4:** pass. **Step 5:** commit.

## Task 3: pooled bins and binning

- [ ] **Step 1: failing tests**

```r
test_that("bins are fixed per stat from the pooled values, with an open top bin", {
  v <- tibble::tibble(
    stat = c(rep("rushing YDS", 1000), rep("rushing CAR", 3)),
    value = c(-23, seq_len(998), 400, 1, 2, 3)
  )
  b <- game_stat_bins(v)
  yds <- b[b$stat == "rushing YDS", ]
  expect_equal(yds$width, 10)
  expect_equal(yds$lo, -30)
  # 99.5th percentile, rounded up to the width.
  expect_equal(yds$top, ceiling(stats::quantile(v$value[v$stat == "rushing YDS"], 0.995) / 10) * 10)
})

test_that("binning keeps every value in exactly one bin", {
  v <- tibble::tibble(
    stat = "rushing YDS",
    value = c(-23, -1, 1, 9, 10, 55, 427),
    group = "Running back"
  )
  b <- tibble::tibble(stat = "rushing YDS", width = 10, lo = -30, top = 50)
  out <- bin_game_stats(v, b, .by = "group")
  expect_equal(sum(out$games), nrow(v))
  expect_equal(out$bin, c(-30, -10, 0, 10, 50))
  expect_equal(out$games, c(1, 1, 2, 1, 2))
})

test_that("bin labels name ranges and the open top bin", {
  expect_equal(
    game_stat_bin_label(c(-10, 0, 50), width = 10, top = 50),
    c("-10 to -1", "0 to 9", "50 or more")
  )
  expect_equal(game_stat_bin_label(c(1, 1.5), width = 0.5, top = 4), c("1", "1.5"))
})
```

- [ ] **Step 2:** FAIL.
- [ ] **Step 3: implement**
  - `game_stat_bins(values)`: per `stat`, join the catalog `width`; `lo = min(floor(min(value) / width) * width, 0)`; `top = max(ceiling(quantile(value, 0.995) / width) * width, lo + width)`.
  - `bin_game_stats(values, bins, .by = NULL)`: join on `stat`; `bin = pmin(lo + floor((value - lo) / width) * width, top)`; `count(stat, across(all_of(.by)), bin, name = "games")`, keeping `width`, `top`.
  - `game_stat_bin_label(bin, width, top)`: `bin >= top` → `"<top> or more"`; `width < 1` or `width == 1` → `format(bin)`; else `"<bin> to <bin + width - 1>"`.
- [ ] **Step 4:** pass. **Step 5:** commit.

## Task 4: conference facet

- [ ] **Step 1: failing test**

```r
test_that("FBS conferences keep their name and everything else pools", {
  expect_equal(
    game_stat_conference(c("SEC", "Pac-10", "Big Sky", NA, "Heartland"), c(3, 3, 1, NA, NA)),
    c("SEC", "Pac-12", "FCS and below", "FCS and below", "FCS and below")
  )
})
```

- [ ] **Step 3: implement**: tier ≥ 2 keeps the conference (Pac-10 → Pac-12, the glossary's rename rule), else `"FCS and below"`.
- [ ] Steps 2/4/5 as above.

## Task 5: plotly builder

- [ ] **Step 1: failing test** (structure only; behaviour is checked in a browser):

```r
test_that("the plotly view has one frame per stat and season and fixed traces", {
  binned <- tidyr::expand_grid(
    stat = c("rushing CAR", "passing ATT"),
    season = c("All seasons", "2024"),
    panel = c("Alpha", "Beta"),
    bin = c(1, 2)
  ) |>
    dplyr::mutate(width = 1, top = 30, games = 5L)
  w <- game_stat_plotly(binned, panels = c("Alpha", "Beta"), colours = c(Alpha = "#111111", Beta = "#222222"))
  fr <- w$x$frames
  expect_length(fr, 4)
  expect_setequal(vapply(fr, `[[`, "", "name"), c("rushing CAR|All seasons", "rushing CAR|2024", "passing ATT|All seasons", "passing ATT|2024"))
  expect_true(all(lengths(lapply(fr, `[[`, "data")) == 2))
  expect_length(w$x$layout$updatemenus[[1]]$buttons, 2)
})
```

- [ ] **Step 3: implement** `game_stat_plotly(binned, panels, colours, title = NULL, subtitle = NULL, ncol = 3L, start_stat = NULL)`: per stat × season a frame of one `bar` trace per panel (`x = bin + width / 2`, `width`, `y = 100 * games / sum(games)` within panel, hover = label, games, share), and a frame `layout` with each panel's x range `[lo, top + width]` and y autorange. Dropdown buttons and slider steps use `method = "skip"`; `htmlwidgets::onRender()` keeps `{stat, season}` and calls `Plotly.animate(gd, [stat + "|" + season], {mode: "immediate", frame: {duration: 0, redraw: true}, transition: {duration: 0}})` on `plotly_buttonclicked` / `plotly_sliderchange`. Panels with no rows that frame get an empty trace.
- [ ] Steps 2/4/5.

## Task 6: glossary term

- [ ] Add to `inst/cards/terms.yml` (after `recorded-stat`):

```yaml
per-game-value:
  label: Per-game value
  definition: "The value of one stat for one player in one regular-season game, from that game's box score. Only recorded, non-zero values are shown: a game with no line is not counted, and no line does not mean the player did not play. Defensive and fumble stats are recorded from 2016 on."
```

## Task 7: the card

- [ ] `Rscript -e 'pkgload::load_all(); new_card("game-stat-distributions", "How many passes, carries, catches and tackles does a player log in a game?")'`
- [ ] Setup chunk: DuckDB query (regular season, `season <= last_complete_cfb_season()`, `stat <> '0'`, count stat types only) → `game_stat_values()`; roster position per `(playerId, season, team)` via `position_group()`, "Position not recorded" dropped and counted; `conference_tiers` join → `game_stat_conference()`. `stopifnot()` that the joins keep the value rows.
- [ ] Figure chunk: thumbnail. Facets: each group's main stat (QB pass attempts, RB carries, WR and TE catches, DL/LB/DB total tackles, special teams field-goal attempts; offensive line only if its main stat has at least 1% of the QB panel's games), bars as a share of the panel's games in the group colour, a dark grey median line with a computed label, `theme_card()`, `card_caption()`, `card_thumbnail()`.
- [ ] Interactive by group: `game_stat_plotly()` over all stats, "All seasons" plus each season, panels = groups.
- [ ] Interactive by conference: the same over conferences, each stat limited to its main group (the group with the most values, computed).
- [ ] Front matter: categories, terms `per-game-value`, `recorded-stat`, `position-group`, `conference`, `fcs-and-below`; followup to F17.
- [ ] `Rscript -e 'pkgload::load_all(); print(check_card_style("vignettes/card-game-stat-distributions.qmd"))'` → no rows.
- [ ] Render: `quarto render vignettes/card-game-stat-distributions.qmd` (from the worktree; plain path), then check the page in a browser (dropdown + slider change bars).

## Task 8: finish

- [ ] `devtools::test()` all pass; `air format .`.
- [ ] `vignette-reviewer` agent on the card; address findings.
- [ ] NEWS.md entry; commit; push; PR with `Feature: F25` (after the user reviews the card).
