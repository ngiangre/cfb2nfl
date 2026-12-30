# Features: what we build toward the goals

The middle of the chain **goal → feature → task** ([README.md](README.md)).
A feature is a capability a persona can use or rely on (a post series, an
explorer tab, a data asset, a model). Each one sits under its primary goal
or constraint ([goals.md](goals.md)) and names its persona(s)
([personas.md](personas.md)).

**Tasks are GitHub issues.** An issue (or PR) joins a feature with a line
`Feature: Fnn` in its body or a comment, and carries the label of each goal
or constraint on the feature's **Goals** line. The **Tasks** checklist on
every card is generated between its `<!-- tasks Fnn -->` markers by:

```sh
Rscript -e 'pkgload::load_all(quiet = TRUE); sync_feature_tasks()'
```

Do not edit inside the markers by hand; the next sync overwrites them.

Statuses: `idea` → `accepted` (passed the `feature-reviewer` agent) →
`in progress` → `shipped`, or `deferred` / `dropped` (say why). Features
shipped before 2026-11-22 were backfilled from the repo history and have no
acceptance criteria.

<!-- Next free ID: F33 -->

## G1 · Answer the project's questions with evidence

### F07 · Posts: who reaches the draft

- **Goals:** G1 · **Personas:** P1 · **Status:** shipped
- **Links:** posts 2026-10-24 (outcome prevalence, eligibility by position)
- **Tasks:**
<!-- tasks F07 -->
- [x] [#105](https://github.com/ngiangre/cfb2nfl/issues/105) Revise F07 posts for the roster population of outcomes
- [x] [PR #118](https://github.com/ngiangre/cfb2nfl/pull/118) docs(posts): revise outcome posts for the roster population; Explorer lists NFL entrants without a stat line
- [x] [PR #120](https://github.com/ngiangre/cfb2nfl/pull/120) docs(posts): revise the clock-dependent posts for the corrected eligibility clock (F07, F10, F11)
<!-- /tasks -->

### F08 · Posts: player movement

- **Goals:** G1 · **Personas:** P1 · **Status:** shipped
- **Links:** transfers, position stability, Buechele and Allen posts;
  decision 0036
- **Tasks:**
<!-- tasks F08 -->
- [x] [#49](https://github.com/ngiangre/cfb2nfl/issues/49) feat(analysis): position stability from high school to college to the NFL
- [x] [#221](https://github.com/ngiangre/cfb2nfl/issues/221) Card: are players drafted more often in the seasons after they transfer? (F08)
- [x] [PR #225](https://github.com/ngiangre/cfb2nfl/pull/225) docs(cards): transfer seasons and the drafted rate (F08)
<!-- /tasks -->

### F09 · Posts: coaches and programs

- **Goals:** G1 · **Personas:** P1 · **Status:** shipped
- **Links:** posts 2026-10-30, 2026-10-31 (counting coaches, conferences,
  who produces draftees, winning and draftees)
- **Tasks:**
<!-- tasks F09 -->
- [x] [#106](https://github.com/ngiangre/cfb2nfl/issues/106) Revise F09 posts for the roster population of outcomes
- [x] [PR #118](https://github.com/ngiangre/cfb2nfl/pull/118) docs(posts): revise outcome posts for the roster population; Explorer lists NFL entrants without a stat line
- [x] [#222](https://github.com/ngiangre/cfb2nfl/issues/222) Card: are players drafted less often after their head coach changes? (F09)
- [x] [PR #224](https://github.com/ngiangre/cfb2nfl/pull/224) docs(cards): head-coach change and draft rate card (F09)
<!-- /tasks -->

### F10 · Posts: career shape

- **Goals:** G1 · **Personas:** P1 · **Status:** shipped
- **Links:** redshirt, performance arcs, playing time, absence posts;
  decisions 0037–0039, 0044
- **Tasks:**
<!-- tasks F10 -->
- [x] [#47](https://github.com/ngiangre/cfb2nfl/issues/47) feat(analysis): player performance arcs, adjusted for opponent strength
- [x] [#50](https://github.com/ngiangre/cfb2nfl/issues/50) feat(analysis): playing time per game and per season from game_player_stats
- [x] [#51](https://github.com/ngiangre/cfb2nfl/issues/51) feat(analysis): career-ending injury and injured-vs-benched proxies (data limits)
- [x] [#107](https://github.com/ngiangre/cfb2nfl/issues/107) Revise F10 posts for the roster population of outcomes
- [x] [PR #118](https://github.com/ngiangre/cfb2nfl/pull/118) docs(posts): revise outcome posts for the roster population; Explorer lists NFL entrants without a stat line
- [x] [PR #120](https://github.com/ngiangre/cfb2nfl/pull/120) docs(posts): revise the clock-dependent posts for the corrected eligibility clock (F07, F10, F11)
<!-- /tasks -->

### F11 · Post: combine invite-to-draft funnel

- **Goals:** G1 · **Personas:** P1 · **Status:** shipped
- **Links:** post 2026-11-14
- **Tasks:**
<!-- tasks F11 -->
- [x] [#64](https://github.com/ngiangre/cfb2nfl/issues/64) Blog post: combine measurables by position, and the invite-to-draft funnel
- [x] [#108](https://github.com/ngiangre/cfb2nfl/issues/108) Revise the combine funnel post for the roster population of outcomes
- [x] [PR #118](https://github.com/ngiangre/cfb2nfl/pull/118) docs(posts): revise outcome posts for the roster population; Explorer lists NFL entrants without a stat line
- [x] [PR #120](https://github.com/ngiangre/cfb2nfl/pull/120) docs(posts): revise the clock-dependent posts for the corrected eligibility clock (F07, F10, F11)
<!-- /tasks -->

### F12 · Post: game flow by EPA with play-level attribution

- **Goals:** G1, G3 · **Personas:** P1 · **Status:** shipped
- **Links:** post 2026-11-18
- **Tasks:**
<!-- tasks F12 -->
- [x] [PR #91](https://github.com/ngiangre/cfb2nfl/pull/91) feat(post): game-flow EPA post with play-level player attribution
<!-- /tasks -->

### F04 · Play-by-play and per-game play stats

- **Goals:** G1, C2 · **Personas:** P1, P2 · **Status:** shipped (backfill
  ongoing)
- **Links:** decisions 0031, 0045; `plans/plays.md`
- **Tasks:**
<!-- tasks F04 -->
- [x] [#44](https://github.com/ngiangre/cfb2nfl/issues/44) feat(data): ingest CFBD play-by-play into the pipeline, assets, and data model
- [x] [#68](https://github.com/ngiangre/cfb2nfl/issues/68) Measure play-stats revisions (Nov 15 to Dec 6 runs), record, then remove the measurement
- [ ] [#95](https://github.com/ngiangre/cfb2nfl/issues/95) data(play_stats): backfill 2025 and 2024 in December, 2023 in January
- [x] [PR #121](https://github.com/ngiangre/cfb2nfl/pull/121) docs(decisions): record the first play-stats re-pull counts, extend the measurement two weeks (F04)
- [x] [PR #184](https://github.com/ngiangre/cfb2nfl/pull/184) data(play_stats): record the 2025 backfill (F04)
- [x] [PR #215](https://github.com/ngiangre/cfb2nfl/pull/215) data(refresh): stop re-pulling last week's play stats (F04)
- [x] [PR #226](https://github.com/ngiangre/cfb2nfl/pull/226) data(play_stats): backfill 2024 (F04)
<!-- /tasks -->

### F05 · Combine measurables linked to college players

- **Goals:** G1 · **Personas:** P1, P2 · **Status:** shipped
- **Links:** decision 0043
- **Tasks:**
<!-- tasks F05 -->
- [x] [#45](https://github.com/ngiangre/cfb2nfl/issues/45) feat(data): ingest nflverse combine data and link to CFBD athlete ids
<!-- /tasks -->

### F16 · Post style rules, checker and cold-read reviewer

- **Goals:** G1, C1 · **Personas:** P1, P2 · **Status:** superseded by F25
  (decision 0054, 2026-11-27: `check_post_style()` and the post rules
  retired; cards use `check_card_style()` and the card-mode reviewer)
- **Links:** decisions 0025, 0040; superseded by F25 (decision 0054)
- **Tasks:**
<!-- tasks F16 -->
<!-- /tasks -->

### F24 · Post: how college careers end, by position, as competing outcomes over time

- **Goals:** G1 · **Personas:** P1 (P2 for method) · **Status:** shipped
- **Links:** posts 2026-10-24 (outcome prevalence, eligibility by
  position), extending F07; decision 0032 (`outcomes` survival bookkeeping)
- **Why:** reading the 2026-10-24 posts, the user asked whether, by
  position group, the NFL outcome is a time-to-event question with mutually
  exclusive events over time. Those posts report per-season rates, which
  answer "how often" but not "by when, and instead of what". Each eligible
  season a player is drafted, signs as an undrafted free agent, exhausts
  eligibility undrafted, or plays on; the first three are mutually
  exclusive and absorbing (a season off every roster followed by a return
  is a missed season, not an ending). P1 wants "of every 100 eligible
  linebackers, how many are drafted by their third eligible season, and
  what happened to the rest?". F17 later uses the hazards this post
  describes (the prevalence post's eligible-season-index followup).
- **Acceptance criteria** (revised 2026-11-25 to the post as written: three
  endings, left the data folded into eligibility ended undrafted, the
  recruiting-record comparison in place of the drafted-only curve and the
  three-treatment table, and the ruled-out entrants counted overall rather
  than by position group):
  - [x] A dated post shows, for each position group with at least 30
    players at risk (others named as omitted), the cumulative incidence of
    drafted and signed undrafted by eligible season, each with an interval,
    and every ending's share (eligibility ended undrafted included) at the
    third eligible season.
  - [x] At every eligible season, the cumulative incidences plus the share
    still playing sum to 100% (an `expect_equal` check in the tests).
  - [x] The post defines censoring (still playing, awaiting a first draft),
    takes each player's ending from his final eligible season (a missed
    season is not an ending), and fixes his group at his position in his
    first eligible season, in the nine groups of the 2026-10-24 eligibility
    post.
  - [x] The post reports how many NFL entrants are ruled out because the
    clock puts their entry before their first eligible season, and says in
    plain language why they are missing from the curves.
  - [x] The post shows, on one group, how each season's chance is computed
    from the players still at risk, and explains in plain language before
    naming Aalen-Johansen why that differs from a simple share.
  - [x] The post compares every NFL route for players with and without a
    matched recruiting record, the check on the estimated clock.
  - [x] A fan can hover any curve point and read the group, season, share,
    interval and players at risk; every number in the prose is an inline
    variable (the title states the finding as of the last revision).
  - [x] Named players show each ending, their paths computed from the data
    and linked to their Explorer page (offensive linemen unlinked), and the
    post says the curves describe groups, not any one player's chances.
  - [x] The functions that build the competing-risks frame and the curves
    are tested (`testthat`), including a fixture where the estimate
    matches a hand-computed Aalen-Johansen value.
- **Depends on:** the `outcomes` label fixes found 2026-11-22 (drafted
  players labeled `left_data` after a final season with no stat line, and
  labeled `signed_udfa` when the pick's id differs from the stat id);
  without them the drafted curves are understated, most for linemen.
- **Out of scope:** covariate models, cause-specific hazard regressions or
  forecasts (F17); NFL careers after entry (F19); a new published table
  (decision 0041: build on the fly from `outcomes`).
- **Cost:** 0 CFBD calls; no new tables; `survival::survfit()` multi-state
  (installed), optionally `tidycmprsk`/`ggsurvfit` in Suggests. Decision
  record: none (whether F17 treats a final season off every roster as an
  ending is F17's call).
- **Review:** feature-reviewer 2026-11-22: aligned after changes (8
  findings, all applied); 2026-11-25: criteria revised to the post as
  written, aligned after changes (all applied)
- **Tasks:**
<!-- tasks F24 -->
- [x] [#97](https://github.com/ngiangre/cfb2nfl/issues/97) Post: how college careers end, by position, as competing outcomes over time (F24)
- [x] [PR #98](https://github.com/ngiangre/cfb2nfl/pull/98) docs(product): F24 competing-outcomes post card
- [x] [PR #101](https://github.com/ngiangre/cfb2nfl/pull/101) feat(post): how college careers end, by position, as competing outcomes (F24)
- [x] [#109](https://github.com/ngiangre/cfb2nfl/issues/109) Revise the career-endings post for the roster population of outcomes
- [x] [PR #115](https://github.com/ngiangre/cfb2nfl/pull/115) docs(post): career endings on the roster population; fix the site build (F24)
- [x] [PR #122](https://github.com/ngiangre/cfb2nfl/pull/122) docs(posts): build the career endings post up to its probabilities (F24)
- [x] [PR #124](https://github.com/ngiangre/cfb2nfl/pull/124) docs(posts): finish the career endings post and revise F24 to it (F24)
- [x] [PR #125](https://github.com/ngiangre/cfb2nfl/pull/125) docs(product): sync feature task links after F24 ships (F24)
<!-- /tasks -->

### F25 · Investigations as a figure wall of cards that graduate to the rest of the site

- **Goals:** G1, G3, C1 · **Personas:** P1 (P2 via each card's code) ·
  **Status:** shipped (2026-11-27: all 16 posts migrated to 71 cards; the
  wall, glossary, checker and graduation are live)
- **Links:** issue #127; supersedes F16 once decision 0054 lands (F16 →
  superseded by F25); replaces F14's Blog index page and its navbar entry;
  lays the ground for F21
- **Why:** after 16 dated posts the figures are what readers come back to,
  but the prose still reads as AI-written despite rounds of rules, the
  one-sentence titles cannot be scanned, about 113 helpers are redefined
  inline, and a flat date-ordered index cannot answer "every QB figure" or
  "everything about transfers". P1 wants to scroll and filter every figure
  the project has made, open one to probe it, and see which ideas became
  standing parts of the site. Most of what it delivers is G3 (a click or
  two to a figure, probing at finer grain, phones); it sits under G1
  because it changes how G1's questions are answered and tracked, and
  rewrites G1's "has a dated post" signal.
- **Acceptance criteria:**
  - [x] A fan can scroll the Investigations page as a grid of cards, each
    showing its question, a static thumbnail, a status pill (sketch /
    investigation / graduated) and its tags, with images loading as they
    scroll and a single column at a 390 px viewport.
  - [x] A fan can narrow the grid with a search box (matching the question
    and the figure's alt text) and by clicking any tag, and open any card to
    its own page with the interactive version of the figure and its code.
  - [x] Every card has a figure (a table only sits under one) whose title
    and subtitle say what is shown, so the thumbnail passes the card
    reviewer on the thumbnail alone; the card page carries no narrative
    prose beyond the question and its follow-ups.
  - [x] Every term and method a card uses is defined on the card (in the
    figure's subtitle or caption, a definitions table under it, or the
    card's glossary footer from `inst/cards/terms.yml`), with
    reader-facing labels and no column names, and every card page passes
    the `site-personas` P1 walkthrough.
  - [x] Every number in a card's title, subtitle, annotation or table is
    computed from the data, not typed in; the style check flags numeric
    literals in title and subtitle strings.
  - [x] Each card page shows the `data-latest` release date it was rendered
    from, its card id and URL never change once published, and its visible
    code fold reproduces the figure from `cfb2nfl.duckdb` (decision 0040).
  - [x] A card's thumbnail and its page always show the same data vintage.
    The style check fails a card with an unapproved tag, missing alt text,
    no figure, or a missing thumbnail or one older than the card's code or
    the `R/` functions it calls; a newer data release only reports the card
    as stale (it does not fail the build).
  - [x] Tags come only from an approved vocabulary. Every question tag has an
    entry in `questions.yml` with its status (a question marked not
    answerable carries a one-line reason, shown on its cards), and
    filtering the wall by a question tag shows every card behind it.
  - [x] Every card follow-up links to a question tag in `questions.yml` or
    to a feature in `features.md`.
  - [x] A migration ledger maps every section of the 16 dated posts (Data
    and Results alike) to a card, a merge or a drop with a reason; the
    population and outcome definitions from dropped Data tables stay
    reachable from every card that uses them; each old post URL redirects.
  - [x] At least one card has graduated to Explorer, Analysis or another
    page, which renders the figure from a tested `R/` builder and links back
    to the card, and the card shows where it went.
  - [x] No card redefines a shared helper (`fmt`, `pct`, `wilson`, team
    colors, the card theme); they live in `R/` with tests.
- **Out of scope:** displaying or filtering by question status on the wall,
  and the standalone question board (F21); new analyses (new cards belong
  to the feature their question serves) and any change to analyses or the
  data model during migration (figures move and are retitled, not
  recomputed into new results; decision 0041 still applies to a builder
  promoted at graduation); Explorer or Analysis redesign beyond the one
  graduated card; multi-tag (AND) filtering beyond Quarto's listing;
  interactive thumbnails.
- **Order:** the pilot posts stay up until decision 0054 is accepted;
  redirects land with or after it.
- **Cost:** 0 CFBD calls; no new data tables; new registries
  `inst/cards/tags.yml`, `questions.yml` and the migration ledger;
  `site.yaml` render time for about 70 cards (measured early). Decision
  record 0054 (supersedes or amends 0015 and 0025, and 0040 where it
  applies) and a `goals.md` signal change for G1 ("has a dated post") and
  G3 ("every Results section"), written after the pilot.
- **Review:** feature-reviewer 2026-11-26: aligned after changes (7
  findings, all applied)
- **Tasks:**
<!-- tasks F25 -->
- [x] [#127](https://github.com/ngiangre/cfb2nfl/issues/127) Rework Investigations into a figure wall of cards that graduates ideas to the rest of the site
- [x] [#131](https://github.com/ngiangre/cfb2nfl/issues/131) Shared post helpers, the card theme and card_thumbnail() in R/ (F25)
- [x] [#132](https://github.com/ngiangre/cfb2nfl/issues/132) Card template, approved tags, questions registry, check_card_style() and the figure wall page (F25)
- [x] [#133](https://github.com/ngiangre/cfb2nfl/issues/133) Pilot: migrate the draft-outcomes posts to cards and graduate one card (F25)
- [x] [#134](https://github.com/ngiangre/cfb2nfl/issues/134) Decision 0054, goals.md signals and AGENTS.md for the figure wall (F25)
- [x] [PR #135](https://github.com/ngiangre/cfb2nfl/pull/135) docs(product): add the F25 figure wall card and sync task links (F25)
- [x] [PR #136](https://github.com/ngiangre/cfb2nfl/pull/136) feat(cards): shared number helpers and card thumbnail helpers (F25)
- [x] [PR #137](https://github.com/ngiangre/cfb2nfl/pull/137) docs(product): mark F25 in progress and sync task links (F25)
- [x] [PR #140](https://github.com/ngiangre/cfb2nfl/pull/140) feat(cards): Investigations figure wall, card template and card style checks (F25)
- [x] [PR #141](https://github.com/ngiangre/cfb2nfl/pull/141) feat(cards): pilot cards from the three draft-outcome posts, one graduated (F25)
- [x] [PR #142](https://github.com/ngiangre/cfb2nfl/pull/142) docs(decisions): figure cards replace dated posts; retire the post rules (F25)
- [x] [PR #143](https://github.com/ngiangre/cfb2nfl/pull/143) fix(site): let the Investigations wall tiles resize to fit a phone (F25)
- [x] [#144](https://github.com/ngiangre/cfb2nfl/issues/144) Migrate the programs and conferences posts to cards (F25)
- [x] [#145](https://github.com/ngiangre/cfb2nfl/issues/145) Migrate the player movement posts to cards (F25)
- [x] [#146](https://github.com/ngiangre/cfb2nfl/issues/146) Migrate the career shape posts to cards (F25)
- [x] [#147](https://github.com/ngiangre/cfb2nfl/issues/147) Migrate the coaches and combine posts to cards (F25)
- [x] [#148](https://github.com/ngiangre/cfb2nfl/issues/148) Migrate the game-flow post to cards (F25)
- [x] [PR #149](https://github.com/ngiangre/cfb2nfl/pull/149) feat(cards): migrate coaches and combine posts to figure cards (F25)
- [x] [PR #150](https://github.com/ngiangre/cfb2nfl/pull/150) Migrate the programs posts into figure cards (F25)
- [x] [PR #151](https://github.com/ngiangre/cfb2nfl/pull/151) feat(cards): game-flow cards for Georgia vs Missouri (F25)
- [x] [PR #152](https://github.com/ngiangre/cfb2nfl/pull/152) Migrate the movement posts to figure cards (F25)
- [x] [PR #153](https://github.com/ngiangre/cfb2nfl/pull/153) fix(cards): check the footer chunk and stock palettes (F25)
- [x] [PR #154](https://github.com/ngiangre/cfb2nfl/pull/154) fix(cards): run the card hook against the card's own repository (F25)
- [x] [PR #155](https://github.com/ngiangre/cfb2nfl/pull/155) feat(cards): career-shape figure cards from four dated posts (F25)
- [x] [PR #156](https://github.com/ngiangre/cfb2nfl/pull/156) fix(site): Investigations is the figure wall alone; report unclosed card chunks (F25)
- [x] [PR #157](https://github.com/ngiangre/cfb2nfl/pull/157) fix(site): declare forcats, used by eight cards; test card packages (F25)
- [x] [PR #158](https://github.com/ngiangre/cfb2nfl/pull/158) docs(product): mark F25 shipped and sync task links (F25)
- [x] [PR #159](https://github.com/ngiangre/cfb2nfl/pull/159) fix(site): render the card wall tag buttons, not code blocks (F25)
- [x] [PR #160](https://github.com/ngiangre/cfb2nfl/pull/160) feat(cards): split undrafted signings by position group (F25)
- [x] [PR #161](https://github.com/ngiangre/cfb2nfl/pull/161) feat(cards): school-by-position cards; conference colours on the undrafted card (F25)
- [x] [PR #163](https://github.com/ngiangre/cfb2nfl/pull/163) feat(cards): roster paths by season and season EPA leaders cards (F25)
- [x] [PR #164](https://github.com/ngiangre/cfb2nfl/pull/164) feat(cards): split the study-population flow chart's drafted leaf by round (F25)
- [x] [PR #166](https://github.com/ngiangre/cfb2nfl/pull/166) feat(cards): discrete-time competing-risks model card for career endings (F25)
- [x] [PR #167](https://github.com/ngiangre/cfb2nfl/pull/167) feat(cards): animated stats-recorded-by-position card (F25)
- [x] [#170](https://github.com/ngiangre/cfb2nfl/issues/170) Card: does winning come before a school's draftees or after them? (F25)
- [x] [#172](https://github.com/ngiangre/cfb2nfl/issues/172) Card: are NFL-bound players less likely to have a postseason stat line? Two 2x2 tables, by team and conference (F25)
- [x] [PR #177](https://github.com/ngiangre/cfb2nfl/pull/177) feat(cards): per-game stat distributions by position group and conference (F25)
- [x] [PR #181](https://github.com/ngiangre/cfb2nfl/pull/181) feat(cards): postseason statistics by NFL outcome, playoff and position (F25)
- [x] [PR #182](https://github.com/ngiangre/cfb2nfl/pull/182) docs(product): sync task links after #172 ships (F25)
- [x] [#185](https://github.com/ngiangre/cfb2nfl/issues/185) Card: which future NFL players were their college teams most better with? (F25)
- [x] [#186](https://github.com/ngiangre/cfb2nfl/issues/186) Card: which schools rose and fell together? (F25)
- [x] [PR #188](https://github.com/ngiangre/cfb2nfl/pull/188) docs(plans): drop the winning-direction question (F25)
<!-- /tasks -->

### F21 · Question status board

- **Goals:** G1, G3 · **Personas:** P1 · **Status:** idea
- **Why:** P1 needs to see every question's status (answered, in progress,
  not answerable and why); today that lives in issue #11's triage comment
  and scattered `followups:`.
- **Tasks:**
<!-- tasks F21 -->
- [x] [#11](https://github.com/ngiangre/cfb2nfl/issues/11) Questions
<!-- /tasks -->

### F20 · Assistant-coach data feasibility post

- **Goals:** G1 · **Personas:** P1 · **Status:** idea
- **Links:** VISION §9
- **Tasks:**
<!-- tasks F20 -->
<!-- /tasks -->

## G2 · Forecast draft outcomes honestly

### F17 · Per-position draft forecast (explanatory and predictive)

- **Goals:** G2 · **Personas:** P1, P2 · **Status:** in progress
- **Links:** VISION §5–§7, decisions 0058, 0074, 0076; `R/model.R` carries
  the folds, the naive baseline and the stage-1 exit model
- **Why:** the project's big initiative (VISION §1): after each season, how
  likely is a player to enter the NFL, be drafted or sign undrafted, and in
  which round. The 2027 draft is the first milestone (decision 0058).
- **Acceptance criteria:**
  - [x] Each forecast question in `inst/cards/questions.yml` has its six-part
    spec (decisions 0058, 0059, 0076) and cards that justify it: one
    `Exit forecast` (the five readings merged, decision 0076 item 9) and
    `Draft round`.
  - [x] The fan heuristic (position, recruiting stars with "unrated" a
    category, conference tier, eligible-season index, team) is scored by
    rolling origin over the 2022–2026 classes: joint log loss, per-state
    calibration, predicted exits and top-N precision, each with a bootstrap
    interval (decision 0076).
  - [x] The registry declares the stage-1 model's terms: a
    `model_terms:` field on `inst/ontology/features.yml` (e.g.
    `eligible_season_index:factor`, `hs_rating:eligible_season_index`) that
    `contract_timing()` gates to in-career-or-earlier features only. No new
    outcome label: the response is the existing `status_end_of_season`.
  - [x] The exit model, per position group with a declared training window per
    feature tier, is scored on the same folds; the page reports where it ranks
    well (15–28 points above a guess) and where it over-predicts the rare
    exits.
  - [x] The exit question is one two-stage model (plan:
    `plans/two-stage-forecast.md`). Stage 1 predicts, per draft-eligible
    player-season, the mutually exclusive state at the end of the season
    (`status_end_of_season`: continuing / drafted / signed undrafted free
    agent / final roster season without NFL entry / left the data; the
    row-by-row `status_end_of_season`, not a career-level reclassification)
    with a discrete-time multinomial model (`nnet::multinom`), `censored`
    rows dropped; every row keeps its state, no data is dropped for the
    mixing of early exits and used-up eligibility, and the probabilities sum
    to one by construction.
    Stage 2 (draft round and pick given drafted) waits until stage 1 passes.
  - [x] Stage 1 is a `nnet::multinom` with team as a plain factor (decision
    0074's feature set), team-free `mgcv` GAM rejected on cost: 535 s against
    12.9 s on synthetic data of the real shape. The season-varying baseline
    hazard enters as `eligible_season_index` (factor) and its interaction
    with recruiting rating as declared model terms.
  - [x] Every term is interacted with position group (one fit per group), so
    slopes and intercepts differ by position; thin groups merge into `other`
    by a declared minimum-count rule, and any state a group never sees is
    reported rather than silently predicted.
  - [x] Stage 1 is scored on the rolling-origin folds with multinomial log
    loss, per-event calibration, predicted against observed exits and top-N
    precision on the entry ranking, each with a bootstrap interval clustered
    by person; the row-level probabilities are published so the page derives
    its threshold curves; the `left_data`-as-state versus dropped sensitivity
    is reported; the analysis page's rung panels are replaced.
  - [ ] Before the 2027 draft, the after-season forecast for every
    draft-eligible player is frozen as its own release
    (`forecast-2027-after-season`: predictions, training-table snapshot,
    manifest), and a card scores it after the draft.
  - [ ] A fan can look up a named player and see their forecast
    probabilities (Explorer or a card).
- **Out of scope:** combine data (F27); pick-level prediction until stage 2
  (draft round and pick given drafted) is taken up; causal claims.
- **Cost:** 0 CFBD calls for the models; the play-level tier relies on the
  2023–2024 play-stats backfill (about 1,700 calls per season, spread over
  months, F04).
- **Tasks:**
<!-- tasks F17 -->
- [x] [#104](https://github.com/ngiangre/cfb2nfl/issues/104) Model population: roster player-seasons, matching outcomes
- [x] [PR #117](https://github.com/ngiangre/cfb2nfl/pull/117) fix(outcomes): nickname pick links; model table on the roster population (F22, F17)
- [x] [PR #206](https://github.com/ngiangre/cfb2nfl/pull/206) docs(vision): rewrite the vision around the forecast ladder and the 2027 draft (F17)
- [x] [PR #207](https://github.com/ngiangre/cfb2nfl/pull/207) docs(cards): gap cards behind the drafted, undrafted and round forecast questions (F17)
- [x] [PR #208](https://github.com/ngiangre/cfb2nfl/pull/208) docs(forecast): split the undrafted path with a career-end step (F17)
- [x] [PR #210](https://github.com/ngiangre/cfb2nfl/pull/210) docs(cards): card review chunk 1, how seasons and careers end (F17)
- [x] [PR #211](https://github.com/ngiangre/cfb2nfl/pull/211) docs(cards): card review chunk 2, tag the base-rate cards (F17)
- [x] [PR #212](https://github.com/ngiangre/cfb2nfl/pull/212) docs(cards): card review chunk 3, who shows up in the stats (F17)
- [x] [PR #213](https://github.com/ngiangre/cfb2nfl/pull/213) docs(cards): card review chunk 4, tag the career-shape cards (F17)
- [x] [PR #214](https://github.com/ngiangre/cfb2nfl/pull/214) docs(cards): card review chunk 5, programs, conferences and schools (F17)
- [x] [PR #216](https://github.com/ngiangre/cfb2nfl/pull/216) docs(cards): card review chunk 6, coaches (F17)
- [x] [PR #217](https://github.com/ngiangre/cfb2nfl/pull/217) docs(cards): card review chunk 7, movement and position (F17)
- [x] [PR #218](https://github.com/ngiangre/cfb2nfl/pull/218) docs(cards): card review chunk 8, the combine link gap (F17, F27)
- [x] [PR #219](https://github.com/ngiangre/cfb2nfl/pull/219) docs(cards): card review chunk 9, the Georgia vs Missouri game (F17)
- [x] [PR #220](https://github.com/ngiangre/cfb2nfl/pull/220) docs(product): sync feature task lists after the card review (F17)
- [x] [#221](https://github.com/ngiangre/cfb2nfl/issues/221) Card: are players drafted more often in the seasons after they transfer? (F08)
- [x] [#222](https://github.com/ngiangre/cfb2nfl/issues/222) Card: are players drafted less often after their head coach changes? (F09)
- [x] [#228](https://github.com/ngiangre/cfb2nfl/issues/228) docs(forecast): a six-part spec and a justifying card for each forecast question (F17)
- [x] [#229](https://github.com/ngiangre/cfb2nfl/issues/229) feat(model): forecast features in model_table, by feature tier and position group (F17)
- [x] [#230](https://github.com/ngiangre/cfb2nfl/issues/230) feat(model): rolling-origin evaluation, the naive baseline and the pass rule (F17)
- [ ] [#231](https://github.com/ngiangre/cfb2nfl/issues/231) feat(model): the NFL entry model per position group, scored against the baseline (F17)
- [x] [#232](https://github.com/ngiangre/cfb2nfl/issues/232) feat(model): stage-1 exit model: decision, registry, response and fit (F17)
- [x] [#233](https://github.com/ngiangre/cfb2nfl/issues/233) feat(model): score the stage-1 exit model and replace the rung panels (F17)
- [ ] [#234](https://github.com/ngiangre/cfb2nfl/issues/234) feat(model): stage-2 draft round and pick conditional on drafted (F17)
- [ ] [#235](https://github.com/ngiangre/cfb2nfl/issues/235) feat(release): freeze forecast-2027-after-season before the draft and score it after (F17)
- [ ] [#236](https://github.com/ngiangre/cfb2nfl/issues/236) feat(explorer): look up a named player's forecast probabilities (F17)
- [x] [PR #237](https://github.com/ngiangre/cfb2nfl/pull/237) docs(product): ship F22, link the F17 forecast issues, renumber F26 slice 1 decision
- [x] [PR #241](https://github.com/ngiangre/cfb2nfl/pull/241) docs(forecast): six-part specs for every forecast question (F17)
- [x] [PR #268](https://github.com/ngiangre/cfb2nfl/pull/268) feat(model): the forecast input scaffolding (F17, #229)
- [x] [PR #269](https://github.com/ngiangre/cfb2nfl/pull/269) feat(model): the play-level feature tier (F17, #229)
- [x] [PR #270](https://github.com/ngiangre/cfb2nfl/pull/270) fix(model): sum a transferred season's stints in the season-stat join (F17, #229)
- [x] [PR #272](https://github.com/ngiangre/cfb2nfl/pull/272) feat(model): rolling-origin evaluation and the naive baseline (F17)
<!-- /tasks -->

### F27 · A pre-draft forecast with combine data, set beside the after-season one

- **Goals:** G2, C1 · **Personas:** P1, P2 · **Status:** idea
- **Links:** decisions 0043, 0058; builds on F05 and F17
- **Why:** between the end of the season and the draft, fans learn who was
  invited to the combine and how they tested. P1 wants to know how much
  that changes a player's chances; P2 wants to know what the combine adds
  over in-career data alone. Decision 0058 sets two forecast moments
  (after-season, pre-draft) and keeps combine data out of the first.
- **Acceptance criteria:**
  - [ ] For each forecast question that has passed the decision 0058 bar,
    scored by rolling origin over 2022–2026 with and without the combine
    tier on the same folds: log loss, calibration and top-N precision, each
    with its fold-to-fold spread, shown on a card by position group.
  - [ ] In the pre-draft training table, every eligible row has an invite
    status (`invited` / `no record`, never NA), and measurables are
    non-missing only for invitees (a contract checks both).
  - [ ] In training and at forecast time, the combine feature uses only
    links available before the draft (`name_school`, never `draft_slot`,
    which needs the outcome). The card reports the linked share of invitees,
    drafted vs undrafted, under that rule, and how much of the combine's
    gain survives once the gap is accounted for.
  - [ ] A fan can look up a named 2027 draft-eligible player and see the
    after-season and pre-draft probabilities side by side, with the
    combine's change highlighted.
  - [ ] A pre-draft 2027 forecast is frozen as its own release
    (`forecast-2027-pre-draft`) before the draft, beside F17's frozen
    after-season release, and both are scored after it.
- **Out of scope:** combine data in the after-season forecast; pro-day
  results; pick-level prediction.
- **Cost:** 0 CFBD calls (combine is nflverse); no new tables; a decision
  record if the combine link changes.
- **Tasks:**
<!-- tasks F27 -->
- [x] [PR #218](https://github.com/ngiangre/cfb2nfl/pull/218) docs(cards): card review chunk 8, the combine link gap (F17, F27)
<!-- /tasks -->

### F31 · A model leaderboard: many candidates scored on the same folds

- **Goals:** G2, C1 · **Personas:** P1, P2 · **Status:** accepted
- **Links:** decisions 0041, 0058, 0076, 0079; builds on F17 and on F30
  Step 5 (the forecast task/candidate interface and stored fits,
  `plans/f30-close-out.md`, to be recorded as decision 0083);
  feeds F27, F32 and stage 2 (#234)
- **Why:** F17 ships one exit forecast with an additive diagnostic. Whether
  it is the right model is still open: no other engine, feature set or
  pooling choice has been scored against it on the same rows. P2 wants to
  see which modeling choices matter and by how much, with the uncertainty
  shown. P1 wants to trust that the forecast on the site beat the
  alternatives fairly, not by luck of one fold or of trying many models.
- **Acceptance criteria:**
  - [ ] The exit task is scored for a first set of candidates: the F17
    baseline (`exit_full`), `exit_additive`, a pooled fit with position
    group as a predictor, one penalized multinomial, one tree ensemble and
    the training-share null model. A new candidate is added without editing
    any function body, and an unchanged candidate is never refit.
  - [ ] Every candidate is scored out of time on the same draft-class folds
    (2022 to 2026), the same rows and the same bootstrap draws, so
    differences from the baseline are paired; a contract fails if two
    candidates of one task were scored on different rows.
  - [ ] A leaderboard table per task: one row per candidate with each
    metric's estimate and interval (joint log loss primary, calibration,
    top-N precision), the paired difference from the baseline with its
    interval, and fit time. Rankings never mix tasks.
  - [ ] Leaderboard figures, following the card rules: the primary metric by
    candidate with intervals (baseline highlighted, the rest dark grey), and
    the metric by draft class, so a reader sees whether a lead holds every
    year.
  - [ ] A fan can read, in plain words computed from the table, whether any
    alternative beat the published model, and by how much.
  - [ ] The published forecast stays the F17 model unless a candidate beats
    it under a stated multiplicity rule: candidates are ranked by joint log
    loss pooled over the 2022 to 2025 folds, and the single best one must
    also beat the baseline on the held-back 2026 class, with the paired
    interval excluding zero. The 2026 class is the holdout for this round
    only; a later round of candidates before the freeze needs a new rule in
    the decision record. The page reports the rule and both results. A
    switch is its own decision record.
  - [ ] Any switch lands before F17's frozen `forecast-2027-after-season`
    release; after the freeze the leaderboard only scores later candidates
    and never changes a frozen release.
  - [ ] Adding the first candidate set raises the measured cold
    `tar_make()` by no more than the minutes set in the decision record, or
    expensive candidates run behind a flag that the page records.
- **Out of scope:** explaining predictions (SHAP, F32); hyperparameter
  search beyond the listed candidates (a tuning grid is a later candidate
  type, with tuning nested inside each fold's training seasons); pre-draft
  candidates with combine data (F27 adds them); stage 2 draft-round models
  (#234, a second task through the same leaderboard).
- **Cost:** 0 CFBD calls; the leaderboard scores are target-only until a
  second consumer (decision 0041), never a new published table; one card
  or an Analysis section; the penalized-multinomial and tree-ensemble
  engine packages (for example `glmnet`, `ranger` or `xgboost`) in
  Suggests; one decision record, numbered after F30's (0083 to 0085), for
  the primary metric, the multiplicity rule, the switch rule and the build
  budget.
- **Order:** after F30 Step 5 ships. It must not delay F17's 2027
  after-season freeze or its named-player lookup; if time is short before
  the 2027 draft, F17 goes first (the maintainer's call). A switch not
  decided by the freeze date the maintainer sets is dropped for 2027, and
  the baseline ships.
- **Review:** feature-reviewer 2026-12-28: aligned after changes (6);
  re-review 2026-12-28: aligned after changes (3), all applied; third
  pass 2026-12-28: aligned
- **Tasks:**
<!-- tasks F31 -->
- [ ] [#299](https://github.com/ngiangre/cfb2nfl/issues/299) docs(decisions): leaderboard primary metric, multiplicity rule and switch rule (F31)
- [ ] [#300](https://github.com/ngiangre/cfb2nfl/issues/300) feat(model): register and score the first exit-model candidates on paired folds (F31)
- [ ] [#301](https://github.com/ngiangre/cfb2nfl/issues/301) feat(model): build the leaderboard table and apply the selection rule (F31)
- [ ] [#302](https://github.com/ngiangre/cfb2nfl/issues/302) docs(cards): which model forecasts best, and did any beat the published one? (F31)
<!-- /tasks -->

### F32 · Why the forecast says what it says: SHAP explanations from the stored fits

- **Goals:** G2, C1 · **Personas:** P1, P2 · **Status:** accepted
- **Links:** decisions 0058, 0076, 0079; builds on F30 Step 5 (stored
  fits, `forecast_fold_fits`), F17 (the frozen release and the
  named-player lookup, #236) and F31 (which candidates are worth
  explaining); VISION §5 (association, not causation)
- **Why:** a probability alone does not tell P1 why a named player is
  likely to be drafted, or P2 which features drive each exit state in each
  position group. Explanations computed from the very fits that produced
  the published probabilities let both check that the model leans on
  sensible signals, which is part of trusting it (C1).
- **Acceptance criteria:**
  - [ ] For any stored fit, predictions are explained without a refit: one
    attribution per original feature (team, stars, season index, not dummy
    columns) and per exit state, recording the position-group fit each row
    came from. The same explanation runs interactively from a stored fit and
    as a pipeline target, giving identical values.
  - [ ] Explanations cannot leak: an explanation is refused unless its
    background rows come from the fit's own training seasons, checked
    against the training rows the fit records, never the assessed draft
    class.
  - [ ] A contract checks additivity: for every explained row and state, the
    baseline plus the attributions equals the predicted probability within
    a stated tolerance, and the explained predictions match the published
    fold probabilities.
  - [ ] A figure of the features that move each exit state most, by position
    group, for the published model, and for F31's runner-up when its
    paired difference from the published model has an interval including
    zero. Every explained candidate keeps its fits (`keep_fit: true`);
    a candidate whose fits are not kept cannot be explained.
  - [ ] (Second slice.) A fan looking up a named player on the forecast page
    sees the features behind that player's drafted probability, worded as
    association ("players with this profile were drafted more often"),
    never as cause. The explanation comes from the fit behind the frozen
    2027 release, recorded in its manifest, and a contract checks that the
    fit's training rows exclude the 2027 class.
- **Out of scope:** causal effects of any feature; explanations of
  candidates F31 does not rank near the top; global surrogate models.
- **Cost:** 0 CFBD calls; attributions target-only, never in the DuckDB;
  Kernel SHAP compute per explained fit (explained rows sampled if the cold
  build needs it); `kernelshap` and `shapviz` in Suggests; one decision
  record, numbered after F30's and F31's, for the explanation method and
  the additivity tolerance.
- **Order:** the first slice (the position-group figure plus the leakage
  and additivity contracts) needs only F30 Step 5, since it explains the
  published model; the runner-up waits for F31's leaderboard; the
  named-player view is a second slice after F17's lookup (#236) ships. It
  must not delay F17's freeze or its named-player lookup.
- **Review:** feature-reviewer 2026-12-28: aligned after changes (4), all
  applied; re-review 2026-12-28: aligned
- **Tasks:**
<!-- tasks F32 -->
- [ ] [#303](https://github.com/ngiangre/cfb2nfl/issues/303) feat(model): SHAP explanations from stored fits with a training-only background (F32)
- [ ] [#304](https://github.com/ngiangre/cfb2nfl/issues/304) feat(model): cache SHAP explanations behind an additivity contract (F32)
- [ ] [#305](https://github.com/ngiangre/cfb2nfl/issues/305) docs(cards): which player traits move each career ending most, by position group? (F32)
- [ ] [#306](https://github.com/ngiangre/cfb2nfl/issues/306) feat(explorer): show the features behind a named player's drafted probability (F32)
<!-- /tasks -->

## G3 · Let fans go from a question to an answer to the next question

### F13 · Interactive Explorer

- **Goals:** G3 · **Personas:** P1 · **Status:** shipped
- **Links:** decision 0046; `plans/explorer.md`
- **Tasks:**
<!-- tasks F13 -->
- [x] [#70](https://github.com/ngiangre/cfb2nfl/issues/70) feat(site): interactive explorer replacing the Visualizations page (teams, game timelines, players, combine, map)
- [x] [#78](https://github.com/ngiangre/cfb2nfl/issues/78) Explorer Suggestions
- [x] [#84](https://github.com/ngiangre/cfb2nfl/issues/84) Explorer Suggestions
- [x] [#87](https://github.com/ngiangre/cfb2nfl/issues/87) Show college and NFL jersey numbers alongside position on Explore pages
- [x] [#89](https://github.com/ngiangre/cfb2nfl/issues/89) Combine explorer: label UDFAs who made NFL rosters; clarify Draft pending
- [x] [#110](https://github.com/ngiangre/cfb2nfl/issues/110) Explorer: player outcomes rebuilt on the roster population of outcomes
- [x] [PR #118](https://github.com/ngiangre/cfb2nfl/pull/118) docs(posts): revise outcome posts for the roster population; Explorer lists NFL entrants without a stat line
- [x] [#128](https://github.com/ngiangre/cfb2nfl/issues/128) Explorer revisions: bolder team line, play-text players in game view, drop Team dropdown on Players/Combine, fix Combine 3D plot
- [x] [PR #129](https://github.com/ngiangre/cfb2nfl/pull/129) feat(explorer): play-text players, bolder team line, hide Team on Players/Combine, size the Combine 3D plot (F13)
- [x] [PR #130](https://github.com/ngiangre/cfb2nfl/pull/130) docs(product): mark F13 shipped after the #128 Explorer revisions (F13)
- [x] [#189](https://github.com/ngiangre/cfb2nfl/issues/189) Explorer Players tab: outcome lanes and filter to compare drafted, UDFA and no-NFL players
- [x] [PR #202](https://github.com/ngiangre/cfb2nfl/pull/202) feat(explorer): outcome lanes and Show filter on the Players tab (F13)
- [x] [PR #204](https://github.com/ngiangre/cfb2nfl/pull/204) fix(explorer): key a split transfer's seasons on one person (F13)
- [x] [PR #205](https://github.com/ngiangre/cfb2nfl/pull/205) docs(product): sync feature task lists after #204 (F13)
<!-- /tasks -->

### F06 · Team and conference geography

- **Goals:** G3 · **Personas:** P1 · **Status:** shipped
- **Links:** decision 0047
- **Tasks:**
<!-- tasks F06 -->
- [x] [#48](https://github.com/ngiangre/cfb2nfl/issues/48) feat(data): team and conference geography from /teams location (map)
<!-- /tasks -->

### F14 · Fan pages: Home, About, Explore hub, Blog index

- **Goals:** G3 · **Personas:** P1 · **Status:** shipped
- **Links:** decision 0006
- **Tasks:**
<!-- tasks F14 -->
- [x] [PR #116](https://github.com/ngiangre/cfb2nfl/pull/116) ci(site): deploy Pages in a separate job
<!-- /tasks -->

### F18 · querychat companion app

- **Goals:** G3 · **Personas:** P1 · **Status:** deferred (2026-11-22, not
  for now)
- **Links:** goals.md G3 "Not this goal"
- **Tasks:**
<!-- tasks F18 -->
<!-- /tasks -->

### F29 · See how a player, a team and a season connect, in football words

- **Goals:** G3 · **Personas:** P1 · **Status:** accepted
- **Links:** `inst/cards/terms.yml` (the glossary); `vignettes/about.qmd`
- **Why:** F26's semantic map is for researchers, so a fan who wonders "how
  does a recruit become a draft pick in this data, and what counts as a
  transfer?" has no picture of it. The Explorer shows numbers, not how the
  things behind them relate.
- **Acceptance criteria:**
  - [ ] One figure card (`vignettes/card-<id>.qmd`, e.g. "How does a recruit
    become a draft pick in this data?") is reachable in one click from Home
    or About. At a 390 px viewport there is no sideways scroll, and every
    part (recruit, player, team, season, game, transfer, draft, NFL entry)
    is tappable, shows a one-sentence meaning and links to an Explorer tab
    or card. A test fails on a missing or broken link.
  - [ ] Every label and meaning comes from `inst/cards/terms.yml`, with the
    missing plain player, team, season and game entries added there first;
    a test fails if the figure shows a label or meaning that is not a
    glossary entry.
  - [ ] The figure states in plain words what counts as a transfer, shows
    that cards read it two ways (`transfer-event` on stat-line seasons,
    `roster-transfer`), and links one card for each. A usability pass (the
    `site-personas` skill, P1) finds a fan can answer "what is a transfer?"
    without the Data page.
- **Out of scope:** the researcher's semantic map and ontology download
  (F26); no change to the Data page or F26's map; explaining the pipeline,
  id linking or contracts; new data.
- **Cost:** 0 CFBD calls; no dependency on F26. Built from glossary entries
  and a few hand-declared links in the card, using `card_interactive()`
  tooltips and the `terms:` footer; no new `R/` file or decision record.
  It could later be generated from `model.yml`.
- **Review:** feature-reviewer 2026-12-07: aligned after changes (4, all
  applied: cost dependency dropped, glossary-only labels, transfer wording,
  testable criterion 1; built as a figure card).
- **Tasks:**
<!-- tasks F29 -->
<!-- /tasks -->

## G4 · Follow players into the NFL

### F22 · NFL outcome labels: draft-slot bridge, longevity, outcomes table over every roster player-season

- **Goals:** G4, G2, C1 · **Personas:** P1, P2 · **Status:** shipped
  (2026-12-07; reopened 2026-11-24 for the roster population)
- **Links:** decisions 0014, 0032
- **Why:** the `outcomes` population is player-seasons with a stat line, so
  the denominator a fan reads ("how many players like him get drafted?")
  leaves out offensive linemen, every defender before 2016 (CFBD has no
  defensive stats until then) and final seasons without a stat line: 916 of
  4,095 picks from 2011 to 2026 have no stat line at all. Rosters are
  complete every season, so they define who could have been drafted.
- **Acceptance criteria:**
  - [x] Every roster player-season (reused ids and pre-enrollment seasons
    excluded, issue #114) appears exactly
    once in `outcomes`, each with `has_stat_line` and a season-aware tier;
    the contract fails on a missing tier rather than defaulting. Both
    columns and the tier source are defined in `inst/dict/outcomes.yml`
    and `inst/data-model.md`.
  - [x] Every 2011-2026 pick whose CFBD id is on a roster has a drafted row
    in `outcomes`, linemen and pre-2016 defenders included.
  - [x] No drafted row's `draft_year` differs from the pick's draft year
    (234 today; Kenyon Green, 2022 pick on his 2019 row, is a test case).
  - [x] A pick whose name differs from the college name only by a nickname
    or spelling links to the player (Mitchell/Mitch Trubisky, Mo/Maurice
    Hurst, Obo/Ogbonnia Okoronkwo, Dawaune/Dawuane Smoot, Cam/Cameron
    Sutton as tests), and none is labeled undrafted.
  - [x] Every roster-only player who signed as an undrafted free agent
    (name guard, decision 0032) has `signed_udfa` on one entry row, and no
    drafted player's `gsis_id` is on an undrafted row.
  - [x] Rows past `last_complete_draft` have NA outcomes, never 0, for
    roster-only rows as for stat-line rows.
  - [x] `outcomes` carries each player's first roster season and a flag on
    the row that is that season (never NA, defined in
    `inst/dict/outcomes.yml`); flagged rows are kept, since 1.4% of picks
    enter the NFL right after their first roster season (transfers from
    programs the data does not cover).
  - [x] An imputed `hs_grad_year` is the earlier of the first roster and
    first stat season (decision 0051), flagged by `hs_year_imputed`.
  - [x] A decision record replaces the stat-line population (decision 0032
    and the v1 rule in AGENTS.md) with the roster population for both
    `outcomes` and the model population, and reports before/after row,
    player, eligible and drafted counts.
  - [x] Rebuilding and publishing `outcomes` makes 0 CFBD calls, shown by
    the call log.
- **Out of scope:** revising the posts that read `outcomes` (each owning
  post feature carries its own task); the forecast itself (F17). Explorer
  player outcomes rebuild from the new population with no code change; any
  Explorer page revision is an F13 task.
- **Cost:** 17 CFBD calls once, to re-pull the roster with names (#111);
  otherwise 0 CFBD calls, through a targeted refresh-mode build of
  `outcomes_file` alone (`tar_make(names = outcomes_file, shortcut = TRUE)`
  in a `data-raw/refresh-outcomes.R` like `refresh-nfl.R`) that refuses to
  publish if any CFBD call was made or another parquet changed. `outcomes`
  is written whole, not season-spliced, so no splice schema guard applies;
  the publish and merge happen in one sitting, Monday to Saturday. One
  decision record; schema change to a published table.
- **Review:** feature-reviewer 2026-11-24: aligned after changes (all
  applied)
- **Tasks:**
<!-- tasks F22 -->
- [x] [#99](https://github.com/ngiangre/cfb2nfl/issues/99) fix(outcomes): drafted and undrafted labels lost or misassigned (late entry, id mismatch, namesakes)
- [x] [PR #100](https://github.com/ngiangre/cfb2nfl/pull/100) fix(outcomes): keep late, id-mismatched and namesake NFL labels straight
- [x] [#102](https://github.com/ngiangre/cfb2nfl/issues/102) Outcomes population: roster player-seasons with a stat-line flag, not stat lines only
- [x] [#103](https://github.com/ngiangre/cfb2nfl/issues/103) fix(outcomes): pick name fallback misses nicknames and spellings (Trubisky labeled undrafted)
- [x] [#111](https://github.com/ngiangre/cfb2nfl/issues/111) fix(roster): keep CFBD roster names so roster-only players can match undrafted signings
- [x] [PR #112](https://github.com/ngiangre/cfb2nfl/pull/112) feat(outcomes): every roster player-season, with has_stat_line and tier (F22)
- [x] [PR #113](https://github.com/ngiangre/cfb2nfl/pull/113) fix(roster): keep CFBD names so roster-only players can be matched (F22)
- [x] [#114](https://github.com/ngiangre/cfb2nfl/issues/114) fix(roster): CFBD lists some players before they enrolled (Burrow at Ohio State in 2014)
- [x] [PR #117](https://github.com/ngiangre/cfb2nfl/pull/117) fix(outcomes): nickname pick links; model table on the roster population (F22, F17)
- [x] [PR #119](https://github.com/ngiangre/cfb2nfl/pull/119) fix(outcomes): the eligibility clock follows the NFL three-year rule for unrecruited players (F22)
- [x] [PR #123](https://github.com/ngiangre/cfb2nfl/pull/123) fix(roster): drop roster seasons listed before a matched recruiting class (F22)
- [x] [#187](https://github.com/ngiangre/cfb2nfl/issues/187) fix(outcomes): a transfer's earlier CFBD id is not linked to his NFL id (Bo Nix at Auburn)
- [x] [#200](https://github.com/ngiangre/cfb2nfl/issues/200) docs(outcomes): tell exhausted_undrafted apart from eligibility_exhausted (F22)
- [x] [PR #203](https://github.com/ngiangre/cfb2nfl/pull/203) fix(outcomes): fold a transfer's split CFBD id into his NFL id (F22)
- [x] [PR #223](https://github.com/ngiangre/cfb2nfl/pull/223) docs(outcomes): tell exhausted_undrafted apart from eligibility_exhausted (F22)
- [x] [PR #227](https://github.com/ngiangre/cfb2nfl/pull/227) fix(check): declare person_id as a global variable
- [x] [PR #237](https://github.com/ngiangre/cfb2nfl/pull/237) docs(product): ship F22, link the F17 forecast issues, renumber F26 slice 1 decision
- [x] [#243](https://github.com/ngiangre/cfb2nfl/issues/243) fix(link): 103 of the 115 draft name-guard failures are benign name variants (F22)
- [x] [#244](https://github.com/ngiangre/cfb2nfl/issues/244) feat(identity): fold same-person athlete ids the name guard rejects (F26/F22)
<!-- /tasks -->

### F23 · NFL play, snap and roster-status data, 2022 on

- **Goals:** G4, C1, C2 · **Personas:** P2 (P1 via F19) ·
  **Status:** shipped (2026-12-03: the 2026-11-29 `data-current.yaml` run
  moved only 2026 rows)
- **Why:** NFL outcomes today are roster seasons and box-score totals, which
  say nothing about linemen, playing time, or whether a pick played right
  away, had to earn it, or was hurt. Each table serves an F19 question:
  `nfl_rosters_weekly`, where a player stood each week (active, practice
  squad, inactive, injured reserve, cut, moved teams); `nfl_snap_counts`,
  how much he was on the field each game, every position and the current
  season included; `nfl_pbp`, what his credited plays were worth (EPA,
  success), the basis for attributing contributions to game outcomes, with
  all columns kept while that method is open (user decision 2026-11-22);
  `nfl_participation`, on-field presence per play for players with no
  credited plays (linemen), plus formation and personnel.
- **Acceptance criteria:**
  - [x] A P2 reader can download `nfl_pbp`, `nfl_participation`,
    `nfl_snap_counts` and `nfl_rosters_weekly` from `data-latest` and query
    them in the DuckDB, covering 2022 through the last completed NFL season
    (participation: through the last season nflverse published).
  - [x] Of `outcomes` players (drafted or undrafted) with an NFL entry
    season of 2022 or later, at least X% appear in `nfl_rosters_weekly`, and
    at least Y% of `nfl_snap_counts` rows map to a `gsis_id` (through a
    pipeline crosswalk target, not the explorer's); the contract fails below
    these thresholds, with X and Y set from the first backfill and recorded
    in the decision record and the contract.
  - [x] A test fails if any of the four tables is upstream of `model_table`
    or `model_fit` in `tar_network()` (NFL data stays an outcome, decision
    0014).
  - [x] The one-time `Rscript data-raw/refresh-nfl.R --yes` backfill (2022
    to current) with `CFB2NFL_CALL_LOG` set logs 0 CFBD calls, and every
    non-NFL parquet is unchanged afterwards.
  - [x] A `data-current.yaml` run replaces only the current NFL season's
    rows in the four tables with 0 CFBD calls for them, and leaves the 2022
    to 2025 row counts unchanged.
  - [x] `cfb2nfl.duckdb` stays under the 2 GiB asset limit and `site.yaml`
    succeeds with the larger download.
  - [x] `inst/dict` and `inst/data-model.md` give each table's grain, key and
    join path, say that season-grain `nfl_rosters` remains the longevity
    source, state that coverage starts in 2022 (careers that began earlier
    are truncated; use season-grain `nfl_rosters` for whole careers) and
    that the current season is partial, and include a worked query from
    `outcomes` to one named player's weekly status and snaps.
- **Out of scope:** any performance metric or thrive/fizzle classification
  (F19); injury reports and the trades table; NFL seasons before 2022; CFB
  `play_stats` backfill.
- **Cost:** 0 CFBD calls; ~168 MB added to `cfb2nfl.duckdb` (535.8 MB
  measured after the backfill, ~21 years of headroom to the 2 GiB limit);
  four new tables; one decision record; new `data-raw/refresh-nfl.R`.
  Plan: `plans/nfl-pbp.md`.
- **Review:** feature-reviewer 2026-11-22: aligned after changes (2
  required + 4 optional findings, all applied)
- **Tasks:**
<!-- tasks F23 -->
- [x] [#93](https://github.com/ngiangre/cfb2nfl/issues/93) feat(data): NFL play, snap and roster-status data, 2022 on (F23)
- [x] [PR #94](https://github.com/ngiangre/cfb2nfl/pull/94) feat(data): NFL play, snap and roster-status data from 2022 (F23)
- [x] [PR #96](https://github.com/ngiangre/cfb2nfl/pull/96) docs(product): tick F23 criteria 1 and 6; link #95 to F04
- [x] [PR #183](https://github.com/ngiangre/cfb2nfl/pull/183) docs(product): tick F23 criterion 5 and mark F23 shipped (F23)
<!-- /tasks -->

### F19 · NFL thrive-or-fizzle from NFL play-by-play

- **Goals:** G4 · **Personas:** P1, P2 · **Status:** idea
- **Links:** builds on F23
- **Tasks:**
<!-- tasks F19 -->
<!-- /tasks -->

## C1 · Every number is trustworthy and reproducible

### F01 · Cleaned parquet + DuckDB assets on the `data-latest` release

- **Goals:** C1 · **Personas:** P2 · **Status:** shipped
- **Links:** decisions 0016–0018
- **Tasks:**
<!-- tasks F01 -->
- [x] [#4](https://github.com/ngiangre/cfb2nfl/issues/4) Get data
<!-- /tasks -->

### F02 · Contract-gated pipeline with an audit log

- **Goals:** C1 · **Personas:** P2 · **Status:** shipped
- **Links:** decisions 0005, 0023, 0053
- **Why:** the play-level tables grow every week (decision 0045), and the
  build copied each one into memory and into the targets store.
- **Acceptance criteria** (added 2026-11-26 with issue #126; the gating
  itself shipped earlier):
  - [x] A track-mode `tar_make()` from the published release finishes
    faster than the previous build on the same machine, with the wall time
    and store size measured in decision 0053.
  - [x] Holding the largest tables as lazy Arrow datasets (decision 0053)
    leaves every contract result, audit row, explorer file and DuckDB table
    identical to the previous build, shown by a recorded comparison.
  - [x] A failed contract on a lazily held table still stops `tar_make()`
    (a fixture test).
  - [x] Reading a lazy target whose parquet changed after the build errors
    instead of returning the new data (a fixture test), and the pipeline
    docs tell a P2 reader to set `TAR_ASK=false` for a non-interactive
    `tar_read()` of one.
- **Out of scope:** peak memory (decision 0053).
- **Cost:** 0 CFBD calls, no new tables, decision 0053.
- **Review:** feature-reviewer 2026-11-26: aligned after changes (applied).
- **Tasks:**
<!-- tasks F02 -->
- [x] [#126](https://github.com/ngiangre/cfb2nfl/issues/126) perf(pipeline): keep large data-frame targets lazy with an Arrow-backed custom format
- [x] [PR #138](https://github.com/ngiangre/cfb2nfl/pull/138) perf(pipeline): keep the largest tables lazy with an Arrow-backed format (F02)
- [x] [PR #139](https://github.com/ngiangre/cfb2nfl/pull/139) docs(product): sync feature task links after F02 lazy pipeline (F02)
<!-- /tasks -->

### F15 · Technical pages: Data, Pipeline, Reference

- **Goals:** C1 · **Personas:** P2 · **Status:** shipped (reopened
  2026-11-29 for #165; shipped in its seven batch PRs, #171, #173-#176,
  #178 and #179)
- **Links:** decisions 0006, 0042, 0055, 0056
- **Why:** a P2 reader who clones the repo and runs `devtools::load_all()`
  should be able to call any function in `R/`, see what it expects and
  returns, and watch it work on a small input, without reading the source
  or running the pipeline. On 2026-11-29 only 4 of ~430 functions had an
  example.
- **Acceptance criteria** (from #165, delivered in batches by stage):
  - [x] Decision records for the examples rule (0055) and the code layout
    and naming (0056), reflected in AGENTS.md.
  - [x] Every file in `R/` belongs to one layer; misfiled functions moved,
    outlier names renamed, the Reference page grouped by `@family`.
  - [x] Unused functions (no caller in `R/`, `_targets.R`, `data-raw/`,
    `vignettes/`, `.github/`, the app or tests other than their own)
    removed with their tests and Rd, listed in each PR.
  - [x] Shared toy-input helpers (`example_*()`) in `R/`, internal, tested,
    and each used by more than one example.
  - [x] Every function in `R/` has a title, a description, `@param` for
    every argument and an `@family`; its `@return` names the class and,
    for a data frame, the grain (one row per ...), the key columns and the
    row-count change against its input.
  - [x] Every function has an example that, after `load_all()` with no
    `data/`, network or API key, builds a toy input, calls the function and
    prints the result. Functions that need data, network or a key wrap the
    call in `if (<guard>)` inside the `\dontrun{}`, with the guard's reason
    in a comment (decision 0055). The examples test runs every example
    in under 60 s, and reports the slowest.
  - [x] An automated check (a testthat test or CI step) fails when an Rd
    file has no `\examples` or an example errors.
  - [x] Touched code passes `air format --check`; existing tests and
    contracts pass without edits other than renames (any other test change
    is listed in the PR as a behaviour change); `document()` and `check()`
    report 0/0/0; the Reference page renders.
- **Out of scope:** behaviour changes to any function; new tables;
  installing the package (decision 0042).
- **Cost:** 0 CFBD calls, no new tables; decisions 0055 and 0056 (done).
- **Tasks:**
<!-- tasks F15 -->
- [x] [#165](https://github.com/ngiangre/cfb2nfl/issues/165) refactor(R): remove dead code, tidyverse style, roxygen docs with fast runnable examples (F15)
- [x] [PR #171](https://github.com/ngiangre/cfb2nfl/pull/171) refactor(R): one layer per file, stage-verb names, @family groups (F15)
- [x] [PR #173](https://github.com/ngiangre/cfb2nfl/pull/173) docs(R): runnable examples for refresh, ingest and data assets (F15)
- [x] [PR #174](https://github.com/ngiangre/cfb2nfl/pull/174) docs(R): runnable examples for clean, link and shared helpers (F15)
- [x] [PR #175](https://github.com/ngiangre/cfb2nfl/pull/175) docs(R): runnable examples for features, outcomes and model (F15)
- [x] [PR #176](https://github.com/ngiangre/cfb2nfl/pull/176) docs(R): runnable examples for explorer assets and the app (F15)
- [x] [PR #178](https://github.com/ngiangre/cfb2nfl/pull/178) docs(R): runnable examples for contracts and audit (F15)
- [x] [PR #179](https://github.com/ngiangre/cfb2nfl/pull/179) docs(R): runnable examples for card helpers and developer tools; F15 complete
- [x] [PR #180](https://github.com/ngiangre/cfb2nfl/pull/180) docs(product): sync task links after F15 ships (F15)
<!-- /tasks -->

### F26 · An ontology-aligned star-schema data model a researcher can learn and query through a semantic layer

- **Goals:** C1, G2 · **Personas:** P2 · **Status:** shipped
- **Links:** issue #162; decisions 0013, 0014, 0016, 0018, 0021, 0022,
  0034, 0041, 0043, 0045, 0049, 0050, 0053, 0054, 0068, 0069, 0070, 0071;
  plan
  `plans/ontology-data-model.md` (step 2 of #162). Criterion 7 is the
  input-path guard F17 relies on.
- **Why:** the DuckDB asset has grown to 29 data tables and 874 columns
  (372 of them `nfl_pbp`) in a 577 MB file (2026-12-03). The same kind of
  thing is modelled several ways (four stat tables at season, game and play
  grain; three roster tables; two draft-pick tables; three type
  dimensions; seven identifier namespaces spread across tables), so the
  ERD is hard to take in, every query has to know which variant to join,
  and abbreviated codes (`outcome_drafted_d`, `hc_changed`, `TRD`) need the
  dictionaries to read. The leakage boundary (decision 0014) is a
  convention in builder code, not something a reader or a contract can
  check from the data.
- **Acceptance criteria:**
  - [x] A P2 reader can download an American football ontology in Turtle
    (`inst/ontology/cfb.ttl`, generated from `inst/ontology/model.yml` and
    linked from the Data page). Every class has
    an `rdfs:subClassOf` chain to a BFO 2020 class and every object
    property to an RO or BFO property; a reasoner (ROBOT `reason` with ELK)
    reports no unsatisfiable classes; every published table and column maps
    to one of its classes or properties (criterion 11's test). A test fails
    on any of these.
  - [x] Every published base table outside `nfl_pbp` and
    `nfl_participation` (the F23 play-level tables, renamed to
    `national_football_league_play_by_play` and
    `national_football_league_participation` in slice 8; the old names
    shipped as compatibility views until slice 10 removed them, decision
    0071) is a dimension, a fact or a statistic table of one
    grain (`dimension_`, `fact_`, `statistic_` prefixes), and a contract
    fails on a foreign key that does not resolve to its dimension. The raw
    cleaned sources stay published as raw inputs (the wide statistic
    sources, `picks`, `recruiting`, `combine`, `nfl_draft_picks`,
    `nfl_snap_counts`), outside the star schema by design (decisions 0067
    and 0071).
  - [x] Every new table, column and concept code is spelled out; each
    abbreviation survives only as the concept's `skos:notation` with a
    `skos:definition` and `dcterms:source` in `cfb.ttl`. A test splits
    every new name on `_` and fails on a token that is neither in the
    committed word list `inst/ontology/words.txt` nor a sourced concept
    (`sp_plus` and `elo` pass as sourced concepts; the F23 play-level tables'
    source-named columns — `national_football_league_play_by_play` and
    `national_football_league_participation` since slice 8 — are exempt; the
    compatibility-view-name exemption ended with slice 10).
  - [x] Each person appears once in `dimension_person` with a
    `dimension_identifier` crosswalk over the seven person-identifier
    namespaces (link method and recycled-id flag included; ids that knowingly
    merge people under decision 0022 are flagged and counted), and the "Join
    keys & namespaces" section of `inst/data-model.md` is checked against it.
  - [x] A P2 query written against the 2026-12-03 table and column names
    still ran against the published DuckDB for at least one release after
    each rename (a test ran the old `data-model.md` example queries), and
    the Data page publishes an old-name to new-name table for every renamed
    table and column. Amended at slice 10: the compatibility views were
    one-release scaffolding, and decision 0071 retires them and replaces
    the old-name test with the Data page's renames table (backed by
    `renames.csv`) as the standing map.
  - [x] Counting base tables and their columns only (no views), and
    excluding `national_football_league_play_by_play` and
    `national_football_league_participation` (F23, renamed in slice 8), the published model has
    fewer tables and fewer columns than on 2026-12-03 once the
    compatibility views are removed; each `data-model.md` example query
    runs in a test against the new DuckDB with no more joins between fact
    and statistic tables than before (dimension lookups not counted); the
    decision record gives the before/after counts and DuckDB size. 29 data
    tables / 471 columns after, against 29 / 874 on 2026-12-03 (decision
    0071).
  - [x] Model inputs and labels are separate (slice 9, #198, closed). `person_season` is
    `outcomes_backbone()` under a new name (same grain and row count),
    labels come only from `outcomes`, and each feature and label definition
    records its inputs and time window. One contract fails if a
    `model_table` column reads data dated after its season or an NFL or
    combine table, or if a label reads data dated in or before its season;
    person-seasons whose outcome window is still open stay flagged
    right-censored (the existing `outcomes` bookkeeping).
  - [x] Each semantic-layer view is built from a tested `R/` function or
    SQL file, is listed in `data-model.md` with its definition, and has a
    parquet equivalent or a recorded reason it is DuckDB-only; a derived
    table becomes a view only under decision 0041's promotion rule
    (`semantic_views()`, slice 10, decision 0071).
  - [x] Every card's computed figure text and tables, every contract
    result, audit row, explorer file and the `outcomes` row count are
    identical before and after each slice (recorded diff), with every
    touched card's thumbnail re-rendered and its sidecar current (final
    diff in decision 0071's Outcome: 1 pre-declared change).
  - [x] A `data-current.yaml` run and `refresh-nfl.R` replace only their
    seasons or games, with the same CFBD call count as before (logged with
    `CFB2NFL_CALL_LOG`; final slice-10 evidence: refresh-nfl 2026 dry run
    0 calls).
  - [x] A P2 reader can open a semantic map on the Data page: an
    interactive, searchable network of the model's classes, tables and
    relationships. A class node shows its definition and source; a table
    node shows its grain, key and columns (column definitions are read from
    `inst/dict`, which stays their home); a plain table lists the same
    definitions. `inst/ontology/model.yml` is the single source of classes,
    relationships and table and column mappings; `cfb.ttl`, the map's data
    file, the foreign-key contract and the ERD block of `inst/data-model.md`
    are generated from it by `tar_make()`, so a developer edits only the
    YAML. The map replaces the ERD widget (`data_model_network()`) on the
    Data page. A test fails if a published table or column has no entry in
    `model.yml`, if a column ending `_key` or `_identifier`, or a join in the
    `data-model.md` example queries, has no declared foreign key, or if the
    committed `cfb.ttl` differs from what `model.yml` generates.
- **Out of scope:** an RDF triple store or SPARQL endpoint as the site's
  query path (the Turtle file is the model's definition; DuckDB stays the
  asset); dropping `nfl_pbp` or `nfl_participation` columns (F23 keeps them
  until F19 settles the attribution method); new data sources; a long
  feature store (feature values stay wide); fitting a model (F17); a
  fan-facing view of the model (F29: the map is P2's, and the Data page is a
  P2 surface); the app's `mod_erd` module, which keeps its own ERD until a
  later issue retires it.
- **Cost:** 0 CFBD calls for every slice (track-mode rebuilds); the season
  and game splices of the existing refresh scripts must keep working on the
  merged tables; new tables go on `data-latest` alongside the old files,
  which are removed only after the merge deploys; a decision record
  amending 0041. Lazy formats (0053) carry over to any merged table that
  includes `plays`, `play_stats` or `game_player_stats`. The reasoner check
  needs Java and ROBOT (a CI setup step, or a documented local step if CI
  cost is too high). Slice 1 depends on #187 (`transfer_links`, decision
  0057). Delivered in slices, each its own issue. The first
  slice (`dimension_person`, `dimension_identifier`, `fact_draft_selection`
  from `picks` and `nfl_draft_picks`) meets criteria 2, 3, 4, 5, 9 and 10
  for its tables, and delivers the semantic map and `model.yml` for those
  three tables only; criterion 11's completeness test and the `cfb.ttl`
  diff are claimed from slice 2 (`model.yml` maps `nfl_pbp` columns as column
  groups, not one by one). The map adds `R/semantic_map.R` (a decision 0056
  table and AGENTS.md entry), a generated map data file and an
  OJS-or-`visNetwork` choice (decision 0046); decision 0060 records D5 (the
  YAML is the source, Turtle is generated and never hand-edited).
- **Review:** feature-reviewer 2026-11-27: aligned after changes;
  2026-12-03: aligned after changes (10 findings, all applied; Goals line
  gained G2 rather than moving criterion 7 to F17). task-reviewer
  2026-12-03 on the plan: gaps (11), all applied to the plan.
  feature-reviewer 2026-12-07 on the semantic-map criterion: aligned after
  changes (5, all applied: P2 only with the fan view split to F29, map
  criterion moved to 11 so the other numbers hold, independent foreign-key
  check, slice 1 scoped to its three tables, map replaces the ERD widget).
  Slice 6 (2026-12-12): feature-reviewer aligned after changes (3, all
  applied: the epoch claim softened to "no feature reads the table yet",
  parity and 0-call evidence recorded in decision 0068's Outcome, this
  card's Links and Review lines updated); task-reviewer: delivers after
  changes (3, same fixes applied; criterion 6 stays open until slice 10).
  Slice 7 (2026-12-12): task-reviewer on PR #256: delivers after changes
  (2, both applied: the re-rendered card's committed thumbnails confirmed
  byte-identical with the page HTML carrying the fixed labels, and the
  plan's call-log box ticked; parity result and 0 calls recorded in
  decision 0069's Outcome, this card's Links line updated).
  Slice 8 (2026-12-12): task-reviewer on PR #257: delivers after changes
  (1, applied: this card's Review line; also a direct unit test for the
  empty-compound fallback the slice 8 dry run exposed in slice 5's
  `build_statistic_player_game()`, and the criteria wording notes the
  renamed F23 table names). Parity 0 changed/0 added; refresh-nfl dry run
  0 calls; renamed parquet published on data-latest, old assets removed
  (decision 0070's Outcome).
  Slice 10 (2026-12-12): task-reviewer on PR #258: delivers after changes
  (5, all applied: criterion-6 counts restated per the criterion's
  definition (29 data tables / 471 columns after, against 29 / 874 on
  2026-12-03), an Outcome section with the parity diff, call-count
  evidence and test results added to decision 0071, criterion 5 amended to
  end at slice 10 with the Data page's renames table as the standing map,
  criteria 2 and 3 reworded for the retired views, and the card's
  remaining criteria reconciled and ticked — status now shipped).
- **Tasks:**
<!-- tasks F26 -->
- [x] [#162](https://github.com/ngiangre/cfb2nfl/issues/162) refactor(data): align the data model with a BFO-based American football ontology and consolidate tables (F26)
- [x] [#190](https://github.com/ngiangre/cfb2nfl/issues/190) feat(data): one person and identifier table plus one draft-selection table (F26 slice 1)
- [x] [#191](https://github.com/ngiangre/cfb2nfl/issues/191) feat(ontology): American football ontology in Turtle aligned with BFO 2020 (F26 slice 2)
- [x] [#192](https://github.com/ngiangre/cfb2nfl/issues/192) refactor(data): seasons, organizations, places and memberships (F26 slice 3)
- [x] [#193](https://github.com/ngiangre/cfb2nfl/issues/193) refactor(data): games, teams in games and plays (F26 slice 4)
- [x] [#194](https://github.com/ngiangre/cfb2nfl/issues/194) refactor(data): six statistic tables, one per bearer and grain (F26 slice 5)
- [x] [#195](https://github.com/ngiangre/cfb2nfl/issues/195) refactor(data): one assessment table for recruiting, combine and pre-draft grades (F26 slice 6)
- [x] [#196](https://github.com/ngiangre/cfb2nfl/issues/196) refactor(data): one concept table for every coded value (F26 slice 7)
- [x] [#197](https://github.com/ngiangre/cfb2nfl/issues/197) refactor(data): spelled-out names for the NFL play-level tables (F26 slice 8)
- [x] [#198](https://github.com/ngiangre/cfb2nfl/issues/198) refactor(model): person-season unit, labels out of feature tables, timing contract (F26 slice 9)
- [x] [#199](https://github.com/ngiangre/cfb2nfl/issues/199) refactor(data): semantic-layer views and retiring the compatibility views (F26 slice 10)
- [x] [PR #201](https://github.com/ngiangre/cfb2nfl/pull/201) docs(product): add F26 ontology-aligned data model card and plan (F26)
- [x] [PR #237](https://github.com/ngiangre/cfb2nfl/pull/237) docs(product): ship F22, link the F17 forecast issues, renumber F26 slice 1 decision
- [x] [PR #238](https://github.com/ngiangre/cfb2nfl/pull/238) feat(identity): same-school split ids link through the draft (F26 slice 1)
- [x] [#244](https://github.com/ngiangre/cfb2nfl/issues/244) feat(identity): fold same-person athlete ids the name guard rejects (F26/F22)
- [x] [PR #246](https://github.com/ngiangre/cfb2nfl/pull/246) refactor(ontology): spell out column names and name the person-season unit (F26 slice 9)
- [x] [PR #248](https://github.com/ngiangre/cfb2nfl/pull/248) feat(data): season, organization and place dimensions (F26 slice 3a)
- [x] [PR #250](https://github.com/ngiangre/cfb2nfl/pull/250) feat(data): person membership facts (F26 slice 3b)
- [x] [PR #255](https://github.com/ngiangre/cfb2nfl/pull/255) feat(data): one assessment table for recruiting, combine and pre-draft grades (F26 slice 6)
- [x] [PR #256](https://github.com/ngiangre/cfb2nfl/pull/256) feat(data): one concept table for every coded value (F26 slice 7)
- [x] [PR #257](https://github.com/ngiangre/cfb2nfl/pull/257) feat(data): spelled-out names for the NFL play-level tables (F26 slice 8)
- [x] [PR #258](https://github.com/ngiangre/cfb2nfl/pull/258) refactor(data): semantic-layer views, compatibility views retired (F26 slice 10)
<!-- /tasks -->

### F30 · A lean codebase: a faster pipeline, half the functions, a fast site build

- **Goals:** C1 · **Personas:** P2 · **Status:** in progress
- **Links:** issue #274; decisions 0004, 0017, 0018, 0023, 0040, 0041,
  0042, 0053, 0054, 0056, 0071, 0077, 0079, 0080, 0081, 0082, 0083, 0085 (private data release; amends 0054/0040 for the card
  architecture, 0056 for the file layout, 0071 for one implementation of
  each semantic view, and sits beside 0042 for fixtures in a
  never-installed package)
- **Why:** the codebase grew to 661 functions in 71 `R/` files (about 42k
  lines, `contracts.R` alone 6,755), a 2,751-line `_targets.R` with 236 live
  targets, a 2,077-line hand-built toy world for examples, and a site
  render of 20+ minutes for 76 cards that each `load_all()` the whole
  package. P2 cannot learn or reuse functions that hard-code their columns,
  read globals or return different shapes; every change pays the pipeline
  and render time, which slows the fixes and cards P1 sees. Trust (C1)
  rests on code a reader can check: small functions with stated contracts,
  tested on real data. The forecast (G2) is only as trustworthy as the
  code under it; the maintainer cannot yet trust it without this work.
  P1 benefits as a side effect: fixes and new cards reach the site sooner.
- **Acceptance criteria:**
  - [ ] A track-mode `tar_make()` from a clean store finishes in at most
    half the slice 0 baseline time (recorded in
    `plans/refactor-baseline.md`), with the same published parquet
    (or reviewed diffs), the contract gate passing and 0 CFBD calls.
  - [ ] `_targets.R` reads as a table of contents: published tables come
    from one source spec through a target factory / `tar_map()`, the target
    count is down at least 40%, `tar_validate()` is clean and
    `tar_outdated()` is empty after a clean run.
  - [ ] `R/` holds no dead code and no private single-caller helper that
    reads better inlined; each remaining function is reachable from a target,
    a card, a page, a test or documented tooling (decision 0085, which
    replaced "about half the functions (at most ~350)"). Dead and replaced
    code is deleted outright, with no deprecation shims, aliases or
    compatibility wrappers (no one depends on the codebase yet).
  - [ ] A committed design check (`data-raw/check-function-design.R` or a
    lintr config, run in CI) reports 0 violations of the mechanical rules:
    no `Sys.getenv()`, `tar_read()` or file I/O inside compute functions;
    input validated at the boundary; a zero-rows-in, zero-rows-out test
    with the same columns. The judgement rules of the #274 checklist (one
    job, primary data first so it pipes with `|>`, column names and
    thresholds as arguments, new sources, contracts or cards added by a
    spec row) are ticked per function in review.
  - [ ] Reader-facing outputs survive the refactor: every card URL (and
    alias) resolves, each card's computed numbers and figure match the
    pre-refactor render or the diff is reviewed, every man page keeps its
    example, and `fit_draft_model()` and `fit_exit_workflow()` reproduce the
    pre-refactor out-of-time metrics on the same split.
  - [ ] Modeling functions take the **formula** (and the model spec, e.g.
    family, engine, weights, the time split) as arguments, so one function
    returns the same type for any data frame that carries the formula's
    columns: the same function piped the same data with a different
    formula, or different data with the same formula, gives comparable
    fits (`fit_draft_model()` and `fit_exit_workflow()` stop building their
    formulas internally). It validates that the formula's variables exist
    in the data and the out-of-time guard still holds.
  - [ ] Every example and test runs on real data, a fixture slice of the
    pipeline outputs (`load_fixture()`) or a small `fixture_duckdb()`,
    regenerated by one script; `R/examples.R`'s toy world is gone and
    `test-examples.R` passes in under 30 s.
  - [ ] A cold `site.yaml` render finishes in under 8 minutes, and under 3
    when no card changed; adding an investigation touches only its own
    folder and the card registry, and `check_card_style()`, thumbnail
    hashing and the `vignette-reviewer` still pass.
- **Out of scope:** new analyses, cards or data tables; changes to model
  results beyond what reparameterization makes reproducible; the Explorer's
  content (only how it is built).
- **Order:** deliberately ahead of the open G2 forecast work, by the
  maintainer's call: the forecast is not at risk and will follow, but it
  cannot be trusted until the code under it is refactored (C1 first).
  Within F30: slice 0 measures the baseline; fixtures before the function
  cuts; the model reparameterization lands against the reproduced
  out-of-time metrics; the card architecture decision before migrating
  cards (slices in #274). The site render can ship as an early slice,
  independent of the `R/` cut.
- **Cost:** 0 CFBD calls (track mode only); no new published tables.
  Decision records: the card architecture (amends 0054/0040), spec-driven
  sources and generated contracts, real-data fixtures replacing
  `R/examples.R` (beside 0042), formula-parameterized model functions,
  one SQL implementation per semantic view (amends 0071), and the
  consolidated file layout (amends 0056).
- **Review:** feature-reviewer 2026-12-19: aligned after changes (4
  findings, all applied; G3 dropped, the order ahead of G2 is the
  maintainer's call)
- **Progress (2026-12-30):** slices 0 to 5 are merged (#297) and so is the
  formula and design-check PR (#298); the close-out PR
  (`refactor/f30-close-out`, plan in `plans/f30-close-out.md`) is in
  progress. Met: the cold build, at 11 m 49 s against the 19 m 14 s ceiling
  (decision 0082); `R/examples.R`'s toy world is gone; and the target count,
  at 141 `tar_target`-family calls against 236 at baseline (goal at most 141;
  244 manifest rows), by one `tar_map()` table for the 75 contracts and eight
  folded single-consumer targets (decision 0083, `tar_validate()` clean,
  `tar_outdated()` empty after a clean run, 0 errors, gate passing). Still
  open:
  - **Functions:** decision 0085 replaced the ~350 target with a structural
    rule. 629 top-level functions (637 before Step 5) after inlining the 7 private single-caller
    helpers that read better inlined (644 before). Left for the card step: 5
    such helpers in card files, whose edit stales card thumbnails.
  - **Design check:** strict in `lint.yaml`
    (`--strict=validates,zero_rows`): no environment reads and no file I/O
    in compute functions (25 exemptions, all legacy I/O), exported functions
    validate their input, and every compute function with a table first
    argument has a zero-row test (0 left; a violation fails the build).
    Non-exported validation (146) is reported, not gated. `zero_rows`
    applies by type: only where the first argument is a table, read from the
    man page or the code, and `@return` is not a plot, widget, scale, R6
    object, function, vector, list, scalar, formula, expression, recipe,
    rset, workflow or other object, nor a one-row summary (exempt by type:
    71 contracts and hooks, 108 non-table inputs, 32 non-table returns, 3
    one-row returns; 8 exemptions with a reason, such as a model fit and
    NULL-by-design returns). The registry (`inst/design-contract.csv`)
    covers 100 functions with the inputs their callers pass; 7 connection
    readers are tested against `fixture_duckdb(empty = TRUE)`; the other 110
    assert zero rows with inline rows in their own tests.
  - **Reader-facing outputs:** exit-model predictions and scores reproduce the
    frozen oracle exactly through the candidate registry; the card, URL and
    man-page diff is not done.
  - **Models:** one interface (decision 0083): a task (`forecast_task()`,
    `exit_task()`) says what is predicted and a registry row
    (`inst/models/candidates.yml`) how; `fit_candidate()` takes the formula
    and spec from the row, validates them and the out-of-time guard, and
    `predict_candidate()`/`score_candidate()` serve any task. The stub
    `fit_draft_model()` and the exit-named generics are deleted (629
    functions). Each fold and candidate is fitted once (`forecast_fold_fits`),
    the fit stored only where `keep_fit` (`exit_full`, 104.7 MB, from about 310 MB), and
    `exit_model_scores`/`exit_model_predictions` match the frozen oracle
    (`identical()`). The criterion text still names `fit_draft_model()` and
    `fit_exit_workflow()`.
  - **Examples:** `test-examples.R` takes 77 s on 2026-12-30 (goal under 30 s);
    the examples alone run 608 pages in about 68 s. A session cache for
    `load_fixture()` saved about 2 s and a lighter exit-scores example 4.5 s.
    The 25 heaviest pages (app, card and contract examples) take about 34 s
    and 427 pages take under 0.05 s each, so the rest needs fewer functions
    (Step 1) as well as lighter examples.
  - **Site render:** 6.1 min warm on CI after #281, and about 27.9 min with a
    cold freeze cache, not re-measured since (goals under 3 and under 8).
  - **Card architecture:** not started.
- **Tasks:**
<!-- tasks F30 -->
- [ ] [#274](https://github.com/ngiangre/cfb2nfl/issues/274) refactor: streamline pipeline, halve R/ functions, and speed up site render
- [x] [PR #275](https://github.com/ngiangre/cfb2nfl/pull/275) docs(product): add the F30 lean-codebase feature card (#274)
- [x] [PR #276](https://github.com/ngiangre/cfb2nfl/pull/276) docs(plans): F30 slice 0 baseline for the pipeline and site render (#274)
- [x] [PR #277](https://github.com/ngiangre/cfb2nfl/pull/277) ci(site): persist the targets store between site builds (F30, #274)
- [x] [PR #278](https://github.com/ngiangre/cfb2nfl/pull/278) ci(site): cache the Quarto freeze keyed on data release
- [x] [PR #279](https://github.com/ngiangre/cfb2nfl/pull/279) feat(fixtures): real-data fixtures and load_fixture() (F30 slice 1a)
- [x] [PR #280](https://github.com/ngiangre/cfb2nfl/pull/280) feat(data): private data release (decision 0077)
- [x] [PR #281](https://github.com/ngiangre/cfb2nfl/pull/281) ci(site): turn off code-link (one R session per page)
- [x] [PR #282](https://github.com/ngiangre/cfb2nfl/pull/282) docs(plans): F30 baseline progress log
- [x] [PR #283](https://github.com/ngiangre/cfb2nfl/pull/283) docs(f30): accept decision 0077, link it from F30, note fixtures setup
- [x] [PR #284](https://github.com/ngiangre/cfb2nfl/pull/284) test(fixtures): port tests and examples off the toy world, delete R/examples.R (F30 slice 1b)
- [x] [PR #285](https://github.com/ngiangre/cfb2nfl/pull/285) refactor(dead-code): remove 19 unreachable functions (F30 slice 2)
- [x] [PR #290](https://github.com/ngiangre/cfb2nfl/pull/290) feat(model): fit the exit model as a tidymodels workflow (F30 slice A)
- [x] [PR #291](https://github.com/ngiangre/cfb2nfl/pull/291) refactor(sources): spec-driven sources (F30 slice 3, #274)
- [x] [PR #297](https://github.com/ngiangre/cfb2nfl/pull/297) perf(pipeline): parallel targets and a split exit model (F30 slice 5)
- [x] [PR #298](https://github.com/ngiangre/cfb2nfl/pull/298) refactor(model): formula-parameterized exit model, design check, boundary validation (F30)
<!-- /tasks -->

## C2 · Stay current within the API budget

### F03 · Season-scoped scheduled refresh

- **Goals:** C2 · **Personas:** P1, P2 · **Status:** shipped
- **Links:** decision 0034
- **Tasks:**
<!-- tasks F03 -->
- [x] [#46](https://github.com/ngiangre/cfb2nfl/issues/46) feat(pipeline): season-scoped refresh (current season on a schedule, history on demand)
<!-- /tasks -->

### F28 · Early draft declarations as a label on the outcomes table

- **Goals:** G2, C1 · **Personas:** P1, P2 · **Status:** in progress
- **Links:** decisions 0072; issue #263
- **Why:** a player who declares early never reaches the draft-eligible
  seasons the unconditional forecast's risk set assumes, and the declaration
  itself is knowable each January. P1 wants the declaration told as part of a
  player's story; P2 needs P(declare) before any declaration-conditioned
  revision of the F17 forecast questions.
- **Shape:** phase 1 is a feasibility card over committed declaration lists
  (Wikipedia CC BY-SA 2011-2019; official-release facts 2020-2026) matched to
  CFBD athlete ids by the guarded name + school link. Phase 2 adds a
  `declared_early` column to `outcomes`, timed by `epoch` in features.yml —
  no new published table (decision 0041).
- **Tasks:**
<!-- tasks F28 -->
- [x] [#263](https://github.com/ngiangre/cfb2nfl/issues/263) feat(data): early draft declarations - licensing, feasibility card, declared_early on outcomes (F28)
- [x] [PR #264](https://github.com/ngiangre/cfb2nfl/pull/264) feat(data): early-declaration lists, linker, feasibility card (F28 phase 1)
- [x] [PR #265](https://github.com/ngiangre/cfb2nfl/pull/265) feat(outcomes): declared_early label from the committed declaration lists (F28)
- [x] [#292](https://github.com/ngiangre/cfb2nfl/issues/292) feat(card): do early declares match the high school class clock and stay off college rosters? (F28)
- [x] [#293](https://github.com/ngiangre/cfb2nfl/issues/293) feat(card): where do early declares sit in the player stat distributions? (F28)
- [x] [PR #295](https://github.com/ngiangre/cfb2nfl/pull/295) feat(card): do early declares match the class clock and stay off college rosters? (F28, #292)
- [x] [PR #296](https://github.com/ngiangre/cfb2nfl/pull/296) feat(card): where do early declares sit in the stat distributions? (F28, #293)
<!-- /tasks -->

