# F28 Phase 1 — declaration manifest + feasibility card (drafts 2011–2026)

Feature F28, issue #263. Phase 0 (decision 0072) is done and amended below.
**0 CFBD calls. No new parquet, no DuckDB table, no pipeline/target changes.**

## Sourcing decision (user-selected)

Commit the actual declaration rows from **Wikipedia's "List of <year> NFL
draft early entrants"** pages (CC BY-SA 4.0 — redistributable with
attribution; coverage confirmed at least 2002–2025), plus a per-year
manifest citing both the Wikipedia revision and the official NFL release.
Decision 0072 is amended: its "manifest only" posture applies to NFL.com
content; Wikipedia-derived rows are committed under CC BY-SA attribution.

Per-year fallbacks, in order:
1. Wikipedia list page (committed rows).
2. If a Wikipedia page is missing or unparseable for a year (e.g. 2026,
   where none was found in search), fall back to the official
   media.nfl.com release — facts only (name/position/school/status),
   committed, with the release URL in the manifest (facts are
   uncopyrightable; consistent with decision 0072's reasoning).
3. If neither works for a year, leave that year absent from the committed
   data and let the card state the gap.

## Steps

1. **Amend decision 0072** — append to Outcome: Wikipedia CC BY-SA 4.0
   sourcing adopted for committed rows; official releases cited in the
   manifest for provenance; scope draft years 2011–2026 (2027 excluded,
   cycle incomplete).

2. **Scrape script** `data-raw/scrape-declarations.R`:
   - rvest, read-only, one polite fetch per page.
   - URL pattern `https://en.wikipedia.org/wiki/List_of_<year>_NFL_draft_early_entrants`
     (some years may deviate — resolve by search if 404, record actual
     URL in the manifest; pin the **revision permalink** for stability).
   - Parse the wikitable: `draft_year, name, position, school,
     declaration_type (special_eligibility / degree), drafted_by,
     draft_pick, source_url, retrieved`.
   - Write `data-raw/declarations/<year>.csv` and
     `data-raw/declarations/manifest.csv` (one row per draft year:
     source URLs, revision permalink, retrieval date, row counts,
     per-year source used).
   - Run locally, commit the CSVs. The script itself stays in data-raw
     (not part of the targets pipeline).

3. **Linker** `link_declarations()` in `R/link.R` (with roxygen,
   `@family` link), modeled on tier 2 of `link_combine()`:
   - Inputs: declarations tibble + the membership/roster names the cards
     already have (`fact_membership_season` college_player rows, final
     pre-draft season window `dy-2`, `link_school_key()` guard,
     `reused_ids()`/`plausible()` guard, single-candidate rule).
   - Output: declarations rows + `playerId`, `link_method`
     (`name_school` / `unmatched`). Never a guessed link.
   - Tests in `tests/testthat/test-link_declarations.R` with inline
     fixtures (multi-candidate ambiguity → unmatched; school mismatch →
     unmatched; recycled id → unmatched).

4. **Card** `vignettes/card-declared-early-feasibility.qmd`
   (`new_card()` from the template; question: *"Can we know who declared
   early for each draft?"*):
   - Standard duckdb setup chunk + reads the committed CSVs from
     `data-raw/declarations/`.
   - Checks reported, per draft year 2011–2026:
     a. count declared; b. share linked to a CFBD athlete id, overall
     and by position group (`add_position_group()` / `position_group()`);
     c. linked players' `picks`/`nfl_draft_picks` draft year == the
     declaration's draft year (no multi-year leaks); d. share of
     declared players drafted that year; e. draft picks **not** on the
     list (seniors/misses — completeness sanity check); f.
     `eligible_season_index` < last-possible season / `draft_eligible`
     clock check on `season = draft_year - 1`, excluding rows with
     `high_school_graduation_year_imputed`.
   - One figure carries a/b (counts + linked share by year; position
     split if it adds something); tables only where they add a different
     summary; computed numbers only; `theme_card()`/`card_caption()`;
     one colour per meaning (`ending_palette()` conventions); plain-language
     data limits (name-only linking, declaration vs accepted lists,
     clock imputation).
   - Register any new tags in `inst/cards/tags.yml`, terms in
     `terms.yml`, and a question in `questions.yml` if used; add
     `followups:` linking to `Feature: F28`.
   - `card_thumbnail()` committed; `check_card_style()` must pass; render
     locally before committing.

5. **Attribution**: a `data-raw/declarations/README.md` (or header comment
   in the manifest) carrying the CC BY-SA 4.0 attribution to Wikipedia
   and pointing at decision 0072; the card's caption/credits cite it.

6. **PR hygiene**: NEWS.md entry, `air format .`, tests green,
   `vignette-reviewer` agent run on the card before the PR.

## Out of scope

- Phase 2 (`declared_early` on `outcomes`, features.yml timing, annual
  January update script).
- Any revision of the F17 model issues (#229–#236).

## Known risks

- Wikipedia per-year pages vary in completeness across years (especially
  the degree-fulfilled second list in recent years); the card must state
  per-year provenance (`source` in the manifest) and not pool silently.
- 2026 has no Wikipedia page (as of search today); the official-release
  facts fallback likely applies there.
- CFBD pre-2004 athlete-id coverage doesn't matter (we start at 2011),
  but name-only linking before roster/staff coverage widens may pull the
  early-year link share down — that is itself a finding, not a blocker.
