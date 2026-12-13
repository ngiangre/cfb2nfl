# 0060 — Person resolution, the semantic model source, and the 0041 amendment

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

F26 slice 1 (#190) needed one place that says who a published id belongs to.
Today a P2 reader must know which of seven id namespaces each table uses and
which `link_*()` function bridges them; the pipeline carries that knowledge
function by function, with no person-level record. Slice 1 introduces
`dimension_identifier` (one row per published identifier, resolved to a
person), `dimension_person` (one row per person) and `fact_draft_selection`
(one row per draft slot with its selectee resolved), plus the semantic-model
machinery later slices reuse. It changes no raw published table and no
refresh splice.

## Decision

1. **Person resolution is connected components.** Ids are nodes and links
   are edges; each component is one person, named by its anchor id
   (`person_key` = `"<namespace>:<value>"`, namespace precedence CFBD
   athlete → gsis → pfr → Sports Reference → CFBD NFL athlete → recruit →
   coach, then the lowest value). Edges come only from rows and linkers
   already in the published tables (rule 1); `transfer_links` is the only
   same-namespace exception (rule 2); a gsis id claimed for several CFBD ids
   that `transfer_links` does not join adds no edges and everyone involved is
   flagged `conflicting_link` — a deliberate difference from `outcomes`,
   which attaches the gsis id (rule 3); recycled CFBD ids merge and are
   flagged (rule 4, decision 0022).
2. **Counted exceptions in the identifier contract** (2026-12-08): the
   contract accepts a person holding two ids of one namespace when
   - every id of that `(person, namespace)` pair joined through a row that
     shares another of the person's identifiers (**source variant** — the
     Sports Reference slug the combine source records differs from the slug
     the draft-picks source records, e.g. `jj-watt-1`/`jj-watt-2`; 19
     persons), or
   - every id is a non-positive CFBD athlete id (**placeholder** — CFBD
     placeholder rows, 2 persons), or
   - the person holds two athlete ids joined only through a name-guarded
     match outside the transfer fold (**source split** — 13 persons, e.g.
     roster "Trenton Robinson" vs pick "Trent Robinson"). These are CFBD
     split ids `link_transfer_ids()` did not fold; the fix belongs to a
     name-variant fold (issues #243, #244) and the exception is removed then.
3. **The semantic model's source is `inst/ontology/model.yml`** (D5):
   hand-edited classes, definitions, properties, table/column mappings and
   foreign keys. `cfb.ttl` (slice 2), the semantic map and
   `contract_foreign_keys()` are generated from it; nobody hand-edits
   Turtle.
4. **The 0041 amendment:** in F26, a table joins the DuckDB bundle because
   the model needs it, not because a second card asks for it (slice 1's
   three tables are bundled without a parquet, D1). Compatibility views for
   renamed tables (slice 9) are additionally allowed in the bundle, one
   release, then removed (D4).
5. **`fact_draft_selection` details:** one row per CFBD pick (13,080);
   `sources_agree` is FALSE exactly on the 115 slots where the slot join's
   name guard fails (103 of the 115 pass `name_variant()` — filed as #243,
   no fix here); `selectee_person_key` resolves through the fallback chain
   CFBD athlete → gsis → CFBD NFL athlete → pfr → Sports Reference, and on
   real data every row resolves. The 1988 and 1996 drafts are absent from
   the CFBD feed; the gap is recorded in `inst/dict/picks.yml` and the new
   dict.

## Hypotheses / expectations

- Joining through `dimension_identifier` removes the "which namespace is
  this column?" class of join error; `contract_foreign_keys()` keeps any
  new `_key`/`_identifier` column from escaping the model.
- The counted exceptions shrink to zero as the name-variant fold lands; if
  they grow instead, the identity rules are wrong.

## Consequences

- `test-duckdb.R`'s no-views assertion stays true for slice 1 (no views
  yet); slice 9 amends it for compatibility views.
- Slice 2 must map slice 1's tables in `model.yml` before generating
  `cfb.ttl`.
- The parity baseline moves: three new tables, new contract and audit rows.

## Outcome / what we learned

- The name-variant fold landed (#243, #244). #243 gave the sources the shared
  `name_agrees()` guard; #244 taught `link_transfer_ids()` to fold on a
  surname + hometown/school candidate join filtered by it, exact name matches
  outranking variants. The `source_split` exception did not shrink to zero:
  the persons the fold cannot reach are those holding a CFBD non-positive
  placeholder id (e.g. Da'Ron Payne's 2015 roster row, `-1000888`, whose
  early seasons carry no real id and whose outcomes rows already carry the
  NFL-entry flag). The exception was narrowed to that placeholder shape
  (2026-12-13); splits of two real ids must be explained by the fold.
