# 0068 — Assessment facts carry source identifiers, not person keys

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

F26 slice 6 (issue #195) replaces the assessment content of `recruiting`,
`combine` and `picks.preDraft*` with one `fact_assessment` table. The
ratified ontology plan
([plans/ontology-data-model.md](https://github.com/ngiangre/cfb2nfl/blob/main/plans/ontology-data-model.md),
§4) keys it on `person_key`. But decision 0067 already amended the plan's
§4 keys for the statistic tables, for the same structural reason: facts the
refresh splices rewrite must not depend on the track-mode identity build,
and `person_key` values shift whenever `transfer_links` grows. The
recruiting feed is one of the season-keyed ingests the 0034 splice
rewrites in season, and its `athleteId` is an untrusted namespace anyway
(decision 0013).

## Decision

`fact_assessment` carries `(identifier_namespace, identifier_value)` pairs,
like the membership and game facts (decisions 0065/0066); joins to people
go through `dimension_identifier`. Recruiting rows use the
`college_football_data_recruit` namespace; combine rows use the shared
athlete namespace, with `unmatched` rows (decision 0043; 604 of 5,710)
**left out of the fact** — no identifier, no guessed link: a name/school
fallback key would manufacture false matches. Those rows stay on the
`combine` raw source, which remains published like `picks`. Each row
carries an `epoch` column (`pre_enrollment` / `pre_draft`) so the
in-career/pre-draft boundary `contract_timing()` reads is data, not a
table-name rule. Alternatives not picked: resolving `person_key` at build
time (couples the splice to identity, rejected in 0067); a name/school
fallback key for unmatched rows (guesses a link the pipeline deliberately
does not make).

## Hypotheses / expectations

- The recruiting splice keeps working with no identity dependency, and
  `CFB2NFL_CALL_LOG` counts are unchanged (0 for the track-mode build).
- `dimension_identifier` already covers the recruit and athlete namespaces,
  so no new identity machinery is needed.

## Consequences

- Slice 7's `dimension_concept` will take over the `evaluator`/`measure`
  vocabularies; until then they are source-derived text.
- The grain key is simply
  `(identifier_namespace, identifier_value, evaluator, assessment_year,
  measure)` — no identifier-less rows means no fallback columns in the key.
  Combine assessments for unmatched athletes remain source-only until a
  better link exists.
- The three sources (`recruiting`, `combine`, `picks`) stay raw published
  tables this slice: no faithful compatibility view can rebuild their
  non-assessment context (`recruiting`'s name-guard inputs and
  `committed_to`; `combine`'s pfr/cfb ids and unmatched rows), so no
  consumer migration is needed. Their retirement is slice 10's cleanup.
- The fact is a track-mode derived table (the slice-1 recipe): the
  recruiting splice keeps updating `recruiting.parquet` and the fact
  rebuilds from the published file.

## Outcome / what we learned

_Filled in later._
