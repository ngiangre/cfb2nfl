# 0063 — A generated OWL ontology aligned to BFO, RO, IAO, CCO, SKOS, OWL-Time and PROV-O

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

F26 slice 1 (decision 0060, D5) made `inst/ontology/model.yml` the single
hand-edited source for the semantic model, and said `cfb.ttl` would be
generated from it. Slice 2 (issue #191) delivers that Turtle, aligned to
published ontologies so a researcher can read our terms against ones they
already know, and maps every published table and column. The issue's
checkbox put the mapping in an `ontology:` field of `inst/dict/*.yml`; that
predates D5.

## Decision

1. **The mapping lives in `model.yml`**, not in the dictionaries. The
   dictionaries keep describing each published column; `model.yml` says which
   property each column is and which class each table's rows are. One source,
   one place to edit (D5).
2. **`cfb.ttl` is generated, never edited.** `write_ontology_ttl()`
   (`R/semantic_map.R`) renders it deterministically, the `ontology_ttl`
   target writes `inst/ontology/cfb.ttl`, and a test fails when the committed
   file differs from a fresh render.
3. **External ontologies are referenced by IRI, not imported.** Each cited
   class or property is declared locally. Each local class carries an explicit
   `rdfs:subClassOf` to its BFO parent and a `skos:exactMatch` or
   `skos:closeMatch` to the external term (`person` is a BFO object and an
   exact match of CCO Person). This keeps the reasoned file small: ROBOT
   cannot follow a chain through a class only named by IRI, and importing
   OWL-Time fails on six triples (`generalYear`, `generalMonth`,
   `generalDay`) ROBOT cannot parse. A MIREOT `robot extract` is the fallback
   if a reviewer wants the real subclass chain.
4. **Match links are annotation properties** (`skos:exactMatch`,
   `skos:closeMatch`), because they relate classes and an object property
   between classes is OWL punning.
5. **Verified terms.** Every external term is registered in
   `external_terms:` with the release it was checked against on 2026-12-09
   (listed in `plans/f26-slice2-ontology.md`, section 9): BFO 2020 core, RO
   2026-09-04, IAO 2026-03-30, CCO merged 2026-08-13, OWL-Time 2016, SKOS,
   PROV-O 2013-04-30 and Dublin Core terms. Findings: `bfo:realized_in` and
   `time:during` do not exist (use `BFO_0000055`/`BFO_0000054` and
   `time:intervalDuring`); `part of` (`BFO_0000050`) is declared in RO, not in
   `bfo-core.owl`; IAO has no `count` term. `contract_semantic_model()` now
   checks that every cited CURIE uses a declared prefix and is a registered
   term, every class chains to a BFO class, every object property is
   aligned, and every concept is sourced.
6. **Modelling choices.** Person is a BFO object (CCO Person); organization an
   object aggregate (CCO Organization); place a site; season a temporal
   interval (close match of OWL-Time `ProperInterval`); game, play, assessment
   and draft selection are processes; head coach is a role; identifier an IAO
   identifier (one subclass per source namespace); statistic an IAO
   measurement datum; concept a SKOS concept. Three classes are new:
   `roster_entry`, `conference_tier_assignment` and `audit_record`, each a
   generically dependent continuant. `person_season` and `outcome` stay under
   `independent_continuant`; whether an observation belongs there is open.
7. **Sourced vocabulary.** Abbreviations survive only as a concept's
   `skos:notation`, with `skos:definition` and a source. `dcterms:source` is
   emitted as a **text literal**, a deviation from Dublin Core's intent of a
   non-literal value, because the sources are citations, not IRIs. The
   name-token test accepts a concept's notation as a sourced word.
8. **Column groups and source-named tables.** `nfl_pbp` (372 columns) and
   `nfl_participation` map as column groups, one property each. A table
   flagged `source_named: true` keeps its source's table and column names
   (CFBD, nflverse); its properties are still spelled out and checked by the
   name-token test. 28 of the 34 mapped tables are flagged. The scaffold of
   about 305 properties came from the dictionary descriptions in one pass;
   the generated definitions have had no line-by-line review.
9. **ROBOT in CI.** A job in `check.yaml` runs the `ontology` tests with
   Temurin 21 (newer JDKs print `sun.misc.Unsafe` warnings) and a pinned,
   cached ROBOT 1.9.11 jar. The reasoner test skips when ROBOT is absent
   (`ROBOT_JAR`, `robot` on PATH, or `~/bin/robot`).
10. **The Data page shows the semantic map** (`semantic_map_overview()`:
    classes, tables and foreign keys; columns in table tooltips), replacing
    the ERD widget there, and links to `cfb.ttl`. `data_model_network()` stays
    for the app.

The base IRI is `https://ngiangre.github.io/cfb2nfl/ontology/cfb#`. It is hard
to change once published.

Alternatives not picked: an `ontology:` field in the dictionaries (two
sources); importing the external ontologies (size, the OWL-Time parse
failure); hand-edited Turtle (D5).

## Hypotheses / expectations

- A reader can find the external term behind any class through its
  `skos:exactMatch` or `rdfs:subClassOf` without loading the source ontology.
- The reasoner stays fast (ELK, seconds) as slices 3 to 8 add classes.
- The 0041 rule is untouched: no new published table.

## Consequences

- Every new table or column needs a `model.yml` entry (the completeness test
  fails otherwise); every new external term needs an `external_terms:` entry
  with its release.
- Reference-only alignment means a wrong `subClassOf` to a BFO parent is not
  caught against the real CCO chain; the verification in the plan is the
  check.
- `dcterms:source` literals will be flagged by a strict Dublin Core
  validator.

## Outcome / what we learned

_Filled in later._ The first `robot reason` run (ELK) over the 8,617-line
file found no unsatisfiable class and no inconsistency.
