# 0069 — One concept table for every coded value

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

F26 slice 7 (issue #196). The data model carried three vocabulary tables
(`play_types`, `play_stat_types`, `stat_taxonomy`) plus coded values defined
only in code or dictionaries: conference-tier labels, the harmonized position
codes, the membership roles, and the NFL roster statuses. A researcher
querying through the semantic layer had to know which of four places a
code's meaning lived. Slice 2's `model.yml` had already captured the roster
statuses as concepts with sourced definitions; the published data did not.

## Decision

`dimension_concept` (DuckDB-only, built in track mode by
`build_dimension_concept()` in `R/concepts.R`) holds one row per coded value,
keyed `(scheme, code)`, with `notation`, `label`, `broader`, `definition`
and `source`. Schemes:

- `college_football_data_play_type`, `college_football_data_play_statistic_type`
  — the CFBD ids as text, labels from the sources.
- `season_statistic` — the stat taxonomy, `code` = `statistic_category_statistic`,
  `notation` = the CFBD `statType`, `broader` = the statistic's phase.
- `statistic_phase` — offense / defense / special teams, so `broader`
  resolves inside the table.
- `conference_tier`, `position_group`, `position_code`, `membership_role`
  — the static vocabularies the pipeline defines.
- `national_football_league_roster_status` — the nflverse roster-status
  dictionary, labels quoted from it.

The `stat_taxonomy` label fixes ride along: "QB hurries" → "Quarterback
hurries" and "(yds)" → "(yards)" in `inst/extdata/stat_taxonomy.csv`, which
propagate through `stat_taxonomy()` to every consumer; the one card whose
figure text changes (`card-stats-recorded-by-position`) re-renders with a
fresh thumbnail and is the slice's listed parity exception.

Alternatives not picked: making the three CFBD taxonomy tables compatibility
views over `dimension_concept` now (rejected — the per-game play-stats
splice reads `play_stat_types` and the `play_stats` compatibility view joins
it; the tables keep their published form for one release and slice 10
retires them), and declaring foreign keys from the play facts into
`dimension_concept` (rejected — the facts store integer ids, the codes are
text, and `(scheme, code)` is not stored beside them, so a bare-code FK
would be ambiguous across schemes; the play-type id's resolution is
documented in `model.yml` instead).

## Hypotheses / expectations

- The parity diff shows no changed facts beyond the re-rendered card's
  figure text and the slice's own audit/contract rows.
- No CFBD calls: the build is track mode throughout.

## Consequences

- Every coded value a reader meets now has one spelled-out label and a
  sourced definition in the bundle.
- Slice 10 retires `play_types`, `play_stat_types` and `stat_taxonomy` (and
  the `statistic_player_play → play_stat_types` foreign key moves to the
  concept table's scheme).
- `stat_taxonomy()` stays the analysis-facing lookup (phase and `kind` are
  properties of how a statistic is used, not of the vocabulary entry), so
  the CSV remains package data.

## Outcome / what we learned

Parity diff (2026-12-12): 0 changed facts, 2 added — the slice's own
`ok_dimension_concept` contract row and the `build_dimension_concept` audit
row. The re-rendered card (`card-stats-recorded-by-position`) carries the
fixed labels in its page HTML; its committed thumbnails and sidecar are
byte-identical, because the tile figure does not print the changed labels
and the sidecar hashes code, not data. CFBD calls: 0.

One trap worth recording: targets does not watch `inst/extdata/
stat_taxonomy.csv` (or `model.yml`), so the first build shipped a stale
`stat_taxonomy_tbl` and `cfb.ttl`; both needed manual `tar_invalidate()`
before the DuckDB and the card picked up the changes. Until a file watcher
exists, renaming or redefining package data requires invalidating its
target by hand.
