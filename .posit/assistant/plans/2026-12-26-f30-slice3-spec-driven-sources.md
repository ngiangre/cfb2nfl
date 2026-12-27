# F30 slice 3: spec-driven sources (issue #274)

Goal: one source spec table drives ingest, clean, contract and target
creation, so adding a source means adding a row, not editing function bodies.
Track mode only, 0 CFBD calls. Published parquet hashes must match (or diffs
reviewed), contract gate passes, timings re-recorded in
`plans/refactor-baseline.md`.

## Design decision: S3, but only where it earns its keep

S3 dispatch on a **provider** class, not on a class per table.

- `new_source_spec()` builds a validated `cfb2nfl_source` object (a list with
  a class vector such as `c("cfb2nfl_source_cfbd", "cfb2nfl_source")`).
  Fields: `name`, `provider` (`cfbd` / `nflverse` / `derived`), `endpoint` or
  `loader`, `params`, `season_keyed`, `lazy`, `path`, `dict` (path to
  `inst/dict/<name>.yml`), `clean_hook` (NULL or a function), `contract_hooks`.
- Generic `ingest_source(spec, seasons = NULL)` dispatches on provider:
  `.cfb2nfl_source_cfbd` calls `cfbd_get()` per season/endpoint (budgeted,
  paced by `cfbd_game_get()` for the `/games` family); `.cfb2nfl_source_nflverse`
  calls the nflverse loader. This is the one place dispatch pays off: the two
  providers differ in mechanics, not in interface.
- `clean_source(data, spec)` and `contract_schema(data, spec)` are **plain
  functions** that read the spec/dict. No dispatch: they behave the same for
  every provider, and per-table classes would just recreate the 47
  `ingest_*`/`clean_*` functions under another name, against the issue's
  "add a row, don't edit a function body" principle.
- Pipeable: data first, spec second (`raw |> clean_source(spec) |>
  contract_schema(spec)`), each returning the data so the chain composes, with
  `ungroup()` and zero-row stability.
- Bespoke rules stay as small named hooks referenced by the spec (roster
  weight 100-500, pre-enrollment, id reuse, recruiting name guard). Hooks are
  the escape hatch, not the default.

## Design rationale

