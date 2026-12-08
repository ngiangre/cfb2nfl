# 0062 — Spell out column names and the person-season unit

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

F26 slice 1 (decision 0060) landed the semantic model over tables whose
column names carry abbreviations that mean different things per source —
`outcome_*_d`, `hs_grad_year`, `sp_plus`, `ps_change` — and a modeling unit
(`model_table`) whose grain was implicit. Issue #162 comment 2 specified the
renames; the constraint is one release of compatibility: the published
DuckDB is a public interface (Explorer queries, cards, `reference` pages),
so renames break downstream readers unless old names stay readable.

## Decision

1. **Rename abbreviations to spelled-out names** across `R/`, tests,
   vignettes, dicts and the ontology, per the #162 comment-2 map:
   `outcome_*_d` → `outcome_*_next_draft`,
   `outcome_nfl_entry_*` → `outcome_national_football_league_entry_*`,
   `years_since_hs` → `years_since_high_school_graduation`,
   `person_id` → `person_identifier`,
   coded values (`r1` → `round_1`, `udfa` → `undrafted_free_agent`,
   `exhausted_undrafted` → `final_roster_season_without_national_football_league_entry`),
   and the `ps_change` table → `player_season_changes` with
   `srs` → `simple_rating_system`, `hc_changed` → `head_coach_changed`,
   `prev_*` → `previous_*`, `coach_id` → `coach_identifier`.
   Two sourced proper nouns keep their abbreviations: `gsis_id`
   (NFL Games & Stats Identification System) and the `sp_plus_*` family
   (Bill Connelly's SP+). Source-column names are not renamed — `playerId`
   stays everywhere because it is CFBD's name.
2. **Name the unit `person_season`** (new outcomes-stage table, built by
   `build_person_season(outcomes, dimension_identifier)`): the model-table
   backbone at person grain, with `person_key` resolved from the identity
   dimension. `model_table` remains the feature-carrying table built on it.
3. **Compatibility views, one release.** `build_duckdb()` creates one
   read-only view per renamed table (`ps_change` over
   `player_season_changes`) selecting all columns with the old names
   aliased, driven by `inst/ontology/renames.csv`. Views are dropped in the
   next data-model slice (F26 slice 10, issue #199); downstream readers get
   one release to move. Views over a *renamed table* work; renames *within*
   `outcomes` (whose name did not change) cannot be viewed, so they ship
   without a view — those columns are used only downstream of this repo's
   own pipeline.
4. **Feature/label metadata moves into the ontology.**
   `inst/ontology/features.yml` declares every `model_table` column with its
   input tables, epoch (`pre_enrollment` / `in_career` / `label`) and
   window (`season` / `previous` / `after_season`). The new
   `contract_timing()` checks it against the built table: undeclared
   feature columns, label columns leaked into `model_table`, forbidden
   input sources on the feature side (combine, all `nfl_*`), non-outcome-side
   label inputs, and un-censored labels on open outcome windows.
   `labels` declare only the tables the label *value* comes from — the
   roster/stat backbone that scopes the population is not a label input.

Alternatives not picked: keep abbreviations (rejected — the semantic model
is the public contract, ambiguous names defeat it); keep `person_id`
(rejected — it collides conceptually with the recycled CFBD athlete id);
permanently support both names via views (rejected — two names per concept
forever).

## Hypotheses / expectations

- The parity snapshot before/after shows no changed values on existing
  rows; renames are metadata, not logic.
- The compatibility view keeps every existing consumer reading without
  edits for one release.

## Consequences

- The published `outcomes` and `player_season_changes` schemas change;
  `data-current.yaml` republishes them and `site.yaml` re-renders.
- A new column on `model_table` now fails `ok_timing` unless declared in
  `features.yml` — feature additions get slower but stay auditable.
- Slice 10 (issue #199) deletes `renames.csv`, the views, and the
  `ps_change` dict alias.

## Outcome / what we learned

_Filled in later._
