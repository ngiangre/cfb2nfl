# F26 slice 6: one assessment table (#195)

Plan for issue #195 (feature F26, criteria 1, 2, 3, 4, 5, 6, 9, 10). The
design rationale lives in decision 0068 (stub below; ratify with the first
PR); this file is the work plan. Follows the slice-1 recipe for derived
tables (decision 0060) and the naming precedents of 0066/0067.

## What ships

One table, `fact_assessment`, long — one row per assessed value — pooling
the assessment content of `recruiting`, `combine` and the `preDraft*`
columns of `picks` (ontology plan §4, row 152):

| Source | Rows in | Evaluator | Assessment year | Measures | Epoch |
|---|---|---|---|---|---|
| `recruiting` | 37,163 (deduped one row per athlete, 0013) | `recruiting_industry` | `hs_class` | `stars`, `rating`, `national_rank` | `pre_enrollment` |
| `combine` | 5,106 of 5,710 (matched rows only) | `nfl_scouting_combine` | `season` | `height`, `weight`, `forty`, `bench`, `vertical`, `broad_jump`, `cone`, `shuttle` | `pre_draft` |
| `picks` | up to 13,080 (non-NA values only: 4,865–5,640) | `college_football_data` | `year` | `pre_draft_ranking`, `pre_draft_position_ranking`, `pre_draft_grade` | `pre_draft` |

| Column | Meaning |
|---|---|
| `identifier_namespace` / `identifier_value` | the assessed person's source id (see Identity below) |
| `evaluator` | who produced the value (source-derived text until slice 7's `dimension_concept`) |
| `assessment_year` | the calendar year the assessment is about (class year, combine year, draft year) |
| `measure` | snake-cased measure name (0067 naming style) |
| `value` | the numeric value (rankings integer, times/grades double; one column, units named by `measure`) |
| `epoch` | `pre_enrollment` or `pre_draft` — the timing boundary is data |

**The three sources stay raw published tables this slice.** `picks` is
already read by `fact_draft_selection` (slice 1); `combine` keeps its 604
`unmatched` rows (no CFBD athlete id, decision 0043) plus `pfr_id`/
`cfb_id`/draft-slot copies that exist nowhere else; `recruiting` keeps its
name-guard inputs (`recruit_name`, `recruit_position`) and `committed_to`
— none of which are assessments, so no faithful compatibility view can
rebuild them from a values-only fact. Their retirement is slice 10's
cleanup, which will first have to settle where the guard and commitment
context lives. No compatibility views and no consumer migration in this
slice: every `R/` reader of the three sources is unchanged.

## Identity decision (decision 0068, amends ontology plan §4)

`fact_assessment` carries **source identifiers, not `person_key`** — the
plan's literal key `(person_key, evaluator, year, measure)` is amended, for
the same reasons as decision 0067: the recruiting feed is season-spliced
in-season (0034) and must not depend on the track-mode identity build, and
`person_key` shifts when `transfer_links` grows. People resolve through
`dimension_identifier`.

- Recruiting ids are the **untrusted `college_football_data_recruit`
  namespace** (decision 0013): the rows keep exactly the id the source
  recorded; the name guard lives in `link_recruiting()` (already feeding
  `dimension_identifier`), not in the fact.
- Combine rows whose `athlete_id` is `unmatched` are **left out of the
  fact** — no identifier, no guessed link: a name/school fallback key would
  manufacture false matches. The rows stay on the `combine` raw source.
- The grain key is `(identifier_namespace, identifier_value, evaluator,
  assessment_year, measure)`.

## Derived, in track mode (like slice 1)

The table is built in track mode from the cleaned sources — no ingest
change, no splice change, no refresh-mode target. The recruiting splice
keeps updating `recruiting.parquet`; `fact_assessment` rebuilds from the
published file on the next track-mode build, so the splice risk the issue
flags reduces to a verification that the re-dedupe still holds
(`contract_recruiting` already checks it).

## Work items

1. **Plan + decision docs (first PR):** this file, decision 0068, baseline
   parity snapshot `parity/before-slice6.rds` from clean `main`.
2. **Builder file `R/assessments.R`** (decision 0056 layer entry + table
   entry): `build_fact_assessment()` reading the cleaned `recruiting`,
   `combine` and `picks`. Ingest/clean unchanged.
3. **`_targets.R`:** `fact_assessment` derived target (in-memory, both
   modes), `build_duckdb()` table list, audit step (sources → build),
   `season_coverage` untouched.
4. **Contracts (`R/contracts.R`):** `contract_fact_assessment()` — grain
   uniqueness, measure vocabulary per evaluator, epoch per measure
   (`stars/rating/national_rank` → `pre_enrollment`; combine + preDraft →
   `pre_draft`), star range 2–5, rating range, row-count ties to the
   sources (sum of non-NA measure values), no identifier-less rows; wired
   into `contract_gate`.
5. **Timing:** the `epoch` column makes the in-career/pre-draft boundary
   data on the table itself. No feature reads `fact_assessment` yet, so
   `features.yml` and `contract_timing()` need no change this slice; when a
   feature first reads recruiting measures it declares epoch
   `pre_enrollment`, and pre-draft measures stay off the model path by the
   existing table-input rule until the timing gate grows an epoch check.
6. **Ontology + dicts:** `inst/dict/fact_assessment.yml`; `model.yml`
   tables/columns/fks (identifiers → `dimension_identifier`); regenerate
   `cfb.ttl`; extend `renames.csv`/`words.txt`.
7. **Tests:** `test-assessments.R` (grain, epoch tagging, matched-only
   combine, dedupe parity vs `clean_recruiting_duplicates()`); update the
   contracts/examples tests that enumerate tables.
8. **Docs:** `inst/data-model.md` row + join notes; AGENTS.md table row +
   gotcha (source ids, untrusted recruit namespace, epoch column, sources
   stay raw); NEWS.md; man page with a `\dontrun{}` example on toy inputs
   (extend `R/examples.R` if the world lacks combine shapes).
9. **Verification (offline, 0 CFBD calls):** track-mode `tar_make()` clean;
   parity diff with every difference pre-declared (one added table, nothing
   else changes); `devtools::check()` + testthat green; `air format .`;
   touched cards' thumbnails re-rendered with current sidecars (none should
   change — no card reads the new table yet); `CFB2NFL_CALL_LOG` count
   unchanged (0 calls). Publish (refresh + `pb_upload`) before merge so
   track-mode CI/site builds find the new file.

## Risks

- **Combine loss is bounded and declared:** 604 of 5,710 combine rows
  (10.6%) carry no identifier and stay off the fact; the dict records the
  count, and `combine` remains published with them.
- **`preDraft*` coverage is sparse** (absent before ~2004 like
  `collegeAthleteId`; 4,865–5,640 non-NA values of 13,080 picks); row
  counts are driven by non-NA values, not pick counts.
- **Sources stay raw**, so the redundancy the ontology plan targets
  persists one more slice; decision 0068 records why.
- Small diff (~one R file, no consumer migration) — one branch, sequential
  commits, squash-merge after CI + parity.

## Process

Slice-5 pattern: PR 1 = plan + decision + baseline snapshot; PR 2 =
implementation with the issue's checklist ticked as work completes,
`sync_feature_tasks()` updated, feature-reviewer/task-reviewer run before
merge.