Grounded in Advanced R, 2nd edition (Wickham, https://adv-r.hadley.nz);
applying it to this repo is our inference, not the book's.

- Functional style first (Introduction to OOP, https://adv-r.hadley.nz/oo.html;
  Functional programming intro, https://adv-r.hadley.nz/fp.html): R problems
  decompose into simple functions, and code split into clearly pure or impure
  functions is easier to understand. So `clean_source()` / `contract_schema()`
  are pure; I/O stays in `ingest_source()` and `parquet_asset()`.
- OOP is for polymorphism (oo.html): providers (CFBD vs nflverse) differ in
  mechanics behind one interface, so they get S3 methods. Tables differ only
  in data (columns, keys, ranges), so they get spec rows, not classes.
- Functionals and function factories carry the variation (fp.html, ch. 9-10):
  `tar_map()` over the spec table and the `tar_source_table()` factory.
- S3 discipline (ch. 13, https://adv-r.hadley.nz/s3.html): constructor
  `new_source_spec()` + `validate_source_spec()`, package-prefixed class names,
  no computation in the generic. Keep the hierarchy shallow: `NextMethod()` is
  the hardest part of inheritance and `...` can silently swallow misspelled
  arguments. S3 is the default system (ch. 16,
  https://adv-r.hadley.nz/oo-tradeoffs.html); no S4/R6.
- Efficiency (ch. 24, https://adv-r.hadley.nz/perf-improve.html): S3 dispatch
  is microseconds per call, irrelevant beside parquet I/O. The win is "doing
  less": fewer targets, generated contracts, no repeated reads.

## Steps

1. **Inventory (read-only).** Table every source in `_targets.R`: ingest fn,
   clean fn, contract fn, path, lazy?, season-keyed?, splice fn, chunked?
   Classify into: (a) whole-table CFBD (`picks`, `coaches`, `teams`),
   (b) season-keyed CFBD (`player_stats`, `recruiting`, `roster`),
   (c) chunked `/games` family and plays, (d) nflverse, (e) multi-table
   assets (`game_facts_asset`, membership splices). Commit as a section in
   `plans/refactor-baseline.md`. Decide scope: (a), (b), (d) in this slice;
   (c) and (e) keep their custom assets but get a spec row for
   contracts and dict only.
2. **Characterize before changing.** Record sha256 of every published parquet
   from a track-mode build, and a snapshot of each existing `contract_*()`
   result (checks and pass/fail). These are the regression oracles.
3. **Spec layer** (`R/sources.R`): `new_source_spec()`, `validate_source_spec()`
   (classed `cfb2nfl_error_spec` errors via `cli_abort()`), and
   `source_specs()` returning the table from `inst/sources.yml` (one entry per
   table). Tests on fixtures: valid, missing field, unknown provider.
4. **Generic contract.** `contract_schema(data, spec)` generates pointblank
   checks from the dict: `col_exists`, types, `col_vals_between` for declared
   ranges, `rows_distinct` on the declared key, not-null on key columns. Extend
   `inst/dict/*.yml` with `range:` and `key:` fields where hand-written
   contracts hold them today. For each table, assert the generated contract
   covers every check in the old `contract_<table>()`; move leftovers to a
   short `contract_semantic_*()` list (cross-table only). Delete the replaced
   per-table contracts and their `ok_*` targets.
3b. Run both old and new contract on the same data in a test once, to prove
   equal pass/fail on good data and on injected failures, then delete the old.
5. **Generic clean.** `clean_source(data, spec)`: renames, type coercions and
   derived columns declared in the spec/dict, then optional `clean_hook`. Port
   simple cleaners first (`picks`, `player_stats`, `coaches`, `nfl_draft_picks`);
   keep complex ones (`roster`, `recruiting`, `nfl_rosters`, `combine`) as hooks
   with their existing logic and tests.
6. **Generic ingest.** `ingest_source()` with the CFBD and nflverse methods,
   replacing the whole-table and season-keyed `ingest_*()` functions. Keep
   `cfbd_get()`/`cfbd_request()` untouched; add a test with
   `local_mocked_bindings(cfbd_get = ...)` asserting call counts per spec
   (budget guard, constraint C2).
7. **Target factory.** `tar_source_table(spec)` returns the `raw_*`, `*_file`
   (via `parquet_asset()`, season splice through `splice_seasons()` when
   `season_keyed`), reader (`read_parquet` or lazy `open_dataset`) and contract
   targets; use `tar_map()` over the spec table with `names = name`. Keep
   `cue = "always"` only on the file sentinel. `_targets.R` calls the factory
   once per group. Verify `tar_manifest()` names are stable so downstream
   targets and cards are unaffected.
8. **Audit folded in.** The factory emits one `audit_step()` record per table
   instead of a separate target (preparing slice 5).
9. **Cleanup.** Delete replaced `ingest_*`, `clean_*`, `contract_*`, their
   man pages and tests; update `test-examples.R` expectations, the
   `data-model.md` and decision 0056 file table, and NEWS.md. Add decision
   record `decisions/0080-spec-driven-sources.md` (Proposed; accept when slice 3 merges) (S3 provider dispatch,
   plain generic clean/contract).
10. **Verify and re-measure.** `tar_validate()`, clean track-mode `tar_make()`,
    parquet hashes equal to step 2, `contract_gate` passes, `tar_outdated()`
    empty, CFBD call log empty, `air format .`, `devtools::test()`. Record
    target count, `_targets.R` and `contracts.R` line counts, function count,
    and wall time in the baseline progress log.

## Risks

- Season splice and the 0034/0045 refresh semantics must keep working: test
  `splice_seasons()` through the factory with a tiny fixture before touching
  the real targets.
- A new CFBD ingest through the factory could change call counts: guard with
  the mocked-call test and the `CFB2NFL_CALL_LOG` check.
- Dict files are now load-bearing for contracts; the completeness test already
  requires every column, so extend it to check `key:` and `range:`.
- Do the port one source group per commit so each diff is reviewable against
  its hash.

## Expected outcome

Roughly 25 to 30 `ingest_*`/`clean_*` functions and about 25 per-table
contracts replaced by 3 generic functions, 1 factory, 1 spec file and a
handful of hooks. Contracts shrink from 6,150 lines toward half, and the
76 `ok_*` targets collapse into per-table factory targets.
