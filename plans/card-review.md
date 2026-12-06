# Card review against decision 0058 (proposal)

Status: **done** (2026-12-06): all nine chunks approved and applied; the
wall went from 79 cards (plus three gap cards) to 72. Still open: the gap
cards for the fan questions on transfers and coaching changes (below).

Decision 0058 item 8: every card must **feed a forecast question** (F),
**document a data limit** a forecast question relies on (L), or **answer a
fan question** on its own (Q). A card that does none is a retire or merge
candidate (X). The phase ends when each of the five forecast questions has
its six-part spec (done, decision 0058) and at least one card tagged with
it (G1 signal).

**Tagging rule proposed here:** tag a forecast question only on a card that
justifies part of its spec: the risk set, the outcome, a feature in the
information set or its training window, or the evaluation (base rates, drift
across classes). A Q card keeps its fan question tags and gets no forecast
tag.

Forecast tags (`Question: <tag>`): **Entry** = NFL entry forecast,
**Drafted** = Drafted forecast, **UDFA** = Undrafted entry forecast,
**UDFA|ND** = Undrafted if not drafted (replaced 2026-12-06 by **Career ends** and **Signs if career ended undrafted**, decision 0059; read UDFA|ND below as the latter), **Round** = Draft round.

79 cards: 69 investigation, 9 sketch, 1 graduated.

## Chunk 1 · How seasons and careers end (outcome, risk set, hazard)

The core of rung 1. Nine cards overlap heavily; see the merge question below.

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| outcome-ledger (graduated) | F: outcome definitions | Entry, Drafted, UDFA | keep |
| career-study-population | F: risk set (who ever gets a shot) | Entry | keep |
| end-of-season-status | F: the five end states, incl. `left_data` | Entry | keep or merge into outcome-ledger |
| nfl-route-chance-by-season | F: the per-season hazard, drafted vs UDFA | Entry, Drafted, UDFA (drop Draft chance by position) | keep |
| career-ending-chances-each-season (sketch) | F: per-season competing outcomes; its followups are the baseline | Entry, Drafted, UDFA | keep; revise to the 0058 baseline |
| career-endings-by-position | F: endings by position by third eligible season | Entry, Drafted (drop Draft chance by position) | keep |
| roster-player-leaves-by-season (sketch) | F: where every roster player goes | Entry | merge candidate (with career-ending-chances) |
| early-stop-by-position | F: early stop as a competing ending | Entry | keep |
| nfl-entry-routes | F: entry base rate, drafted vs undrafted | Entry, UDFA | keep |

**Approved 2026-12-06 and done:** end-of-season-status merged into
outcome-ledger (its status bar is the ledger's second figure; the by-season
split it also had repeats career-ending-chances and was dropped);
roster-player-leaves-by-season merged into career-study-population (its
by-final-season bars are the flow chart's second figure; the by-path panel
was dropped); career-ending-chances and undrafted-signing-chance-by-season
both kept. Both retired URLs redirect through `aliases:`. Tags applied,
with Career ends (decision 0059) added where a card shows careers ending.

## Chunk 2 · Base rates by position, class and round

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| drafted-rate-by-position | F: drafted base rate by position | Drafted (drop Draft chance by position) | keep |
| drafted-share-by-class | F: drift across classes (out-of-time evaluation) | Drafted, Entry | keep |
| quarterback-drafted-chance | F: QB hazard per season | Drafted (drop Draft chance by position) | keep (fan framing) |
| undrafted-share-by-position | F: UDFA share of entrants by position | UDFA, UDFA\|ND | keep |
| average-pick-by-position | F: round by position | Round | keep |
| first-round-share-by-position | F: first-round share by position | Round (drop Draft chance by position) | keep |
| rookie-games | Q: NFL careers | (NFL careers) | keep |

**Approved 2026-12-06 and done:** tags applied as proposed, except
undrafted-share-by-position, which shows the undrafted share of NFL
entrants and so carries Undrafted entry forecast only (UDFA\|ND was
replaced by decision 0059).

## Chunk 3 · Missing data: who shows up in the stats (MNAR)

The data limits behind the per-tier training windows and the lineman rule.

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| stats-recorded-by-position (sketch) | L: which stats exist per position per season (defense from 2016) | Entry | keep; graduate candidate (it is the window table) |
| stat-line-share-by-position | L: stat-line share by position | Entry | keep |
| stat-line-share-by-class-year | L: stat-line share by class year | Entry | keep |
| offensive-line-stat-lines | L: linemen have no stat lines | Entry | keep |
| drafted-stat-line-share | L: stat-line presence relates to the outcome | Entry, Drafted | keep |
| stat-line-coverage | L: school coverage | Entry | keep |
| covered-game-observability | L: game coverage for full-time players | Entry | keep |
| quarterback-game-coverage | L: QB game coverage | Entry | merge candidate (into covered-game-observability) |
| postseason-lines-by-nfl-outcome (sketch) | L: whether NFL-bound players go without postseason stats (bowl opt-outs); if so, postseason stats leak the outcome | Entry, Drafted | keep; if the gap is real, the spec drops postseason stats from the information set |
| game-stat-distributions (sketch) | L: zeros per game by position | Entry | keep |
| game-player-attribution-sources (sketch) | L: where defenders' names come from | Entry | keep |
| recruiting-record-gap | F/L: "unrated" is a category | Entry | keep |

