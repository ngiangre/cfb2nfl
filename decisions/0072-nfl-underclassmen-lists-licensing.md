# 0072 — NFL underclassmen lists: link manifest only, no republished rows

- **Status:** Accepted
- **Date:** 2026-12-13

## Context

F28 needs to know who declared early for each NFL draft (Phase 0 of issue
#263). The source is the league's own published record: an annual
"Players Granted Special Eligibility" press release on
[media.nfl.com](https://media.nfl.com/football-information) (the 2026 one,
dated Jan. 15, 2026, lists 42 special-eligibility players plus 21
degree-fulfilled underclassmen, each with name, position, college). Before
scraping, committing, or redistributing anything, the issue requires a
licensing check of NFL.com's terms of use.

The terms ([nfl.com/legal/terms](https://www.nfl.com/legal/terms), updated
2024-05-16) prohibit, among other things:

- copying, reproducing, distributing or transmitting any of the Services'
  contents for any purpose (§1.1);
- use of the Services "solely for your own individual non-commercial and
  informational purposes", with any other use prohibited absent express
  prior written consent (§1.3);
- "Systematic retrieval of data or other content from the Services,
  whether to create or compile, directly or indirectly, a collection,
  compilation, database, or directory", absent express prior written
  consent (§1.3) — which is close to a description of what any scraper
  would do;
- automated harvesting for commercial purposes (§11), and linking beyond
  the home page without permission (§8).

Two things the terms do **not** do: they cannot transfer rights over the
*facts themselves* (names, schools, positions are uncopyrightable facts,
*Feist*; the releases are also public-record-style announcements a league
publishes for wide dissemination), and they do not forbid linking a
reader to the release or referencing it as a source. But they plainly do
not license republishing the source's own expression or bulk rows, and we
will not seek express written consent for a hobby data project.

## Decision

**Fallback 1 from the issue's ordering is adopted: nothing scraped from
the NFL releases is committed to the repo — no `data-raw/declarations/<year>.csv`
of source rows.** What we keep in-repo is a **link manifest** only: for
each draft year, the source URL, the retrieval date, the count of players
on the list, and per-player rows that carry *our* identifiers only
(`person_id` / CFBD athlete id via the decision 0013 name/school guard,
draft year, match method). A reader who wants the underlying list clicks
the manifest's URL. Scraping happens at build time (locally, respectful
rate), the scraped text is parsed transiently, matched, and discarded;
only the manifest and matching keys survive.

If even the manifest proves impractical (e.g. the releases become
unreachable), the next fallback is build-time fetch from a secondary
tracker — rejected for now as fragile and no more licensed.

Phase 1 may proceed on this basis; Phase 2's `declared_early` column on
`outcomes` is built from the manifest keys, which contain no NFL.com
expression.

## Hypotheses / expectations

- The releases persist at stable media.nfl.com URLs for many draft years
  back (Phase 1 will find the oldest actually available; the issue hopes
  for 2011 on).
- A name + college + position match against CFBD's final-season roster
  will link a high share of list members (the lists are small, ~40–75
  names, and the players are prominent).
- The per-year release URL pattern is regular enough for an annual
  January update script.

## Consequences

- The published data (a future `declared_early` column on `outcomes`,
  Phase 2) contains only derived facts and source ids, never scraped
  rows — same posture as the rest of the pipeline's source-respect
  conventions.
- Anyone auditing the raw source must fetch it themselves via the
  manifest link; the manifest must therefore record the URL *and* a
  human-checkable retrieval date and row count per year.
- The 2026 "championship deadline" nuance (Jan. 23 for title-game
  participants, who appear on a later release) means a draft year may
  have more than one release; the manifest schema should allow multiple
  source URLs per draft year.
- Commercial use of the pipeline remains a non-goal (decision 0002
  posture); the manifest approach does not cure a commercial redistribution,
  which we simply do not do.

## Outcome / what we learned

_Filled in later. Licensing reasoning settled in discussion (2026-12-13):_

**Amendment (2026-12-13, user decision):** Wikipedia maintains a
"List of <year> NFL draft early entrants" page for every draft from at
least 2002, under **CC BY-SA 4.0** — redistributable with attribution.
The committed source rows are therefore scraped from Wikipedia (with
CC BY-SA attribution in `data-raw/declarations/README.md`), not from
NFL.com; the official media.nfl.com releases are cited in the per-year
manifest for provenance, and their facts (unprotectable under *Feist*)
are the fallback where a Wikipedia page is missing (e.g. 2026). The
"manifest only" posture above still governs anything taken from NFL.com
expression. Scope: draft years **2011 through 2026**; 2027 excluded
(cycle incomplete).

- **Facts vs. expression.** Copyright protects original expression and
  compilations, not facts (*Feist*): "player X, position, school, granted
  special eligibility for draft Y" is a fact. A single `declared_early`
  boolean on `outcomes` is therefore not a redistribution of protected
  expression. The residual legal exposure is the scraping act itself (a
  ToS contract with the NFL as site visitor) and any copying of the
  release's prose or formatting — both avoided by the manifest posture.
- **The MIT license is unaffected.** MIT licenses only what we own; it
  covers our code and our derived data and cannot grant rights over NFL
  content. Since nothing encumbered is embedded (facts and our own keys
  only), MIT holds. Document provenance in the data-model/dict entries
  for the future `declared_early` column, pointing at this manifest
  rather than at NFL.com directly.
- **Sources.** Secondary trackers (247Sports, On3, Pro Football Network,
  local outlets reproducing the release) aid availability and archiving,
  not legality; none is a better source. The Wayback Machine likely
  archives each year's release — worth checking in Phase 1 to make the
  manifest robust to link rot.
- **Scope set (2026-12-13):** the manifest covers draft years **2011
  through 2026**. The 2027 declaration cycle is not yet complete and is
  excluded until its official list is final.
