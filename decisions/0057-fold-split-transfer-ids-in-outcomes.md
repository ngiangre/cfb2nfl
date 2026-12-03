# 0057 — Fold a transfer's split CFBD id into his NFL id in `outcomes`

- **Status:** Accepted
- **Date:** 2026-12-03

## Context

CFBD sometimes gives a transfer a new athlete id at his new school (issue
#187). Bo Nix is `4567218` at Auburn (2019-2021) and `4426338` at Oregon
(2022-2023). Only the Oregon id carries his pick, so in `outcomes` his three
Auburn seasons read as a player who never reached the NFL
(`exhausted_undrafted` after 2021), and his Oregon seasons started an
imputed eligibility clock in 2022 instead of his 2019 recruiting class.

A first rule, same `normalize_name()` name, the earlier id ending at most two
seasons before the NFL id starts, unique both ways, found 354 pairs on the
2026-12-03 data. Reading them showed most were namesakes: Ronald Jones the
Pittsburgh receiver (2011-2014) and the USC running back (2015-2017), Troy
Dye the Chattanooga receiver and the Oregon linebacker. The roster's
hometown separates them: of the 354, the 141 with the same hometown on both
ids are almost all one-position careers of six seasons or fewer, while the
169 with different hometowns mostly change position group and span up to
twelve seasons.

## Decision

`link_transfer_ids()` (link stage) links an id that never entered the NFL to
an NFL entrant's id when:

- the two share a `normalize_name()` name **and a hometown** (roster
  `home_city` + `home_state`, case and spaces ignored; a blank city is no
  hometown, so no link; a blank state, common abroad, still matches);
- the earlier id's last season ends 0, 1 or 2 seasons before the later id's
  first (a straight transfer, or a junior-college detour like Alvin
  Kamara's; overlapping seasons are two people);
- the two together span at most 7 seasons (the decision 0022 bound);
- the match is unique both ways (two earlier ids for one NFL id, or one
  earlier id two NFL ids could claim, are left alone).

The NFL entrants come from a first pass, `outcomes_unlinked`
(`build_outcomes()` without links); the links are the `transfer_links`
target, checked by `contract_transfer_links()` and counted in the audit log
(`link_transfer_ids`). `build_outcomes(id_links = transfer_links)` then
builds the labels, eligibility clock and survival bookkeeping once per
person. **Each row keeps its own CFBD `playerId`**, so it still joins
`player_stats` and `roster`; the new `person_id` column is the id the labels
were built on (the NFL id, else `playerId`). The outcomes contract checks
one row per person a season and one entry row per person.

Only `outcomes` is folded. `roster`, `career`, `ps_pop` and `model_table`
keep the CFBD namespace as it is. The builders that count careers from
`outcomes` count people: `career_endings()`, `never_eligible_entrants()`
and `population_leaves()` key each career by `person_id`, and
`career_end_status()` (and the explorer's outcome chip built on it) gives a
split transfer's earlier id his person's draft or undrafted signing.

Not picked:

- **Rewrite `playerId` everywhere** (roster, stats, career): every join on
  the athlete id would need the map, and stats rows on the earlier id would
  no longer match their source.
- **The name-only rule from the issue**: it would also have linked the
  ~210 pairs the hometown guard rejects, most of them namesakes.
- **Position-group match as a guard**: transfers do change position
  (Xavier Williams, quarterback to defensive back), and the hometown already
  separates the namesakes the position mismatch flagged.

## Hypotheses / expectations

- On the 2026-12-03 data, 144 ids are linked (114 straight transfers or
  same-school duplicate records, 23 one-season and 7 two-season gaps). Spot
  checks (Bo Nix, Alvin Kamara, J.C. Jackson, Louis Nix, Barrett Jones) are all
  one person.
- Drafted and NFL-entry rows do not change (3,882 and 9,188): the entry row
  is the person's last row before entry, always on the later id. What
  changes is the earlier id's rows: 230 more rows of future NFL players, 144
  fewer `exhausted_undrafted` endings (114 now `continuing`, 30
  `left_data` across a gap), and 204 more draft-eligible rows (the earlier
  id's recruiting class or first season now starts the clock), so drafted
  draft-eligible rows rise from 3,249 to 3,283 and NFL-entry ones from
  7,729 to 7,793.
- Players with no hometown on either id, and chains of three ids, stay
  split (Robert Nelson's two earlier ids are left alone).

## Consequences

- Building `outcomes` costs a second `build_outcomes()` pass (~45 s).
- A card that counts players from `outcomes` should count `person_id`, not
  `playerId`; counting rows is unchanged. The study-population and
  outcome-ledger cards now do.
- `career_end_status()` keeps one row per CFBD id, so its counts of careers
  still see a split transfer twice, now both ending in the NFL.

## Outcome / what we learned

_Filled in later._
