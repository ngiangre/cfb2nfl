# Refactor baseline (F30 slice 0, issue #274)

Measured 2026-12-19 on `main` at 8ff8408 (after PR #275). Every later
F30 slice re-measures against these numbers. 0 CFBD calls were made.
The numbers below are the baseline and are not edited; progress since is
in "Progress log" at the end.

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

## Progress log

CI step times from the `site.yaml` jobs API, one build job per run. All three
runs read the data from the private release (decision 0077) with every cache
warm except where noted. No `R/` code changed between them, so the pipeline
step is "restore the store, find nothing outdated".

| Run | Change since the previous row | Run pipeline | Render site | Whole job |
|---|---|---|---|---|
| Baseline (last 5 runs) | none; cold store, committed freeze | 19.0 to 45.3 min | 22.7 to 33.9 min | about 60 to 80 min |
| 50563265664 | targets store cached (#277), freeze cache keyed on release date (#278), private release (#280); first run on the new date key, so the freeze cache was cold | 1.0 min | 27.9 min | 31.5 min |
| 50566861791 | freeze cache warm; `code-link: true` | 1.2 min | 11.5 min | 15.4 min |
| 50569442306 | `code-link: false` (#281) | 0.9 min | **6.1 min** | **9.6 min** |

What the last two rows show, from the job logs:

- With the freeze cache warm, only `reference` and `pipeline` execute code
  (they are busted on purpose, about 1.2 min). The other 457 pages render
  without running R chunks.
- Quarto's `code-link: true` started a fresh R session per page to run
  `downlit`: about 1.25 s x 459 pages, 429 warnings ("The downlit and xml2
  packages are required for code linking", because CI installs neither). It
  produced no links. Turning it off halved the per-page cost to about 0.62 s
  and left the output unchanged.
- The remaining 6.1 min is about 4.7 min of per-page Quarto work (cause not
  isolated; the man pages still carry an `eval=FALSE` `{r}` chunk, so they
  still use the knitr engine), about 25 s converting man pages, and about
  1.2 min for the two busted pages.

What these numbers do not show:

- **A cold build is unmeasured on CI.** The manual `fresh_store` dispatch was
  cancelled by the concurrency group, so the 38 m 27 s local cold run and the
  27.9 min cold-freeze render are the cold figures. The F30 criterion "cold
  under 8 minutes" is not yet met; "warm under 3" is not met either (6.1 min).
- **A data refresh starts the freeze cache cold, once.** The key carries the
  release asset's upload date, so every refresh (and every manual re-upload,
  as on 2026-12-20) invalidates all cards. That is intended: Quarto hashes
  only a page's source, not the data it reads.
- **An `R/` change recomputes only what depends on it.** The 1.0 min pipeline
  step is the no-change case. A change to `build_model_table()` or the like
  still reruns the 19.9 min model group; slice 5 is where that shrinks.

### Status of the findings above

1. CI built the pipeline cold: **fixed** by #277 (store cached, saved after a
   failure too).
2. Model scoring is 57% of compute: **open** (slice 5); hidden in CI by
   finding 1 unless the model code or its inputs change.
3. Contracts cost 7 min: **open** (slice 3).
4. Stale committed freeze cache: **fixed** by #278 for CI; the committed
   `_quarto/_freeze/` is still stale and CI no longer depends on it.
5. Man pages: the 10 min was mostly `code-link` per page, not R start-up for
   `\dontrun{}` examples as first written. **Mostly fixed** by #281; what is
   left of their cost is the open question above.
6. Cards cost 19 min cold: **open** (slices 6 and 7); hidden when the freeze
   cache is warm, but every data refresh pays it once.

### Fixtures (slices 1a and 1b, #279 and #284)

The committed fixtures hold nflverse rows only. The CFBD fixtures, including
the derived tables cut from the `_targets` store, are built per machine by
`Rscript data-raw/make-fixtures.R` and are gitignored, because of the CFBD
terms (decision 0077). They ship as one private release asset,
`fixtures-cfbd.tar.gz` (2.4 MB) on `data-latest`; `check.yaml` restores it
with `CFB2NFL_DATA_TOKEN` and fork PRs skip those tests. Republish it with
`Rscript data-raw/publish-fixtures.R --yes --publish` when `make-fixtures.R`
changes. `test-examples.R` runs 602 pages in about 74 s locally, so the "under
30 s" criterion is not yet met. A committed `fixture.duckdb` is replaced by
`fixture_duckdb()`, built per session.
