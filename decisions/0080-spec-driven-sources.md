# 0080 — Spec-driven sources with S3 provider dispatch (F30, #274)

- **Status:** Proposed
- **Date:** 2026-12-26

## Context

F30 slice 3 (#274) targets the copy-pasted source layer. Each published
source table has its own `ingest_*()` (R/ingest.R), `clean_*()` (R/clean.R),
`contract_*()` (R/contracts.R, 6,150 lines) and a hand-written block of
`raw_*` / `*_file` / reader / `ok_*` targets in `_targets.R` (2,751 lines).
Adding a source touches five or more places, and most of the per-table code
restates what `inst/dict/*.yml` already records (columns, types, keys).
Contracts cost about 7 minutes of the 38 m 27 s track-mode build
(plans/refactor-baseline.md).

F30 asks that new sources be added by adding a row to a spec, that functions
be pipeable (data first, then config) and pure where possible, and that
decisions 0017/0018 (parquet == DuckDB == dict), 0023 (contract gate), 0034
and 0045 (season and per-game splicing), 0053 (lazy tables) and C2 (no CFBD
calls during the refactor) keep holding.

We considered three dispatch designs: one S3 class per table, classes per
provider, and classes per provider plus shape (season-keyed, chunked, lazy).

## Decision

**1. A validated source spec.** `inst/sources.yml` holds one entry per
source: name, provider, endpoint or loader, params, `season_keyed`, `lazy`,
path, dict, and optional named hooks. `new_source_spec()` builds a
`cfb2nfl_source` object and `validate_source_spec()` checks it with classed
`cli_abort()` errors.

**2. S3 dispatch on provider only.** The spec's class vector is
`c("cfb2nfl_source_<provider>", "cfb2nfl_source")`. The generic
`ingest_source(spec, seasons)` has a `cfbd` method (through `cfbd_get()`, with
its retries and pacing) and an `nflverse` method. These are the only S3
methods in the source layer.

**3. Plain functions for clean and contract.** `clean_source(data, spec)` and
`contract_schema(data, spec)` read the spec and dict and behave the same for
every provider. Bespoke rules (roster weight range, pre-enrollment drops, the
recruiting name guard) are named hooks stored in the spec. Cross-table rules
stay as a short list of hand-written semantic contracts.

**4. A target factory.** `tar_source_table(spec)` builds each table's
targets and is mapped over the spec table with `tar_map()`. The `/games`
family, plays and the multi-table membership and game-fact assets keep their
custom targets in this slice. They get spec rows for dict and contract only.

**Not chosen:**

- **A class per table.** This would keep one method per table (the current
  function count with dispatch added), hide control flow, and duplicate the
  dict.
- **Shape classes.** These are deferred until two or more tables share
  behavior that a spec field cannot express.

The rationale follows Advanced R, 2nd edition (https://adv-r.hadley.nz),
chapters on OOP (oo.html), functional programming (fp.html), S3 (s3.html),
trade-offs (oo-tradeoffs.html) and performance (perf-improve.html). The book
recommends a functional style by default and OOP for polymorphism. It also
recommends S3 with a constructor and validator over S4 or R6, and shallow
hierarchies. At this scale, dispatch cost is negligible.

## Hypotheses / expectations

- Roughly 25 to 30 `ingest_*` and `clean_*` functions and about 25 per-table
  contracts are replaced by three generic functions, one factory, one spec
  file and a handful of hooks.
- `R/contracts.R` falls toward half its size, `_targets.R` shrinks
  substantially, and the `ok_*` targets collapse into factory targets.
- Contract time drops below the 7-minute baseline.
- A new whole-table or season-keyed source needs only a spec row and a dict
  file.
- Published parquet hashes and contract pass/fail match the pre-slice
  oracle. Any diff is reviewed.

## Consequences

- The dict files become load-bearing for contracts. The completeness test is
  extended to check the `key:` and `range:` fields.
- The replaced functions, their man pages, tests and targets are deleted
  outright, with no shims (F30).
- Target names produced by the factory must match the current names, so
  downstream targets and cards are unaffected.
- Testing CFBD ingest needs mocked `cfbd_get()` (`local_mocked_bindings()`),
  with a call-count test per spec as a budget guard.
- Decision 0056's file table gains `R/sources.R`.

## Outcome / what we learned

_Filled in later._
