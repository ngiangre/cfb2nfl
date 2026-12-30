# 0085 — Replace the F30 "about 350 functions" target with a structural rule (F30, #274)

- **Status:** Accepted (maintainer, 2026-12-30)
- **Date:** 2026-12-30
- **Amends:** the F30 acceptance criterion "R/ holds about half the functions
  (at most ~350)" in `product/features.md`

## Context

F30 asked for about half of the 661 functions counted at slice 0, so that a
reader (P2) could learn and trust small, tested functions. On 2026-12-30
`data-raw/count-codebase.R` counted 644 top-level functions. Measured with
`data-raw/dead-code.R` and a caller count:

| Group | Count | Exported | Tested directly |
|---|---|---|---|
| Unreachable from any root (dead) | 19 candidates, about 1 really dead | | |
| Builders used in exactly one place (96 a pipeline target, 52 a card, 8 another page, 16 tooling) | 172 | 133 | 151 |
| Helpers called by exactly one other function | 147 | 28 | 68 |
| of which private and not tested directly | 73 | 0 | 0 |

Reaching about 350 would mean moving the tested builders out of `R/` into
`_targets.R` and the card `.qmd` files, dropping about 150 direct tests and
about 130 man pages. That contradicts AGENTS.md ("shared logic lives in `R/`
with tests") and works against C1: the count would fall because the code moved
somewhere harder to test, not because there was less of it.

Reviewing the 73 private single-caller helpers one by one, only 23 are called
once, at most 15 lines long and in their caller's file; of those, 5 live in
card files (editing them stales card thumbnails), and 11 read better as named
functions (they name a matching rule, sit in a family of siblings, or would
lengthen an already long function). The remaining 7 were inlined (644 to 637).

## Decision

The criterion becomes: **`R/` holds no dead code and no private single-caller
helper that reads better inlined; each remaining function is reachable from a
pipeline target, a card, a page, a test or documented tooling.**
`data-raw/dead-code.R` reports unreachable functions, and a reviewer judges the
single-caller helpers it lists. A count is still reported (`data-raw/count-
codebase.R`) to watch the trend, but no longer gates F30.

## Consequences

- F30's function criterion is met by the structural rule, not by a number.
- The `test-examples.R` budget (under 30 s) loses the help a halved function
  count would have given; its floor is about 33 s at today's count (583 pages
  that each pay a small fixed cost), so that criterion needs its own change:
  lighter examples, or a budget on the executed examples only.
- New functions are held to the same rule in review: a private helper with one
  caller is inlined unless its name documents something.

## Alternatives not picked

Inline all 73 mechanically (about 570): duplicates helpers called several times
in one caller (`min_or_na()` four times in `build_outcomes()`) and lengthens
long functions. Reach about 350 (above): trades tests for a number.
