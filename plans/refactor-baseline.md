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

## Source inventory (F30 slice 3, step 1)

Read-only inventory of every source in `_targets.R` (2,751 lines). Every
source has a `raw_*` target (`if (refresh_enabled()) ingest_*()`, NULL in
track mode). "Splice" is how refresh merges into the published parquet.
`ok_*` is the contract target. Sources marked *no file* feed the membership
facts and publish no parquet of their own.

### (a) Whole-table CFBD (one call, no splice)

| Source | Ingest | Clean | File / reader | Contract | Notes |
|---|---|---|---|---|---|
| picks | `ingest_picks` | `clean_picks` | `picks_file`, read_parquet | `ok_picks` | |
| teams | `ingest_teams` | `clean_teams` | `teams_file`, read_parquet | `ok_teams` | contract also takes `player_season` |
| coaches | `ingest_coaches` | `clean_coaches` | *no file* (`coaches_cleaned`) | `ok_coaches` | `coaches` is rebuilt from `fact_membership_season` |
| play_types | `ingest_play_types` | `clean_play_types` | `play_types_file`, read_parquet | `ok_play_types` | `contract_play_dimension` |
| play_stat_types | `ingest_play_stat_types` | `clean_play_stat_types` | `play_stat_types_file`, read_parquet | `ok_play_stat_types` | `contract_play_dimension` |

### (b) Season-keyed CFBD (`refresh_seasons(source=)` + `splice_seasons()`)

| Source | Ingest | Clean | File / reader | Splice key | Contract | Notes |
|---|---|---|---|---|---|---|
| player_stats | `ingest_player_stats` | `clean_player_stats` | `player_stats_file`, read_parquet | `season` | `ok_player_stats` | long stats |
| recruiting | `ingest_recruiting` | `clean_recruiting` | `recruiting_file`, read_parquet | `hs_class` | `ok_recruiting` | `dedupe = clean_recruiting_duplicates` hook; name guard lives downstream |
| roster | `ingest_roster` | `clean_roster` | *no file* (`roster_cleaned`) | via membership splice | `ok_roster` | weight 100-500 rule; `roster` is rebuilt from the membership fact |

### (c) Chunked CFBD (dynamic branching, decisions 0029/0031/0045)

| Source | Ingest (per branch) | Clean | File / reader | Splice | Contract | Lazy |
|---|---|---|---|---|---|---|
| games -> fact_game, fact_team_game | `ingest_games_chunk` (games_grid) | `clean_games` | `game_facts_file` (one target, two parquet) | `game_facts_asset` / `splice_game_facts` | `ok_fact_game`, `ok_fact_team_game` | no |
| game_team_stats | `ingest_game_team_stats_chunk` (week_grid) | `clean_game_team_stats` | `game_team_stats_file` | `splice_seasons` | `ok_game_team_stats` | no |
| game_player_stats | `ingest_game_player_stats_chunk` (week_grid) | `clean_game_player_stats` | `game_player_stats_file` | `splice_seasons` | `ok_game_player_stats` | yes |
| plays -> fact_play | `ingest_plays_chunk` (week_grid) | `clean_plays` (needs play_types) | `fact_play_file` | `splice_fact_play` (needs fact_game, fact_team_game) | `ok_fact_play` | yes |
| play_stats | `ingest_play_stats_chunk` (play_stats_grid, per game) | `clean_play_stats` inside `splice_play_stats` | `play_stats_file` | `splice_play_stats` (per game, decision 0045) | `ok_play_stats` | yes |

### (d) nflverse (no CFBD calls)

