# Plan: F26 slice 1 finish (#190 tasks 5–12), then slice 9 (#198) with the full rename

## Context

- Slice 1 tasks 0–4 are already merged (`R/identity.R` has `build_dimension_identifier()` /
  `build_dimension_person()` + both contracts and 29 tests), but **nothing is wired into
  `_targets.R`**, `inst/ontology/` does not exist, and `build_fact_draft_selection()` is missing.
- Known blocker: `contract_dimension_identifier()` fails on real data (66 rows / 34 persons in
  `unexplained_multi`, mostly Sports Reference id variance and name variants). Wiring it into the
  gate without resolving this aborts `tar_make()`.
- The parity baseline `parity/before.rds` (taken at 9b83363) predates #238/#239's outcomes
  republish, so a fresh baseline must be taken before any diff.
- Slice 9 scope chosen by the user: **full rename** of `outcomes` columns/codes per #162 comment 2,
  behind **DuckDB compatibility views** (removed by slice 10), and slice 9 runs **after slice 1**
  so `person_key` exists.
- `fit_draft_model()` reads `model_table$drafted` (placeholder rate) — the only label read today;
  its `features` list also includes the four label columns.

## Branch / bookkeeping (both phases)

- Branch `feat/f26-slice1` off `origin/main`, then `feat/f26-slice9` (or one branch, sliced PRs).
- Merge PR #242 (fix/check-notes) first — it is the check-note tidy-up already open.
- Retake the parity baseline on main after #242: `Rscript data-raw/parity-snapshot.R --out
  parity/before.rds` after a track-mode `tar_make()`.

## Phase A — finish slice 1 (#190, tasks 5–12)

1. **`build_fact_draft_selection()`** (new, `R/identity.R`):
   - 13,080 rows, one per pick slot; columns per plan §6 (`draft_year`, `round`,
     `pick_in_round`, `overall_pick`, `selectee_person_key`, `nflverse_selectee_person_key`,
     `sources_agree`, `national_football_league_club`, `college_team`, `position`,
     `side_of_ball`, `age_at_draft`).
   - Selectee fallback: CFBD athlete → gsis → CFBD NFL athlete (`nflAthleteId`) → pfr →
     Sports Reference; redoes the slot join (`link_nfl_draft()` drops `nfl_name`, so it cannot
     separate guard-fail from no-slot).
   - `sources_agree = FALSE` exactly on the 115 name-guard failures; the nflverse person stays a
     separate row. Measure how many of the 115 pass `name_variant()`/`nickname_of()` (report;
     any that do go to an F22 issue). Record the 1988/1996 CFBD gap in `inst/dict/picks.yml`.
   - Key: `(draft_year, round, pick_in_round)` (plan §6's §4 key `(draft_year, overall_pick)` is
     inconsistent — flag in the plan/decision, use the Task 5 key). `picks.playerId` and
     `picks.drafted` are left out.
   - `contract_fact_draft_selection()` (row count == picks, key unique, selectee resolves to a
     person, `side_of_ball` in set).
2. **Resolve the 34-person `unexplained_multi` failure** before wiring the gate: classify the 66
   rows (Sports Reference id variance, name variants, coach ids); either add the missing edges
   per rule 1/3 or document accepted cases in the contract. Record counts in decision 0060.
3. **`inst/ontology/model.yml`** (hand-edited, D5) + `R/semantic_map.R` (`read_semantic_model()`,
   `build_semantic_graph()`) + `contract_semantic_model()` covering the three dimension/fact
   tables.
4. **`contract_foreign_keys()`** (`R/contracts.R`): rules from `model.yml` plus an independent
   DuckDB scan (any `*_key`/`*_identifier` column, or any join in a `data-model.md` example query,
   with no declared foreign key fails). Wire into `contract_gate`.
5. **`inst/ontology/words.txt`** + `test-ontology-names.R`; **`renames.csv`** header-only with an
   empty-state message on the Data page.
6. **Example queries**: freeze `tests/testthat/fixtures/data-model-queries-2026-12-03.sql`,
   `test-data-model-queries.R` (against `example_duckdb()` and the real DuckDB); rewrite the
   "Join keys & namespaces" section of `inst/data-model.md` as a parsed person-namespace table
   (team/conference/slot/game keys under their own heading).
7. **Wire the pipeline**: targets `dimension_identifier`, `dimension_person`,
   `fact_draft_selection`, `semantic_map_file` (with `audit_step` rows), add the three tables to
   `duckdb_file`, dicts (`inst/dict/dimension_*.yml`, `fact_draft_selection.yml`),
   `data-model.md`, roxygen `@family link` / semantic families. Contracts into the gate.
8. **Data page**: semantic-map section (OJS or visNetwork) + accessible table; ERD widget stays
   until slice 2. `R/mod_querychat.R:42` still advertises the removed `player_season_inputs` view —
   fix while there.
9. **Verify**: 0 CFBD calls; parity diff vs the fresh baseline (existing rows identical,
   additions listed); `devtools::test()`; `air format .`; `R CMD check` clean.
10. **Docs/ship**: decision 0060 (person resolution, 0041 amendment D1–D3, the §4/§6 key
    inconsistency); NEWS; PR; after merge `pb_upload` the DuckDB and re-dispatch `site.yaml`.

## Phase B — slice 9 (#198)

1. **Parity baseline** retaken after slice 1 merges.
2. **`person_season`** target: `outcomes_backbone()` under the new name, same grain and row count,
   plus the eligibility-clock columns currently computed inside `build_outcomes()`
   (`hs_grad_year`…, `draft_eligible`, `eligible_season_index`), keyed with a `person_key`
   column resolved through `dimension_identifier` (id precedence per plan §6; `person_id` stays).
   `outcomes` becomes `person_season` + the label columns (still one published parquet).
3. **`player_season_changes`**: rename of `ps_change` **without** `draft_year`/`draft_round`/
   `draft_overall`/`drafted`; plus #162's column renames (`prev_*`→`previous_*`,
   `coach_id`→`coach_identifier`, `hc_changed`→`head_coach_changed`,
   `conference_coach`→`coach_conference`, `srs`→`simple_rating_system`, `sp_*`→`sp_plus_*`;
   `draft_overall_pick` moves to `outcomes`). Move `link_drafted()` **off** the `ps_pop` chain so
   `tar_network()` upstream of `model_table` no longer sees `picks` (build_outcomes only uses
   playerId/player/season/team from ps_pop, so this is safe).
4. **Labels out of feature tables**: `build_model_table()` reads `player_season_changes`
   (renamed) and no longer carries label columns; labels are joined from `outcomes` at fit time.
   `fit_draft_model()`'s `draft_rate` reads `outcomes` (or is dropped — placeholder stays a stub).
5. **Full `outcomes` renames** per #162 comment 2 (column list in the report: 15 renamed columns +
   9 outcome labels; coded values `drafted_r1`→`drafted_round_1`, `r2_3`→`rounds_2_to_3`,
   `signed_udfa`→`signed_undrafted_free_agent`, `exhausted_undrafted`→
   `final_roster_season_without_national_football_league_entry`, etc.). Consumer surface: ~47
   files touch `outcome_*_d`, 18 touch `ps_change`, ~13 the hs/entry columns, 7 read
   `outcomes.gsis_id`. Update all of R/, `_targets.R`, tests, cards, explorer/app modules,
   `data-raw/refresh-outcomes.R`.
6. **Compatibility views**: `build_duckdb()` creates DuckDB views under the old table/column
   names over the renamed tables (generated from `renames.csv`); amend `test-duckdb.R`'s
   no-views assertion to allow exactly these views. Lifetime one release (removed by #199).
   Parquet readers are not covered — every in-repo parquet consumer of the old names is updated
   in the same PR.
7. **`inst/ontology/features.yml`**: feature and label definitions (code = column name, inputs,
   epoch, window, builder), wide format per plan §5; extend the dictionary checks
   (`test-dict-derived.R`) to validate it.
8. **`contract_timing()`** (`R/contracts.R`, pointblank pattern + gate entry):
   - every `model_table` feature column's `features.yml` entry has an epoch; no feature reads data
     after its season or from any NFL/combine table (checked via `tar_network()` edges — new
     ground, precedent only in `test-nfl-leakage.R`);
   - no label column exists in `model_table`;
   - labels are built only from data after season s;
   - open outcome windows stay `outcome_observed_*`-censored.
9. **Refresh/publish**: `outcomes` and `player_season_changes` schema changes are derived-table
   republishes — `Rscript data-raw/refresh-outcomes.R --yes --publish` (0 CFBD calls, roster
   already published). `splice_seasons()` is not on this path. Update its `summ()` for the new
   names. After merge: `pb_upload`, re-dispatch `site.yaml`.
10. **Verify**: parity diff (existing rows identical except the listed rename exceptions, new
    `person_season` facts added); full test suite; cards re-rendered with committed thumbnails;
    `check_cards_style()`; `R CMD check`; dict/DuckDB/`data-model.md`/audit rows/AGENTS.md/NEWS
    updated.

## Risks / open questions

- **Unexplained_multi (34 persons)** may not be fully resolvable without new edges; decision 0060
  documents the outcome and the contract is adjusted accordingly.
- **Views vs decision 0041**: `test-duckdb.R` asserts no views; slice 9 amends it and decision
  0060 records the 0041 amendment. Parquet readers cannot be viewed over — all are updated in-PR.
- **The verbose `gsis_id` rename** (`national_football_league_game_stats_and_info_service_identifier`)
  is what #162 comment 2 specifies; flagging it as deliberate per the issue rather than silently
  shortening it — surface to the user at PR review if it looks unintended.
- **Scope**: slice 9's full rename touches ~60 files. If the session runs long, Phase A lands
  first as its own PR and slice 9 continues in the next session.
