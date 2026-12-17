# 0075 — The Analysis page tells the story in sections

- **Status:** Accepted
- **Date:** 2026-12-16

## Context

The F17 naive-baseline work produced a figure card
(`card-naive-baseline.qmd`), and the study-population card
(`card-career-study-population.qmd`) already carried the flow diagram and the
season-by-season endings. The user reviewed the card and asked for the
prediction figures to live on the Analysis page instead, organized in sections
so the reader can trace one continuous story: the study population flow
diagram, then the numbers by season (highlighting the seasons we predict),
then the predictions.

## Decision

**The Analysis page (`vignettes/analysis.qmd`) hosts the population and
prediction figures as one narrative**, in this order under "What we know":

1. *How often eligible seasons end in the NFL* (the existing outcome ledger).
2. *The study population* — the flow diagram, every roster player by final
   college season, and when careers end (from the study-population card).
3. *The seasons we predict* — a new figure: eligible seasons per calendar
   season, with the seasons feeding the 2022-2026 draft classes highlighted.
4. *What the obvious facts already forecast* — the naive baseline's two-panel
   figures and the position-group diagnostic (from the naive-baseline card).

**The figure builders move to `R/draft_cards.R`** (family card helpers, the
outcome-ledger precedent): `population_endings()`, `plot_population_flow()`,
`plot_final_seasons()`, `plot_ending_seasons()`, `forecast_rung_labels()`,
`plot_forecast_panels()` and `plot_forecast_groups()`, each with a test. The
Analysis page computes nothing but the inputs and calls the builders.

**Both cards graduate** (`status: graduated`, `graduated_to:` the Analysis
anchor), keeping their full code and terms as the record; the page links back
to them. The seasons-we-predict figure is page-native (no card) because it
organizes the other two — it is a table of contents drawn from `risk`, not an
investigation of its own.

## Hypotheses / expectations

- The graduation pattern (builder in `R/`, card keeps the terms, destination
  renders) scales to multi-figure cards as well as it did for the single
  outcome-ledger figure.
- A reader landing on the Analysis page now gets the population → seasons →
  forecast chain without visiting three cards.

## Consequences

- The cards' figure code and the Analysis page's builders are the same
  functions; a figure change happens once.
- The site renders one more figure set on the Analysis page; the cards stay
  on the Investigations wall as graduated entries.
- Later F17 rung models (#231-#236) should add their figures to the Analysis
  page's forecast section, not open new cards, unless they answer a new
  question.

## Outcome / what we learned

_Filled in later._
