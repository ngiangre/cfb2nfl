# 0081 — One implementation per derived table, written in dbplyr (F30, #274)

- **Status:** Accepted
- **Date:** 2026-12-27
- **Amends:** 0071 (semantic views, no compatibility views)

## Context

`career_summary`, `team_season` and `team_draft` each exist twice. The R
builders (`build_career_summary()` in R/features.R, `build_team_season()` and
`build_team_draft()` in R/teams.R) feed the pipeline targets `career`,
`team_season` and `team_draft`. Hand-written SQL strings
(`sql_career_summary()` and siblings, R/semantic_views.R, 451 lines) define
the DuckDB views of the same names. `tests/testthat/test-semantic-views.R`
exists to prove the two agree, and every change has to be made twice.

The slice 4 oracle (data-raw/slice4-oracle.R, parity/slice4-oracle.rds)
checked the claim on the real build: the R target and the SQL view of the
same name have identical content for all three tables (134,934, 7,211 and
26,859 rows; rows sorted, numerics rounded to 9 places). The two inputs differ
in principle (the R builders read `roster_enrolled`, the SQL reads
`fact_membership_season` and drops pre-enrollment seasons in a CTE), but not in
the published data.

Dataflow constrains the choice. `career` feeds `outcomes`, which is built
before `cfb2nfl.duckdb`, so a view that exists only inside the DuckDB cannot
serve the targets unless they run the query themselves. SQL `team_draft` reads
`outcomes`, and it also needs the R-built exit cohort.

F30 asks for pipeable, accessible functions with named defaults, and for
lazy evaluation instead of premature `collect()`.

## Decision

**1. dbplyr is the one implementation.** Each derived table is a function
from lazy tables to a lazy table, written with dplyr verbs
(https://dbplyr.tidyverse.org). The hand-written SQL and the R builders both go.

```r
career_summary <- function(
  roster_enrolled = tbl_roster_enrolled(),
  max_span = 7L
) {
  roster_enrolled |> ...
}
```

Arguments default to named tables (decision 0080's convention), so examples
call the function bare. Arguments are lazy `tbl_lazy` objects on one DuckDB
connection. Data-frame arguments are not accepted, so one code path exists.

**2. The pipeline executes it.** A helper, `compute_derived()`, opens an
in-memory DuckDB, registers the required tables from the targets (Arrow
datasets or parquet through `duckdb::duckdb_register_arrow()`, no copy), runs
the function and `collect()`s once. The targets `career`, `team_season` and
`team_draft` keep their names and types. `build_duckdb()` registers the same
functions as views by rendering them with `dbplyr::sql_render()` (a
generated string, not a maintained one).

**3. Translation rules**, from the dbplyr reference (verb translation,
`window_order()`/`window_frame()`, `sql_translation_window`, joins):

- Nearest non-missing value: `group_by(team) |> window_order(season) |>
  tidyr::fill(x, .direction = "downup")`. Window ordering must be explicit;
  dbplyr errors otherwise.
- Null-safe joins: `na_matches = "na"` renders `IS NOT DISTINCT FROM`.
- Most frequent value with a name tie-break: `count()`, then
  `window_order(desc(n), x) |> mutate(rn = row_number()) |> filter(rn == 1)`.
- Compound CTEs become named intermediate steps in the function body. Shared
  steps (the team-season CTEs) are small functions both views call.
- `arrange()` goes last (dbplyr puts `ORDER BY` in subqueries only when
  forced to). `sql()` is allowed for a single expression with no dplyr
  equivalent, with a comment saying why.
- The generated SQL is dialect-neutral where cheap, but DuckDB is the only
  supported backend.

**4. `team_draft` stays hybrid at first.** It consumes `exits`
(`build_exit_cohort()`, R, wide fan-in of picks and roster). The dbplyr
function takes `exits` as a lazy table; the cohort builder is revisited only
if it is a second derived table's input.

**5. Deleted, no shims.** `build_career_summary()`, `build_team_season()`,
`build_team_draft()`, the `sql_*()` builders, `semantic_views()` in its
current string form, their man pages, and the parity test. Tests move to the
dbplyr functions and run on fixtures through an in-memory DuckDB. Dict
completeness tests keep checking the schemas.

**Not chosen:**

- **Keep R, delete SQL.** Views would become materialized tables, which
  decision 0041 argues against (the DuckDB would carry derived data the
  pipeline already holds).
- **Keep both, enforce parity.** Status quo: double maintenance, the cost
  F30 exists to remove.
- **Raw SQL strings as the one implementation.** Not pipeable, not testable
  piecewise, and hard to read for the P2 audience.
- **duckplyr.** Not installed and a heavier change, and it would replace
  rather than extend the dplyr verbs the rest of the code uses.

## Hypotheses / expectations

- Each function translates without `sql()` except possibly a few
  expressions; the spike showed the window fill, null-safe join and mode
  idioms render correctly on DuckDB.
- `R/semantic_views.R` (451 lines), the three R builders and the parity test
  are replaced by three shorter dbplyr functions. Function count in R/ falls
  by at least 8.
- Parquet hashes and contract results match the slice 3 oracle. The three
  derived tables match the slice 4 oracle (content hash per table); any diff
  is reviewed, not accepted.
- Pipeline time does not increase by more than 10 seconds across the three
  targets.

## Consequences

- `dbplyr` moves to Imports in DESCRIPTION, as the build depends on it.
- `career` and `team_season` become pure functions of registered tables, so
  `outcomes_backbone()` and its callers still receive tibbles.
- The explorer, `career_end_status()` and `transfer_rate()` keep reading the
  collected tibble targets.
- Decision 0071's statement that SQL views reproduce the R builders exactly
  no longer applies: there is one builder.
- Contracts on the three tables are unchanged.

## Outcome / what we learned

- Function count in `R/` fell from 628 on `main` to 620 (8 fewer), meeting
  the hypothesis exactly. `team_record()` and `mode_chr()` remain because
  `build_player_game()` and `contract_player_usage()` still use them.
- The slice 3 oracle shows 0 parquet and 0 contract differences. The slice 4
  oracle shows `career` (134,934 rows), `team_season` (7,211) and
  `team_draft` (26,859) unchanged, as R targets and as views.
- The verification caught one leak: the first translation read the pooled
  `statistic_player_season`, which put NFL stat lines upstream of
  `model_table`. `roster_enrolled` and `team_season` now take a college-only
  `college_stat_lines`; the views derive it with `college_stat_lines()`.
- Pipeline time across the three targets was not measured separately; the
  incremental builds were short, and no cold build was timed in this slice.
