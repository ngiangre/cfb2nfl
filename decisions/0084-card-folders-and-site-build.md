# 0084 — One folder per card, and a site build that runs only stale pages (F30, #274)

- **Status:** Accepted
- **Date:** 2026-12-31
- **Amends:** 0054 (figure cards: file layout), 0040 (visible card code: the
  setup chunk is unchanged), 0006 (site: altdoc is replaced), 0015 and 0025
  where they still describe card paths

## Context

F30's last criterion asks for a cold `site.yaml` render under 8 minutes,
under 3 with no card changed, and an investigation that touches only its own
folder and the card registry. On 2026-12-30 the CI render took 6.4 minutes
warm and 32 minutes cold (27 December). It was built by `altdoc::render_docs()`, which:

- rendered every man page through Quarto: 349 pages, 3.9 of the 6.4 warm
  minutes, though they run no code;
- ran every page in sequence, so a cold build paid each card's knit time one
  after another (1,279 s for the 76 cards, 454 s for the man pages);
- kept the card file at `vignettes/card-<id>.qmd` and its thumbnail at
  `vignettes/card-thumbs/<id>.{png,json}`, so a card was two places, and the
  committed `_quarto/_freeze/` (549 files, last refreshed 9 December) was
  stale and discarded by every CI run.

Profiling the cold card renders showed that a page's fixed cost (Quarto,
R start-up, `load_all()`, the thumbnail and the widget) is about 8 s, and that
the rest sat in a handful of shared `R/` builders that summarised with one R
call per group over 100k-plus groups: `career_endings()` (17.5 s, six cards),
`population_leaves()` (29 s), `never_eligible_entrants()` (10 s),
`roster_transfers()` (20 s, two cards), `build_play_involvement()` (31 of
`season_involvement()`'s 48 s), `build_postseason_lines()` (16 s) and
`season_arc()` (14 s).

## Decision

1. **A card is a folder.** `vignettes/cards/<id>/index.qmd` beside its
   committed `thumb.png` and `thumb.json`. The id is still the permanent URL:
   the page moves from `vignettes/card-<id>.html` to
   `vignettes/cards/<id>/index.html`, and each card carries
   `aliases: [../../card-<id>.html]` (plus its earlier aliases) so every old
   link redirects. `card_path()`, `card_paths()` and `card_source()` find
   cards; `card_thumbnail()` and `card_freshness()` default to the card's
   folder. Adding a card touches only its folder and `inst/cards/*.yml`.
   The setup chunk is unchanged (decision 0040): cards still `load_all()` and
   read `cfb2nfl.duckdb` in visible code.
2. **The site is a plain Quarto project built by `data-raw/build-site.R`**
   (altdoc removed). `site/_quarto.yml` and `site/custom.scss` replace
   `altdoc/`; the script assembles `_quarto/`, executes in parallel only the
   pages whose freeze entry is stale (each in a one-page throwaway project,
   so a card's freeze entry is written independently; `reference` and
   `pipeline` always run), renders the project from the freeze cache, and
   writes man pages directly with `tools::Rd2HTML()` (`site/man.css`). The
   freeze cache leaves git and lives only in the CI cache keyed on the data
   release.
3. **Published URLs are a ledger.** `site/urls.txt` lists every page, card,
   alias and public man page; `data-raw/check-urls.R` fails the site build
   when one stops resolving. A URL leaves the ledger only in the PR that
   removes it on purpose (this PR: the 12 man pages of the exit-model
   functions decision 0083 deleted).
4. **Builders a card waits on are vectorised.** The seven builders above find
   each group's first or last row by position in sorted data
   (`duplicated()`, `match()`, `tabulate()`, a stable `order()`), not by a
   per-group `summarise()`. Each rewrite returns an `identical()` result to
   the old code on the full release (checked case by case), and the existing
   tests and zero-row registry pass unchanged.

Not picked: precomputing every card's figure as a pipeline target (the plan's
first option). It would move each card's logic out of its page, against
decision 0040, and the profile showed the time was in a few shared builders,
not spread across cards.

## Hypotheses / expectations

- A cold render is the slowest page (`analysis.qmd`), plus the stale pages
  over four workers, plus about 2 minutes for the project render and man
  pages: under 8 minutes on a GitHub runner.
- A warm render (no card changed) executes only `reference` and `pipeline`
  and renders the rest from the cache: under 3 minutes.

## Consequences

- Card pages move; old links redirect through `aliases:`. The Investigations
  listing reads `cards/*/index.qmd`.
- Man pages lose Quarto's navbar and site search; they link back to the
  Reference page, which is the search surface for functions.
- The 12 deleted functions' man-page URLs are gone on purpose.
- `R/` builders that summarise per group over the full tables are a known
  render cost; new ones should follow the positional pattern.

## Outcome / what we learned

CI timings on the branch (`site.yaml` "Render site" step, 4-core runner):

| Run | Before (altdoc) | After |
|---|---|---|
| Cold (no freeze cache) | about 28 to 32 min | 9 m 54 s |
| Warm (no card changed) | 6.4 min | 1 m 57 s |

- The warm target (under 3 minutes) is met: `reference` and `pipeline`
  execute, everything else renders from the cache, and the man pages take
  11 s instead of 3.9 min.
- The cold build missed the 8-minute guess. 82 pages took 1,845 s of work
  on 4 workers (472 s wall, load-balanced), then about 110 s for the
  project render and 11 s for the man pages. The fixed cost per page is
  small (about 3.5 s locally); the time is the cards' own data work, led by
  `game-stat-distributions` (137 s), `analysis` (108 s) and
  `season-player-epa-by-position-group` (69 s). The maintainer reworded the
  F30 target to under 10 minutes rather than spend more on card builders.
- Lesson: a page's cost is its data work, so a slow card is fixed in the
  `R/` builder it waits on (seven were vectorised here with identical
  output), not in the build.
