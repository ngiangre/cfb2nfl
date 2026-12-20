# Refactor baseline (F30 slice 0, issue #274)

Measured 2026-12-19 on `main` at 8ff8408 (after PR #275). Every later
F30 slice re-measures against these numbers. 0 CFBD calls were made.

## How it was measured

- **Local cold pipeline:** the repo copied to a scratch directory without
  `_targets/`, `.git`, `docs/` or `_quarto/`. The published `data/`
  (1.0 GB, 32 files) was kept, and `CFBD_API_KEY` and every
  `CFB2NFL_REFRESH*` variable were unset (track mode). Then
  `system.time(targets::tar_make(reporter = "timestamp"))`, with
  `CFB2NFL_CALL_LOG` set to prove 0 calls. Apple Silicon (arm64), R 4.5.1.
- **CI:** step timings of the last 5 successful `site.yaml` runs
  (GitHub Actions jobs API). Per-target and per-page timings come from the
  build log of run 50505927668 (2026-12-19 15:37 UTC): targets'
  `completed [..]` lines, and the timestamp deltas between Quarto's
  `[ i/458]` lines.

## Headline numbers

| Metric | Baseline | F30 target |
|---|---|---|
| Live targets (`tar_manifest()`) | 236 (5 dynamic; 1,140 incl. branches) | at least 40% fewer (~140) |
| `_targets.R` | 2,751 lines | ~600, table of contents only |
| `R/` | 71 files, 661 functions, 41,928 lines | ~350 functions |
| Local cold track-mode `tar_make()` | **38 m 27 s** wall (34.7 min summed target time) | at most 19 m |
| CI "Run pipeline" step | 19.0 / 30.4 / 45.3 / 39.0 / 41.6 min (last 5) | at most ~20 min |
| CI "Render site" step | 22.7 / 31.6 / 33.9 / 28.7 / 32.6 min (last 5) | under 8 min cold, 3 warm |
| Whole `site.yaml` build job | ~60–80 min | under ~25 min |

## Where the pipeline time goes (local cold run)

| Group | Targets | Minutes |
|---|---|---|
| Model (`exit_model_scores`, `exit_model_predictions`, `model_table`) | 3 | 19.9 |
| Contracts (`ok_*`, `contract_gate`) | 76 | 7.0 |
| Derive / link / features | 113 | 4.4 |
| Explorer assets | 15 | 2.6 |
| Audit (`audit_log`, `schema_history`) | 2 | 0.5 |
| DuckDB build | 1 | 0.3 |
| `raw_*` (no-op in track mode) | 26 | 0.0 |

Slowest targets: `exit_model_scores` 13.3 min, `exit_model_predictions`
4.7, `model_table` 1.9, `ok_statistic_player_game` 1.1,
`outcomes_unlinked` 1.0, `ok_game_player_stats` 0.9, `explorer_plays`
0.9, `ok_fact_play` 0.8, `explorer_player_seasons` 0.8, `ok_outcomes`
0.8, `dimension_identifier` 0.7. CI shows the same order:
`exit_model_scores` 11 m 49 s, `exit_model_predictions` 3 m 17 s.

The one target warning: `explorer_player_seasons` uses the deprecated
`.data` inside tidyselect.

## Where the render time goes (CI run 50505927668)

Quarto renders **458 files** in 31.8 min:

| Kind | Files | Minutes | Median seconds |
|---|---|---|---|
| Cards (`vignettes/card-*.qmd`) | 76 | 19.2 | 9 |
| Man pages (`man/*.qmd`) | 371 | 10.4 | 2 |
| Other pages | 11 | 2.2 | 4 |

Slowest pages: `analysis` 94 s, `card-game-stat-distributions` 87,
`card-season-player-epa-by-position-group` 83,
`card-career-study-population` 76, then a long tail of cards at 30–40 s.

## Findings that re-rank the plan in #274

1. **CI always builds the pipeline cold.** `site.yaml` starts from a fresh
   checkout with no `_targets/` store, so all 236 targets rebuild on every
   site build, including the ~15 minutes of model scoring. Persisting the
   store between runs (a release asset or `actions/cache` keyed on `R/`,
   `_targets.R` and the data release) would make an unchanged build mostly
   skipped targets. This is likely the cheapest single win, and it is
   independent of the refactor.
2. **Model scoring is 57% of pipeline compute.** `exit_model_scores` and
   `exit_model_predictions` refit rolling-origin models on every build. They
   belong in a model stage that reruns only when its inputs change (point
   1), and the formula-parameterized `fit_*()` functions (F30) are where to
   make them cheaper (fewer refits, a shared design matrix).
3. **Contracts are the second cost**, at 7 min across 76 targets. The
   slowest re-scan large tables (`statistic_player_game`,
   `game_player_stats`, `fact_play`, `explorer_plays`). Generated schema
   contracts that run in DuckDB over the parquet, instead of pointblank over
   collected frames, are the planned fix.
4. **The committed freeze cache is stale, so CI re-executes almost
   everything.** A clone-and-render of `main` with `freeze = TRUE`
   re-executed 386 of 458 pages and changed 336 freeze files (plus
   rewrote 29 tracked card thumbnails). Quarto's `freeze: auto` keys an
   entry on the md5 of the page source. 66 of the 80 committed card entries
   no longer match their source, because `_quarto/_freeze/` changes only
   when someone renders locally and commits, and CI discards what it
   writes. About 270 man-page entries changed without the pages being
   edited: each page lists every function in its `@family`, so adding one
   function changes the whole family. altdoc's copy step does not defeat
   the hash check. Man-page examples are `\dontrun{}`, so executing them is
   pure overhead (about 10 min). The hash covers only the source, not the
   data a card reads, so a cached card can show an older data release.
   Fix: cache `_quarto/_freeze/` in CI keyed on the data release date, and
   stop executing man pages.
5. **Man pages cost 10 min** at about 2 s each, mostly R start-up and
   `library(cfb2nfl)` for `\dontrun{}` examples that never execute. Halving
   the function count halves this; rendering them without a knitr engine
   (they run no code) could remove it.
6. **Cards cost 19 min.** Each starts R, runs `load_all()`, opens the
   DuckDB and computes. The four slowest (76–94 s) are where the card
   architecture pilot should start.
