# F26 slice 2 (#191): `cfb.ttl` and the full table/column mapping

Feature: F26 (criteria 1, 3, 9, 10, and criterion 11's completeness and
Turtle-diff tests). Parent: #162. Design: `plans/ontology-data-model.md`
sections 6-8 (D5). Status: draft, not started.

## 0. Starting point

- `inst/ontology/model.yml` (294 lines) declares 16 classes, 7 of them
  identifier namespaces, 33 properties, 7 tables and 8 foreign keys. Only
  slice 1's tables, `person_season`, `player_season_changes`, `outcomes` and
  `coaches` are mapped.
- Classes have a `parent:` chain, but only `independent_continuant` is
  anchored to BFO. Nothing is yet an IRI.
- `R/semantic_map.R` reads the YAML (`read_semantic_model()`), builds the
  graph (`build_semantic_graph()`) and checks it
  (`contract_semantic_model()`, `contract_foreign_keys()`). It has no
  Turtle writer.
- Java 27 and ROBOT 1.9.11 are installed locally. CI has neither.

## 1. Decision: where the mapping lives

**Recommendation: `inst/ontology/model.yml`, not an `ontology:` field in
`inst/dict/*.yml`.**

- Decision 0060 D5 already made `model.yml` the single hand-edited source of
  classes, relationships and table and column mappings. The #191 checkbox
  ("an `ontology:` field per table/column in `inst/dict/*.yml`") predates
  D5 and conflicts with it. Update the issue text to match.
- Putting the mapping in the dictionaries would give two homes for one fact,
  and the completeness test would have to reconcile them.
- `inst/dict` keeps what it owns: column descriptions, types and provenance.
  The map already reads column definitions from there.
- Cost: `model.yml` grows (about 459 columns outside the two F23 tables).
  Mitigate with `column_groups` (below) and a shared-property pattern so one
  property such as `season` serves many columns.

Record this in the new decision record (section 6).

## 2. Model changes (`model.yml`)

1. **IRIs.** Add a `prefixes:` block and an `iri:` per class, plus an
   `aligned_to:` for each BFO, RO, IAO, CCO, SKOS or OWL-Time term it
   specialises. Every IRI from the #162 brainstorm gets checked against the
   current release and the check recorded (section 6).
2. **Concepts.** Move the sourced vocabulary from the #162 first comment
   into a `concepts:` list: `code`, `notation`, `definition`, `source`.
   The abbreviation survives only as `notation`. Mark the issue comment
   superseded.
3. **Property kinds.** Split `properties` into datatype and object
   properties. Each object property carries a `maps_to:` RO or BFO property
   (for example `person_key` references use a `has_participant`-style RO
   term).
4. **Mappings for every published table.** Add a `tables:` entry for each
   remaining base table (about 27), mapping each column to a property.
   Add `column_groups:` for `nfl_pbp` (372 columns) and `nfl_participation`
   as patterns (for example `passing_*`), so the completeness test counts a
   group, not each column.
5. **Compatibility.** Old-name tables stay mapped until slice 10 retires
   them.

Ordering: do 1 and 2 first, since the Turtle writer and the name-token test
depend on them.

## 3. Code

| Item | Where | Notes |
|---|---|---|
| `write_ontology_ttl(model, path)` | `R/semantic_map.R` (or a new `R/ontology.R`, in the decision 0056 table and AGENTS.md list) | Pure function of the model. Deterministic ordering so the diff test is stable. |
| `ontology_ttl` target | `_targets.R` | `format = "file"`, writes `inst/ontology/cfb.ttl`; feeds the Data page link. |
| `contract_ontology()` | `R/contracts.R` plus `contract_gate` | R-side checks: BFO subClassOf chain, property to RO or BFO, no orphan class. |
| Name-token test update | `tests/testthat/test-ontology-names.R` | Accept `concepts:` notations as sourced words (`sp_plus`, `elo`); keep the `nfl_pbp`, `nfl_participation` and compatibility-view exemptions. |
| Completeness test | `tests/testthat/test-semantic-map.R` | Fails if a published table or column (from the DuckDB or dict) has no `model.yml` entry. Existing `contract_semantic_model()` is the base. |
| Turtle-diff test | same | Fails if the committed `cfb.ttl` differs from `write_ontology_ttl(read_semantic_model())`. |
| Reasoner check | `tests/testthat/test-ontology-reasoner.R` | `skip_if_not(nzchar(Sys.which("robot")))`; runs `robot reason --reasoner ELK` and fails on non-zero exit. Uses `jar` path from `ROBOT_JAR` env or `~/bin`. |
| Semantic map | `R/semantic_map.R`, Data page | Replace `data_model_network()` with the map reading the generated data file; show class definition and source. Criterion 11 asks for this, and the design doc assigns it to slice 2. |

Tests get a lazy-input case wherever a mapped table is lazy (`plays`,
`play_stats`, `game_player_stats`), and `example_*()` gains only what the
tests need.

