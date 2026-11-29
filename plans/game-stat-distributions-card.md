# Spec: card `game-stat-distributions`

Status: design approved 2026-11-29. Feature: F25 (figure card). This is the
data-only first step toward the parked model in
[`stat-distributions-model.md`](stat-distributions-model.md) (#169).

## Question

"How many passes, carries, catches and tackles does a player log in a game?"

The card shows the raw data, with **no fitted model or overlay**, so a reader
(and later the model) can see how per-game stats are generated: the range,
the spike at zero, and how the shape moves across seasons and conferences.

## Data

- **One draw = player × covered team-game** while he is on that season's
  roster for that team. A covered game is a **regular-season** game
  `game_player_stats` holds for the team (glossary `covered-game`), so
  pre-2021 FBS-vs-FCS games the data never covered do not show up as false
  zeros. No line in a covered game = **0** for every stat.
- **Count stats only** (~25). Composite strings are split: `passing C/ATT` →
  completions and attempts, `kicking FG` / `XP` → made and attempted.
  Derived stats are dropped (`AVG`, `LONG`, `PCT`, `QBR`, kicking `TOT`):
  they are functions of the counts.
- **Seasons:** 2010 through `last_complete_cfb_season()`, so the season in
  progress doesn't change the shapes. Defensive and fumble stats exist from
  2016 only. Before then those stats are **left out, not zero** (no draws
  for that stat-season).
- **Position:** the season's roster position via `position_group()`;
  "Position not recorded" left out.
- **Conference:** each FBS conference of that season (season-aware,
  `conference_tiers` tier 3 and 2) plus one pooled **"FCS and below"**
  (tier 1), from the team's conference in that season.

## Shared logic in `R/` (with tests)

- `game_stat_counts(game_player_stats)`: long player-game → one row per
  `(playerId, season, team, gameId, stat)` count, composites split, derived
  dropped, regular season only. Works on a lazy input (`collect_cols()`;
  test with `as_lazy()`).
- `game_stat_draws(counts, roster, covered)`: crosses each rostered
  player-season with the team's covered games and each stat recorded that
  season, filling 0 where there's no line. Contract-style checks in the
  function: rows = rostered players × covered games × stats in season (no
  silent loss), no line lost from `counts` except for players with no roster
  row for that team-season (counted and reported).
- Memory: the full cross is large (~100k rostered player-seasons × ~12 games
  × ~25 stats). Build **histogram bins** in DuckDB or by aggregating rather
  than materialising every zero row. The card needs counts per
  `(season, conference, group, stat, value bin)` plus the zero count. The
  functions return those aggregates; the row-count check is on the
  aggregates (sum of bins = rostered player × covered team-games).

## Histogram bins

`stat_bins(stat)` returns fixed breaks **per stat**, decided once from the
pooled data (all seasons, conferences and groups through the last complete
season) and reused in every panel and slider frame, so frames compare
bar for bar. Breaks never depend on the facet's own data.

- **"No line" is its own bar**, left of the value axis and apart from a
  recorded 0. They differ: a defender with tackles but no pass breakup has
  a *recorded* `PD = 0`; a defender with no defensive line at all is
  "no line". Yards can also be a real 0 (carries for no gain).
- **Small counts** (pooled 99th percentile ≤ 30: attempts, completions,
  carries, receptions, TDs, INTs, tackles, PD, punts, returns, kicks): one
  bar per value, width 1. `SACKS` and `TFL` take half units (shared
  sacks), so width 0.5.
- **Yards** (99th percentile 86–434, and negative values: rushing to
  -108, interception returns to -100): a fixed width of 10 yards for
  rushing, receiving, return and interception yards, and 25 for passing and
  punting yards. Bins run from the pooled minimum, floored to the width.
  The bin holding 0 starts at 0.
- **Open top bin** at the pooled 99.5th percentile, rounded up to the width
  ("450+"). A few implausible values (100 carries, 50 receptions, 52 punts
  in a game) would otherwise stretch the axis. The tooltip gives the count
  in the top bin. The extreme values are noted for the data contracts, not
  dropped.
- Widths live in one small lookup in `R/` with a test that every count
  stat has breaks, breaks are increasing, and every pooled value falls in
  exactly one bin.

## Card page

1. **Thumbnail (static, `card_thumbnail()`):** one panel per position group,
   each with its main stat: QB pass attempts, RB carries, WR and TE
   receptions, DL/LB/DB total tackles, special teams field-goal
   attempts (punts are in the dropdown). Each panel is a histogram of
   per-game counts, seasons pooled, all conferences. The 0 bar is styled
   apart from the counts (same hue, outline only). The subtitle says the
   "no line" bar is games with no line. Position colours via `position_palette()`.
2. **Interactive, by position group:** a stat dropdown (every count stat),
   a season slider starting at "All seasons", one facet per group.
   Tooltips: value, games, share of the group's team-games.
3. **Interactive, by conference:** the same dropdown and slider, facets =
   FBS conferences + "FCS and below", limited to the chosen stat's main
   position group.
4. `cat(card_footer())`. No table.

Front matter: `status: sketch`; categories `Topic: Games`, `Position: By
position group`, `Population: Roster seasons`, `Figure: Distribution`;
terms `covered-game`, `position-group`, plus a new `rostered-team-game`.
Its definition: one game his team played, in the data, while he was on the
roster; a line means he played; no line means he did not record a stat,
which may or may not mean he did not play. Followup links to #169.

## Out of scope

- Any model, fitted distribution, opponent adjustment or per-opportunity
  rate (#169).
- A "games not played" validation plot: college data has no independent
  record of who played (dropped 2026-11-29; see the parked plan).

## Done when

- `R/` functions + tests pass (`devtools::test()`), including a lazy-input
  test.
- `check_card_style()` passes; card renders locally; thumbnail + sidecar
  committed.
- `vignette-reviewer` findings addressed; `air format .`; NEWS.md entry;
  PR with `Feature: F25`.
