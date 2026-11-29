# Spec: card `game-stat-distributions`

Status: design approved 2026-11-29. Feature: F25 (figure card). This is the
data-only first step toward the parked model in
[`stat-distributions-model.md`](stat-distributions-model.md) (#169).

## Question

"How many passes, carries, catches and tackles does a player log in a game?"

The card shows the raw data, with **no fitted model or overlay**, so a reader
(and later the model) can see how per-game stats are generated: the range,
the shape, and how it moves across seasons and conferences.

## Data

- **One draw = one player-game stat with a non-zero value**, from a
  regular-season game's box score. **Zeros are not plotted**: neither games
  with no line (not observed, and ambiguous: no line ≠ did not play) nor
  recorded zeros (a defender with tackles but `PD = 0`). Negative yards are
  non-zero and are kept. Dropped earlier in design: a rostered × covered
  team-game cross that filled the zeros. The zero/participation layer belongs
  to the model (#169), not this card.
- **Count stats only** (~25). Composite strings are split: `passing C/ATT` →
  completions and attempts, `kicking FG` / `XP` → made and attempted.
  Derived stats are dropped (`AVG`, `LONG`, `PCT`, `QBR`, kicking `TOT`):
  they are functions of the counts.
- **Seasons:** 2010 through `last_complete_cfb_season()`, so the season in
  progress doesn't change the shapes. Defensive and fumble stats exist from
  2016 only. They simply have no draws before then.
- **Position:** the season's roster position via `position_group()`;
  "Position not recorded" (incl. no roster row) left out, counted and stated.
- **Conference:** each FBS conference of that season (season-aware,
  `conference_tiers` tier 3 and 2) plus one pooled **"FCS and below"**
  (tier 1), from the team's conference in that season.

## Shared logic in `R/` (with tests)

- `game_stat_counts(game_player_stats)`: long player-game → one row per
  `(playerId, season, team, conference, gameId, stat)` with a numeric
  `value`, composites split, derived dropped, regular season only, zeros
  dropped. Works on a lazy input (`collect_cols()`; test with `as_lazy()`).
  Row check: every non-zero count-stat cell of the input lands in exactly
  one output row (composites → two).
- `stat_bins()` and `bin_game_stats(counts, bins)`: aggregate to counts per
  `(season, conference, group, stat, bin)`. Row check: the sum of the bin
  counts = input rows.

## Histogram bins

`stat_bins()` returns fixed breaks **per stat**, decided once from the
pooled data (all seasons, conferences and groups through the last complete
season) and reused in every panel and slider frame, so frames compare
bar for bar. Breaks never depend on the facet's own data.

- **Small counts** (pooled 99th percentile ≤ 30: attempts, completions,
  carries, receptions, TDs, INTs, tackles, PD, punts, returns, kicks): one
  bar per value, width 1. `SACKS` and `TFL` take half units (shared
  sacks), so width 0.5.
- **Yards** (99th percentile 86–434, and negative values: rushing to
  -108, interception returns to -100): a fixed width of 10 yards for
  rushing, receiving, return and interception yards, and 25 for passing and
  punting yards. Bins run from the pooled minimum, floored to the width,
  with a bin edge at 0.
- **Open top bin** at the pooled 99.5th percentile, rounded up to the width
  ("450+"). A few implausible values (100 carries, 50 receptions, 52 punts
  in a game) would otherwise stretch the axis. The tooltip gives the count
  in the top bin. The extreme values are noted for the data contracts, not
  dropped.
- Widths live in one small lookup in `R/` with a test that every count
  stat has breaks, breaks are increasing, and every value falls in exactly
  one bin.

## Card page

1. **Thumbnail (static, `card_thumbnail()`):** one panel per position group,
   each with its main stat: QB pass attempts, RB carries, WR and TE
   receptions, DL/LB/DB total tackles, offensive line (whatever it records
   most; likely fumble recoveries or none, so drop the panel if it has
   almost no draws), special teams field-goal attempts (punts are in the
   dropdown). Each panel is a histogram of per-game values, seasons pooled,
   all conferences, free y scale. Position colours via `position_palette()`.
2. **Interactive, by position group:** a stat dropdown (every count stat),
   a season slider starting at "All seasons", one facet per group.
   Tooltips: bin, games, share of the panel's games.
3. **Interactive, by conference:** the same dropdown and slider, facets =
   FBS conferences + "FCS and below", limited to the chosen stat's main
   position group.
4. `cat(card_footer())`. No table.

Front matter: `status: sketch`; categories `Topic: Games`, `Position: By
position group`, `Population: Stat-line seasons`, `Figure: Distribution`;
terms from the glossary (`stat-line`, `position-group`, plus a new
`game-stat-value` if needed: a stat a player recorded in one game, non-zero;
games with no line are not shown, and no line does not mean he did not
play). Followup links to #169.

## Out of scope

- Any model, fitted distribution, opponent adjustment or per-opportunity
  rate (#169).
- Zeros and participation (#169).
- Postseason games (#172).
- A "games not played" validation plot: college data has no independent
  record of who played (dropped 2026-11-29; see the parked plan).

## Done when

- `R/` functions + tests pass (`devtools::test()`), including a lazy-input
  test.
- `check_card_style()` passes; card renders locally; thumbnail + sidecar
  committed.
- `vignette-reviewer` findings addressed; `air format .`; NEWS.md entry;
  PR with `Feature: F25`.
