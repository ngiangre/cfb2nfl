# Per-game stat distributions → draft-outcome model (parked)

Status: **dropped** (2026-12-05). It feeds none of the five forecast
questions of decision 0058, so its issue (#169) was deleted. Kept for the
record; the data-only card it led to (`game-stat-distributions`) stays as a
data-limit card. Feature: F17.

## The question

Use the data to derive each player's probability of each career ending
(drafted / signed undrafted / eligibility ended / still playing, as in
`card-career-study-population`), refit every year, and use the realised
outcomes to measure **how much the data lets us learn, or not**, group by
group.

## Decided so far

- **Both model cultures, in sequence.** First a direct outcome model (stats
  summarised into shrunk rates and shares → hierarchical multinomial /
  competing-risks model of the endings) as the predictive baseline. Then a
  latent-ability model: a θ per player, a position-specific measurement model
  per stat type, and the ending as one more noisy indicator of θ.
- **One draw = player × covered team-game** while he is on that season's
  roster; no line = 0. "Covered" = the team has box-score lines for that game
  (glossary `covered-game`). Otherwise pre-2021 FBS-vs-FCS games read as
  false zeros.
- **Conference grain:** each FBS conference of the season (season-aware via
  `conference_tiers`) plus one pooled "FCS and below".

## What the data does and does not observe

Three layers that a box score conflates:

1. **Availability** (dressed, healthy): never observed in college data.
   There's no injury report or depth chart, so a missing game ≠ injured.
2. **Participation** (snaps): not observed. A line means he did something
   *countable*. For linemen participation is invisible.
3. **Recorded events given participation**: position-biased (passing and
   receiving are recorded better than line or coverage play) and
   opportunity-driven (team play-calling, pace, game script, opponent).

So "share of games with a line" measures reliability only where a player
records on most snaps (QB, RB, WR, and defenders from 2016). Elsewhere it
measures recordability. The evidence is one-sided: **a line proves he
played; no line proves nothing**, and games not played can't be estimated
from college data. Higher counts mean more *usage* (ability mixed with
opportunity), not better play; efficiency or value per play, opponent-adjusted,
is what's needed for "better". If a calibration is wanted later: NFL
2022 on (`nfl_snap_counts` against `nfl_pbp`) gives P(no line | played) by
position, the only ground truth available, possibly as a prior for the hurdle
part. The card considered and dropped this as a validation plot (2026-11-29).

Data facts that the model must handle:

- Box scores list a player only if he recorded something: counts are
  truncated at 1 (rushing `CAR` starts at 1).
- Game coverage is about 800–890 games/season 2010–2020 and about 1,500–1,700
  from 2021 (FCS games enter). Distributions shift because the population changes.
- Defensive and fumble stats start in 2016.
- Postseason is recorded the same way as the regular season, but its zeros
  are **outcome-correlated**: draft-bound players opt out of bowls (since
  about 2016). Drop bowl games, or model them separately, or the zero
  leaks the draft decision. About 51 postseason games a season from 2021
  (bowls and CFP; FCS playoffs mostly missing). Measured in
  `card-postseason-lines-by-nfl-outcome` (#172): among final-season players
  whose team played a covered bowl, drafted players had no postseason line
  far less often than the rest through 2019 (odds ratio about 0.2 to 0.4),
  and from 2020 about as often (0.7 to 1.2). The convergence is a
  non-playoff-bowl effect: playoff teams' drafted players almost always
  have postseason statistics (about 12% without, against 47%), so split
  playoff from non-playoff games (`playoff_teams()`). So a missing bowl line means
  "regular" before 2020 and "maybe opted out for the draft" after: the
  zero's meaning shifts with season and with the outcome. Some bowls also
  have a regular box score but no defensive one (2022 especially), so
  postseason zeros for defenders need the same coverage guard the card uses
  (`build_postseason_lines()`, at least six defensive lines per team-game).
- About half the 51 stat types are derived (`AVG`, `LONG`, `PCT`, `QBR`) or
  composite strings (`C/ATT`, `FG`, `XP` as "30/37"). Model the ~25 count
  primitives and derive the ratios.

## Candidate measurement approaches (least → most accurate)

| Approach | Measures | Here |
|---|---|---|
| Raw counts | Volume, confounded with team/opportunity | All seasons |
| Rates, team share ("market share", breakout age) | Usage the team gave him | `game_player_stats` + `game_team_stats` |
| Hierarchical shrinkage (beta-binomial, gamma-Poisson; Efron–Morris) | Ability with small samples pooled | The Bayesian layer |
| Player EPA/PPA | Value per play, skill positions only | `/ppa/players/games`, `/player/usage` (1 call/season), not ingested |
| Plus-minus / WAR from participation (nflWAR, Yurko et al. 2019) | Credit to all on field | NFL 2022 on only (`nfl_participation`) |
| Charting / tracking (PFF, Next Gen Stats) | Closest to "how good" | Proprietary |

There's no public college measure of line or most defensive play. Expect roster
seasons, recruiting stars, conference tier and team quality to carry most of
the signal for those groups. That itself is an answer to "how much can we learn".
Literature to verify before citing: Berri & Simmons and Wolfson et al. on QB
draft prediction (college production weakly predictive).

## "How much we learn", made measurable

Posterior contraction of P(ending) from one season to the next, by position
group, and the gain of the stat likelihoods over a prior built from
recruiting + team + tier. Evaluated out of time (a fit never sees the class
it predicts).

## Open questions for when we return

- Exposure/offset per stat: team attempts, carries, targets, plays (from
  `game_team_stats` / `plays`)?
- Opponent adjustment: Elo band as a covariate or a random effect?
- How to treat the 2016 defensive break and the 2021 coverage break: separate
  eras, or a coverage indicator?
- Ingest `/player/usage` and `/ppa/players/games`? (Cheap: about 1 call per
  season for usage. Check the budget first.)
- Hurdle vs zero-inflated likelihood per stat, by position group.

## Card first

`card-game-stat-distributions`: data only, no fitted model. See the design
in the conversation that opened this plan, and the card itself.