| Source | Ingest | Clean | File / reader | Splice | Contract | Lazy |
|---|---|---|---|---|---|---|
| nfl_draft_picks | `ingest_nfl_draft_picks` | `clean_nfl_draft_picks` | `nfl_draft_picks_file` | none (whole table) | `ok_nfl_draft_picks` | no |
| nfl_player_stats | `ingest_nfl_player_stats` | `clean_nfl_player_stats` | `nfl_player_stats_file` | none (whole table) | `ok_nfl_player_stats` | no |
| nfl_pbp | `ingest_nfl_pbp` | `clean_nfl_pbp` | `nfl_pbp_file` | `splice_nfl_play` | `ok_nfl_pbp` | yes |
| nfl_participation | `ingest_nfl_participation` | `clean_nfl_participation` | `nfl_participation_file` | `splice_nfl_play` | `ok_nfl_participation` | yes |
| nfl_snap_counts | `ingest_nfl_snap_counts` | `clean_nfl_snap_counts` | `nfl_snap_counts_file` | `splice_nfl_play` | `ok_nfl_snap_counts` | no |
| nfl_rosters | `ingest_nfl_rosters` | `clean_nfl_rosters` | *no file* (`nfl_rosters_cleaned`) | via membership splice | `ok_nfl_rosters` | no |
| nfl_rosters_weekly | `ingest_nfl_rosters_weekly` | `clean_nfl_rosters_weekly` | *no file* (`nfl_rosters_weekly_cleaned`) | via `splice_fact_membership_week` | `ok_nfl_rosters_weekly` | no |
| combine | `ingest_combine` | `clean_combine` + `link_combine` | `combine_file` | none (whole table) | `ok_combine` | no |
| nfl_players (crosswalk) | `ingest_nfl_players` | none | no parquet; always ingested, both modes | none | `ok_nfl_bridge` | no |

Whole-table nflverse sources take a `seasons = 2010:2026` default but the
targets never pass a selector. `combine` is a hybrid: its published parquet
is built from five other targets (picks, statistic_player_season,
fact_membership_season, roster, nfl_draft_picks) plus `reused`.

### (e) Multi-table assets (custom targets stay)

| Asset | Builds | Why it stays custom |
|---|---|---|
| `game_facts_file` | `fact_game` + `fact_team_game` | one target owns two files, published as a pair |
| `fact_membership_season_file` | roster + coaches + nfl_rosters -> one fact | three sources, `splice_fact_membership_season` |
| `fact_membership_week_file` | nfl_rosters_weekly -> `fact_membership_week` | `splice_fact_membership_week`, returns NULL in track mode |
| `fact_play_file`, `play_stats_file` | see (c) | cross-table splice inputs |

### Out of scope: derived published tables

`statistic_*` (six), `fact_assessment` and the identity/organization
dimensions are `build_*()` products of the sources above. They use
`parquet_asset()` (some with `splice_seasons(within = "league")`) but have no
ingest or clean step, so they are not source rows. Their `ok_*` contracts
remain hand-written.

### Observations that shape scope

- The 17 sources in groups (a), (b) and (d) each have their own `ingest_*`
  and `clean_*` pair (except `nfl_players`, which has no clean step); the
  `_file` plus reader pair is the same boilerplate in all of them. The only variation is the splice call, the reader
  (`read_parquet` vs lazy `open_dataset`) and the contract arguments.
- Contracts are not uniform: `ok_teams`, `ok_roster`, `ok_coaches`,
  `ok_combine`, `ok_fact_play` and `ok_play_stats` take other tables as
  arguments (cross-table), so a dict-driven `contract_schema()` covers only
  their per-table part; the rest becomes the short semantic list.
- `*_cleaned` intermediates (coaches, roster, nfl_rosters,
  nfl_rosters_weekly) have no reader of their own and only run in refresh
  mode. The factory needs a "no file" option for these.
- Season selector names do not always equal the table name
  (`source = "plays"` for fact_play, `"games"` for the game facts,
  `statistic_refresh_seasons()` for pooled tables).

### Proposed scope

In this slice: (a) picks, teams, play_types, play_stat_types, coaches; (b)
player_stats, recruiting, roster; (d) nfl_draft_picks, nfl_player_stats,
nfl_pbp, nfl_participation, nfl_snap_counts, nfl_rosters,
nfl_rosters_weekly, combine, nfl_players. Group (c) and (e) keep their custom
targets and get a spec row for dict and contract only. Open question:
`coaches`, `roster`, `nfl_rosters` and `nfl_rosters_weekly` are refresh-only
intermediates, so I suggest they get `ingest`/`clean` from the spec and keep
a hand-written file target.

## Contract inventory (F30 slice 3, step 4)

