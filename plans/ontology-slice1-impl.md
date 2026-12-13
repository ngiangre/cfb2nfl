# F26 slice 1: people, identifiers and draft selections (Implementation Plan)

> **For agentic workers:** steps use checkbox (`- [ ]`) syntax for tracking.
> Work task by task, test first; tick boxes as they land.

**Issue:** #190 (`Feature: F26`, `goal:G2`, `constraint:trust`). Parent #162.
**Design:** `plans/ontology-data-model.md` section 6 is the spec; this file is
the build order. When the two disagree, fix the design doc first.

**Goal:** Publish `dimension_identifier`, `dimension_person` and
`fact_draft_selection` in `cfb2nfl.duckdb` (DuckDB-only, D1), and build the
shared machinery later slices reuse: parity snapshot, old-query test, rename
table, foreign-key contract, name-token test. Also start the **semantic map**:
one developer-editable source of definitions and relationships, rendered as
an interactive network on the site and rebuilt by `tar_make()` (Tasks 6 and 10).

**Criteria claimed:** 2, 3, 4, 5, 9, 10 for the three tables. Slice 1 also
starts criterion 11, the semantic map, for its three tables only (the
completeness test and the `cfb.ttl` diff start in slice 2). The map is P2's;
the fan view is F29.

**Cost:** 0 CFBD calls (track-mode build, logged with `CFB2NFL_CALL_LOG`).

**Branch:** `feat/f26-slice1-identity`.

---

## Facts the engineer needs

- #187 has merged: `transfer_links` target, `link_transfer_ids()`,
  `outcomes.person_id` (decision 0057). Reuse them; do not write a second
  resolver.
- Edges come from existing linkers only: `link_nfl_draft()`,
  `link_combine()`, `link_recruiting()`, `resolve_nfl_outcome()`,
  `transfer_links`. An id a linker nulls adds no edge.
- `game_player_stats` and `play_stats` are lazy (decision 0053): read ids
  with `distinct_values()`, never `x$col`.
- `reused_ids()` only looks at roster spans; slice 1 extends the flag to
  picks (one id on picks more than 7 draft years apart, or two picks in one
  draft: Roquan/Royce Smith 3915189, the two 2005 Derrick Johnsons).
- Measured counts to reproduce (2026-12-03): 13,080 picks; 4,350 nflverse
  slots, all slot-matched, 115 failing the name guard; 259 gsis ids on more
  than one CFBD id in `outcomes`; 7,160 picks with no CFBD id; 23
  `nfl_draft_picks` rows with no gsis id. Re-measure on the parity baseline
  and record any drift in the issue.
- The existing ERD (`R/erd.R`, `R/mod_erd.R`) draws table-level joins; the
  semantic map (Tasks 6 and 10) is a separate view of meaning (classes,
  properties, definitions), and may later absorb the ERD. Read both first.
- No new parquet (D1). The three tables are built in track mode from
  published tables, like `ps_change`.
- No live `nflreadr::load_players()` in person resolution (D2). Measure what
  it would add and report it in the issue only.

---

## Task 0: Scope check (before code)

- [x] Semantic-map criterion added to F26 as criterion 11 (P2 only); the
  `feature-reviewer` pass (2026-12-07, five findings) is applied. The fan
  view is a separate G3 card, F29 (`accepted`).
- [x] **D5, the definition source**: decided (YAML), recorded in the design
  doc section 8.
- [x] `task-reviewer` pass on this plan (2026-12-07, aligned after changes,
  12 findings) applied.

## Task 1: Parity snapshot (shared machinery)

- [x] Tests first, on toy inputs, failing: `parity_snapshot()` and
  `parity_diff()` (in `R/audit.R`) record and compare card figure text and
  tables, every `ok_*` contract result, audit rows, explorer file hashes and
  the `outcomes` row count; the diff reports changed existing rows and lists
  new rows separately.
- [x] Implement the helpers, then `data-raw/parity-snapshot.R --out <path>`
  and `--diff a b`.
- [x] Take the **parity baseline**: from a `git worktree` of `main` at the
  first release with #187 (the branch is not needed), run
  `data-raw/parity-snapshot.R --out before` once the script exists on the
  branch (copy the script into the worktree). Keep the snapshot in a
  gitignored `parity/` directory in the main checkout so it survives branch
  switches. Re-measure the counts under "Facts" and record drift in #190.

## Task 2: Extend the example world

- [x] In `R/examples.R`, add: a transfer split across two CFBD ids (Nix
  pattern) with a `transfer_links` row; a recycled CFBD id on two picks
  far apart; a gsis id name-matched to two unrelated CFBD ids; a pre-2004
  pick with no CFBD id; a slot where the name guard fails.
- [x] The new rows must not change any existing test's expected counts;
  update `test-example-data.R` only for the additions, then run
  `devtools::test()`.