**Approved 2026-12-06 and done:** quarterback-game-coverage merged into
covered-game-observability (its quarterback tiles are the third figure;
URL redirects; its tiles now use the dark-grey "one game or none" marker
of the figure above, not team colours); tags applied as proposed. "Draft chance by position" was
retired the same day: its last card (conference-draft-rate-by-position,
chunk 5) carries Drafted forecast instead.

## Chunk 4 · Career shape: features from the whole career so far

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| yardage-across-career | F: career trajectory | Entry | keep |
| yardage-by-opponent-strength | F: opponent adjustment | Entry | keep |
| opponent-elo-bands | L: how opponent strength is banded | none | keep |
| game-to-game-yardage-spread | Q (feature candidate: volatility) | none | keep |
| absence-readable-by-position | L: is an absence visible at each position | Entry | keep |
| benching-vs-injury-shape | F: usage decline vs absence | Entry | keep |
| final-season-absence-by-ending | F: final-season absence by ending | Entry | keep |
| redshirt-shaped-seasons | L: redshirt detection (eligibility clock) | none | keep |
| season-player-epa-by-position-group (sketch) | F: the play-level tier for 2026 | Entry | keep; revise title when 2023–2025 land |

**Approved 2026-12-06 and done:** tags applied as proposed, plus Career
ends on final-season-absence-by-ending (it compares how careers ended).

## Chunk 5 · Programs, conferences and schools

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| power-conference-draft-rate | F: tier feature | Drafted | merge candidate (into conference-draft-rate-by-position) |
| conference-draft-rate-by-position | F: tier feature by position | Drafted (drop Draft chance by position) | keep |
| undrafted-signings-by-conference | F: tier feature for UDFA | UDFA | keep |
| draft-rate-across-windows | F: program persistence (school effect) | Drafted | keep |
| win-pct-and-draft-rate | F: team strength feature | Drafted | keep |
| sp-plus-and-draft-rate | F: SP+ vs win % as the team-strength feature | Drafted | keep |
| win-pct-without-transfer-ins | F: robustness of the team-strength feature | Drafted | keep |
| schools-above-expected-draftees | F: school residual given players | Drafted | keep |
| over-under-producers | Q: schools above or below their record | (What matters) | keep |
| nfl-entry-by-school-position (sketch) | F: school × position entry | Entry | keep |
| undrafted-vs-drafted-by-school-position (sketch) | F: school × position, UDFA vs drafted | UDFA\|ND | keep |
| school-draft-concentration | Q | none | keep |
| fcs-school-draft-picks | Q (and the FCS edge of the risk set) | none | keep |
| fan-nicknames-against-data | Q | none | keep |
| fbs-realignment-waves | L: season-aware tiers | none | keep |

**Approved 2026-12-06 and done:** power-conference-draft-rate merged into
conference-draft-rate-by-position, which keeps its by-position figure as
the tile; the pooled conference ranking is its second figure (the pooled
card's table and season lines repeated this card's tier table and season
panel and were dropped; URLs redirect). Tags applied as proposed, with
undrafted-vs-drafted-by-school-position on Undrafted entry forecast
(UDFA\|ND was replaced by decision 0059).

## Chunk 6 · Coaches (an input the forecast tests)

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| coach-counting-rules | L: how a draftee's coaches are counted | (Head coach effect) | keep |
| coach-tenure-and-draftees | F: tenure as a feature | Drafted, (Head coach effect) | keep |
| coaches-share-of-draftees | Q | (Head coach effect) | keep |
| coach-draftees-by-school | Q | (Head coach effect) | keep |
| top-coaches-position-mix | Q | (Head coach effect) | keep |
| draftee-position-groups-by-coach | Q | none | merge candidate (into top-coaches-position-mix) |

**Approved 2026-12-06 and done:** draftee-position-groups-by-coach merged
into top-coaches-position-mix (its pooled bar was already the "All head
coaches" bar; its every-coach chart is now a share-of-draftees dot plot
with the pooled share as a tick; URL redirects). The review also caught
the stacked bars ordering segments by tooltip text, fixed with
`group = group`. coach-tenure-and-draftees carries Drafted forecast.

