# F26 slice 7: one concept table for every coded value

Issue #196. Plan distilled from `plans/ontology-data-model.md` §7 and the
slice 5/6 workflow; implemented 2026-12-12.

## Scope

- `dimension_concept` (DuckDB-only, `R/concepts.R`,
  `build_dimension_concept()`): one row per `(scheme, code)` with
  `notation`, `label`, `broader`, `definition`, `source`. Schemes:
  CFBD play types, CFBD play-stat types, season statistics (phase as
  `broader`), statistic phases, conference tiers, position groups, raw
  position codes, membership roles, NFL roster statuses (nflverse
  dictionary; observed-but-undocumented `E01` unlabeled by design).
- Label fixes in `inst/extdata/stat_taxonomy.csv` ("Quarterback hurries",
  "(yards)"); parity exception: `card-stats-recorded-by-position`
  re-rendered with fresh thumbnails.
- Contract `contract_dimension_concept()` in the `contract_gate`; audit
  step; dict `inst/dict/dimension_concept.yml`; `model.yml` table, column
  and property entries; `cfb.ttl` regenerated; `data-model.md`, AGENTS.md
  (data table, 0056 list, decision pointer), NEWS, decision 0069.
- The three replaced vocabularies keep their published form for one
  release; slice 10 retires them (and moves the
  `statistic_player_play → play_stat_types` foreign key).

## Out of scope

- Migrating the analysis-facing consumers off `stat_taxonomy()` (the CSV
  stays package data; phase and `kind` are use properties).
- Compatibility views for the old names (no rename happened; the tables
  simply retire in slice 10).

## Checklist (issue #196)

- [x] Parity snapshot before/after (`parity/before-slice7.rds`); diff
      checked with the card-text exception pre-declared
- [x] `CFB2NFL_CALL_LOG` build shows the expected CFBD call count (0 — the
      log file is only created on calls, and it was never created; track
      mode throughout)
- [x] dict, `data-model.md`, audit rows, contracts in `contract_gate`,
      tests, runnable examples, AGENTS.md, NEWS