## Task 3: `build_dimension_identifier()` (test first)

New file `R/identity.R`, link stage. Add it to the decision 0056 table and
the AGENTS.md layer list (collected in Task 11).

- [x] Tests (failing first): every id column of every published table except
  `nfl_pbp` / `nfl_participation` appears once per
  `(namespace, identifier_value)`; lazy input via `as_lazy()`; `link_method`
  and `link_function` set per section 6; `reused_identifier` from extended
  `reused_ids()`; `conflicting_link` on the gsis case; nulled links add no
  edge.
  Note: `reused_ids()` itself was not extended. `reused_identifiers()`
  (`R/identity.R`) wraps it and adds the picks rule, so the career and model
  tables and the parity baseline are unchanged.
- [x] Implement: collect `(namespace, value)` nodes, edges from the
  linkers, connected components (igraph or a small union-find in R;
  prefer no new dependency if union-find is under ~30 lines).
  Union-find in `identifier_roots()`, no new dependency.
- [x] Contract `contract_dimension_identifier()`: a component holds two ids
  of one namespace only when rules 2-4 explain it; `(namespace,
  identifier_value)` unique. In `R/contracts.R`; tests in
  `tests/testthat/test-identity.R`.

## Task 4: `build_dimension_person()` (test first)

- [x] Tests: one row per component; `person_key` anchor by namespace
  precedence then lowest value; `name_source` order roster, picks,
  nflverse, recruiting, combine, coaches; `merged_reused_identifier`.
- [x] Implement; no height/weight/hometown.
- [x] Contract `contract_dimension_person()`: exactly one row per component
  of `dimension_identifier`; `person_key` unique and non-null.
- [x] Report the person count in #190. Measure the D2 effect (what live
  `nflreadr::load_players()` would add) once in a scratch script, not
  committed, and report it in #190 only.

## Task 5 (implemented 2026-12-08): `build_fact_draft_selection()` (test first)

- [ ] Tests: one row per pick in the toy world; `sources_agree` FALSE
  exactly on name-guard failures, with `nflverse_selectee_person_key` set
  only then; `side_of_ball` spelled out. A real-data test asserts 13,080
  rows and is skipped when the DuckDB is absent.
- [ ] Contract `contract_fact_draft_selection()`: row count equals picks;
  key `(draft_year, round, pick_in_round)` unique; every
  `selectee_person_key` resolves to `dimension_person`; `side_of_ball` in
  the allowed values.
