# Dead-code sweep (F30 slice 2, issue #274)

Measured on `main` at the branch point. 629 top-level functions are defined
in `R/` (`name <- function` at top level, found with `getParseData`).

## Rules

1. **Roots** (a function reachable from any of these is live): every symbol or
   string token in the top-level non-function code of `R/`, `_targets.R`,
   `app.R`, and every text file under `vignettes/`, `data-raw/`, `inst/`
   (fixtures excluded), `altdoc/`, `.github/` and `parity/`. Tokens are matched
   loosely (any word equal to a function name, prose included), so the sweep
   errs toward keeping.
2. **Edges:** inside `R/`, a function references every symbol and every word in
   a string constant of its body (this covers `do.call("fn")`, `get("fn")`,
   `purrr::map(x, fn)`, registries listing names). Roxygen comments are not
   code and are ignored. Searched for `paste0("contract_", ...)`,
   `get(paste0(...))`, `match.fun`, `do.call`, `getNamespace`: none resolve to a
   function name, so no name-building rule was needed. NAMESPACE `S3method`
   lines: only `print.cfb_dossier`, whose generic is `player_dossier`.
3. **Candidate** = unreachable from the roots. `tests/` are not roots; they are
   only listed.
4. **KEEP** = a candidate with a documented hand-run or planned role.
5. Iterate to a fixed point; `man/`, `NAMESPACE` exports and roxygen are
   regenerated, never counted.

## Round 1 candidates (delete)

| Function | File | Lines | Tests that call it | Why dead |
|---|---|---|---|---|
| `contract_redshirt` | R/contracts.R | 822-843 | test-contracts.R | No target gates it |
| `contract_career_end` | R/contracts.R | 923-973 | test-career-end.R | No target gates it |
| `contract_player_season_stats` | R/contracts.R | 1985-2017 | test-contracts.R | No target gates it |
| `contract_games` | R/contracts.R | 2039-2059 | test-games.R | Retired `games` shape (decision 0066) |
| `contract_plays` | R/contracts.R | 2299-2343 | test-plays.R | Retired `plays` shape (decision 0066) |
| `plays_cover_played_weeks` | R/contracts.R | 2369-2384 | test-plays.R | Only caller is `contract_plays` |
| `contract_season_arc` | R/contracts.R | 3043-3103 | test-season-arc.R | No target gates it |
| `contract_game_production` | R/contracts.R | 3131-3190 | test-game-production.R | No target gates it |
| `contract_coaches_picks` | R/contracts.R | 4110-4192 | test-link-coaches-picks.R | No target gates it |
| `player_dossier` | R/dossier.R | 79-333 | test-dossier.R | No caller outside its tests |
| `stats_positions`, `paste_hometown`, `fmt_value` | R/dossier.R | 350-395 | none | Helpers of the dossier |
| `print.cfb_dossier` | R/dossier.R | 429-559 | none | S3 method of a deleted class |
| `label_stats` | R/stat_taxonomy.R | 86-97 | test-stat-taxonomy.R | Only caller is `player_dossier` |
| `plot_exit_breakdown` | R/draft_cards.R | 872-926 | test-draft-cards.R | No card or page calls it |
| `erd_node_title` | R/erd.R | 333-388 | none | Only caller is `data_model_network` |
| `data_model_network` | R/erd.R | 415-474 | none | No page or module calls it (`erd_network` is the live one) |

## Round 2 (found after round 1)

| Function | File | Tests | Why dead |
|---|---|---|---|
| `resolve_nfl_outcome` | R/link.R | test-nfl-outcome.R | Its only caller was `player_dossier`. `identity.R` writes the string `"resolve_nfl_outcome"` as a provenance label in the published `link_function` column; that is data, not a call, and stays unchanged |

Fixed point: re-running the rule after round 2 finds no new candidates beyond
the KEEP table (`bundle_cfbd_fixtures` looks dead only if `data-raw/publish-fixtures.R`
is skipped as a fixture path; it is called there, so it is live). No round 3.

## KEEP (unreachable but retained)

| Function | File | Reason |
|---|---|---|
| `new_card` | R/card_style.R | AGENTS.md "Start with `new_card()`": the hand-run card scaffold |
| `card_project_copy` | R/card.R | Called in the `@examples` that `test-examples.R` runs for live card helpers |
| `sync_feature_tasks`, `feature_ids_in`, `goal_labels`, `feature_goals`, `task_line`, `splice_tasks` | R/feature_tasks.R | Hand-run developer tool named in AGENTS.md and the sdlc-alignment skill and task-reviewer agent |
| `querychat_setup`, `mod_querychat_ui`, `mod_querychat_server` | R/mod_querychat.R | Wired in `app_server.R`/`app_ui.R` as commented-out lines; the querychat companion app is planned (VISION §7, DESCRIPTION Suggests) |
| `verify_wikipedia_ratings`, `wiki_extract`, `wiki_parse_star`, `wiki_parse_years` | R/verify_wikipedia_ratings.R | Documented on-demand data-quality check (file header, AGENTS.md developer tools) |