Pointblank verbs used by each existing source contract (counted from the
function bodies) against what `inst/dict/*.yml` records. A dict column holds
only `name`, `type`, `description`, `provenance`; the table-level `key:` is
free prose (for example "(year, round, pick). collegeAthleteId ... is NOT
unique"). No dict carries a range, a value set, a pattern or a machine-readable
key.

| Source | exists | not_null | between | distinct | other | Dict file |
|---|---|---|---|---|---|---|
| picks | 2 | 0 | 2 | 1 | | yes |
| teams | 1 | 2 | 2 | 1 | equal 1, 3 agents, needs `player_season` | yes |
| coaches | 1 | 1 | 1 | 0 | | no |
| play_types, play_stat_types | 1 | 1 | 0 | 1 | `specially` 1 | yes |
| player_stats | 1 | 1 | 1 | 0 | | yes |
| recruiting | 1 | 1 | 3 | 1 | | yes |
| roster | 1 | 1 | 4 | 1 | | no |
| nfl_draft_picks | 1 | 1 | 1 | 1 | gte 1 | yes |
| nfl_player_stats | 1 | 1 | 1 | 1 | gte 1 | yes |
| nfl_pbp | 0 | 1 | 2 | 1 | in_set 1, regex 1 | yes |
| nfl_participation | 0 | 1 | 1 | 1 | | yes |
| nfl_snap_counts | 0 | 1 | 2 | 1 | gte 1, in_set 1 | yes |
| nfl_rosters | 1 | 1 | 3 | 1 | | no |
| nfl_rosters_weekly | 0 | 1 | 1 | 1 | regex 2 | yes |
| combine | 1 | 1 | 2 | 1 | equal 3, gte 2, lte 1, in_set 1 | yes |

### Gaps and design

- `col_exists` and column types come free from the dict (all 47 dicts list
  every column), so the generic contract can assert the whole schema, a
  stricter check than today's hand-picked lists.
- Not-null, ranges, value sets, patterns and keys are not in the dict. Add
  optional per-column fields `range: [lo, hi]`, `na_pass: true`,
  `values: [...]`, `pattern: <regex>`, `not_null: true`, and make table-level
  `key:` a list of column names, moving the prose to `key_note:`.
- `col_vals_equal`, `gte`/`lte` against other columns, `specially` and the
  `teams` coverage check are cross-column or cross-table. They stay as named
  `contract_hooks` in the spec (a short hand-written function per table).
- `coaches`, `roster` and `nfl_rosters` have no dict (they feed the membership
  facts). Either add a dict for each (they publish no parquet, so decision
  0018 does not require one) or keep their contracts hand-written. Proposal:
  keep them hand-written; the generic path covers the 11 sources with dicts.
- Oracle: step 2 recorded every check per `ok_*` target, so the generated
  contract is compared against it on pass/fail and on injected failures
  (plan step 3b).

Design: `contract_schema(data, spec, dict = read_dict(spec$dict))` is a plain
function. It builds one pointblank agent: `col_exists` for every dict column,
`col_vals_not_null`/`between`/`in_set`/`regex` from the column fields,
`rows_distinct` on the key list, label from `spec$name`; it then applies
`spec$contract_hooks` (each takes and returns the agent) and
`interrogate()`s, ending in `enforce_contract()`. It returns the agent
invisibly like today's contracts, so `ok_*` targets keep their shape.

## Slice 3 regression oracle (step 2)

Taken at `6f5307f3` from a clean track-mode `tar_make()` (`CFBD_API_KEY`
blank, `CFB2NFL_CALL_LOG` set). The build finished: 178 targets built, 914
skipped, 2 h 42 min wall but only about 39 min CPU, so the wall time is not
comparable with the 38 min baseline above (the machine was probably asleep or
starved part of the time; not verified). Re-time in step 10 on an idle
machine.

- **CFBD calls: none.** The call log file was never created, which is what
  the logger does when no call is made.
- **Track mode left the published parquet untouched.** sha256 of all 28
  `data/*.parquet` files is identical before and after the build.
- **Contracts: 75 `ok_*` targets, all `TRUE`, 1,051 pointblank checks.**
  Every `ok_*` target ran at least one check. Contracts that return several
  agents are `ok_teams` (3), `ok_tiers` (2) and `ok_stat_taxonomy` (2).
- **Files** (kept out of git, `parity/` is ignored): `parity/slice3-oracle.rds`
  (parquet sha256, size, rows and schema hash, plus every contract's result
  and check rows), `parity/slice3-parquet-after-build.sha256` (full hashes),
  `parity/slice3-build.log`. Script: `data-raw/slice3-oracle.R`
  (`--out` to snapshot, `--diff a.rds b.rds` to compare). The `.rds` is
  rebuilt by rerunning the script on a finished build.

| Parquet | sha256 (first 12) | Rows | Schema hash |
|---|---|---|---|
| combine | 947783f88a59 | 5,710 | 182a27ee |
| fact_assessment | 99da28937783 | 152,674 | 8f2324cf |
| fact_game | 3de7a97e3088 | 37,249 | 0f15b437 |
| fact_membership_season | 415869928f2b | 395,565 | f43f592c |
| fact_membership_week | 7915c877cb1c | 221,788 | 35b4e30b |
| fact_play | 45c77aa491a2 | 3,179,942 | b42f73c5 |
| fact_team_game | e77996199e4f | 74,498 | 9df42883 |
| game_player_stats | 1ab7493939bd | 6,707,283 | 8bb747ee |
| game_team_stats | ac0a1fc70b40 | 1,064,485 | c7b0107f |
| national_football_league_participation | 0b5d82e6f796 | 187,421 | bf617786 |
| national_football_league_play_by_play | 6d55d5964ad9 | 234,114 | 5d735482 |
| nfl_draft_picks | feaab1d5405f | 4,350 | c23dc995 |
| nfl_player_stats | 365e53ce7105 | 32,362 | 003b115b |
| nfl_snap_counts | 9290751452f1 | 125,846 | 98154e2e |
| outcomes | f6eff6e5c5fd | 336,230 | 4f29799e |
| picks | 98707ebd3bb2 | 13,080 | 8df1fe5e |
| play_stat_types | fe0b7b8b2209 | 31 | e51e23e8 |
| play_stats | 0bf54709d3bc | 1,090,901 | 85751d15 |
| play_types | 5e156ac97b16 | 49 | 28570f65 |
| player_stats | 6b0c3af739ce | 1,527,424 | 8672cd27 |
| recruiting | a40328401ac3 | 37,163 | a4659017 |
| statistic_player_career | 2ee2c58121c3 | 74,055 | c52a2a34 |
| statistic_player_game | d6c48701f594 | 7,217,504 | b0b75b77 |
| statistic_player_play | a151a21476c5 | 1,090,901 | 2d7c77f7 |
| statistic_player_season | 195f987dbfe1 | 2,045,216 | 0b949cd6 |
| statistic_team_game | e2ec231387a1 | 1,209,649 | a63d77c7 |
| statistic_team_season | de99a9d84553 | 69,257 | 09285c24 |
| teams | 6b0dc96e250c | 1,868 | 25203bbf |

Caveats:

- Because track mode does not rewrite the parquet, these hashes prove the
  published files did not change, not that a new clean or ingest step would
  reproduce them. Step 5 and 6 equivalence needs the raw-to-clean comparison
  on fixtures (and `clean_*` outputs compared with the published parquet).
- `ok_season_coverage` records one check. The `season` and
  `nfl_play_min_season` names the oracle skipped are `$season` accessors and
  a constant in its command, not target dependencies, so nothing was lost.
- 75 `ok_*` targets, not the 76 the plan mentions; the earlier count was
  approximate.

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

### F30 slice 3 re-measure (step 10, #274)

Taken on the branch tip after step 9 (`ba51c8e0`) against the oracle at
`6f5307f3`. Track mode, `CFBD_API_KEY` blank, old store moved aside so the
build was cold. The machine was not fully idle (load average about 2 from
other work), so the times are indicative.

| Check | Result |
|---|---|
| `tar_validate()` | passes; 246 targets in the manifest |
| Cold `tar_make()` | 1,150 completed, 0 skipped, 0 errored; 42 min 15 s wall (40 min 32 s user) |
| `contract_gate` | passes; every `ok_*` has the same TRUE as the oracle |
| `tar_outdated()` | empty |
| Parquet vs oracle | 0 differences (sha256, rows, schema hash, all 28 files) |
| Parquet before vs after build | identical (track mode writes none) |
| CFBD calls | none (call log never created) |
| Contracts | 13 report "checks differ": they now run through `contract_schema()`, so the pointblank steps changed; pass/fail unchanged |
| `air format . --check` | clean |
| `devtools::test()` equivalent | 6 min 37 s; one failure, below |

Size, before (`6f5307f3`) to after:

| Measure | Before | After |
|---|---|---|
| `_targets.R` lines | 2,751 | 2,724 |
| `R/contracts.R` lines | 6,150 | 5,746 |
| Functions defined in `R/` | 631 | 616 |
| `tar_target`-family calls in `_targets.R` | 236 | 218 (the factory adds 28 targets from 7 specs) |
| Man pages | 615 | 593 |

Known failure: `test-examples.R:188` caps the whole examples pass at 120 s.
In the full suite it took 135 s; alone it took 65.8 s and passed. The earlier
35 s figure was lower, so the examples pass is slower now than when measured
in step 9 (cause not isolated; the machine was loaded). The cap is
load-sensitive and was not changed.

What is still not verified: refresh mode, and `ingest_source()` against a real
CFBD or nflverse pull (the old `ingest_*()` functions were deleted without a
side-by-side real pull). The contract time (7 min) was not re-measured
separately.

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

## F30 slice 4 inventory

Derived views (R builder vs SQL builder):

| View | R builder | Target (`_targets.R`) | SQL builder (`R/semantic_views.R`) | SQL `requires` |
|------|-----------|-----------------------|------------------------------------|----------------|
| `career_summary` | `build_career_summary(roster_enrolled)` in `R/features.R` | `career` (1604) | `sql_career_summary()` | fact_membership_season, dimension_organization, statistic_player_season, recruiting |
| `team_season` | `build_team_season(roster_enrolled, games_joined, tiers, player_season, coaches)` in `R/teams.R` | `team_season` (1633) | `sql_team_season()` (shares `sql_team_season_ctes()`) | the above plus fact_game, fact_team_game, fact_organization_membership |
| `team_draft` | `build_team_draft(exits, team_season)` in `R/teams.R` | `team_draft` (1652) | `sql_team_draft()` | the above plus picks, outcomes |

Callers of the R builders: targets `career`, `team_season`, `team_draft`; `career` feeds `outcomes_backbone()`, `career_end_status()`, `transfer_rate()`, `contract_career_summary()` and the explorer builders. Tests: `test-features.R` (5 uses), `test-teams.R` (6), `test-dict-derived.R` (5), `test-semantic-views.R` (parity). SQL is used by `semantic_views()` in `build_duckdb()` and `R/fixtures.R`.

Input mismatch to resolve before deleting either side: the R builders read `roster_enrolled` (pre-enrollment seasons dropped, `drop_pre_enrollment()`), while the SQL reads `fact_membership_season` directly. Parity holds on fixtures only. `team_draft` needs R-built `exits` (`build_exit_cohort()`), and SQL `team_draft` reads `picks` and `outcomes`, so `outcomes` is a dependency in SQL but `career` is upstream of `outcomes` (a cycle risk for a SQL-only `career`).

Environment reads in `R/` (non-doc): `R/refresh.R` 7 (`CFB2NFL_REFRESH_SEASONS` x5 as argument defaults at 186, 298, 333, 359, 1248, 1585; `CFB2NFL_REFRESH` 877; `CFB2NFL_PLAYS_STATS` 1250); `R/ingest.R` 2 (`CFBD_API_KEY` 58, `CFB2NFL_CALL_LOG` 116); `R/release.R` 2 (`CFB2NFL_DATA_REPO`, `CFB2NFL_DATA_TOKEN`); `R/card.R` 1 (`CFB2NFL_ROOT`); `R/app_data.R` 1 (`CFB2NFL_DB`); `R/mod_table_browser.R` 2 (`DT_DEBUG*`, debug only). Scripts: `data-raw/` reads `CFBD_API_KEY`, `GITHUB_PAT`, `CFB2NFL_FIXTURE_DATA`, `CFB2NFL_CALL_LOG`. Only the `refresh.R` group is in scope for step 5.

### Slice 4 results

Decision 0081 is accepted. Functions in `R/`: 628 on `main`, 620 on the
branch (same grep count). Slice 3 oracle: 0 parquet and 0 contract
differences. Slice 4 oracle: `career`, `team_season` and `team_draft` row
counts and content unchanged, as targets and as views. Cold build time was
not remeasured. A track-mode `tar_make()` made 0 CFBD calls; the two
`/roster` and `/teams` log entries came from `test-ingest.R`, which calls
`cfbd_log_call()` while the call log variable was set.

## F30 slice 5 baseline (cold build at `f97d5b68`, slice 4 merged)

Measured 2026-12-27, same method as slice 0 (scratch copy without
`_targets/`, published `data/` kept, track mode, `CFBD_API_KEY` and
`CFB2NFL_REFRESH*` unset). Apple Silicon, 10 cores, 16 GB RAM. The machine was
not idle: load average 2.9 at the start and 2.8 at the end. Per-target
metadata is in `parity/slice5-baseline-meta.rds`.

| Measure | Slice 0 | Slice 3 | Slice 5 baseline |
|---|---|---|---|
| Wall time | 38 m 27 s | 42 m 15 s | **94 m 45 s** |
| User CPU | not recorded | 40 m 32 s | 29 m 42 s |
| Summed target time | 34.7 min | not recorded | 82.2 min |
| Targets (`tar_meta` rows) | 1,140 | 1,150 | 1,824 incl. branches and helpers |
| Store size | not recorded | not recorded | 257 MB |
| CFBD calls | 0 | 0 | 0 (call log never created) |
| Errors | 0 | 0 | 0 |
| Parquet before vs after build | identical | identical | identical (28 files, sha256) |

Wall time is about three times the user CPU, so most of the run was waiting
(I/O, memory or the other load), not computing. Groups (summed minutes):

| Group | Slice 0 | Slice 5 baseline |
|---|---|---|
| Model (3 targets) | 19.9 | 11.9 |
| Contracts (`ok_*`, gate) | 7.0 | 27.0 |
| Explorer assets | 2.6 | 20.6 |
| Audit (`audit_log`, `schema_history`) | 0.5 | 17.5 |
| DuckDB build | 0.3 | 0.3 |

Slowest targets (seconds): `explorer_player_seasons` 1,140, `audit_log`
1,050, `ok_outcomes` 746, `ok_dimension_identifier` 436,
`exit_model_scores` 410, `exit_model_predictions` 175, `model_table` 125,
`ok_roster` 101, `dimension_identifier` 83, `outcomes_unlinked` 75.

Reading: the model group fell by 8 minutes since slice 0 (the tidymodels
workflow), so it is no longer the bottleneck. Four I/O-heavy targets
(`explorer_player_seasons`, `audit_log`, `ok_outcomes`,
`ok_dimension_identifier`) went from under a minute each to 7 to 19 minutes.
Whether that is a real regression or contention from the other load on the
machine is checked by the isolated re-time below.

### Isolated re-time of the slow targets (2026-12-27)

Each target invalidated and rebuilt alone in the scratch store (upstream up to
date), load average 1.3 to 2.3, same machine:

| Target | Cold run (s) | Isolated (s) | Slice 0 (s) |
|---|---|---|---|
| `ok_outcomes` | 746 | 50 | about 48 |
| `explorer_player_seasons` | 1,140 | 56 | about 48 |
| `audit_log` | 1,050 | 58 | about 30 |

The isolated times match slice 0, so the 5x to 20x slowdown in the cold run was
contention (the build waited, user CPU was a third of wall time), not a code
regression from slices 3 and 4. What caused the waiting during the cold run is
not identified; memory pressure from other processes on the 16 GB machine is
the first suspect. Consequence for the plan: the cold wall time is only
comparable when the machine is idle, so the real baseline for slice 5 is the
summed isolated cost (not yet measured for every target), and a re-measure
needs a quiet machine and `vm_stat`/`uptime` samples during the run.

### Quiet re-run of the cold build (2026-12-27)

Same scratch copy, store removed, `vm_stat`/`uptime` sampled every 30 s
(`parity/slice5-baseline-quiet-meta.rds`). Load stayed 1.4 to 1.9 (the user's
idle session), peak 3.8.

| Measure | Result |
|---|---|
| Wall time | 2,480 s (**41 m 20 s**) |
| User CPU | 2,400 s |
| Summed target time | 37.4 min |
| Errors / CFBD calls | 0 / 0 |
| Swap | flat at 800 MB |
| Compressor | 4.2 GB at start, peak about 7.2 GB |

This is the slice 5 baseline (slice 0: 38 m 27 s; slice 3: 42 m 15 s; slice 4
did not move it). The earlier 94 m 45 s run was contention, not memory
thrashing. Slowest targets (s): `exit_model_scores` 858, `exit_model_predictions`
306, `model_table` 129, `outcomes_unlinked` 75, `dimension_identifier` 72,
`ok_statistic_player_game` 68, `explorer_plays` 58, `ok_outcomes` 53,
`ok_game_player_stats` 52, `explorer_player_seasons` 51.

Reading: the two exit-model targets are 1,164 s (19 min), about half of the
37 min summed, and `exit_model_scores` alone is 14 min. The model group went
UP relative to the contended run's 410 s for the scores target, so it is
sensitive to something other than CPU alone. Decision: slice 5 prioritises
refactoring how the exit model is fit and scored; contracts and explorer
stragglers are secondary (each under about 1 min).

## F30 slice 5 result (2026-12-27)

Same scratch copy and method as the quiet re-run above: store removed,
`CFBD_API_KEY` and `CFB2NFL_REFRESH*` unset, published `data/` kept, load 1.5
to 1.9 from the idle session.

| Measure | Slice 0 | Slice 5 baseline (quiet) | Slice 5 result |
|---|---|---|---|
| Wall time | 38 m 27 s | 41 m 20 s | **11 m 49 s** (4 crew workers) |
| User CPU | not recorded | 40 m 00 s | 38 m 14 s |
| Errors / CFBD calls | 0 / 0 | 0 / 0 | 0 / 0 |
| Parquet before vs after | identical | identical | identical (SHA-1, 29 files) |
| DuckDB | n/a | n/a | same 39 tables and row counts; file bytes differ (not deterministic) |

Progression (wall): serial 41 m 20 s; parallel on workers 14 m 37 s; with
`memory = "transient"` 15 m 20 s (no gain, kept for the smaller footprint);
plus vectorised `model_table`, the per-fold exit split, `outcomes` and
identity speed-ups 11 m 49 s.

Isolated target gains (same output, `identical()`): `model_table` 129 s to
about 10 s; `outcomes_unlinked` 62 s to 25 s; `dimension_identifier` 67 s to
12 s; exit chain 1,164 s serial to about 260 s on the critical path.

Slowest targets now (s): `exit_fold_probs` branches 69 to 105 (653 summed),
`exit_fold_scores` branches 15 to 20 (190 summed), `ok_statistic_player_game`
76. Not done in this slice: contract and explorer stragglers (each under a
minute), which no longer sit on the critical path.

## F30 close-out Step 5: stored fits (2026-12-30)

`forecast_fold_fits` (10 branches, draft classes 2022-2026 by `exit_full` and
`exit_additive`) stores the slimmed fit only for registry rows with
`keep_fit: true` (`exit_full`), plus every branch's probabilities:
104.7 MB in `_targets/objects` (five `exit_full` branches 17.0 to 24.9 MB,
five `exit_additive` branches 0.3 MB each), from about 310 MB when every fit
was kept. Fit branches summed 18 m 24 s, scores 3 m 1 s; the exit chain
alone (`tar_make(names = ...)`, 8 workers) took 10 m 13 s wall including the
upstream `model_table`/outcomes rebuild. `exit_model_scores` and
`exit_model_predictions` are `identical()` to `parity/f30-exit-oracle.rds`;
0 CFBD calls.

## F30 close-out: site build and examples (2026-12-31)

`site.yaml` "Render site" step on `refactor/f30-close-out` (4-core runner,
`data-raw/build-site.R --workers=4`):

| Run | Render step | Breakdown |
|---|---|---|
| Cold (run 52970995825, `fresh_store=true`) | 9 m 54 s | 82 pages, 1,845 s of work in 472 s wall; project render about 110 s; man pages 11 s |
| Warm (run 52983920002) | 1 m 57 s | `reference` and `pipeline` only; whole job 4 m 36 s |

Slowest cold pages on CI (s): `game-stat-distributions` 137,
`analysis` 108, `season-player-epa-by-position-group` 69,
`benching-vs-injury-shape` 53, `covered-game-observability` 52,
`final-season-absence-by-ending` 49, `absence-readable-by-position` 41; the
median card about 17. Locally a page that only loads the package renders in
about 3.5 s.

`test-examples.R` executed pass: 30.3 s on CI (591 pages, 101.8 s of work on
4 workers), 21.8 s locally; the file took 77 s on 2026-12-30.
