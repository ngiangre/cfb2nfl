# 0078 — Lint semantics with lintr, formatting with air

- **Status:** Accepted
- **Date:** 2026-12-25

## Context

`air` enforces formatting in CI (`format-check.yaml`), but nothing checked what
code does. `<<-`, `sapply()` (unstable return type), bare `library()` calls and
`:::` had crept into `R/` and the tests, and a few functions had grown very
branchy (`check_card_style()`, `build_outcomes()`, `name_variant()`,
`parse_query_joins()`).

## Decision

Add `lintr` as a blocking CI job (`lint.yaml`, `lintr::lint_package()` with
`LINTR_ERROR_ON_LINT`). `.lintr` enables only semantic linters: undesirable
functions (`sapply`, `library`, `require`, `setwd`, `browser`), undesirable
operators (`<<-`, `:::`) and `cyclocomp_linter` with a limit of 25. Style
linters stay off because `air` owns formatting. `object_usage_linter` is off:
its global-binding check duplicates `R CMD check`, and its unused-variable
check misfires on locals used in `case_when()` formulas and `cli` strings.
Generated and non-package paths (`docs`, `_quarto`, `vignettes`, `data-raw`,
`altdoc`, ...) are excluded. Alternative not picked: the default lintr style set
(overlaps `air`, noisy).

## Hypotheses / expectations

Lint stays at zero lints on `main`, so a new lint is always the author's. The
complexity cap keeps functions small enough to test in isolation.

## Consequences

`<<-` is replaced by explicit environments, tests read Rd pages without
`tools:::`, and the four functions above are split into helpers with unchanged
output. New code must pass `lintr::lint_package()`; a deliberate exception needs
a `# nolint` with a reason. CI installs `cyclocomp` and the package.

## Outcome / what we learned

_Filled in later._