## Chunk 7 · Movement and position

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| transfer-share-by-season | L: transfer feature drift | none | keep |
| transfer-direction | Q/F: transfer direction | none | merge candidate (with transfer-tier-moves) |
| transfer-tier-moves | Q/F: tier-to-tier moves | none | keep |
| transfer-direction-by-position | Q/F | none | keep |
| position-group-college-to-nfl | L: NFL position differs, so group on the roster position | Entry | keep |
| position-group-hs-to-college | Q | none | keep |
| position-linkage-funnel | L: how many athletes get a position group | Entry | keep |
| allen-buechele-college-to-nfl | Q: named UDFA story | none | keep |
| allen-buechele-recruiting-rank | Q | none | merge candidate (into allen-buechele-college-to-nfl) |

**Approved 2026-12-06 and done:** transfer-direction merged into
transfer-tier-moves (pooled direction bar, in one grey since this card asks
about the Group of Five row, plus the named-players table; URL redirects),
and allen-buechele-recruiting-rank into allen-buechele-college-to-nfl (its
rating plot and profile table, keyed on athlete id, now between the college
timeline and the NFL stints; URL redirects). The two position-linkage cards
carry NFL entry forecast.

## Chunk 8 · Combine (F27, pre-draft only)

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| combine-invitees-in-the-population | L: the link gap (F27 criterion 3) | Drafted, UDFA | keep; revise to split linked share drafted vs undrafted under the pre-draft link rule |
| combine-invitation-rate | F: invite base rate | Drafted | keep |
| invited-players-drafted-rate | F: invite vs drafted | Drafted | keep; revise to note the link bias |
| quarterback-skip-forty-drafted | F: skipping the forty as a feature | Drafted | keep |
| combine-measurables-recorded | L: measurable missingness | Drafted | keep |
| forty-yard-dash-drift | Q (and drift for F27) | none | keep |
| combine-position-size-and-speed | Q | none | keep |

**Approved 2026-12-06 and done:** combine-invitees-in-the-population gains
a chart of how invitees link, drafted against undrafted (0.5% against
25.7% unmatched), and invited-players-drafted-rate states that bias in its
caption; a `combine-link` glossary term explains it. The proposed
forecast tags were **not** applied: combine data enter only the pre-draft
forecast (decision 0058), so these cards link to F27 through follow-ups
instead of carrying the after-season question tags.

## Chunk 9 · One game (Georgia vs Missouri, F12)

| Card | Purpose | Proposed tags | Action |
|------|---------|---------------|--------|
| game-epa-running-total | Q | none | keep |
| game-players-named-on-valuable-plays | Q (play attribution) | none | keep |
| game-drive-outcomes | Q | none | merge candidate |
| game-value-by-quarter | Q | none | merge candidate |
| game-player-epa-by-position-group | Q | none | keep or merge |

Five cards on one game; none feeds a forecast question. Keep two or three?

**Approved 2026-12-06 and done:** reduced to two fan cards.
game-epa-running-total absorbs game-value-by-quarter and
game-drive-outcomes (quarter bars by play size and the drive field);
game-players-named-on-valuable-plays absorbs
game-player-epa-by-position-group. Old URLs redirect, and
`inst/cards/migration.yml` now points every retired card's sections at the
card that absorbed it.

## Gaps: questions with too few cards behind them

| Forecast question | Cards proposed | Gap card to write |
|-------------------|----------------|-------------------|
| Entry | many | none needed |
| Drafted | many | **Recruiting stars vs drafted, by position**: drafted on this branch as sketch `recruiting-stars-drafted-rate` (vignette-reviewer findings addressed) |
| UDFA | 4 | none needed |
| UDFA\|ND | 2 | **How undrafted eligible seasons end, by eligible season and position**: drafted on this branch as sketch `undrafted-signing-chance-by-season`. Finding for the spec: the "not drafted" risk set is mostly players still in college (71% of first eligible seasons); of careers that ended, 4% to 16% sign, so the conditional model is mostly a model of staying in school unless its risk set is narrowed |
| Round | 2 | **Round group by recruiting stars and tier**: drafted on this branch as sketch `recruiting-stars-draft-round` |

Fan questions in `personas.md` with no card: **"Do transfers get drafted
more?"** (transfer cards describe moves, not outcomes) and **"Does a
coaching change hurt a player's odds?"** (coach cards count draftees, not
changes). Both are also features the forecast tests.

## Housekeeping

- Done on this branch: `plans/stat-distributions-model.md` is marked
  dropped and `plans/game-stat-distributions-card.md` no longer points at
  #169 (deleted 2026-12-05, it fed none of the five questions).
- Retag the seven `Draft chance by position` cards (listed above) once the
  chunks are approved; the question entry then becomes `answered` by the
  Drafted forecast question or is retired.

## Counts (as proposed)

All 79 cards are classified: 35 feed a forecast question (34 F, 1 F/L),
21 document a data limit, 23 answer a fan question (20 Q, 3 Q/F). 10 are
merge (or keep-or-merge) candidates; none is proposed for retirement
outright.
