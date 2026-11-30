# 0055 — Man-page examples stay in `\dontrun{}` and run after `load_all()`

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

Issue #165 (feature F15) asks for an example on every function in `R/`
that a coder (P2) can run after `devtools::load_all()`: a tiny input built
in a few lines, one call, the result printed. On 2026-11-29 only 4 of ~430
functions had an `@examples` block.

Two constraints shape how the examples are written:

- **The package is never installed** (decision 0042). altdoc turns each
  man page's examples into a Quarto chunk that starts with an injected
  `library("cfb2nfl")`. The chunk is evaluated unless the example contains
  `\dontrun`, `\donttest` or `## Not run:`, so an evaluated example fails
  the site build.
- **altdoc also evaluates `@examplesIf` blocks** whose condition is true
  when the site builds (`altdoc:::.rd2qmd()` evals the condition). The site
  build has `data/cfb2nfl.duckdb`, so a guard such as
  `file.exists("data/cfb2nfl.duckdb")` would be true there and the injected
  `library()` call would fail.

## Decision

- **Every example is wrapped in `\dontrun{}`.** The site shows it without
  running it.
- **Examples are still run, by `tests/testthat/test-examples.R`.** It
  extracts every page's example code (`\dontrun{}` included), runs it after
  `load_all()` with `CFBD_API_KEY` cleared, in a temporary directory and a
  non-interactive session, and fails when an Rd file has no `\examples`
  section or an example errors, reporting the slowest examples. Do not use
  `devtools::run_examples(run_dontrun = TRUE)` in your own session for this:
  with the key set and `interactive()` true, every guard below passes and
  the live examples call CFBD (spending quota), nflverse, Wikipedia and
  GitHub.
- **Functions that cannot run offline** (`ingest_*()`,
  `cfbd_get()`/`cfbd_request()`, `build_duckdb()`, publish helpers, Shiny
  modules) put the guard inside the `\dontrun{}` block, as
  `if (nzchar(Sys.getenv("CFBD_API_KEY"))) { ... }` or
  `if (file.exists("data/cfb2nfl.duckdb")) { ... }`, or `if (interactive())`
  for downloads that need no key (nflverse, Wikipedia, GitHub), with a one-line
  comment saying what the guard waits for. We do not use `@examplesIf`, for
  the reason above.
- **Examples are short and fast**: a toy input of a handful of rows, one
  call, one print, well under a second each. Toy inputs shared by several
  examples live in internal helpers in `R/` (e.g. `example_roster()`), with
  tests, so the examples do not each re-type a fixture. The whole
  pass of the examples test, without the guarded examples,
  should take about a minute or less.

Not taken: `@examplesIf` (it runs on the site, as above); unwrapped
examples with the package installed for the site build (reverses decision
0042).

## Hypotheses / expectations

- A P2 reader can copy any example into a `load_all()` session and see the
  input and output without the pipeline, `data/` or an API key.
- The site keeps rendering every man page without executing code.
- An example that rots (renamed column, changed signature) fails the check,
  not a reader.

## Consequences

- The site shows examples unexecuted, so a reader sees the code but not the
  printed output there; running it locally shows both.
- The executing check is the only thing that runs the examples, so it must
  run in CI.
- The documentation work lands in batches by pipeline stage (issue #165);
  each batch adds the examples, the toy-input helpers it needs, and their
  tests.

## Outcome / what we learned

2026-11-29, after the six documentation batches of #165: all 439 man pages
carry an example, and `tests/testthat/test-examples.R` runs them in about
28 s. The checker is a testthat test rather than `run_examples()`, so it
runs every page in one session, reports the slowest, and also catches what
`R CMD check` does not on internal pages (a missing `@param` or `@return`).

- Running the examples found rot the moment the checker existed: the one
  older example (`format_arrow_lazy()`) had stopped running.
- A shared toy world (`R/examples.R`) beat per-example fixtures. Examples
  read as a story (the same four players everywhere), and when a toy input
  was unrealistic, an example showed it (no 2026 game made a finished
  career read "Still playing"), so the world was fixed once for every page.
- Contracts read best as a pass on the toy input and a fail on a broken
  copy. Floors sized for real data (coverage rates, the default explorer
  team) are passed explicitly in the example with the reason.
- Writing examples surfaced two existing defects, not fixed here: a
  contract that ignores its own failures with `stop_on_fail = FALSE`
  (`contract_coaches_picks()`), and `player_dossier()` warning when given
  `career` without `roster_flags`, and `game_stat_values()` failing on a box
  score with no composite stat (`C/ATT`, `FG`, `XP`), which real data always
  has.
