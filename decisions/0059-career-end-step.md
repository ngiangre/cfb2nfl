# 0059 — A career-end step in the forecast ladder

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

Decision 0058 put "undrafted if not drafted" on the forecast ladder:
P(signs undrafted | not drafted), trained on eligible seasons not followed
by a pick. The card behind it (`undrafted-signing-chance-by-season`) showed
that this risk set is mostly players still in college: 71% of undrafted
first eligible seasons are back on a roster the next year, and they cannot
sign that year. So the model would mostly predict who stays in school, not
who signs.

The question the owner wants is narrower: for a player whose college career
is over and who was not drafted, how likely is he to sign? At the
after-season forecast nobody knows yet whose career is over (underclassmen
have not declared), so that condition has to be predicted first.

There is no recorded signal that a career ended. `build_outcomes()`
(`R/outcomes.R`) labels a season `exhausted_undrafted` when it is the
player's last season on any college roster in the data, with no draft pick
and no NFL signing; nothing checks his eligibility. A season with no stat
line but a roster row is `continuing`, because rosters are the complete
backbone and stat lines are not (decision 0050).

## Decision

1. **Replace "undrafted if not drafted" with two questions:**
   - **Career ends** (unconditional): after season *s*, does the college
     career end? Outcome: `status_end_of_season` is `drafted`,
     `signed_udfa` or `exhausted_undrafted` (no later roster row). A
     `left_data` season (absent next season, back later) is not an ending.
     Risk set: the 0058 base (`draft_eligible`, `outcome_observed_d`).
     48,689 of 108,436 eligible, observed seasons (44.9%) end.
   - **Signs if career ended undrafted** (conditional): among seasons whose
     career ended without a pick (`signed_udfa` or `exhausted_undrafted`),
     does he sign? Outcome: `outcome_signed_udfa_d`. 4,510 of 45,406
     (9.9%) sign.
2. **Combination.** P(UDFA) = (P(career ends) − P(drafted)) × P(signs |
   ended undrafted), since every drafted player's career ends. The
   coherence checks add: P(career ends) ≥ P(drafted), and the direct
   P(UDFA) agrees with the combined one.
3. **The career-end label is inferred from roster omission** and is noisy
   where rosters are: a transfer to an uncovered program, a missing roster
   season, or a player whose next season is not yet in the data (handled by
   `outcome_observed_d` censoring) looks like an ending. Each spec that uses
   it states this as a data limit.
4. **Relabel the status for readers.** The glossary label of
   `exhausted-undrafted` becomes "Last college season, undrafted" (was
   "Exhausted eligibility undrafted"); the definition already said "last
   observed college season". The `outcomes` value `exhausted_undrafted`
   keeps its name (a schema change is out of scope).

This amends decision 0058 items 2 and the rung-spec table; everything else
in 0058 stands. The ladder is now six questions: NFL entry; drafted,
undrafted, career ends, signs if career ended undrafted; round given
drafted.

| Rung | Question (`questions.yml` tag) | Kind | Risk set | Outcome | Forecast as |
|------|--------------------------------|------|----------|---------|-------------|
| 2 | Career ends | unconditional | base | `status_end_of_season` in drafted, signed_udfa, exhausted_undrafted | direct |
| 2 | Signs if career ended undrafted | conditional | base, `status_end_of_season` in signed_udfa, exhausted_undrafted | `outcome_signed_udfa_d` | × (P(career ends) − P(drafted)) |

## Hypotheses / expectations

- The eligibility clock (`eligible_season_index`) carries most of the
  career-end signal; declaring early is the hard part.
- Within the ended-undrafted set, recruiting grade, school tier and
  stat-line presence separate signers clearly (three-stars sign about 14%
  of the time, five-stars about 49%; Power players with a stat line about
  25%, FCS players without one under 1%, per the 2026-12-05 exploration).

## Consequences

- `inst/cards/questions.yml` drops "Undrafted if not drafted" and adds the
  two questions; the card behind it is retagged; F17's coherence criterion
  is updated.
- The career-end model is where early declaring gets predicted; an
  early-declaration source (F28) would let it be checked.
- The wall-wide palette label "Eligibility ended, undrafted"
  (`ending_palette()`) is defined honestly by the `eligibility-ended` term
  ("for any reason"), so it is left as is; renaming it would re-render most
  endings cards.

## Outcome / what we learned

_Filled in later._
