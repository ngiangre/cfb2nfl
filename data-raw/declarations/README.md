# NFL draft early-declaration lists

One CSV per draft year (`<year>.csv`) plus a `manifest.csv` recording each
year's sources, produced by `../scrape-declarations.R`.

## Licensing

- **2011–2019** rows are scraped from Wikipedia's
  ["List of <year> NFL draft early entrants"](https://en.wikipedia.org/wiki/List_of_2011_NFL_draft_early_entrants)
  pages, whose text is available under the **Creative Commons
  Attribution-ShareAlike 4.0 License** (authors, via Wikipedia). These
  CSVs are therefore redistributable under CC BY-SA 4.0 with attribution;
  this directory is that attribution.
- **2020–2026** rows carry facts (name, position, school, eligibility
  status) taken from the NFL's own announcements or their verbatim
  reprints, cited per year in `manifest.csv` (`source_url` is what was
  parsed; `official_url` is the NFL's own release where known). Facts are
  not copyrightable (*Feist*), and no NFL.com expression — prose or
  formatting — is redistributed; decision
  [0072](../../decisions/0072-nfl-underclassmen-lists-licensing.md)
  records the reasoning.
- Scope: draft years 2011–2026 (decision 0072 amendment). The 2027 cycle
  is excluded until its official list is final.

## Columns

`draft_year`, `name`, `position`, `school`, `declaration_type`
(`special_eligibility` / `degree` / `other_eligible` / `unspecified`),
`drafted_by`, `draft_pick`, `source_url`, `source_kind` (parser used),
`official_url`, `retrieved` (date).

Counts are parsed values and can differ slightly from the official
release counts (a name lost in a table-to-text conversion, or a secondary
source's variant); the feasibility card (F28 Phase 1) reports those
deltas rather than smoothing them.

## Annual update (Phase 2)

Each January, find that year's official release, add its parser entry to
`../scrape-declarations.R`, run it for the new year only, and commit the
new CSV plus a manifest row. Append-only: existing years are never
re-spliced.
