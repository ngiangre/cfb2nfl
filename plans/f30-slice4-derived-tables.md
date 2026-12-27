# F30 slice 4: one implementation per derived table, env out of `R/` (issue #274)

Slice 3 (PR #291) put every plain source behind a spec. Slice 4 removes the
two remaining places where the same thing is written twice or read from the
environment deep inside compute code. It follows the order in #274: slice 4
is "one implementation per derived table (SQL semantic views vs R builders),
with `refresh.R` / env handling pulled out to `_targets.R` arguments".

Constraints are unchanged: 0 CFBD calls (track mode only), the contract gate
passes, published parquet hashes match the slice 3 oracle
(`parity/slice3-oracle.rds`), target names stay stable, no shims or
compatibility wrappers, replaced functions, man pages and tests are deleted.

## Where things stand (measured at the slice 3 tip)

- `career_summary`, `team_season` and `team_draft` each exist twice: R
  builders (`build_career_summary()` in `R/features.R`, `build_team_season()`
  and `build_team_draft()` in `R/teams.R`) feed targets `career`,
  `team_season`, `team_draft`; SQL (`sql_career_summary()` and siblings in
  `R/semantic_views.R`, 451 lines) feeds the DuckDB views.
  `tests/testthat/test-semantic-views.R` asserts the two agree. The R side is
  also read by `outcomes_backbone()`, `career_end_status()`,
  `transfer_rate()` and the explorer builders, so it is on the model path.
- `Sys.getenv()` appears 26 times in `R/`: 7 in `R/refresh.R` as argument
  defaults (`CFB2NFL_REFRESH_SEASONS`, `CFB2NFL_REFRESH`,
  `CFB2NFL_PLAYS_STATS`), plus `R/ingest.R` (API key, call log),
  `R/release.R`, `R/card.R`, `R/app_data.R`, `R/mod_table_browser.R`. About
  half sit in docs examples (`if (nzchar(Sys.getenv(...)))` guards), which
  stay.
- `R/refresh.R` is 1,592 lines and 29 functions; `_targets.R` has 44
  `refresh_enabled()` / `refresh_seasons()` call sites.

## Open design question (decide in step 2, before any deletion)

Which implementation survives? #274 says SQL. The catch is dataflow: `career`
feeds `outcomes`, which is built before `cfb2nfl.duckdb`, so a SQL-only
`career_summary` needs the targets to run the SQL themselves.

- **Option A (recommended to try first): SQL is the one implementation, run
  by the pipeline.** A `build_derived_view(name, tables, con)` helper opens an
  in-memory DuckDB, registers the `requires` tables from their parquet/targets
  (lazily where lazy), runs `semantic_views()[[name]]$sql` and returns the
  tibble. `career`, `team_season`, `team_draft` targets call it; the R
  builders and their parity test are deleted, the SQL test becomes a fixture
  test of the SQL itself. Gate: oracle parquet and contract results identical,
  and `tar_meta()` seconds for the three targets no worse than now.
- **Option B: keep R, delete SQL.** Smaller change, but the views the cards
  and Explorer query would have to be materialized from the targets
  (`write_duckdb_table()`), which turns three views into three tables
  (decision 0041, "lean data model", argues against). Choose B only if A's
  SQL cannot reproduce a builder exactly (for example `flag`-style logic that
  needs R).
- Decide per table: `team_draft` depends on `exits`/`cohort` built in R
  (`build_exit_cohort()`), so it may be the one that stays hybrid at first.
  Record the choice in a new decision (0081, amends 0071).

## Steps

1. **Inventory (no code change).** For each of the three views list: R
   builder, SQL builder, requires, every caller (targets, cards, explorer,
   tests), and the columns the contract checks. Write it to
   `plans/refactor-baseline.md` under "Slice 4 inventory". Also list every
   `Sys.getenv()` in non-example code with its caller chain and which target
   or entry point supplies it today.
2. **Oracle.** Reuse `data-raw/slice3-oracle.R` against the slice 3 tip
   (it covers parquet, contracts and audit rows). Add the three derived
   targets' content hashes (`career`, `team_season`, `team_draft`) as rows,
   since they are not published parquet, and snapshot them. Decide the
   A / B question here and write decision 0081 as Proposed.
3. **`career_summary`.** Implement the chosen path for the simplest view
   first. `max_span` stays an argument. Gate: `career` content hash equals the
   snapshot (same rows, same columns, same order after `arrange` on the key).
4. **`team_season`, then `team_draft`.** Same gate each. Delete the replaced R
   builders (or SQL), their tests, man pages and the now unused helpers
   (`rg` for callers, as in the slice 2 sweep).
5. **Env out of compute.** Resolve `CFB2NFL_REFRESH`,
   `CFB2NFL_REFRESH_SEASONS`, `CFB2NFL_PLAYS_STATS` once at the top of
   `_targets.R` into plain values (`refresh <- refresh_config()` returning a
   list: `enabled`, `seasons`, `plays_stats`), and pass them as arguments to
   `refresh_seasons()`, `splice_seasons()` and the ingest helpers that read
   them now. Functions in `R/refresh.R` lose their `Sys.getenv()` defaults
   (arguments become required or take the config value). `cfbd_get()` keeps
   reading the API key, because that is the boundary function; `release.R`
   keeps reading the repo and token for the same reason. A new lintr
   `undesirable_function_linter` entry for `Sys.getenv` is deferred to the
   design-check slice, but this step makes it passable.
6. **Trim `R/refresh.R`.** After step 5, re-read the 29 functions for
   duplicates (the season-selector parsing and the splice guards are
   candidates) and for dead code left over from slice 3. Only collapse where
   a second use exists (the "do not generalize speculatively" rule).
7. **Verify and re-measure.** `tar_validate()`, cold track-mode `tar_make()`,
   oracle diff with 0 parquet differences, `tar_outdated()` empty, empty call
   log, `air format .`, full `devtools::test()`, then target, line and
   function counts into the baseline progress log. Record the
   `test-examples.R` time again (it was 65.8 s alone at slice 3; the
   criterion is 30 s, which is a later slice's job, but note the trend).
8. **Close out.** NEWS entry, decision 0081 Accepted on merge, squash-merge
   PR via the `gh` R package.

## Risks

- `team_draft` and `team_season` read tables that are `NULL`-able in track
  mode (`games_joined` is rebuilt in-pipeline). Check that the SQL path sees
  the same inputs the R path sees, not the DuckDB's later versions.
- The explorer assets read `team_season` (R) through `explorer_team_season`;
  confirm they use the target, not the view, before deleting an R builder.
- Dataset order: Arrow lazy tables do not guarantee row order. Compare on
  sorted keys, not file order.
- `contract_career_summary()` and friends are hand-written (no dictionary
  yet). If the derived tables get dictionaries, the slice 3 `contract_schema()`
  covers them for free; that is an optional follow-up, not part of this
  slice.

## Out of scope

Model reparameterization and the spec x fold branching (slice 5), the card
architecture (slices 6 and 7), file consolidation (slice 8), moving the
remaining hand-written sources (recruiting, nflverse play tables, combine,
membership sources, `/games` family) onto the factory. The last is a
slice 3 follow-up that could ship before or after this slice.