- [x] Measure how many of the 115 pass `name_variant()` / `nickname_of()`;
  if any, file an F22 issue (no fix here). Measured in #243: 103 pass
  `name_variant()`, 0 pass `nickname_of()` alone, 12 are real disagreements.
  The fix (issue #243, 2026-12-13) added the shared `name_agrees()` guard in
  `R/link.R` — `normalize_name()` agreement or a benign `name_variant()` —
  and `link_nfl_draft()` and `build_fact_draft_selection()` both use it; real
  data now reports 12 `sources_agree == FALSE` (4,338 TRUE, 8,730 `NA`),
  and the toy world gained a variant slot (Josh Hines-Allen / Josh Allen).
- [ ] Record the 1988/1996 gap in `inst/dict/picks.yml` and the new dict.

## Task 6 (implemented 2026-12-08): Semantic model source (before the foreign-key contract)

Built before Task 7 so foreign-key rules have a source to read.

- [ ] **D5: the YAML is the source.** Hand-edited `inst/ontology/model.yml`
  (classes with `definition`, `source`, `parent`; properties with `domain`,
  `range`, `parent`; tables and columns mapped to classes; foreign keys),
  for the three slice-1 tables only. `cfb.ttl` is generated from it from
  slice 2 (`write_ontology_ttl()`), checked by ROBOT; nobody hand-edits
  Turtle.
- [ ] `read_semantic_model()` + `build_semantic_graph()` in a new
  `R/semantic_map.R` (explorer-assets layer): nodes (class, table, column
  group, namespace) and edges (is-a, maps-to, foreign key, links-via), each
  with its definition. Tests on a toy YAML, failing first.
- [ ] `contract_semantic_model()`, scoped to the **three slice-1 tables and
  their relationships** (not every published table; the completeness test
  starts in slice 2): each is declared, every declared foreign key names a
  real column.

## Task 7 (implemented 2026-12-08): Foreign keys, names, renames

- [ ] Failing fixture first: a toy DuckDB with an orphan key must fail.
- [ ] `contract_foreign_keys()` in `R/contracts.R`, wired into
  `contract_gate`: rules are generated from `model.yml`, **and** an
  independent check runs against the actual DuckDB tables: any column
  ending `_key` or `_identifier`, or a join in `data-model.md` example
  queries, with no declared foreign key fails.
- [ ] `inst/ontology/words.txt` and the name-token test
  (`test-ontology-names.R`, failing first on a bad name): every new table
  and column name split on `_` must be a listed word (sourced concepts join
  from slice 2).
- [ ] `inst/ontology/renames.csv` (old table, old column, new table, new
  column, slice) created header-only: slice 1 renames nothing. The Data
  page renders it with an empty-state message.

## Task 8 (implemented 2026-12-08): Old-query test and join keys

- [ ] Freeze the 2026-12-03 `data-model.md` example queries into
  `tests/testthat/fixtures/data-model-queries-2026-12-03.sql`.
  `test-data-model-queries.R` (failing first against a dropped table) runs
  each against `example_duckdb()` and the real DuckDB when present
  (skipped otherwise), asserts each still runs, and that no pre-slice table
  is missing.
- [ ] Rewrite "Join keys & namespaces" in `inst/data-model.md`: a parsable
  person-namespace table checked against `dimension_identifier`; team,
  conference, draft-slot and game keys under their own heading. Tell P2 to
  join through `dimension_identifier` on a source id, not to store
  `person_key`.

## Task 9 (implemented 2026-12-08): Pipeline wiring

- [ ] Targets in `_targets.R`: `dimension_identifier`, `dimension_person`,
  `fact_draft_selection`, each with an `audit_step()` row.
- [ ] Add to the `duckdb_file` table list; `inst/dict/*.yml` for each;
  `inst/data-model.md` entries.
- [ ] Roxygen with `@family`, `@return`, `@param`, `\dontrun{}` examples on
  toy input (`test-examples.R` must pass); `devtools::document()` and commit
  the regenerated `man/`.
- [ ] Target `semantic_map_file` writes `docs`-bound JSON (nodes, edges,
  definitions) via `format = "file"`, so an edit to `model.yml` rebuilds it.
- [ ] State in the PR that slice 1 changes no refresh splice; run the
  splice tests (`splice_seasons()`) unchanged.

## Task 10: Semantic map on the Data page

- [ ] Section "How the data is represented": an OJS force graph (or
  `visNetwork` if OJS is overkill; match the Explorer's stack, decision
  0046), searchable, with a side panel showing a node's definition,
  source, tables and columns. Slice 1 content: person, identifier
  namespaces, draft selection and their links. Later slices add nodes by
  editing `model.yml` only.
- [ ] Accessibility: a plain table of the same definitions under the graph
  (search and screen readers); large fonts per the figure standard.
- [ ] Run `site-personas` on the section (P2).
- [ ] Replace the ERD widget (`data_model_network()`) only once `model.yml`
  covers every table (slice 2); until then the page shows both and says
  which is which. `mod_erd` in the app is untouched.
- [ ] Out of this slice: the completeness test, the `cfb.ttl` diff and
  `write_ontology_ttl()` (slice 2); the F29 fan view.

## Task 11: Verify

- [ ] `CFB2NFL_CALL_LOG=<scratch file> Rscript -e 'targets::tar_make()'` in
  track mode: 0 CFBD calls; contract gate passes.
- [ ] Parity diff against the Task 1 baseline: existing rows identical; new
  rows listed in the issue. The `conflicting_link` difference from
  `outcomes` (rule 3) is recorded, `outcomes` unchanged.
- [ ] `devtools::test()`, `devtools::check()` clean, `check_cards_style()`;
  if any card was touched, re-render it and commit its thumbnail and sidecar
  (criterion 9). Run `air format .` before every commit.
- [ ] Render the site from a plain-path copy; check the Data page map and
  the rename table empty state.

## Task 12: Record and ship

- [ ] Decision 0060: person-resolution rules, the rule 3 `conflicting_link`
  deviation from `outcomes`, `person_key` precedence, before/after counts,
  the 0041 amendment, D1-D3, D5.
- [ ] NEWS entry linking 0060; list any changed `person_key` values (none
  on first release).
- [ ] Update `plans/ontology-data-model.md` status and slice 2 (TTL
  generated from `model.yml`).
- [ ] Docs checklist: decision 0056 table (`R/identity.R`,
  `R/semantic_map.R`), AGENTS.md layer list and Data table rows,
  `inst/data-model.md`, dicts, `man/` regenerated.
- [ ] `task-reviewer` on the branch diff against F26; address findings.
- [ ] PR (`feat(data): one person and identifier table plus one
  draft-selection table (F26 slice 1)`), CI green (the site build must not
  fail on the unpublished DuckDB: slice 1 adds no parquet), squash-merge.
- [ ] After merge: build the DuckDB from the published tables, then
  `piggyback::pb_upload("data/cfb2nfl.duckdb", tag = "data-latest",
  overwrite = TRUE)`, and dispatch `site.yaml` with the `gh` R package.
- [ ] Tick #190 in F26's task list (`sync_feature_tasks()`).