## 4. CI

- **Decided (user, 2026-12-09): ROBOT runs in CI.** Add a job to
  `check.yaml` with `actions/setup-java` (Temurin 21, which avoids the
  `sun.misc.Unsafe` warnings seen on 27) and a pinned ROBOT 1.9.11
  download, with the jar cached. The test stays skippable when `robot` is
  absent, so local runs without it still pass.
- `format-check.yaml` already covers the R side; run `air format .` before
  pushing.

## 5. Parity and housekeeping

- Run the parity snapshot before and after (`data-raw/parity-snapshot.R`).
  Expected: existing rows identical. The listed additions are `ontology_ttl`
  and its contract or audit rows.
- Run with `CFB2NFL_CALL_LOG` set. Expected: 0 CFBD calls.
- Re-render any card whose code or helpers change (probably none) and keep
  the thumbnail sidecars current.
- Update `inst/dict`, `inst/data-model.md` (a pointer to `cfb.ttl`), the
  AGENTS.md file list, the Data page link and NEWS.

## 6. Decision record (next number after 0062)

Records: the mapping location (D5 applied), the IRI verification table
(term, release checked, date), the modelling choice for each statistic and
role class, the CI/ROBOT choice, and the 0041 interaction (none, since there
are no new tables).

## 7. Sequence

1. Verify the BFO, RO, IAO, CCO, SKOS, OWL-Time and PROV-O IRIs and record
   them.
2. Extend `model.yml` (IRIs, concepts, property kinds), then map every
   table, then `nfl_pbp` column groups.
3. `write_ontology_ttl()`, the `ontology_ttl` target and the first
   `cfb.ttl`.
4. Run `robot reason` locally and fix unsatisfiable classes.
5. Tests: completeness, Turtle diff, name tokens, reasoner.
6. Semantic map replaces the ERD widget; Data page link.
7. CI job, decision record, docs, NEWS, parity diff, call log.

## 8. Decisions and open questions

Decided (user, 2026-12-09):
- ROBOT runs in CI (section 4).
- External ontologies are referenced by IRI, not imported (no other drawback
  found; see the notes under section 9).
- `nfl_pbp` and `nfl_participation` map as column groups.

Open:
- Rewrite the #191 `ontology:` dict checkbox (section 1); the mapping lives in `model.yml` (decision 0063).

## 9. IRI verification (step 1, checked 2026-12-09)

Method: downloaded each ontology's current release, listed every class and
property with its label through `robot query`, and looked each term up by
label. A term is "verified" when its IRI and label resolve in that release
and it is not marked `owl:deprecated`. Every term the brainstorm or
`model.yml` needs is below. Prefixes: `obo:` is `http://purl.obolibrary.org/obo/`.

Releases checked:

| Ontology | Release checked | Source |
|---|---|---|
| BFO 2020 (core, ISO/IEC 21838-2) | version IRI `obo:bfo/2020/bfo-core.owl` | github.com/BFO-ontology/BFO-2020 `21838-2/owl/bfo-core.owl` |
| RO | 2026-09-04 | github.com/oborel/obo-relations `ro.owl` |
| IAO | 2026-03-30 | github.com/information-artifact-ontology/IAO `iao.owl` |
| CCO (merged) | 2026-08-13 (depends on BFO 2020 core) | github.com/CommonCoreOntology/CommonCoreOntologies `cco-merged` |
| OWL-Time | 2016 (`time#2016`) | https://www.w3.org/2006/time.ttl |
| SKOS | W3C Recommendation 2009 | https://www.w3.org/2004/02/skos/core.rdf |
| PROV-O | W3C Recommendation 2013-04-30 | https://www.w3.org/ns/prov-o.ttl |
| Dublin Core terms | current DCMI release | https://www.dublincore.org/specifications/dublin-core/dcmi-terms/ |

Classes:

| Our class | Term | IRI | Result |
|---|---|---|---|
| `independent_continuant` | BFO independent continuant | `obo:BFO_0000004` | verified |
| (parent of person, organization) | BFO material entity, object, object aggregate | `obo:BFO_0000040`, `obo:BFO_0000030`, `obo:BFO_0000027` | verified |
| person | CCO Person | `https://www.commoncoreontologies.org/ont00001262` | verified; chains Animal, Organism, object, material entity, independent continuant, to BFO |
| organization | CCO Organization | `https://www.commoncoreontologies.org/ont00001180` | verified; chains Group of Agents, object aggregate, to BFO |
| place | BFO site | `obo:BFO_0000029` | verified |
| role | BFO role | `obo:BFO_0000023` | verified |
| game, play, draft selection, assessment | BFO process | `obo:BFO_0000015` | verified |
| season, week | OWL-Time ProperInterval | `http://www.w3.org/2006/time#ProperInterval` | verified |
| (BFO analogue of the season) | BFO temporal interval, one-dimensional temporal region | `obo:BFO_0000202`, `obo:BFO_0000038` | verified |
| identifier | IAO identifier | `obo:IAO_0020000` | verified |
| (parent of identifier) | IAO information content entity | `obo:IAO_0000030` | verified |
| statistic | IAO measurement datum | `obo:IAO_0000109` | verified |
| concept, concept scheme | SKOS Concept, ConceptScheme | `http://www.w3.org/2004/02/skos/core#Concept`, `#ConceptScheme` | verified |
| model fit, prediction (future) | PROV-O Activity, Entity | `http://www.w3.org/ns/prov#Activity`, `#Entity` | verified |

