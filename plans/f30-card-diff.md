# F30 close-out: card diff, `main` against the branch (Step 6)

Date 2026-12-31. Every card was rendered twice on the same data release and
targets store: from `main` at `c489be50` (a worktree, cards at
`vignettes/card-<id>.qmd`) and from `refactor/f30-close-out` (cards at
`vignettes/cards/<id>/index.qmd`). The script compared, per card:

- **(a) computed objects:** every htmlwidget payload (the `girafe` SVG and
  `plotly` JSON the figures draw from) and every rendered table, after
  normalising the ids that change on every render (`svg_*`, `htmlwidget-*`,
  UUIDs, `data-for`).
- **(b) thumbnails:** a pixel difference of each card's PNG (share of pixels
  differing by more than 1/255).

## Result

| | Cards |
|---|---|
| Widgets and tables identical | 75 of 78 |
| Thumbnails pixel-identical | 78 of 78 |
| Differ, reviewed | 3 |

| Card | What differs | Verdict |
|---|---|---|
| `quarterback-drafted-chance` | `plotly`'s `visdat` key, a random id per render | No change: the id is not data |
| `stats-recorded-by-position` | Draw order of the heatmap cells in the interactive SVG | No change: two renders of `main` differ the same way; the cells and colours are the same, the thumbnail is pixel-identical |
| `undrafted-signings-by-conference` | Draw order of the beeswarm points in the interactive SVG | No change: two renders of `main` differ the same way; the thumbnail is pixel-identical |

## What the branch changed under the cards

The builders a card waits on were vectorised for the render budget (decision
0084): `career_endings()`, `never_eligible_entrants()`, `population_leaves()`,
`roster_transfers()`, `build_play_involvement()`, `build_postseason_lines()`
and `season_arc()`. Each was compared with the old code on the full data
release and returns an `identical()` result; the card diff above checks the
same thing from the reader's side. Two cards (`early-stop-by-position`,
`final-season-absence-by-ending`) replaced a grouped `slice_max()` with a
sort and `distinct()` that keeps the same row; their figures are identical.
Three single-caller helpers were inlined (`last_known()`,
`game_spot_at_snap()`, `reporting_hover()`; decision 0085), with identical
figures.

## URLs and man pages

`data-raw/check-urls.R` resolves all 548 URLs in `site/urls.txt` against the
built `docs/`: every page, every card at its folder URL and at its old flat
`card-<id>.html` URL (a redirect through `aliases:`), every earlier alias, and
353 public man pages. Twelve man pages leave the ledger on purpose: the
exit-model functions decision 0083 deleted (`fit_draft_model`,
`fit_exit_workflow`, `predict_exit_workflow`, `exit_formula`,
`exit_interaction`, `exit_recipe`, `exit_model_spec`, `exit_forecast_rset`,
`build_exit_fold_grid`, `build_exit_fold_probs`, `build_exit_model_scores`,
`score_exit_fold`). Every surviving man page has an example
(`test-examples.R`).
