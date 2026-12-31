# 0086 — Retire the Shiny data browser

- **Status:** Accepted (maintainer, 2026-12-31)
- **Date:** 2026-12-31
- **Amends:** 0056 (the "app modules" layer); closes F18 as retired

## Context

`app.R` launched a golem-style Shiny data browser (table browser, ERD tab,
and a querychat module parked since 2026-11-22) deployed to Posit Connect
Cloud. The maintainer deleted the deployment: nothing uses the app, and the
site's Explorer, Data page and DuckDB bundle cover what it offered.

## Decision

Delete the app outright, with no shims: `app.R`, `R/app_data.R`,
`R/app_server.R`, `R/app_ui.R`, `R/run_app.R`, `R/disable_autoreload.R`,
`R/erd.R`, `R/mod_erd.R`, `R/mod_querychat.R`, `R/mod_table_browser.R`, their
man pages and `tests/testthat/test-erd.R`. The "app modules" `@family` layer
is gone. `bslib`, `DT`, `ellmer`, `golem`, `querychat` and `shiny` leave
`DESCRIPTION` (and the querychat `Remotes:`); `htmltools` and `visNetwork`,
now used only by vignettes, move to Suggests. The fixture DuckDB no longer
adds the wide `player_season_stats` table the app opened first.

`app_sys()` is kept, unchanged, in `R/paths.R` (shared helpers): the
pipeline, tests and cards read `inst/` through it, and eleven card
thumbnails hash its body, so renaming it would stale them.

## Hypotheses / expectations

No pipeline, card, site or test behaviour changes beyond the removed
functions; `devtools::check()` and the design check stay clean.

## Consequences

`man/run_app.html` leaves `site/urls.txt`. A future interactive surface
would be a new feature, not a revival of this code (it remains in git
history).

## Outcome / what we learned

_Filled in later._