Properties and annotations:

| Use | Term | IRI | Result |
|---|---|---|---|
| identifier identifies person | IAO denotes | `obo:IAO_0000219` | verified |
| statistic, assessment is about | IAO is about | `obo:IAO_0000136` | verified |
| person holds role | RO has role | `obo:RO_0000087` | verified |
| role realized in a process | BFO realizes / has realization | `obo:BFO_0000055` / `obo:BFO_0000054` | verified; replaces the brainstorm's `bfo:realized_in`, which does not exist |
| takes part in a play or game | RO participates in / has participant | `obo:RO_0000056` / `obo:RO_0000057` | verified (BFO core also has 0000056 and 0000057) |
| program member of conference | RO member of / has member | `obo:RO_0002350` / `obo:RO_0002351` | verified |
| play part of game part of season | part of / has part | `obo:BFO_0000050` / `obo:BFO_0000051` | verified, but declared in RO, not in `bfo-core.owl`; cite RO. BFO core has the narrower `continuant part of` (`obo:BFO_0000176`) and `occurrent part of` |
| game played at place | BFO occurs in | `obo:BFO_0000066` | verified |
| organization based at place | RO located in | `obo:RO_0001025` | verified; BFO core has its own `located in` (`obo:BFO_0000171`), so pick one and record it |
| draft selection has output | RO has output / has input | `obo:RO_0002234` / `obo:RO_0002233` | verified (optional) |
| during a season | OWL-Time interval during | `http://www.w3.org/2006/time#intervalDuring` | verified; replaces the brainstorm's `time:during`, which does not exist |
| season bounds | OWL-Time hasBeginning, hasEnd | `time#hasBeginning`, `time#hasEnd` | verified |
| concept hierarchy | SKOS broader, narrower, inScheme | `skos#broader`, `#narrower`, `#inScheme` | verified |
| abbreviation | SKOS notation | `http://www.w3.org/2004/02/skos/core#notation` | verified (datatype property) |
| definition, label | SKOS definition, prefLabel, altLabel | `skos#definition`, `#prefLabel`, `#altLabel` | verified |
| cross-ontology mapping | SKOS exactMatch, closeMatch | `skos#exactMatch`, `#closeMatch` | verified |
| source of a definition | Dublin Core source | `http://purl.org/dc/terms/source` | verified |
| derivation (future) | PROV-O wasGeneratedBy, used, wasDerivedFrom | `prov#wasGeneratedBy`, `#used`, `#wasDerivedFrom` | verified |

Findings that change the plan:

1. **Two brainstorm terms do not exist** (`bfo:realized_in`, `time:during`);
   use the replacements above. None of the verified terms is deprecated.
2. **`part of` is an RO-declared term** (`obo:BFO_0000050`), not in
   `bfo-core.owl`. The Turtle must either cite RO for it or use BFO core's
   `continuant part of` and `occurrent part of`. Recommendation: use
   `obo:BFO_0000050` and record RO as its source.
3. **Referencing without importing has one cost.** ROBOT cannot follow a
   `subClassOf` chain through a class that is only named by IRI. The
   Turtle therefore declares each referenced class locally and adds both an
   explicit `rdfs:subClassOf` to its BFO parent and a `skos:exactMatch` to
   the external IRI (for example, `person subClassOf obo:BFO_0000030` and
   `exactMatch cco:ont00001262`). The chain test then passes without loading
   2 MB of CCO into ELK. The chains above show those BFO parents are correct.
   The alternative, a small MIREOT extract of the CCO terms through
   `robot extract`, is available if a reviewer wants the real subclass
   chain in the file.
4. **OWL-Time is another reason not to import.** ROBOT reports six
   triples it cannot parse in `time.ttl` (the `generalYear`, `generalMonth`
   and `generalDay` datatype restrictions), so importing it into the
   reasoned file would need handling. Reference-only avoids it.
5. **`dcterms:source` is meant for non-literal values.** `model.yml` uses
   text such as "BFO 2020 (BFO_0000004)" or "hand-edited". Either emit each
   source as an IRI where one exists, or accept literals and note the
   deviation in the decision record.
6. **IAO's `count` is not an IAO term** (it is `APOLLO_SV_00000032`). The
   brainstorm uses only `measurement datum` for statistics, so nothing
   changes, but do not map "count" to IAO.
