# Plan: the forecast chain, in order

Status: rewritten 2026-12-19; supersedes the 2026-11-05 open-issue roadmap,
whose infrastructure prerequisites (season-scoped refresh, decisions 0034 and
0045) have shipped. This file tracks the one thing the project is building
toward: a forecast frozen before the 2027 draft and scored after it (VISION §1,
goal G2, feature F17).

## Where the forecast stands

Stage 1 of the two-stage design ([decision
0076](../decisions/0076-stage-1-exit-model.md)) is built and scored: one
`nnet::multinom` per position group over the five end-of-season states, on the
2013-2026 risk set (86,461 observed draft-eligible player-seasons) and the
2022-2026 rolling-origin folds. The pass rule was fixed before fitting
([decision 0074](../decisions/0074-naive-baseline-and-pass-rule.md): pooled
log loss below the baseline and better in 4 of 5 folds, calibration slope in
[0.8, 1.2], top-N precision at least the baseline's). The naive baseline and
its card are on the Analysis page; `exit_model_scores` and
`exit_model_predictions` are in the DuckDB bundle.

What the scores say so far: the model over-predicts the rare exits out of time
(the 2022 class predicted 354 drafted against 238 observed), which is why the
next model (#231) is scored against the same folds rather than trusted on
face value.

The ladder rung that remains unbuilt is the one the milestone actually needs:
**enter the NFL next draft**, per position group.

## The order

```
#95 play-stats backfill (data, December/January)
      |
#231 NFL entry model  ─────────────────┐
      |                                │  F27 pre-draft (combine, after the
#235 freeze forecast-2027-after-season │  after-season freeze)
      |                                │
#236 Explorer name lookup ─────────────┘
      |
#234 stage 2 (round and pick | drafted)   deferred until stage 1 passes
```

| Issue | What it delivers | Starts when |
|-------|------------------|-------------|
| [#95](https://github.com/ngiangre/cfb2nfl/issues/95) | `play_stats` for 2025 and 2024 (December), 2023 (January), newest first | now (quota, not code) |
| [#231](https://github.com/ngiangre/cfb2nfl/issues/231) | One entry model per position group, each feature tier trained on its `training_classes`, scored on #230's folds against the pass rule | now |
| [#235](https://github.com/ngiangre/cfb2nfl/issues/235) | The immutable `forecast-2027-after-season` release: predictions, training snapshot, manifest; a card scores it after the draft | after #231; frozen after the 2026 postseason stats publish and before the 2027 draft |
| [#236](https://github.com/ngiangre/cfb2nfl/issues/236) | A fan types a name and sees the frozen probabilities, with the freeze date | after #235 (it shows the frozen release, not a moving forecast) |
| [#234](https://github.com/ngiangre/cfb2nfl/issues/234) | Stage 2: round and pick given drafted, plus decision 0059's coherence checks | after stage 1 clears the bar; the round structure needs a spike first |
| F27 | The pre-draft forecast that adds combine data, set beside the after-season one | after #235, before the 2027 draft |

## What sets the order

1. **The 2027 draft is the deadline, not a date on a calendar.** The milestone
   is a forecast frozen while the 2026 season's outcomes are unknown to the
   model and the picks are unknown to everyone. Anything that needs the frozen
   numbers (#236) comes after the freeze; anything that changes the model
   (#231) comes before it.
2. **#95 gates the play-level tier's training window.** Without the 2023
   backfill, the play-level tier trains on the 2024-2026 classes only and the
   card must say so (decision 0058). The backfill costs about 1,700 CFBD calls
   per season inside a 5,000-call month, so it runs alongside the routine
   `current` refresh (about 40-60 calls), not beside a full rebuild.
3. **Pass rule before model.** #231 is scored on the folds and rule #230 fixed;
   a rung that misses is reported as missing, not re-thresholded. #234 waits
   for stage 1 to pass, which is why it is last.
4. **One freeze, no overwrites.** The release script refuses to replace an
   existing `forecast-2027-after-season`, so the model must be finished and
   reviewed before it runs. Re-running the freeze is a new release name, not an
   edit.

## Calendar

- **December 2026:** #231 built and scored; #95 backfills 2025 and 2024.
- **January 2027:** the 2026 postseason stats publish and the routine Sunday
  refresh picks them up; #95 backfills 2023; the 2026 season's rows enter the
  training set.
- **Before the 2027 draft (late April):** #235 freezes the forecast; #236 and
  the F27 pre-draft forecast follow in whichever order the freeze leaves time
  for.
- **After the 2027 draft:** the scoring card from #235; #234 if stage 1 passed.

## Next moves

1. #231 on the entry rung, using the existing folds and pass rule; report the
   `left_data` censored sensitivity beside it.
2. Kick off #95's 2025 backfill in parallel (data, no code review needed).
3. When #231 clears or fails the rule, update this file with the measured
   numbers and point #235's freeze script at the rungs that passed.
