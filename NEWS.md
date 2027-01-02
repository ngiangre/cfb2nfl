# cfb2nfl 0.0.0.9000 (development version)

- A model leaderboard scores six exit-model candidates on the same rows,
  folds and resamples (feature F31, issues
  [#299](https://github.com/ngiangre/cfb2nfl/issues/299) to
  [#302](https://github.com/ngiangre/cfb2nfl/issues/302),
  [decision 0087](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0087-model-leaderboard-rules.md)).
  The registry adds a pooled multinomial, a lasso (`glmnet`), a random
  forest (`ranger`) and a training-shares null model to the published
  `exit_full` and `exit_additive`; new engines are `candidate_spec()`
  switches, and new candidates are registry rows. `score_leaderboard_candidate()`,
  `build_leaderboard()` and `select_forecast_candidate()` give paired
  differences from the published model and apply the rule fixed before any
  score: rank on joint log loss over 2022 to 2025, then test only the best
  alternative once on the 2026 class. The first verdict keeps the published
  model. The leaderboard is target-only; the new card "Which model forecasts
  best, and did any beat the published one?" reads it. Fits are now seeded
  from the registry row, so adding a candidate never moves another one; the
  published scores and predictions are unchanged. `glmnet` and `ranger` join
  Suggests and `withr` moves to Imports. The leaderboard leads the Analysis
  page; `read_forecast_leaderboard()` and `read_candidate_probs()` let a
  follow-up card pull just the candidates it compares. A page or card can
  list checkout files under `depends:` in its front matter: the site build
  re-runs it, and its thumbnail goes stale, when one changes.

- The Shiny data browser is gone
  ([decision 0086](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0086-retire-shiny-app.md)).
  Its Posit Connect Cloud deployment was deleted, so `app.R`, `run_app()`,
  the table browser, ERD and querychat modules and their helpers are
  removed with no aliases. `bslib`, `DT`, `ellmer`, `golem`, `querychat`
  and `shiny` are no longer dependencies; `htmltools` and `visNetwork` move
  to Suggests. `app_sys()` stays, now in `R/paths.R`.

- Compute functions no longer read files themselves (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30,
  [decision 0085](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0085-function-count-criterion.md)).
  Variable data arrives as an argument: `contract_foreign_keys()` takes a
  connection, `contract_explorer_plays_files()` a `read_file_sizes()`
  listing and `parity_snapshot()` the `read_parity_surfaces()` rows. Package
  assets are read by named readers. These renames have no aliases:
  `stat_taxonomy()` becomes `read_stat_taxonomy()`, `source_specs()`
  becomes `read_source_specs()`, and `update_schema_history()` becomes
  `write_schema_history()`. `ontology_file()` is gone (use `app_sys()`).
  `erd_network()` takes the data-model lines. The design check has no I/O
  exemptions left. `tidyselect` moves to Suggests. The examples test
  reports its time rather than failing on it.

- Each figure card is a folder, and the site builds only what changed
  (issue [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30,
  [decision 0084](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0084-card-folders-and-site-build.md)).
  A card lives at `vignettes/cards/<id>/index.qmd` beside its `thumb.png` and
  `thumb.json`; its page moves to `vignettes/cards/<id>/index.html`, and the
  old `vignettes/card-<id>.html` URL redirects there. `card_path()` and
  `card_paths()` find cards. altdoc is replaced by `data-raw/build-site.R`,
  which runs only the pages whose freeze entry is stale, four at a time,
  renders the rest from the cache, and writes the man pages straight from
  the Rd files. `data-raw/check-urls.R` checks that every published URL in
  `site/urls.txt` still resolves (551 URLs), and runs in `site.yaml`. The
  stale `_quarto/_freeze/` leaves git. Seven builders that cards wait on are
  vectorised with identical results (`career_endings()`,
  `never_eligible_entrants()`, `population_leaves()`, `roster_transfers()`,
  `build_play_involvement()`, `build_postseason_lines()`, `season_arc()`;
  for example `population_leaves()` 29 s to 0.9 s). `recipes`, `parsnip`,
  `workflows`, `rsample` and `butcher` move to Suggests, so loading the
  package no longer loads them. `test-examples.R` runs the examples on four
  worker processes and parses the man pages once (77 s to about 22 s locally, 30 s on CI).

- One model interface: a forecast task says what is predicted, a candidate
  row says how (issue [#274](https://github.com/ngiangre/cfb2nfl/issues/274),
  feature F30,
  [decision 0083](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0083-forecast-candidates-and-contract-table.md)).
  `forecast_task()`/`exit_task()` carry the rows, response levels, folds,
  metric set and group rules; `fit_candidate()`, `predict_candidate()`,
  `score_candidate()` and `summarise_candidate_scores()` take any task and any
  registry row (`candidate_spec()` builds the engine, a `pooled` grouping
  fits one model). The exit encoding moves into `build_exit_state_rows()`.
  Deleted with no shims: the stub `fit_draft_model()` and its `model_fit`
  target, `fit_exit_workflow()`, `predict_exit_workflow()`,
  `exit_model_frame()`, `exit_workflow_frame()`, `exit_formula()`,
  `exit_interaction()`, `exit_recipe()`, `exit_model_spec()` and the
  exit-named fold, metric and score helpers (23 functions deleted, 15 added:
  629 top-level functions, from 637). The
  pipeline fits each fold and candidate once (`forecast_fold_fits`) and
  stores the fit only where the registry says `keep_fit` (now `exit_full`
  only); `read_candidate_fit()` reads one back. `exit_model_scores` and
  `exit_model_predictions` are identical to the frozen oracle.

- Every compute function with a table input has a zero-row test, and CI
  gates it (issue [#274](https://github.com/ngiangre/cfb2nfl/issues/274),
  feature F30): `lint.yaml` runs the design check with
  `--strict=validates,zero_rows`, and `zero_rows` fails on any function,
  exported or not. 63 card helpers and builders gain inline zero-row
  assertions. Four returned the wrong shape on zero rows and are fixed:
  `play_text_mentions()` (and so `build_play_text_players()`) dropped its
  mention columns, `coach_change_rates()` and `ending_hazards()` errored,
  and `build_dimension_organization()` could not bind its conference keys.
  Results on non-empty input are unchanged.

- Five functions keep their columns on zero rows (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30):
  `add_season_stat_features()` and `add_play_level_features()` (the career
  and previous-season views are now added on zero rows, and every season
  statistic gets its columns even when no row logged it),
  `build_position_path()` (`name_variant()` and the recruit link guard used
  `mapply()`, which returns a list on zero rows), `build_exit_model_predictions()`
  and, run through `compute_derived()` as its callers run it,
  `build_exit_cohort()`. The design check exempts functions whose `@return`
  is a vector, list or scalar, or a one-row summary; the zero-row registry
  takes scalars and derived tables as R expressions and now covers 100
  functions (79 left without a zero-row test).
  The model table gains the touchdown features `features.yml` declared
  (`season_`, `career_` and `previous_` `passing_tds`, `rushing_tds`,
  `receiving_tds`): since the statistic tables named them `<category>_td`
  (decision 0067) `add_season_stat_features()` had silently dropped them. The
  exit model's formulas do not use them, so its predictions are unchanged.

- The zero-row registry (`inst/design-contract.csv`) pairs each function with
  the table its callers pass it (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30). The old
  discovery kept the first fixture that did not error, so 45 of 65 rows tested
  an unrelated table whose columns came back `NULL`. `test-zero-rows.R` now
  also requires the function to run on the full fixture without a warning and
  to read it: renaming every column must change the answer. 51 functions keep
  a registry row; 7 get a zero-row assertion in their own tests; 5 whose
  input is not a table are exempt. `ending_incidence()` now returns its
  columns on zero rows instead of an empty, column-less table.

- Function-count criterion replaced (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30; decision
  [0085](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0085-function-count-criterion.md)).
  F30 no longer targets about 350 functions; it requires no dead code and no
  private single-caller helper that would read better inlined. Seven such
  helpers (`na_counts`, `box_scores_list_many_players`, `erd_asset`,
  `fixture_path`, `cfbd_base_url`, `nickname_of`, `wiki_parse_years`) are
  inlined into their callers.

- Contracts, candidates and stored fits (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30; decision
  [0083](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0083-forecast-candidates-and-contract-table.md)).
  The 75 contract targets come from one table (`targets/contracts.R`, expanded
  by `tar_map()`), and eight single-consumer targets fold into their consumers:
  `_targets.R` has 141 target calls (236 at baseline) and is about 900 lines
  shorter. The exit model's designs are rows of `inst/models/candidates.yml`
  (`read_candidates()`, `check_candidates()`, `fit_candidate()`); the fitted
  workflows are kept per draft class and candidate in the new `exit_fold_fits`
  targets, slimmed from about 177 MB to 34 MB each, and the fold probabilities
  are read from them. Exit predictions and scores are unchanged. New
  `build_exit_fold_fit()` and `predict_exit_fold()`; `build_exit_fold_probs()`
  takes a `candidates` argument. `data-raw/count-codebase.R` and
  `data-raw/dead-code.R` give one count of functions and targets, and a
  zero-row registry (`inst/design-contract.csv`, `test-zero-rows.R`) covers 65
  functions. New `tarchetypes` and `butcher` dependencies.

- Formula-parameterized exit model and a mechanical design check (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274), feature F30).
  `fit_exit_workflow()` now takes the model `formula` (and an optional
  `interact` formula) instead of a `recipe_fn`, `exit_recipe()` builds its
  recipe from any formula, and both abort before fitting when the formula is
  not two-sided on `state` or names a column the data lacks; new
  `exit_formula()` and `exit_interaction()` give the two existing designs.
  Probabilities are unchanged. `data-raw/check-function-design.R` (run in
  `lint.yaml` with `--strict`) fails on environment reads and file I/O inside
  compute functions (25 legacy cases listed in `inst/design-exemptions.csv`)
  and on exported functions that do not validate their input; every exported
  table-taking function now checks its input with the new `check_columns()` or
  `check_connection()`. `fit_exit_workflow()` lost `recipe_fn` and
  `exit_recipe()` lost `variant`, with no shims. Card thumbnails were
  re-rendered for the changed function hashes.

- A faster pipeline (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274); decision
  [0082](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0082-parallel-pipeline-and-split-exit-model.md)).
  A cold track-mode `tar_make()` takes 11 m 49 s (was 41 m 20 s quiet, 38 m 27 s
  at the slice 0 baseline), with identical parquet, the contract gate
  passing and 0 CFBD calls. Targets run on 4 `crew` workers
  (`CFB2NFL_WORKERS=1` runs serially); the exit model is fitted once per draft
  class and design and shared by the scores and the predictions, with each
  fold its own target; the running totals in `model_table`, the eligibility
  clock in `outcomes` and the identity graph are vectorised. Exit-model
  interval bounds changed by bootstrap noise only (now seeded per fold);
  point estimates are unchanged. New `crew` suggestion;
  `exit_fold_grid()` is now `build_exit_fold_grid()`.

- New card "Where do early declares sit in the stat distributions for their
  position, season and class year?" (issue
  [#293](https://github.com/ngiangre/cfb2nfl/issues/293), feature F28). It
  places a player's stat percentile within position group and season for early
  declares and players who did not declare, at the same seasons since high
  school (matched recruiting classes only),
  and compares drafted declares with other draftees of the same class. New
  `build_stat_percentiles()` and a `stat-percentile` glossary term. No
  pipeline, schema or data change.

- New card "Do early declares match the high school class clock and stay off
  college rosters?" (issue
  [#292](https://github.com/ngiangre/cfb2nfl/issues/292), feature F28; decision
  [0072](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0072-nfl-underclassmen-lists-licensing.md)).
  It checks `declared_early` against the high school class clock and lists the
  undrafted early declares seen on a college roster after the declaration, with
  whether each is also on an NFL roster. No pipeline, schema or data change.

- One implementation of each derived table (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274); decision
  [0081](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0081-one-implementation-derived-tables.md)).
  `career_summary`, `team_season`, `team_draft` and `roster_enrolled` are each
  one dbplyr function; the pipeline runs it with `compute_derived()` and the
  DuckDB bundle renders the same code as a view with `create_semantic_view()`.
  Removed: the hand-written `sql_*()` builders, `drop_pre_enrollment()`,
  `pre_enrollment_seasons()`, `refresh_enabled()`, `play_stats_enabled()`,
  `splice_play_stats()` and `splice_statistic_player_play()`. Refresh settings
  are read once by `refresh_config()` in `_targets.R` and passed as arguments;
  `splice_games()` replaces the two per-game splices. `dbplyr` moves to
  Imports. Parquet files, contracts and the three tables are unchanged.

- Sources are spec-driven (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274); decision
  [0080](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0080-spec-driven-sources.md)).
  `inst/sources.yml` holds one entry per source; `ingest_source()` (S3 on the
  provider: `cfbd`, `nflverse`), `clean_source()` and `contract_schema()` read
  it with the table's dictionary, and `tar_source_table()` builds the raw,
  file, table and audit targets for the plain tables. Bespoke rules are named
  hooks. Removed: the per-table `ingest_*()` functions (all but
  `ingest_teams()`, a hook, `ingest_nfl_players()` and the `/games` family),
  `clean_picks()`, `clean_player_stats()`, `clean_nfl_draft_picks()` and the
  per-table `contract_*()` functions for picks, player stats, recruiting,
  teams, the NFL tables, combine and the play dimensions. The published
  parquet files are byte-identical; the audit step name for picks, player
  stats and NFL draft picks is now `clean_source`.

- The stage-1 exit model is fit with tidymodels (issue
  [#274](https://github.com/ngiangre/cfb2nfl/issues/274); decision
  [0079](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0079-tidymodels-exit-model.md)).
  `fit_exit_workflow()` and `predict_exit_workflow()` fit one multinomial
  workflow per position group from a recipe (`exit_recipe()`) and a parsnip
  specification (`exit_model_spec()`), and `exit_forecast_rset()` exposes the
  out-of-time folds as an `rsample` set. On the real 2022-2026 folds the
  predictions match the hand-written `nnet` fits to 3e-11, so the published
  `exit_model_predictions` and the scores' point estimates and the figures do
  not change; the scores' bootstrap intervals move within resampling noise,
  because the fits no longer draw from the seeded random stream in the same
  order. `fit_exit_model()`, `predict_exit_model()` and `align_levels()` are
  removed. New dependencies: `recipes`, `parsnip`, `workflows`, `rsample`
  and `tidyselect` (`yardstick` for tests).

- Code is now linted in CI (`lint.yaml`, blocking): a `.lintr` enables only
  semantic linters (undesirable functions such as `sapply`/`library`, the
  `<<-` and `:::` operators, cyclomatic complexity); air still owns formatting
  (issue [#274](https://github.com/ngiangre/cfb2nfl/issues/274); decision
  [0078](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0078-semantic-linting.md)). To pass it,
  `<<-` is replaced by explicit environments, the tests read Rd pages without
  `tools:::` internals, and `check_card_style()`, `build_outcomes()`,
  `name_variant()` and `parse_query_joins()` are split into smaller helpers
  with unchanged output. The `data_repo()` example no longer leaves
  `CFB2NFL_DATA_REPO` set in the session.

- The population flow's "Never draft-eligible" box is now "Not yet draft-eligible"
  and is counted from an explicit list (`population_endings()$not_yet`, passed
  to `plot_population_flow()`) instead of a subtraction; the figure stops if
  eligible, ruled out and not yet eligible do not add up to the roster. Players
  who declared early (`declared_early`, decision
  [0072](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0072-nfl-underclassmen-lists-licensing.md))
  now count as draft-eligible in `career_endings()` and
  `never_eligible_entrants()`, so they are no longer ruled out or set aside as
  not yet eligible. The glossary terms are updated to match, and the
  `.data`-in-tidyselect warnings in `plot_exit_probabilities()` and the
  explorer players build are fixed.
- The hand-built toy world (`R/examples.R`) is gone: examples and tests read
  real fixtures (`load_fixture()`, `fixture_duckdb()`; feature F30 slice 1b). The CFBD fixtures ship as one
  private release asset (`data-raw/publish-fixtures.R`) that CI downloads.
- The `data-latest` release moved to a private repository, and the Data page
  no longer links a DuckDB download: CollegeFootballData.com's terms do not
  allow republishing its API data as a bulk download. The page now explains
  how to build the same bundle with your own key (decision
  [0077](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0077-private-data-release.md)).
- The forecast is now one exit model instead of one model per outcome (feature
  F17, decision
  [0076](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0076-stage-1-exit-model.md)):
  a multinomial fit per position group over the five mutually exclusive
  end-of-season states (`status_end_of_season`), with the season clock a
  factor interacted with the recruiting rating and the team a plain
  categorical. New DuckDB tables `exit_model_scores` (one fold × variant ×
  scope × event, every metric with a person-clustered bootstrap interval) and
  `exit_model_predictions` (the row-level probabilities of the scored
  out-of-time folds). The registry gains `model_columns`/`model_terms` and
  `contract_timing()` gates every term to in-career-or-earlier columns. The
  per-rung code, `naive_baseline_scores` and `naive_baseline_curves` are
  retired, and the five forecast question tags merge into one `Exit
  forecast` on the card wall. The scores carry the confusion table at the
  top-N cut (`true_positives`, `false_positives`, `false_negatives`,
  `true_negatives`) beside the precision, and the row-level probabilities are
  published so any PR or ROC curve is one mutation away (issue
  [#230](https://github.com/ngiangre/cfb2nfl/issues/230)). The Analysis page
  reframes its forecast section around it: one forecast per draft-eligible
  player-season, the rolling-origin folds drawn as arrows,
  observed-against-predicted panels annotated over or under by the gap, and
  calibration intercept and slope per class.
- The exit-ranking figure on the Analysis page splits by position group: one
  line per group, in a panel per NFL route (drafted, signed undrafted, either
  route) and draft class 2023-2026, so the model's ranking reads within a
  group instead of for the class as a whole.
- The Analysis page tells one story in sections (decision
  [0075](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0075-analysis-page-narrative.md)):
  the study population flow, the season-by-season endings, the seasons the
  forecast covers, then the naive-baseline predictions. The cards
  `career-study-population` and `naive-baseline` graduated to it, and their
  figure builders moved to `R/draft_cards.R`.
- The rolling-origin evaluation (feature F17, issue
  [#230](https://github.com/ngiangre/cfb2nfl/issues/230), decision
  [0074](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0074-naive-baseline-and-pass-rule.md)).
  One fold per draft class 2022-2026: a class-Y fold trains on the risk-set
  rows whose labels settled before Y and scores the class's own rows, on the
  fan heuristic — position group, recruiting stars with `unrated` a category,
  conference tier, eligible-season index and the team as a plain categorical —
  scored with log loss, calibration and top-N precision, pooled and per
  position group.
- Wrap the three new feature-helper examples (`season_stat_features()`,
  `play_level_features()`, `play_level_first_season()`) in `\dontrun{}`:
  a bare example is evaluated at site build, where the package is not
  installed, and broke the reference render (decision 0055).
- Fix the site build's contract gate: `add_season_stat_features()` joined the
  `(playerId, season, team)` wide stat table onto the one-row-per-player-season
  model table, duplicating the 28 mid-season transfers and failing the
  `roster_weight` and `risk_set` contracts. A transferred season's stints are
  now summed into one player-season.
- The forecast's play-level feature tier (feature F17, issue
  [#229](https://github.com/ngiangre/cfb2nfl/issues/229), decision
  [0058](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0058-vision-revision-and-forecast-framing.md)). `model_table`
  gains the `play_level` tier: ten starter measures from the per-play
  statistics (`statistic_player_play`) — involvement (`play_plays`), the
  carry/catch volume and yards, and the disruption counts the box scores
  miss (sacks, pass breakups, hurries, interceptions) — each as
  `season_play_`, `career_play_` (cumulative through the season) and
  `previous_play_` columns, plus `play_seasons`. Seasons before the play
  coverage (2024 on) are `NA`, not zero, and the tier trains on the
  2024-2026 draft classes (`training_classes` in `features.yml`, decision
  0058) — fully trained once the 2023 play stats arrive with issue #95;
  until then the first fully trained class is 2025.

- The forecast ladder's input scaffolding (feature F17, issue
  [#229](https://github.com/ngiangre/cfb2nfl/issues/229)). The feature ledger
  `inst/ontology/features.yml` gains `feature_tier` (the decision 0058
  tiers: `roster_recruiting_team`, `season_stats`, `play_level`) and
  `training_classes` (the draft classes a tier trains on), checked by
  `contract_timing()`. `model_table` carries the `roster_recruiting_team`
  tier — `position_group` from that season's position, and the name-guarded
  HS recruiting ratings with `recruiting_status` keeping "unrated" a
  category — and the `season_stats` tier: nine starter statistics as
  `season_`, `career_` (cumulative through the season, computed so gapped
  seasons still carry the total) and `previous_` columns plus
  `stat_seasons`. New `build_forecast_risk_set()` and
  `contract_forecast_risk_set()` give the ladder its risk set: the
  draft-eligible, observed player-seasons, with a `left_data` censoring flag
  for the sensitivity analysis.

- New figure card `card-declared-early-feasibility` ("Can we know who declared
  early for each NFL draft?"): every draft pick 2011-2026 placed by
  early-declaration list membership and seasons after high school, in three
  panels for the recruiting class matched, imputed from the first roster
  season, or missing entirely (small-school coverage gaps and international
  pathway picks). An imputed class counts seasons since the first roster row,
  so the 1-2 season buckets mark missing early history rather than true early
  entrants. Supports the `declared_early` label (feature F28, issue
  [#263](https://github.com/ngiangre/cfb2nfl/issues/263)).

- Two pipeline fixes from the 2026-12-13 refresh (decision
  [0073](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0073-strong-identity-bridges-and-splice-guard.md)).
  `splice_seasons()` now drops fresh rows outside the refreshed seasons, so a
  builder that recomputes the full history can no longer double the published
  table (the refresh had appended every non-2026 season of
  `statistic_team_game` a second time). And the identity contract now accepts
  a multi-id person whose athlete ids stay connected once the name-only
  outcome edges are dropped (`strong_bridge`): D.J. James, Justin Brown,
  Anthony Walker Jr., Maurice Hurst and Jamison-Travis are one person each by
  draft-slot, combine and same-source evidence, and outcome edges now label a
  drafted player's gsis `draft_slot` instead of `undrafted_name_match`.

- `outcomes` gains the `declared_early` label (feature F28, issue
  [#263](https://github.com/ngiangre/cfb2nfl/issues/263)): 1 on the row whose
  draft is the player's early declaration, per the committed lists phase 1
  established (`data-raw/declarations/`, read by the new
  `read_declarations()` and linked by `link_declarations()`), 0 for an
  observed non-declarer in a covered draft year, and NA outside 2011-2026
  and on censored rows — declared for a draft that was withdrawn still
  counts (decision
  [0072](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0072-nfl-underclassmen-lists-licensing.md)).

- The early-declaration feasibility work (feature F28, issue
  [#263](https://github.com/ngiangre/cfb2nfl/issues/263)) lands phase 1:
  committed declaration lists for the 2011-2026 drafts
  (`data-raw/declarations/`, scraped by `data-raw/scrape-declarations.R` from
  Wikipedia's CC BY-SA 4.0 early-entrant pages and, for 2020-2026, the facts
  of the league's own releases — decision
  [0072](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0072-nfl-underclassmen-lists-licensing.md)),
  a guarded `link_declarations()` name + school linker, and the
  investigation card asking whether the source is knowable: 88-100% of each
  draft's declared players match a CFBD athlete id (93.2% on average).

- `link_transfer_ids()` now folds same-person CFBD athlete ids whose names the
  strict normalized-name guard rejected: candidates join on surname plus
  hometown (roster splits) or school (draft splits), pass the `name_agrees()`
  variant guard, and an exact name match always outranks a variant. 99 more
  split pairs fold on real data; the identifier contract's `source_split`
  exception narrows to the persons holding a CFBD non-positive placeholder id
  (feature F22, issue [#244](https://github.com/ngiangre/cfb2nfl/issues/244)).

- The draft-slot name guard now accepts benign name variants: 103 of the 115
  slot-matched picks the strict normalized-name guard rejected are suffix,
  initial, nickname or hyphenated-surname differences (Josh Allen / Josh
  Hines-Allen, Patrick Surtain II / Pat Surtain). `name_agrees()` in
  `R/link.R` is the shared guard behind `link_nfl_draft()` and
  `build_fact_draft_selection()`, leaving 12 real disagreements
  (feature F22, issue [#243](https://github.com/ngiangre/cfb2nfl/issues/243)).

- The ontology-aligned data model is complete: no compatibility views remain
  in the DuckDB (feature F26 slice 10, issue
  [#199](https://github.com/ngiangre/cfb2nfl/issues/199)). The old names no
  longer resolve: `roster`, `coaches`, `nfl_rosters` and `nfl_rosters_weekly`
  are the `college_player`, `college_head_coach` and
  `national_football_league_player` rows of `fact_membership_season` and
  `fact_membership_week`; `teams` and `conference_tiers` are
  `dimension_organization`, `dimension_place` and
  `fact_organization_membership`; `games` and `plays` are `fact_game`,
  `fact_team_game` and `fact_play`; `player_stats`, `game_player_stats`,
  `game_team_stats`, `play_stats` and `nfl_player_stats` are the
  `statistic_*` tables; `ps_change` is `player_season_changes`; `nfl_pbp` and
  `nfl_participation` are the `national_football_league_*` tables. The
  parquet of the five wide statistic tables stays published as raw sources,
  and `inst/ontology/renames.csv` remains the rename ledger.
- `career_summary`, `team_season` and `team_draft` are now DuckDB **views**
  (`semantic_views()` in `R/semantic_views.R`, no separate parquet) that
  reproduce the pipeline builders row for row; `player_game` stays a
  materialized table built by `build_player_game()`.
- `play_types`, `play_stat_types` and `stat_taxonomy` left the DuckDB bundle
  (`dimension_concept` is the vocabulary; the `play_types` and
  `play_stat_types` parquet files stay published).
- For R code: `team_display()` rebuilds the legacy `teams` display shape,
  `register_membership_readers()` / `membership_roster()` give the roster
  shape, and `register_game_readers()` registers session-local TEMP views for
  helpers that still query legacy game names. See
  [decision 0071](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0071-semantic-views-and-no-compatibility-views.md).

- The NFL play-level tables get spelled-out names (feature F26 slice 8,
  issue [#197](https://github.com/ngiangre/cfb2nfl/issues/197)):
  `nfl_pbp` is now `national_football_league_play_by_play` and
  `nfl_participation` is now `national_football_league_participation` —
  tables and parquet files; columns are unchanged. The F23 source keys stay
  on the internal targets and functions (`nfl_play_published_names()` maps
  source key to published name), the old names ship as DuckDB compatibility
  views for one release, and the weekly NFL splice writes the new names at
  0 CFBD calls. See
  [decision 0070](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0070-nfl-play-table-names-spelled-out.md).

- One concept table for every coded value (feature F26 slice 7, issue
  [#196](https://github.com/ngiangre/cfb2nfl/issues/196)):
  `dimension_concept` (bundle-only) holds one row per coded value, keyed
  `(scheme, code)` — the CFBD play types and play-stat types, the season
  statistics with their game phase, the phases themselves, conference tiers,
  harmonized position groups and their raw source codes, membership roles,
  and the NFL roster statuses labeled from the nflverse roster-status
  dictionary (observed-but-undocumented `E01` stays unlabeled rather than
  guessed). The three vocabulary tables it replaces keep their published
  form for one release and retire in slice 10. The stat-taxonomy labels are
  spelled out ("QB hurries" → "Quarterback hurries", "(yds)" → "(yards)");
  the one card whose figure text changes re-renders with a fresh thumbnail.
  No CFBD requests changed. See
  [decision 0069](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0069-one-concept-table-for-every-coded-value.md).

- One assessment table (feature F26 slice 6, issue
  [#195](https://github.com/ngiangre/cfb2nfl/issues/195)):
  `fact_assessment.parquet` pools every evaluator rating or measurement —
  recruiting ratings by class year, Scouting Combine measurables and CFBD
  pre-draft grades by draft year — one long row per assessed value, keyed on
  the source identifier and tagged with an `epoch` (`pre_enrollment` or
  `pre_draft`) so the in-career/pre-draft boundary is data. Combine invitees
  with no CFBD athlete id (604 of 5,710) stay off the fact: no identifier,
  no guessed link. The three sources stay published raw tables, and no CFBD
  request changed. A one-time 0-call converter, `data-raw/convert-slice6.R`,
  builds the new file from the last published source files. See
  [decision 0068](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0068-assessment-facts-on-source-identifiers.md).

- Six statistic tables (feature F26 slice 5, issue
  [#194](https://github.com/ngiangre/cfb2nfl/issues/194)): one long table per
  bearer and grain — `statistic_player_play` (lazy), `statistic_player_game`
  (lazy, pooling CFBD box scores and NFL snap counts), `statistic_team_game`,
  `statistic_player_season` (pooling CFBD season stats and NFL season
  totals), `statistic_team_season` (games, wins, losses, SRS and SP+ moved
  off the coach rows of `fact_membership_season`) and
  `statistic_player_career` (the `nfl_draft_picks` career block, melted).
  Rows carry source identifiers and resolve people through
  `dimension_identifier`, never `person_key`; compound source values split
  into single measures (`thirdDownEff` "3-12" becomes
  `third_down_conversions` and `third_down_attempts`; possession time
  becomes seconds) and placeholder values drop. The legacy tables are still
  published alongside for one release: five of them
  (`play_stats`, `game_player_stats`, `game_team_stats`, `player_stats`,
  `nfl_player_stats`) are DuckDB compatibility views rebuilt from the
  statistic tables, while `nfl_snap_counts` keeps its base table (its PFR
  game context exists nowhere else). Pipeline code reads the statistic
  tables directly; slice 10 retires the legacy names. No CFBD request
  changed. A one-time 0-call
  converter, `data-raw/convert-slice5.R`, builds the new files from the last
  published legacy files. See
  [decision 0067](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0067-statistic-tables-on-source-identifiers.md).

- Game, team-game and play facts (feature F26 slice 4, issue [#193](https://github.com/ngiangre/cfb2nfl/issues/193)): `games.parquet` and `plays.parquet` become `fact_game.parquet`, `fact_team_game.parquet` and `fact_play.parquet` (one game, one team in one game, one play; no game context copied onto plays). `season_type` now joins the season key (`dimension_season` 398 to 422 rows) and `dimension_organization` adds two game-only organizations (1,982 to 1,984). `games` and `plays` remain as one-release DuckDB compatibility views with their old shapes and values; outcomes, model inputs and explorer values are unchanged, and no CFBD request changed. A one-time 0-call converter, `data-raw/convert-slice4.R`, builds the facts from the last published files. See [decision 0066](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0066-game-team-game-and-play-facts.md).

- Person memberships (feature F26 slice 3b, issue [#249](https://github.com/ngiangre/cfb2nfl/issues/249)): `fact_membership_season.parquet` combines college players, college head coaches and NFL season-roster players at source-person, organization, season and role grain; `fact_membership_week.parquet` carries NFL weekly roster status. The facts keep source identifiers and recorded team/school strings, never unstable `person_key` values. `roster`, `coaches`, `nfl_rosters`, `nfl_rosters_weekly`, `teams` and `conference_tiers` remain available as one-release DuckDB compatibility views, with every old-to-new table and column listed on the Data page. The five legacy person/conference parquet files are retired (`teams.parquet` remains a dimension source). See [decision 0065](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0065-person-membership-facts.md).

- Season, organization and place dimensions (feature F26 slice 3a, issue
  [#192](https://github.com/ngiangre/cfb2nfl/issues/192)): four new
  DuckDB-only tables, built in track mode with no CFBD calls and no change to
  any existing table. `dimension_season` (league, season, week),
  `dimension_organization` (college programs, NFL clubs and conferences; a
  conference is an organization), `dimension_place` (each city, state,
  country and venue once) and `fact_organization_membership` (a program's
  conference and tier by season, 2010 on). Each has a contract gate, an audit
  row, a dictionary and a `model.yml` mapping. See
  [decision 0064](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0064-season-organization-and-place-dimensions.md).

- Ontology (feature F26 slice 2, issue
  [#191](https://github.com/ngiangre/cfb2nfl/issues/191)): `inst/ontology/cfb.ttl`
  is generated from `inst/ontology/model.yml` by `write_ontology_ttl()` (target
  `ontology_ttl`) and aligned to BFO 2020, RO, IAO, CCO, SKOS, OWL-Time and
  PROV-O by IRI, with every external term and its verified release registered
  in the model. Every published table and column is now mapped to a class or
  property (`nfl_pbp` and `nfl_participation` as column groups), abbreviations
  live on as sourced SKOS concept notations, and the new
  `semantic_map_overview()` replaces the ERD widget on the Data page, which
  links to `cfb.ttl`. A completeness test, a committed-Turtle diff test and a
  ROBOT (ELK) reasoner test run in CI; the published data is unchanged. See
  [decision 0063](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0063-generated-ontology-and-iri-alignment.md).

- Spelled-out names and the person-season unit (feature F26 slice 9, issue
  #198): abbreviations are gone from the published schema — `outcome_*_d` is
  `outcome_*_next_draft`, `outcome_nfl_entry_*` is
  `outcome_national_football_league_entry_*`, `hs_grad_year` is
  `high_school_graduation_year`, `person_id` is `person_identifier`, the
  `ps_change` table is `player_season_changes` (`srs` → `simple_rating_system`,
  `hc_changed` → `head_coach_changed`, `prev_*` → `previous_*`), and coded
  values are spelled out (`r1` → `round_1`, `udfa` → `undrafted_free_agent`).
  `gsis_id` and `sp_plus_*` keep their abbreviations — sourced proper nouns
  (decision 0062). A new `person_season` table is the model backbone at person
  grain (`person_key` from the identity dimension), and draft labels no longer
  ride the player-season chain: `link_drafted()` is gone, labels live on
  `outcomes`. For one release the DuckDB keeps a `ps_change` compatibility
  view with the old column names; it is removed in slice 10
  ([#199](https://github.com/ngiangre/cfb2nfl/issues/199)). The new
  `contract_timing()` and `inst/ontology/features.yml` declare every
  `model_table` column with its epoch and input tables and gate feature/label
  timing in the pipeline.

- Identity (feature F26 slice 1, issue #190): **every published identifier
  resolves to one person.** The DuckDB bundle gains `dimension_identifier`
  (one row per id, with the `link_method` and `link_function` that joined it,
  and `reused_identifier`/`conflicting_link` flags), `dimension_person` (one
  row per resolved person, named by its anchor id) and `fact_draft_selection`
  (one row per draft pick, the selectee resolved through the identifier
  dimension and `sources_agree` comparing the CFBD and nflverse sources; the
  1988 and 1996 drafts are absent from CFBD and 115 slots fail the name
  guard, 103 of them benign name variants, [#243](https://github.com/ngiangre/cfb2nfl/issues/243)).
  The hand-edited semantic model `inst/ontology/model.yml` is the source
  (decision 0060); the Data page renders it as a searchable map, and
  `contract_foreign_keys()` plus a name-token vocabulary
  (`inst/ontology/words.txt`) gate new tables and columns. No CFBD calls; no
  parquet changes.
- Check hygiene: the gitignored `parity/` directory is excluded from the
  source package and #238's new globals are declared, so `R CMD check`
  carries no notes.

- Forecast specs (feature F17, issue #228): **every forecast question carries
  its full six-part spec inline.** Each `forecast:` entry in
  `inst/cards/questions.yml` now states its unit, origin and horizon, risk
  set, outcome (naming its label column in `inst/dict/outcomes.yml`),
  information set and evaluation, so a reader sees what is predicted, for
  whom, from what and how it is judged without reconstructing it from
  decisions
  [0058](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0058-vision-revision-and-forecast-framing.md)
  and
  [0059](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0059-career-end-step.md).
  The career-ends and signs-if-ended specs state the roster-omission data
  limit (0059 item 3). The new `check_forecast_specs()` (run by
  `check_cards_style()`, so the post-style CI covers it) fails when a
  question lacks a part, names an outcome column the dict does not define,
  or has no card carrying its tag (0058 item 8).

- Identity (feature F26, issue #190): **same-school split ids link through
  the draft.** `link_transfer_ids()` gained a branch for a draft pick whose
  CFBD id has no roster seasons: it links to an earlier roster id on the same
  name, the same school and an adjacent season (a sit-out year allowed),
  hometown checked when both sides have one. Ids seen only in the stat tables
  are never candidates, an earlier id already linked to a roster NFL id is
  excluded (no three-id chains), a duplicate record at the same school (same
  surname, first name within a prefix like Matt/Matthew, overlapping seasons)
  is rejected, and the contract adds
  `earlier_entrant`/`earlier_draft`/`chain` checks. On the current data the
  link set grows from 144 to 214 and the identifier contract's
  `unexplained_multi` step falls from 192 persons to 34
  ([decision 0057](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0057-fold-split-transfer-ids-in-outcomes.md)).
  `reused_identifiers()` is merged into `reused_ids()`, which now also flags
  picks-side id reuse via a `picks` argument
  ([decision 0022](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0022-cfbd-athlete-id-reuse.md)).

- Investigations (feature F09): "Are players drafted less often after their
  head coach changes?" is a card. Eligible FBS seasons are read against the
  player's own school: a season is a coaching change when the school's head
  coach differs from the season before or the school had two head coaches
  that season, and a transfer is not counted as a change at the old school.
  The card compares drafted and NFL-entry rates with 95% intervals across
  stayed, transferred and followed-coach seasons, and by competition tier.
  The result is an association, not an effect: a coach often leaves a
  program that is already losing. The move comes from `roster_transfers()`
  (the same reading as the transfer card, gap years kept); the new
  `coach_change_reading()` adds the head-coach columns to it, and
  `coach_change_rates()` gives the per-route rates.

- Data (feature F04, issue #95): **play-by-play athlete credits for 2024.**
  `play_stats` now covers 2024 as well as 2025 and 2026: 1,602 of the 1,610
  games with plays (315,904 rows). The other 8 are FCS games for which CFBD
  has no play stats. The backfill cost 1,671 CFBD calls, as estimated
  ([decision 0045](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0045-incremental-current-season-play-stats.md)).
  2023 follows in January.

- Investigations (feature F08): a new card asks whether players are drafted
  more often in the season they transfer. Transfer seasons are drafted
  less often than stayed seasons in every position group, and the gap holds
  once the position and the eligible-season number are fixed. The card reads
  it as an association, not a cause
  ([decision 0058](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0058-vision-revision-and-forecast-framing.md)).
  The transfer reading comes from the full roster, not the stat lines. The
  card also gives the NFL-entry share by move, and reads a split transfer
  (one player on two athlete ids) as one person. `roster_transfers()` flags a
  move in every roster season, linemen and no-stat seasons included, and
  `transfer_moves()`, `transfer_draft_rates()` and
  `transfer_expected_drafted()` build the card's figures on it (issue #221).

- Docs (feature F22): the dictionary and the `career_end_status()` help now
  say how `exhausted_undrafted` (the last observed college season with no NFL
  outcome, not checked against eligibility) differs from
  `eligibility_exhausted` (the career-level clock). The glossary's
  "Last college season, undrafted" definition says the same. No values
  change; renaming the outcome value is the F26 follow-up
  ([issue #200](https://github.com/ngiangre/cfb2nfl/issues/200)).

- Investigations (feature F17): **the Georgia vs Missouri game is now two
  cards, not five.** The game-flow card also shows each quarter's EPA by
  play size and every drive on the field; the players card also shows EPA
  per involvement by position group. The three old addresses redirect.
  This finishes the card review: the wall has 72 cards, each feeding a
  forecast question, documenting a data limit, or answering a fan question
  ([decision 0058](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0058-vision-revision-and-forecast-framing.md)).

- Data refresh (feature F04): **the weekly refresh no longer re-pulls last
  week's play stats.** Over four measured weeks (2026-11-15 to 2026-12-06),
  CFBD revised one week: 33 of 423 games and 100 of 105,385 play-stat rows
  (0.1%), all rushing and touchdown credits. Each in-season Sunday now
  costs about 115 fewer CFBD calls. A late correction is picked up only
  if the season is backfilled again after it ends
  ([decision 0045](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0045-incremental-current-season-play-stats.md),
  issue #68).

- Investigations (feature F17): the combine cards now show the link gap the
  pre-draft forecast (F27) must handle: drafted invitees link to their
  college record by draft slot, so only 0.5% go unmatched, against 25.7% of
  undrafted invitees, who then count as "not invited". A new "Combine
  link" glossary term explains it, and "No college id" now reads
  "Unmatched".

- Investigations (feature F17): "Do most college transfers stay at the same
  competition level?" is now a chart on the tier-to-tier transfer card, and
  "How highly were Kyle Allen and Shane Buechele rated as recruits?" a
  chart on their college-to-NFL card, which now reads recruit, college,
  NFL; both old addresses redirect.

- Investigations (feature F17): the coaches' position-mix card now stacks
  every coach's bar in the same position order (they were ordered by
  tooltip text, so mixes could not be compared), and it absorbs "Which
  position groups make up most of the draftees credited to head coaches?"
  as a chart of every coach's mix against the pooled one (the old address
  redirects).

- Investigations (feature F17): "Are Power-conference players drafted more
  often?" is now the second figure on "Which conference has the highest
  draft rate at each position?" (its old address redirects), and the
  program and school cards are tagged with the forecast questions they
  support.

- Investigations (feature F17): the career-shape cards (yardage across a
  career and by opponent, absences, benchings, the 2026 play-level regulars)
  are tagged with the forecast questions they could feed.

- Investigations (feature F17): "In how many covered games does each
  quarterback's season show a statistic?" is now the third figure on the
  covered-game card (its old address redirects), and the cards on who shows
  up in the stats are tagged with the forecast questions whose data limits
  they document. The "Draft chance by position" question is retired: its
  cards carry "Drafted forecast", the question it became.

- Investigations (feature F17): the base-rate cards (drafted rate by
  position and by class, quarterback odds, undrafted share, pick and
  first-round share by position) are tagged with the forecast questions
  they support, so filtering the wall by "Drafted forecast" or "Draft
  round" finds them.

- Investigations (feature F17): **the card review starts with how seasons
  and careers end.** "How does a draft-eligible college season end?" is now
  the second figure on the outcome ledger card, and "Where does every
  college roster player end up, season by season?" the second figure on the
  study-population flow chart; their old addresses redirect. The seven
  cards in this group are tagged with the forecast questions they support
  ([plan](https://github.com/ngiangre/cfb2nfl/blob/main/plans/card-review.md)).

- Forecast framing (feature F17): **the undrafted path now asks the
  question that matters.** "Undrafted if not drafted" mostly measured who
  stays in college, so it is replaced by two questions: will a player's
  college career end this season, and, if it ended undrafted, will he sign
  with an NFL team (about one in ten do). A career ending is inferred from
  the roster (no later roster season), and the end-of-season status once
  labelled "Exhausted eligibility undrafted" now reads "Last college
  season, undrafted", which is what the data shows
  ([decision 0059](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0059-career-end-step.md)).

- Investigations (feature F17): **three new cards behind the forecast
  questions.** Five-star recruits' eligible seasons end in a draft pick
  about 12 times as often as three-stars'; 38% of five-stars' picks come in
  the first round against 10% of three-stars'; and most undrafted first
  eligible seasons are players still in college, so the undrafted-signing
  share is shown both of every undrafted season and of the careers that
  ended
  ([decision 0058](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0058-vision-revision-and-forecast-framing.md)).

- Vision (features F17, F27, F28): **the vision is rewritten around what
  the project is now**, a fan's reference for how college careers turn
  into NFL careers, with a forecast as its big initiative and the 2027 NFL
  draft as its first milestone: a frozen forecast before the draft, scored
  after it. The forecast is five questions on a ladder (NFL entry; drafted,
  undrafted, undrafted if not drafted; round if drafted), each with a
  six-part spec, framing rules (whole career so far, per position group,
  a training window per feature tier, no causal claims) and a baseline it
  must beat
  ([decision 0058](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0058-vision-revision-and-forecast-framing.md)).
  The forecast moves up to second priority (G1, G2, G3, G4), the five
  questions join the Investigations question tags, and two new feature
  cards cover a pre-draft forecast with combine data (F27) and an
  early-declaration source (F28).

- Explorer (feature F13, issue #189): **a transfer CFBD split across two ids
  is now one player on the Players tab.** "Find a player" lists Bo Nix once,
  under his latest team (Oregon), and his career plot runs from Auburn in
  2019 to Oregon in 2023, from either id (a game's play card or an old
  link). The players files carry the `person_id` from `outcomes`
  ([decision 0057](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0057-fold-split-transfer-ids-in-outcomes.md))
  where it differs from the season's own id, and the explorer contract
  checks that no person has two ids in one season.

- Explorer (feature F13, issue #189): **compare drafted, undrafted and no-NFL
  players on the Players tab.** A new **Show** filter keeps the NFL outcomes
  you tick, in the swarm and in the player search, and a **By outcome**
  layout gives drafted players, undrafted free agents, players who never
  reached the NFL and players still in college or waiting on a draft their
  own rows on one axis, each with its player count, season by season.
  Percentiles are still ranked among every player at the position. The
  career chip now reads in full ("Drafted 2024, round 1, pick 12 (Denver)";
  "Signed as an undrafted free agent, 2023 (Denver)", dated by the first NFL
  roster season). A player whose next draft is not in the data yet is now
  "Draft pending", never "No NFL" (`career_end_status()`'s
  `right_censored`). The Players and Combine tabs now use the figure cards'
  outcome colours: drafted green by round band, undrafted purple, pale grey
  for No NFL
  ([decision 0054](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0054-figure-cards-replace-dated-posts.md)),
  and a sand no card uses for "Still playing or draft pending".
  New helpers `explorer_outcome_lanes()`, `explorer_udfa_signings()` and
  `explorer_nfl_team_cities()`.

- Data (feature F22, issue #187): **a transfer CFBD split across two ids now
  carries his NFL outcome on both.** CFBD gave Bo Nix one id at Auburn and
  another at Oregon, so his Auburn seasons read as a player who never
  reached the NFL. The new `link_transfer_ids()` links 144 such ids (same
  name and hometown, at most two seasons apart, one match each way;
  namesakes and ambiguous pairs are left alone), and `outcomes` builds each
  person's labels over both ids. Rows keep their own `playerId`; the new
  `person_id` column groups a split career. The career-endings cards and
  the study-population and outcome-ledger counts now count him once, and
  the explorer shows his pick on his Auburn seasons too. Drafted and NFL-entry rows are
  unchanged (3,882 and 9,188); 144 career endings that read "eligibility
  exhausted, undrafted" now continue, and drafted rows in draft-eligible
  seasons go from 3,249 to 3,283
  ([decision 0057](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0057-fold-split-transfer-ids-in-outcomes.md)).

- Data (feature F04, issue #95): **play-by-play athlete credits for 2025.**
  `play_stats` now covers every 2025 game with plays (1,659 games, 367,616
  rows) as well as 2026, so who threw, caught, ran or kicked on each play can
  be read for last season too. The backfill cost 1,726 CFBD calls, as
  estimated
  ([decision 0045](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0045-incremental-current-season-play-stats.md)).
  2024 follows later in December and 2023 in January.

- New figure card, "Do NFL-bound players go without postseason statistics
  more often than the rest?" (feature F25, issue #172). Of the final-season
  players whose team played a bowl or playoff game with a full box score,
  split into playoff teams (the BCS title game's two before 2014) and
  non-playoff bowl teams: NFL-bound playoff players almost always have
  postseason statistics, while at non-playoff bowls drafted players lacked
  them far less often than the rest through 2019 and about as often from
  2020, the bowl opt-out era showing up in the box score. Both 2x2
  comparisons (drafted against not; drafted or signed undrafted against
  neither) are also read by conference (odds ratios from Fisher's exact
  test, Holm-adjusted) and by school (odds ratios shrunk toward the
  all-school value). The main figure plots the gap
  between NFL-bound players and the rest season by season, for all
  positions and each position group: at non-playoff bowls it closes from
  2020, and running backs, receivers and defenders go above zero.
  New helpers `covered_postseason_games()`,
  `playoff_teams()`, `build_postseason_lines()`, `fit_odds_ratio()`,
  `shrink_odds_ratio()` and `share_difference()`, and eight glossary terms.

- Runnable man-page examples, complete (feature F15, issue #165, batch 6):
  the card helpers (the per-game stat card's eight helpers included) and the
  developer tools have examples too, so every one of
  the 439 man pages now has one, and every function in `R/` has a page.
  The card machinery runs on a toy project (`example_card_project()`), so
  its examples show a thumbnail going from missing to fresh to stale when
  the function it draws with changes. The game-flow builders read the toy
  DuckDB bundle, and the expected-points curve is fit on a simulated toy
  season (`example_season_plays()`). `tests/testthat/test-examples.R` now
  holds every page to the full bar: an example that runs, a `@family`, a
  `@return`, a `@param` for each argument, example lines within 100
  characters, and the whole pass in under a minute (about 28 s). Run
  examples through that test, not `devtools::run_examples()` in your own
  session, where the guarded live examples would spend CFBD quota
  ([decision 0055](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0055-runnable-examples-under-dontrun.md)).

- Runnable man-page examples (feature F15, issue #165, batch 5): every data
  contract and audit helper now has an example. Each contract example runs
  the check on its toy input, which passes, then on a broken copy that it
  catches: a repeated key, a lost row, a missing value or an oversized
  asset. Where a contract's floor is sized for the real data (the combine's
  undrafted-link rate, the position path's high-school coverage), the
  example says so and passes the floor explicitly. `contract_plays()` shows
  the hole it exists to catch: a week on the schedule that was never pulled.
  The toy world gains CFBD's full draft-pick columns and the play-level NFL
  tables (weekly rosters, snap counts, play-by-play, participation). Every
  example's code is now formatted with air, like the package code.

- Runnable man-page examples (feature F15, issue #165, batch 4): every
  function in the explorer assets and the app now has an example. The
  explorer builders run on the toy pipeline (`example_target()` gains the
  explorer targets) and the writers write to a temporary directory. The app
  examples read a toy DuckDB bundle (`example_duckdb()`, the real
  `build_duckdb()` on toy tables), so the table-browser and data-model
  modules run under `shiny::testServer()` with no data download. The SQL
  helpers behind the table browser (`dt_sql()` and its clause builders) and
  the app wiring (`app_data()`, `app_ui()`, `app_server()`) gain man pages,
  and two misplaced roxygen blocks are fixed (`erd_asset()` carried another
  function's title, and the app UI's block sat above `app_theme()`). The toy
  world gains a 2026 opener, so the explorer's current season is 2026, as it
  is in the published data.

- Runnable man-page examples (feature F15, issue #165, batch 3): every
  function in the features, outcomes and model stages now has an example.
  A new internal `example_target()` runs the toy world through the real
  pipeline functions, wired as in `_targets.R` and cached for the session,
  so an example can start from `example_target("ps_change")` or
  `example_target("outcomes")` without retyping the chain. The toy world
  gains a 2026 season for its quarterback and a play in CFBD's jersey-style
  text, so the examples show each career ending (drafted, signed undrafted,
  eligibility exhausted, still playing and censored), a redshirt-shaped
  season, a transfer up a tier and a tackler only the play text names.

- Runnable man-page examples (feature F15, issue #165, batch 2): every
  function in the clean and link stages and the shared helpers (seasons,
  release stamp, positions, formatting, themes and palettes) now has an
  example and a `@return` that names its grain and keys. `R/examples.R`
  gains a toy world of four players at four schools, 2022 to 2026, with
  every source table raw and cleaned (`example_roster()`,
  `example_picks_raw()`, ...). It is built to show the cases the code
  guards against: a reused athlete id on a 1985 pick, a recruiting id that
  belongs to someone else, a transfer from a Group of 5 school to a Power
  school, an undrafted signing and a combine row carrying a namesake's draft
  slot.

- Runnable man-page examples (feature F15, issue #165, batch 1): every
  function in the refresh, ingest and data-asset layers now has an example
  that runs after `devtools::load_all()` with no `data/`, network or API key.
  It builds a toy input, calls the function and prints the result; the live
  CFBD and nflverse pulls are guarded and run only with a key or in an
  interactive session
  ([decision 0055](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0055-runnable-examples-under-dontrun.md)).
  The toy inputs live in `R/examples.R` (one LSU-Alabama game, shaped like
  the CFBD responses). A new test runs every example offline, fails on an
  error or a page with no example, reports the slowest, and checks that
  every function has a man page with a `@return`, a `@family` and a
  `@param` for each argument; layers still to come are listed in it and
  shrink with each batch. The `format_arrow_lazy()` example, which had
  stopped running, is fixed.

- Code layout (feature F15, issue #165, batch 0): each file in `R/` now
  belongs to one layer, which is also its roxygen `@family`, and the
  Reference page groups its table by layer in data-flow order (refresh,
  ingest, clean, link, features, outcomes, model, contracts, audit, assets,
  explorer, then card, app, shared and developer helpers). The page's Title
  column shows each function's title again (it had been showing the name),
  and it no longer lists the 58 internal functions altdoc renders no page
  for (their links went nowhere).
  Misfiled functions moved: the refresh selector and splices to `refresh.R`,
  the season calendar to `seasons.R`, the release stamp to `release.R`, the
  position-group logic to `position.R`. Twelve pipeline names that hid their
  stage were renamed (`career_summary()` to `build_career_summary()`,
  `school_key()` to `link_school_key()`, `assemble_play_stats()` to
  `splice_play_stats()`, ...) and 14 unused functions were removed. No
  output changes. See
  [decision 0056](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0056-r-code-layout-and-naming.md)
  for the layout and the full lists, and
  [decision 0055](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0055-runnable-examples-under-dontrun.md)
  for how the coming man-page examples will be written and run.
- Investigations (feature F25): **new card, "How many passes, carries,
  catches and tackles does a player log in a game?"**: the per-game values
  of every count stat in regular-season box scores, from 2010 to the last
  complete season, as data only (no model; zeros and games with no line are
  not drawn). The thumbnail shows each position group's main stat with its
  median. The page adds two views with a stat dropdown and a season slider:
  every stat by position group, and each stat for the group that records it
  most by FBS conference, with every other school pooled as FCS and below.
  New in `R/cards_game_stats.R`: `game_stat_catalog()` (the count stats,
  composites split, with fixed bin widths), `game_stat_values()`,
  `game_stat_bins()` (one set of bins per stat for every panel and season,
  with an open top bin), `bin_game_stats()`, `game_stat_bar()`,
  `game_stat_bin_label()`, `game_stat_conference()` and
  `game_stat_plotly()`. The glossary gains per-game value. The modelling
  this prepares for is parked in `plans/stat-distributions-model.md`
  ([#169](https://github.com/ngiangre/cfb2nfl/issues/169)).

- Site navigation: every navbar tab now has an icon, and the Explore tab is
  replaced by its links (About, Analysis, Data, Explorer, Pipeline) as tabs
  of their own; the old Explore page is removed and its URL redirects to
  About. The Reference page lists every function on one page, with
  no pagination.
- Investigations (feature F25): **new card, "Which stats does the data
  record for each position, season after season?"**, the first animated
  card. A three-by-three grid of heatmaps, one per position group, each with
  three equal column blocks of up to 10 players (drafted, signed undrafted,
  still playing next season) and a row per stat, coloured by standard score
  within the group and blank where the player has no line. One stat order
  is shared by every panel, and `seriate_reported_stats()` orders the stats
  and groups so the recorded data steps from the quarterbacks' passing and
  rushing down to special teams' kicking. Each row of three groups is its
  own figure with its own keys, Play button and season slider above it,
  opening on 2025 and stepping through 2010 to 2025 (defenders have no lines
  before 2016). Two more figures show, for every player with one of the
  same three outcomes, the share and the number of each group's players
  with a line in each stat category. The new
  `stat_reporting_cells()` runs the position groups, standard scores,
  outcome join, seeded player draw and player x stat grid in DuckDB;
  `stat_reporting_plotly()` builds the animation, and `card_interactive()`
  now passes a `plotly` widget through. The glossary gains standard score
  and recorded stat.

- Investigations (feature F25): **new card, "Of the players still playing
  each season, how many are drafted, sign, stop or play on?"**, the first
  model card. It draws the simplest discrete-time competing-risks model of
  the career endings: each eligible season split into drafted, signed
  undrafted, eligibility ended and played on, then the cumulative NFL
  percent from a rate at each season (which reproduces the observed
  Aalen-Johansen curves) against one rate across seasons, and observed
  against a model with a position-group term. The new `ending_multinom()`
  fits the multinomial model on player-seasons, with optional season terms
  and a covariate, and is tested against `ending_hazards()` and
  `ending_incidence()`; the glossary gains season-by-season chances and
  same chances every season.

- Investigations (feature F25): **the study-population flow chart splits
  drafted by round**. "How many college players ever get a shot at the
  draft?" now ends the drafted branch in seven round boxes, each with its
  count and share of the drafted players, in the same round greens as the
  roster-paths card.

- Investigations (feature F25): **new card, "Where does every college roster
  player end up, season by season?"**. Stacked percent bars by final college
  season (plus all seasons) split every roster player into the leaves of the
  study-population flow chart, with drafted shaded by round; a second figure
  shows, for each path, the position groups that take it. The new helpers
  `population_leaves()` and `leaf_palette()` are shared and tested, and the
  glossary gains final college season, never draft-eligible and draft round.

- Investigations (feature F25): **new card, "Which 2026 regulars averaged
  the most EPA per involvement in each position group and competition
  tier?"**, built on the new `season_involvement()` and
  `top_group_players()` helpers, with the involvement regular term in the
  glossary.

- Investigations (feature F25): **two new school-by-position cards**,
  "Which schools send more players to the NFL undrafted than drafted, at
  each position?" and "Which schools send the most players to the NFL, at
  each position?", moved from the undrafted-signings card in team colours.
  On the undrafted-signings card the school figures now cover every
  division, coloured by FBS conference and shaped by division. The new
  helpers `school_position_rates()`, `school_division()`,
  `conference_palette()`, `division_shapes()` and `gap_beeswarm()` are
  shared and tested.

- Investigations (feature F25): **the undrafted-signings card now splits
  by position group**. A scatter shows every school's draft and undrafted
  rates within each group, and two beeswarms show which schools stand out
  in each group: one for undrafted minus drafted, one for players who did
  not enter the NFL minus those who did. The Investigations intro is reworded.

- Investigations (feature F25): **the card wall's tag buttons render as
  buttons again** instead of lines of code. The wall template indented them
  four spaces, which Quarto's markdown pass read as code blocks; a test now
  catches indented markup in the template.

- Site: **the site builds again**. Eight cards use `forcats`, which was not
  declared, so the site build could not install it; it is now in Suggests,
  and a test fails when a card calls a package DESCRIPTION does not declare.

- Investigations (feature F25,
  [#146](https://github.com/ngiangre/cfb2nfl/issues/146)): **the career-shape
  posts are now figure cards**: yardage across a career, by opponent strength
  and game to game; stat-line share by position, class year and draft outcome;
  the early-stop and absence cards; and redshirt-shaped seasons, covered-game
  observability and quarterback game coverage
  ([decision 0054](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0054-figure-cards-replace-dated-posts.md)).
  The four posts are retired and redirect to their cards, and every section's
  fate is in `inst/cards/migration.yml`. Rates stop at the last complete season.

- Investigations (feature F25): **the Investigations page is the figure wall
  alone**, now that every dated post is a card; the posts table is gone. The
  card check reports an unclosed code chunk instead of crashing on it,
  and flags amber highlights, which read as the quarterback orange.

- Investigations (feature F25): **the card check catches two more slips**:
  a footer chunk that would print the glossary as raw text instead of
  markdown, and stock palettes (viridis, the qualitative ColorBrewer sets)
  that reuse the drafted, undrafted or quarterback colours.
- Investigations (feature F25,
  [#144](https://github.com/ngiangre/cfb2nfl/issues/144)): **the programs
  posts become figure cards**, so the conference, who-produces and
  winning-school questions each sit on the figure wall as cards
  ([decision 0054](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0054-figure-cards-replace-dated-posts.md)).
  The three posts are retired and redirect to their cards, and every
  section's fate is in `inst/cards/migration.yml`.

- Investigations (feature F25,
  [#145](https://github.com/ngiangre/cfb2nfl/issues/145)): **the transfers,
  position-stability and Buechele and Allen posts are figure cards**
  ([decision 0054](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0054-figure-cards-replace-dated-posts.md)).
  Their pages redirect to the main card, and every section's fate is in
  `inst/cards/migration.yml`. Rates stop at the last complete college season.

- Investigations (feature F25,
  [#147](https://github.com/ngiangre/cfb2nfl/issues/147)): **the coaches and
  combine posts are now figure cards.** The counting-coaches post becomes
  six cards on head-coach counting, tenure, draftee positions, the share of
  draftees, top-coach position mix and draftees by school, and the
  combine-measurables post becomes seven cards on invitees, recorded
  measurables, the quarterback skip, position size and speed, forty-yard
  drift, invitation rate and the drafted rate. Both posts' URLs redirect to
  their cards, and `inst/cards/migration.yml` records every section's fate.
  Numbers now come from the 2026-11-25 data release.
  [#148](https://github.com/ngiangre/cfb2nfl/issues/148)): **the Georgia vs
  Missouri game-flow post becomes six figure cards** (running EPA, value by
  quarter, drive outcomes, position-group EPA, players named on valuable plays,
  and player attribution sources), with the terms moved to the glossary. The
  correlation between the expected-points curve and CFBD PPA moves from 0.84 to
  0.90 after a fix to the curve's field-position input, and the largest-gap play
  changes with it.

- Investigations (feature F25): **the figure wall's tiles resize with the
  screen** instead of holding a fixed width, so on a phone they fit one
  column without overflowing; thumbnails keep their own proportions, and
  long questions and tags wrap.

- Investigations (feature F25,
  [#134](https://github.com/ngiangre/cfb2nfl/issues/134)): **figure cards
  replace dated posts**
  ([decision 0054](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0054-figure-cards-replace-dated-posts.md),
  superseding 0015 and 0025 and amending 0040). The three draft-outcome
  posts are retired: their pages now redirect to their main cards, and
  every section's fate is in `inst/cards/migration.yml`. The post rules,
  template and `check_post_style()` are gone; `check_card_style()` runs in
  their place in CI, the tests and the edit hook, and the
  `vignette-reviewer` agent reviews cards only. AGENTS.md "Figure cards"
  holds the rules, and the G1 and G3 goals now count cards. The 13
  remaining posts stay listed under the wall until their migration.

- Investigations (feature F25,
  [#133](https://github.com/ngiangre/cfb2nfl/issues/133)): **the first 14
  figure cards are up**, every figure from the three draft-outcome posts
  (outcome prevalence, drafted rate by position, how careers end), Data
  sections included. Each card asks one question, carries its figure as a
  thumbnail on the wall and as interactive figures on its page, and defines
  its terms from a shared glossary (`inst/cards/terms.yml`) printed in its
  footer. The outcome-ledger card **graduated** to a new "What we know"
  section of the Analysis page, drawn by the tested `plot_outcome_ledger()`
  and linking back. `inst/cards/migration.yml` records where every section
  of those posts went; the posts stay up until the card rules are adopted.
  Shared builders behind the cards: `eligible_risk_set()`,
  `add_position_group()`, `outcome_ledger()`, `running_cast()`,
  `label_endings()`, `ending_palette()`, `route_incidence()`,
  `thin_position_groups()`; `card_thumbnail()` now wraps long figure titles
  to the tile, and `position_palette()` / `scale_colour_position()` give
  every position group one colour across cards (drafted green, undrafted
  purple and quarterback orange are reserved). Two cards correct their
  post: rookie games count only completed rookie seasons, and the era
  split of the NFL-entry chance separates the classes before undrafted
  signings were recorded.

- Investigations (feature F25,
  [#132](https://github.com/ngiangre/cfb2nfl/issues/132)): **the
  Investigations page now opens with a wall of figure cards**, a grid of
  tiles (question, thumbnail, status, tags) that a fan can search, including
  each figure's description, or filter by clicking any tag; it is one column
  on a phone, and the dated posts stay listed below until their cards are
  up. A card is one `vignettes/card-<id>.qmd`, started with `new_card()`
  from a template whose page shows the interactive figure, its code, the
  data release and linked follow-ups (`card_footer()`). Tags come only from
  the approved `inst/cards/tags.yml` and the project's questions in
  `inst/cards/questions.yml`. `check_card_style()` runs in CI and the tests
  and fails a card with an unapproved tag, a missing or stale thumbnail,
  typed numbers or column names in figure text, narrative prose, or a
  redefined shared helper. Thumbnail freshness now hashes the source of the
  `R/` functions that shape the figure, so it matches on every platform and
  ignores comments and the card machinery.

- Investigations (feature F25, groundwork for the figure wall in
  [#127](https://github.com/ngiangre/cfb2nfl/issues/127)): **the number
  helpers every post copied inline are now shared, tested functions**
  (`fmt()`, `pct()`, `wilson()`, `and_join()`). New card helpers turn one
  ggplot into a static thumbnail for the wall (`theme_card()`,
  `card_caption()`, `card_thumbnail()`) and an interactive figure for the
  card's page (`card_interactive()`). The caption carries the data release
  date (`data_release_date()`), from a stamp that `data-raw/pull-data.R` and
  the site build now write on download. Each thumbnail carries a record of
  the card's code and the package functions it calls, so `card_freshness()`
  can tell when a thumbnail no longer matches its card or the data has moved
  on.

- Pipeline (feature F02): **a full track-mode build is about a quarter
  faster and its targets store less than half the size**, with every
  output unchanged. The largest tables (plays, play stats, player game
  stats, NFL play-by-play and participation, explorer plays) stay lazy
  Arrow datasets between targets with the new `format_arrow_lazy()` format:
  the published parquet is referenced, not copied into `_targets/`, and each
  step reads only the columns it needs (`collect_cols()`). Contracts, the
  audit log and the DuckDB bundle check and carry exactly what they did
  before. The explorer's play table builds about five times faster (135 s
  to 28 s), its player lists now written for all plays at once. A
  non-interactive `tar_read()` of one of these tables now needs
  `TAR_ASK=false`
  ([decision 0053](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0053-lazy-arrow-pipeline-tables.md)).

- Explorer (feature F13): **the game view's play card names the players the
  play text lists but the play-stats log leaves out**, mostly tacklers, plus
  kickers, holders and penalized players. They are matched by jersey number
  and surname to either team's roster (unmatched or ambiguous names are left
  out), drawn as dashed chips marked "from play text", and link to the
  Players tab when the player has a page. Text from an overturned play's
  original call is ignored. The selected team's line in the conference chart
  is now drawn thick, on top and over faded rivals. The Players and Combine
  tabs hide the Team menu they do not use (the link keeps the team), and the
  Combine 3D chart draws its points on a direct link and resizes with the
  window.

- Posts (feature F24): **the career endings post is finished**. It opens
  with the fan's question and its expectations; the terms and the flow chart
  from roster players to the study population now define the data in 2.1.
  Four example players, one per ending plus a missed season, link to the
  Explorer. Each result carries an explanatory figure that marks its claim
  (a half line and the top group outlined; the recruiting-record gap labeled
  at the third season) and an interactive view by position. The unused
  drafted-only survival helper (`naive_drafted()`) and the option to treat
  leaving the data as censoring are removed.

- Fix (feature F22): **roster seasons CFBD lists before a player enrolled
  are dropped from the career and outcome tables** when a matched recruiting
  record shows the player had not finished high school yet: 26 seasons of 19
  players. The eligibility clock and the drafted and undrafted counts do not
  change. The same copies for players without a recruiting record, such as
  Joe Burrow at Ohio State in 2014, cannot be told apart from real seasons
  and remain a known limit
  ([decision 0052](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0052-drop-pre-enrollment-roster-seasons.md)).

- Posts (feature F24): **the career endings post builds up to its
  probabilities**. The introduction explains the eligible-season clock and
  censoring, and opens with a flow chart that rules out the NFL entrants who
  break the three-year rule and the players with no recorded position. An
  alluvial chart follows the quarterbacks through the risk set season by
  season, and the cumulative chance of each NFL route (drafted, signed
  undrafted, either) is shown for every position and by recruiting record.
  The stat-line comparison and the drafted-only curve are dropped.

- Posts (features F07, F10, F11): **the draft-eligibility, playing-time and
  combine funnel posts follow the corrected eligibility clock**
  ([decision 0051](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0051-imputed-hs-year-is-first-season.md)).
  Their findings hold; the numbers change, the first draft class is now
  2013, and the combine post's invitation rate tops one in twenty only in
  2021, the year of campus workouts.

- Fix (feature F22): **the eligibility clock follows the NFL's
  three-years-out-of-high-school rule for players without a recruiting
  record**. Their estimated high-school year is now their first college
  season, as for a recruit who enrolled straight from high school, instead
  of the year before, which made them eligible one season early
  ([decision 0051](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0051-imputed-hs-year-is-first-season.md)).
  Fewer players are draft-eligible, and more NFL entrants fall outside the
  clock, since their earlier college years are not in the data. In the
  outcome prevalence post the chance of NFL entry now climbs through the
  third eligible season and then levels off, and its figure points at the
  season each example was drafted in.
- Posts (feature F24): **the career endings post is written about
  players** and opens its data section with a flow chart from every roster
  player down to the players its curves follow.

- Explorer (feature F13): **players who reached the NFL are findable even
  without a stat line**. The Players tab adds an offensive-line group, ranked
  on roster weight and height among linemen who reached the NFL, and lists a
  drafted or signed player's college seasons with no stat line as "No stat
  line" in his career table (Eric Fisher, Jadeveon Clowney)
  ([#110](https://github.com/ngiangre/cfb2nfl/issues/110)).
- Posts (features F07, F09, F10, F11): **the posts that read `outcomes` now
  count every rostered player** (decision 0050). Every rate falls (drafted
  2.3% of eligible seasons, from 3.6%); offensive linemen are no longer the
  most drafted group (their 8.4% described only linemen with a stat line),
  quarterbacks are the only group whose entrants are mostly drafted, and
  undrafted linemen are matched through roster names. Each post states its
  population, and its examples are keyed on athlete id
  ([#105](https://github.com/ngiangre/cfb2nfl/issues/105),
  [#106](https://github.com/ngiangre/cfb2nfl/issues/106),
  [#107](https://github.com/ngiangre/cfb2nfl/issues/107),
  [#108](https://github.com/ngiangre/cfb2nfl/issues/108)).
- Model (feature F17): **the model table now has one row per roster
  player-season**, the same keys as `outcomes` (decision 0050), instead of
  stat-line seasons with a row per head coach. `build_model_table()` takes
  stat-line features from `ps_change` (missing where a season has no stat
  line, marked by `has_stat_line`) and team, position, tier and weight from
  the roster for every season. `contract_model_table()` checks the grain
  ([#104](https://github.com/ngiangre/cfb2nfl/issues/104)).
- Fix (feature F22): **draft picks link through nicknames and spellings**.
  When a pick sits on another CFBD id, the name + school fallback now runs a
  second, stricter pass after exact names: the same surname, school and
  entry window, first names that are a prefix, a small spelling edit or a
  common nickname of each other (never just a shared initial), and one
  candidate each way. 47 more players are labeled drafted, including
  Mitchell / Mitch Trubisky (2017, second overall), Mo / Maurice Hurst and
  Dawaune / Dawuane Smoot; Donovan and Devon Smith stay apart
  ([#103](https://github.com/ngiangre/cfb2nfl/issues/103)).
- Post (feature F24): **the career-endings post now counts every player on
  a college roster**, following the new `outcomes` population. Careers end
  in three ways (no career ends by leaving the data on rosters), signing
  undrafted passes being drafted from the third eligible season, and a new
  section shows that counting only players with a stat line nearly doubles
  the offensive line's drafted share. Joe Burrow, Ke'Shawn Vaughn and Shane
  Buechele leave the named players while their roster records are checked
  ([#114](https://github.com/ngiangre/cfb2nfl/issues/114)); Jayden Daniels
  and Grant Calcaterra join
  ([#109](https://github.com/ngiangre/cfb2nfl/issues/109)).
- Data (feature F22): **the roster now carries player names**
  (`first_name`, `last_name` from CFBD `/roster`), so a roster-only player
  with no stat line is named in `outcomes` and can be matched to a recruiting
  record and to an NFL roster. Undrafted signings rise from 4,337 to 5,307
  and drafted players from 3,803 to 3,835 (picks on another CFBD id now
  link by name and school for roster-only players too, e.g. Jonah Williams,
  Dante Fowler Jr.); draft-eligible rows fall from 181,010 to 174,131 as
  more players get a recruited high-school year instead of an imputed one.
  `data-raw/refresh-outcomes.R --roster` re-pulls the roster (17 CFBD
  calls) and publishes it with `outcomes`
  ([#111](https://github.com/ngiangre/cfb2nfl/issues/111)).
- Data (feature F22): **`outcomes` now covers every roster player-season**,
  not only seasons with a stat line
  ([decision 0050](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0050-roster-outcome-population.md)).
  Offensive linemen, every defender before 2016 (CFBD has no defensive stats
  until then) and seasons without a stat line join the population: 336,241
  rows (from 160,771), 134,985 players, and 3,803 drafted players (from
  3,206). New columns `has_stat_line` (the old population is that filter),
  the row's `team` and season `tier` / `tier_label`, `first_roster_season`
  and `is_first_roster_season`. A drafted row's `draft_year` is now always
  the draft it records, with the eligibility clock computed against it; an
  entry after a skipped season lands on the latest row before it.
  Undrafted signings are unchanged (4,337): roster-only players have no
  name yet, so they cannot be matched to an NFL roster.
  `contract_outcomes()` checks the roster grain, a tier on every row, and
  that every in-window pick on a population id has its drafted row. New
  `outcomes_backbone()`; `data-raw/refresh-outcomes.R` republishes the table
  with no CFBD calls
  ([#102](https://github.com/ngiangre/cfb2nfl/issues/102)).
- Post (feature F24): **how college careers end, by position, as competing
  outcomes**. It follows every draft-eligible player season by season to one
  of four endings (drafted, signed undrafted, eligibility ended undrafted,
  left the data), and reports cumulative shares by position, why a
  drafted-only survival curve overstates the drafted share, the per-season
  chance of each NFL route, and the gap between players with and without a
  matched recruiting record. New helpers `career_endings()`,
  `ending_incidence()`, `naive_drafted()`, `ending_hazards()`,
  `never_eligible_entrants()` and `explorer_player_url()`; `survival` is now
  a suggested package
  ([#97](https://github.com/ngiangre/cfb2nfl/issues/97)).
- Fix (feature F22): **an imputed high-school year now starts at the first
  roster season**. For players without a matched recruiting record,
  `outcomes$hs_grad_year` was the first *stat* season minus one, so a
  lineman, redshirt or pre-2016 defender on the roster for years before a
  first stat line got a clock that started too late. It now takes the
  earlier of the first roster and first stat season. 15,603 players move
  earlier (most by one or two years), draft-eligible player seasons rise
  from 86,800 to 102,403, and drafted seasons labeled not yet eligible fall
  from 382 to 229. No other column changes.
- Process: new feature card **F24**, a planned post on how college careers
  end, by position, as competing outcomes over eligible seasons (drafted,
  signed undrafted, eligibility exhausted, left the data), tracked in
  [#97](https://github.com/ngiangre/cfb2nfl/issues/97).
- Fix (feature F22): **NFL outcome labels in `outcomes` are corrected**, so
  drafted rates rise across every post that reads them. 254 more player
  seasons are labeled drafted (2,718 to 2,972) and the undrafted signings are
  cleaner:
  - a draft or undrafted signing that follows final college seasons with no
    stat line (linemen, injured seniors: Isaiah Wynn, Matt Bushman) now
    lands on the player's last stat season instead of being lost;
  - a pick whose CFBD id differs from the player's stat id now links by name
    and school (Carson Wentz, Le'Veon Bell, Tyrann Mathieu, Zay Jones);
  - the undrafted name match no longer links a drafted namesake, or an NFL
    player who debuted while the college player was still playing.
  `contract_outcomes()` now checks one entry row per player, that every
  entrant has one, and that no undrafted entrant is a drafted player
  ([#99](https://github.com/ngiangre/cfb2nfl/issues/99)).
- Fix: `last_complete_nfl_draft()` was one year behind. It now returns the
  current year from May 1, so the April 2026 draft class counts as observed
  in `outcomes` (and in `_meta`) instead of censored. That class's rookie
  roster and games labels stay partial until its first NFL season ends.
- Data (feature F23): **NFL play, snap and roster-status data from 2022 on**,
  for following drafted and undrafted players into the NFL. Four new tables
  on `data-latest` and in the DuckDB: `nfl_pbp` (every nflverse
  play-by-play column, EPA and the players credited on each play),
  `nfl_participation` (who was on the field each play, linemen included),
  `nfl_snap_counts` (snaps per player-game) and `nfl_rosters_weekly` (each
  player's status each week: active, practice squad, inactive, injured
  reserve, cut, traded). All join the model population through
  `outcomes.gsis_id`, cost no CFBD calls, and refresh the current NFL season
  every week; `data-raw/refresh-nfl.R` re-pulls them without touching CFBD.
  New contracts guard the tables, the bridge from college players (at least
  99% coverage) and the model path (NFL data never feeds the model), and the
  DuckDB build now fails before reaching the 2 GiB release-asset limit
  ([decision 0049](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0049-nfl-play-level-data.md)).
- Process: work now traces **issue → feature → goal → persona**. `product/`
  holds who the site serves (`personas.md`: the invested fan first, then
  coders and researchers), what it is for (`goals.md`: answer the questions,
  fan self-serve, NFL careers, then the forecast, under trust and API-budget
  constraints) and the features grouped by goal (`features.md`), backfilled
  from the shipped work. GitHub issues carry `goal:*`/`constraint:*` labels
  and a `Feature:` line, and `sync_feature_tasks()` writes each feature's
  task checklist from them. New `feature-reviewer` and `task-reviewer`
  agents check each link, and the `sdlc-alignment` and `site-personas`
  skills hold the workflow
  ([decision 0048](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0048-goal-feature-task-traceability.md)).
- Post revision: **Georgia vs Missouri game flow by EPA**. Every EPA is now
  CFBD's published PPA, with the spline expected-points model shown only in
  3.1 to explain what PPA measures. The drive chart is a football field with
  one arrow per drive, and drive points now reconcile to the 48-21 final.
  Player attribution replaces the old disruption ledger: players come from
  the play-stats log first, and the play-by-play text adds the tacklers the
  log leaves out (CFBD's log carries no tackle stat type for this game).
  Each play's EPA is split evenly among the players named on each side.
  Position groups are measured against each group's typical play, with the
  offensive line left out because blocking is never recorded. Players are
  ranked by average EPA per involvement, among those named at least four
  times. New helpers `play_text_mentions()`, `match_play_mentions()` and
  `build_play_involvement()` (`R/play_involvement.R`, tested) do the
  attribution on the fly
  ([decision 0041](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0041-lean-data-model.md)).
- Post style: a Results section's table is now optional. It appears only
  when it shows a different summary than the section's figures, never
  restating what a figure already shows
  ([decision 0025](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0025-blog-post-writing-style.md),
  revised 2026-11-20).

- Explorer Combine tab: combine invitees without a draft slot who still show
  up in nflverse's player table are now labelled **"UDFA, made NFL roster"**
  with their NFL span (e.g. "UDFA, NFL roster (2021-2025)") instead of "Not
  drafted". The label comes from a new nflverse player crosswalk
  (`ingest_nfl_players()`, `pfr_id` to `gsis_id` plus rookie and last
  season, no API key), the only bridge that sees undrafted free agents,
  since the draft-slot link cannot. About a quarter of the former "Not
  drafted" combine rows are really UDFAs who made an NFL roster. The
  "Draft pending" label is also clarified: it marks a combine class whose
  draft is not yet in the published data, not an in-flight draft (#89).

- Explorer: player listings now show the jersey number with the position,
  as in "Arch Manning (#7 QB)". The college jersey comes from
  `data/roster.parquet` (94% coverage; the roster and NFL-rosters contracts
  now guard it to the plausible 0-99 range, with out-of-range values
  coerced to NA) and the NFL jersey from nflverse rosters in
  `data/nfl_rosters.parquet`, taken as the most common non-NA week value in
  a season because a traded player's number can change mid-season (ties
  take the smaller number). Jersey numbers are display only and stay off
  the model input path (#87).

- New post: **combine measurables and the invite-to-draft funnel** (#64).
  What the NFL Scouting Combine records at each position, how size and
  speed separate positions and drift from 2010 to 2026, how drill records
  thinned after the cancelled 2021 combine, and how invitees are drafted at
  many times the rate of uninvited draft-eligible players. New helpers
  `combine_funnel_status()` and `build_combine_funnel()` place invitees
  against the draft-eligible population of `outcomes`, joined on athlete id
  (on the fly per
  [decision 0041](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0041-lean-data-model.md)).

- Explorer: every player name now carries the player's position, as in
  "Arch Manning (QB)": play-card chips, Players search results, swarm
  tooltips and the career heading, Combine tooltips and cards, and the draft
  chips and NFL-career tooltips. Combine tooltips also name the position a
  player was drafted at ("Drafted as OG, R5 #150"), which can differ from
  the position they worked out at (#84).

- Explorer Combine tab: **region filters**. Each axis has Any / Low / Mid /
  High buttons (thirds of the invitees shown, with their ranges), so a
  region such as tall and fast receivers can be picked out by tapping instead
  of rotating the 3D chart. Its invitees stay in full color while everyone
  else fades back, they are listed below the chart, and the legend counts
  each color (#84).

- Teams now carry their home stadium's name, city, state, latitude and
  longitude, read from the CFBD `/teams` response the refresh already pulls
  (no extra API calls). Every FBS program has coordinates, and the teams
  contract checks they sit inside the United States (#48,
  [decision 0047](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0047-team-geography.md)).

- The Explorer's **Teams** tab is reorganized around the selected team
  (#48, #70). The team menu now sits in the header beside the season,
  grouped by that season's conferences with teams ordered by record. The tab
  opens on a map of every home stadium at the team's level that season,
  sized by wins, with the team's conference in blue (tap a dot to switch
  team), followed by that conference's Elo lines over time. The team's
  end-of-season Elo and season records now sit side by side, each with a
  dotted line for its conference's average that season, replacing the fixed
  50% line. The all-conference small multiples are gone; the team menu
  covers that navigation.

- The README and About page are rewritten around where the project is now:
  exploring the data so fans can form their own hypotheses, AI agents working
  inside tested guardrails, and later, curated analyses that ask whether the
  data supports or refutes common football wisdom. The README is a short
  landing page; About carries the full story, starting with why the players
  are the ones most invested.

- The Explorer's game timeline now draws one shared crosshair: dragging
  across either the lead chart or the PPA chart (or stepping with
  Previous/Next) puts the vertical line on the same play in both charts,
  matching the play card. Before, each chart tracked the pointer on its own.

- The Explorer's **Draft & careers** tab, which replaces the Visualizations
  page (old links redirect to the Explorer, and the Explore hub's tile now
  opens it): every NFL draft since 2010 split by conference tier, with the
  selected team's picks each year and a tap-through to each player's college
  career; how many NFL seasons drafted players last, by round and pick, with
  the team's picks highlighted and still-active careers marked; and
  transfers by season and tier direction, nationally and into the selected
  team. The old page's `viz_*()` chart functions are removed (#70).

- Explorer polish (#78): axis titles no longer sit on the tick labels, each
  team's season records are drawn as shares of its games (100% bars with a
  50% line, counts in the tooltip) so win rates compare across seasons, and
  the Previous/Next play buttons, game tiles and chips no longer look
  disabled (Quarto's default button style had greyed their text).

- The Explorer's **Combine** tab: every NFL Scouting Combine invitee since
  2010 in a 3D scatter you can rotate, height by weight by 40-yard dash by
  default, with any three of the eight measurements on the axes, filtered by
  position (linemen included) and combine class, colored by draft round.
  Tapping a point shows all of the player's measurements and opens their
  college career in the Players tab. `combine_position_group()` maps combine
  positions onto the same groups the rest of the project uses (#70, #64).

- The Explorer's **Players** tab: a beeswarm of every player at a position
  for a season, one dot per player colored by NFL outcome, on a stat you
  pick (passing yards, sacks, yards per catch, ...), with conference filters
  and a name or school search. Picking a player shows their percentile on
  each of the position's headline stats season by season, the team logo for
  each season, and how their career ended (drafted with round and pick,
  signed as an undrafted free agent, still playing, or no NFL). Player chips
  in a game's play card open the player here (#70).

- Fixed: the Explorer's game timeline failed to load on the live site (GitHub
  Pages compresses the play files, which breaks partial reads); plays now
  ship in small per-season shards (100 per season, fetched whole), which also
  keeps the Pages deploy from timing out on thousands of files.

- The Explorer's **Teams** tab: conference landscapes of every team's
  end-of-season Elo (FCS by win share), each team's rating and record by
  season, its games week by week, and a play-by-play timeline of any game
  with the lead and the cumulative PPA edge you can scrub through (#70).

- New **Explorer** page (preview, not yet in the navigation): pick a season
  and a team to see its end-of-season Elo across every season since 2010. The
  link keeps your place, so it can be shared. It is the shell for the
  team, game, player and combine views coming next
  ([decision 0046](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0046-ojs-explorer.md), #70).
  Each table on the Data page now has its own link target, so other pages can
  point at it.

- The site's interactive graphs are back: the pipeline dependency graph and
  the data-model diagram rendered blank (on desktop and mobile) because their
  visNetwork libraries were never published, and the same gap hid the two
  static figures in the performance-arcs post and the fonts behind the
  interactive charts. A `.gitignore` rule was silently skipping every new
  file in the committed render cache; it now tracks them. The pipeline page
  now re-renders on every site build, so its graph shows the live build
  status rather than a stale local snapshot.

- `play_stats` now covers the 2026 season (who ran, caught, was targeted,
  tackled or sacked on each play) and grows every week: the Sunday refresh
  pulls each newly completed game and re-pulls the past 8 days' games once,
  reporting how many rows changed, so CFBD's corrections are both picked up
  and measured
  ([decision 0045](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0045-incremental-current-season-play-stats.md)).
  Past seasons are still backfilled on demand.

- New play-by-play tables (issue #44,
  [decision 0031](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0031-plays-ingest-and-quota-phasing.md)):
  `plays` (3.1 million plays, 2010 to 2026: down, distance, field position,
  score, clock, play type, yards, predicted points added, play text),
  `play_stats` (who ran, caught, was targeted, tackled, sacked or broke up a
  pass on each play, keyed by the shared athlete id), and the `play_types` /
  `play_stat_types` label tables. Published on `data-latest` and in the DuckDB
  bundle, each guarded by a contract (every game known, every played FBS week
  covered, no play-stats game at CFBD's 2,000-row cap, athlete ids in the
  roster namespace). `plays` refreshes with the season-scoped weekly job (one
  call per played week, about 280 for every season). `play_stats` costs one
  call per game, so it is opt-in (`CFB2NFL_PLAYS_STATS=true` with a season
  selection) and starts empty, to be backfilled one season per month, newest
  first. CFBD's pre-2014 `down = -1` for kickoffs and extra points is
  normalized to `0`, and the few impossible situations (about 125 plays) are
  set to `NA`.

- The weekly current-season refresh (`data-current.yaml`) now runs at 13:17
  UTC instead of on the hour, where GitHub delays or drops scheduled runs; it
  had not yet fired since it was added. A full refresh (`data-refresh.yaml`)
  keeps the published play stats instead of overwriting them.

- **Fix:** per-game box scores (`game_player_stats`) now list every player.
  The ingest kept only the first player per team, stat category and stat type
  in each game, about 7 players per team-game instead of about 33. The table
  was re-pulled and republished on `data-latest`. A new contract check fails
  any box score cut back to one player per stat type
  ([decision 0044](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0044-absence-shaped-season-signals.md)).
  The playing-time and performance-arcs posts are re-rendered on the corrected
  table, and their claims are revised. Most rostered player-seasons now log a
  stat line in some game, so the playing-time post's first expectation fails.
  The arcs post now says running back yardage peaks in the fourth season. Its
  earlier "plateau after the third" claim was wrong in the season totals
  regardless of the fix.

- New post on what the data can define for each position (issue #51): an
  early-stop proxy for finished careers, an injury-shaped absence and a
  benching-shaped usage decline within a season, and the limits (no injury
  feed, no unselected draft entrants). The two season signals come from the new
  `absence_runs()` and `usage_decline()`
  ([decision 0044](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0044-absence-shaped-season-signals.md)).

- Blog posts get a required review step. A new `vignette-reviewer` agent
  reads a drafted post cold, as a fan would, and reports where the argument or
  the reader stalls. A new `check_post_style()` enforces the mechanical
  [blog-style rules](https://github.com/ngiangre/cfb2nfl/blob/main/AGENTS.md)
  (titles in sync with the index entry, one visible setup chunk, numbered
  sections and assertion headings, verdict emojis, captioned tables, no em
  dashes, `stopifnot()` or pie charts). It runs in a new `post-style` CI job,
  in the test suite, and as a Claude Code hook after each edit to a post.

- New `combine` table: NFL Scouting Combine measurables (height, weight, 40,
  bench, vertical, broad jump, 3-cone, shuttle) for every invitee from 2010 on,
  from nflverse, linked to the CFBD athlete id
  ([decision 0043](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0043-combine-link-and-pre-draft-inputs.md),
  issue #45). Drafted invitees link by draft slot (99.7% from draft year 2013
  on); the rest by name, school and final college season (78% of undrafted
  invitees from 2011 on); `link_method` says which, and unmatched invitees are
  kept. Published as `combine.parquet` and in the DuckDB bundle, guarded by
  `contract_combine()`, with the link rate in the audit log's new `pct_linked`
  column. Combine numbers are pre-draft information, documented as such.

- The project is never installed as a package
  ([decision 0042](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0042-never-install-load-from-checkout.md),
  superseding 0030). Every page loads the code the same way, with
  `pkgload::load_all()` from the checkout, and the site and data workflows no
  longer install cfb2nfl. `app_sys()` now reads `inst/` from the checkout
  first, so a stale installed copy can no longer leave tables undocumented in
  the DuckDB `_schema_manifest`. The `cfb2nfl_root()` helper is removed
  (`pkgload::pkg_path()` replaces it).
- Each investigation now has a single setup chunk before its Introduction,
  divided into commented sections, instead of a stack of separate code folds.
  The post template follows the same layout.
- The pipeline page's dependency graph shows targets only
  (`tar_visnetwork(targets_only = TRUE)`), leaving out the functions they call.

- The data model is leaner: it now documents 21 tables instead of 29
  ([decision 0041](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0041-lean-data-model.md)).
  A derived table joins the DuckDB bundle only once a second investigation
  needs it or another table is built from it. Five tables used by at most one
  post are now built on the fly in that post from their tested package
  functions: redshirt flags (`flag_redshirt()`), career endings
  (`career_end_status()`), season arcs (`build_season_arcs()`), game
  production (`build_game_production()`) and wide player-season stats
  (`build_player_season_stats()`). Three with join logic worth guarding on
  every build stay contract-checked pipeline steps, read with
  `targets::tar_read()`, but leave the bundle: the NFL draft-slot bridge
  (`picks_nfl`), `position_path` and `player_usage`. The `player_season_inputs`
  view is dropped. SQL users get the name-guarded `gsis_id` from `outcomes`.

- New `data_model_network()`: a standalone (no Shiny) visNetwork of the data
  model, built dynamically from `inst/data-model.md` (join relationships) and
  `inst/dict/*.yml` (per-table grain, key and column definitions shown in node
  tooltips). The "Data & provenance" vignette now renders this interactive
  graph in place of the static mermaid ERD, and loads the package from the
  checkout with `pkgload::load_all()` like the dated vignettes.

- Blog posts no longer pin their stated numbers with `stopifnot()`
  ([decision 0040](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0040-drop-stopifnot-pins-show-setup.md)).
  A routine data refresh that nudged a count by three had been aborting the
  whole site render one post at a time. Every number in the prose is already
  an inline variable computed from the database, so a refresh now flows through
  the text instead of failing the build. Setup and loading chunks are also made
  visible (code shown, output and library noise suppressed) so each post is
  reproducible from `cfb2nfl.duckdb`. The post template and `AGENTS.md` are
  updated to match.

- New career-ending table: each college career is classified by how it ended
  (drafted, signed as an undrafted free agent, eligibility used up, transferred,
  still active or right-censored, and an early stop with eligibility left).
  The early-stop category is a proxy for an injury-shaped exit, not an injury
  label: CFBD has no injury feed. Derived and bundled in the DuckDB asset, with a
  contract, a dictionary, and an audit row
  ([decision 0039](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0039-career-end-proxy.md)).
- New derived tables `season_arc` (one player-season for a headline stat, with
  the player's career season index) and `game_production` (one player-game
  yardage stat against the opponent-Elo-band baseline, with unrated opponents
  kept as their own band). Both are bundled in DuckDB, carry contracts and
  audit rows, and feed the new performance-arcs post (issue #47; decision
  [0037](https://github.com/ngiangre/cfb2nfl/blob/feat/performance-arcs/decisions/0037-season-arcs-opponent-adjusted-production.md)).
- New derived table `player_usage` in the DuckDB bundle: one row per player,
  season and team with `games_appeared` over `team_games` (the appearance rate),
  regular-season counterparts, per-game passing, rushing, receiving and tackle
  volumes, and the harmonized position group and class year. Players on a roster
  with no stat line are kept with zero appearances. Checked by a new
  `contract_player_usage()` that ties the appearances back to `player_game` and
  `team_record()`. `player_appearance_sequence()` exposes the per-team-game flags
  for the career-end analyses (issue 51)
  ([decision 0038](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0038-player-usage-games-appeared.md)).
- New blog post on playing time: most rostered player-seasons log no stat line,
  offensive linemen almost never do, and drafted player-seasons log one in more
  of their team's games
  ([vignettes/2026-11-05-playing-time.qmd](https://github.com/ngiangre/cfb2nfl/blob/main/vignettes/2026-11-05-playing-time.qmd)).
- Season-scoped refresh: the scheduled data refresh now re-pulls only the
  current season and splices it into the published tables, costing about 28–40
  CFBD calls instead of ~780 (measured: 28 on 2026-11-05). The
  `CFB2NFL_REFRESH_SEASONS` selector (`current`, a year, a range, or a comma
  list) limits the season-keyed ingests; `splice_seasons()` replaces those
  seasons' rows and refuses to write on a missing file, a schema change, or a
  truncated pull; a new `season_coverage` contract checks no season goes
  missing. New `data-current.yaml` workflow (Sundays August–January plus after
  signing day, the combine, and the draft; rebuilds the site), new
  `data-raw/refresh-historical.R` for on-demand season backfills with a call
  estimate and confirmation, and `data-refresh.yaml` is now the on-demand full
  rebuild. Every CFBD call can be logged via `CFB2NFL_CALL_LOG`. Still one
  `data-latest` release, one parquet per table
  ([decision 0034](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0034-season-scoped-refresh.md)).
- New blog post on position stability from high school to college to the
  NFL: most linked recruits keep their position group in college, nearly every
  linked draftee keeps it in the NFL, and the roster source records no
  in-college change
  ([vignettes/2026-11-05-position-stability.qmd](https://github.com/ngiangre/cfb2nfl/blob/main/vignettes/2026-11-05-position-stability.qmd)).
- New `harmonize_position()` maps the recruiting, roster, draft, and NFL
  position codes to eleven shared groups. A contract fails the build if any
  raw code is unmapped
  ([decision 0036](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0036-position-harmonization-and-path.md)).
- New derived table `position_path` (DuckDB bundle only): one row per college
  athlete id with its harmonized high school, college and NFL position groups.
  High school groups come through a guarded recruiting link (exact name, or a
  name variant or missing college name backed by a school + class year match,
  `hs_link_method`), which links 98.6% of recruits instead of 61% at an
  estimated 0.6% wrong-person rate on the new links. NFL groups come only
  through the draft-slot link. Reused athlete ids are excluded
  ([decision 0036](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0036-position-harmonization-and-path.md)).
- New derived table `player_game` in the DuckDB bundle: one row per player per
  game with a stat line. It carries the side, opponent, conferences, points,
  pregame Elo (NA where CFBD has none), the wide per-game usage counts (passing,
  rushing, receiving, defensive), and `team_games`, the team's games played in
  the season, for games-appeared rates. Checked by a new data contract that
  requires one row per distinct player-game in the box score
  ([decision 0035](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0035-player-game-table.md)).

- New blog post testing whether schools that win more produce more
  draftees. The link is strong among Power schools and moderate in the
  Group of 5. The post also names the programs that draft more or fewer
  players than their record predicts, and checks that the result holds with
  SP+ and without transfer-ins
  ([vignettes/2026-10-31-winning-and-draftees.qmd](https://github.com/ngiangre/cfb2nfl/blob/main/vignettes/2026-10-31-winning-and-draftees.qmd)).

- New blog post on which conferences, schools and positions produce
  draftees and undrafted signings, including a check of fan nicknames
  such as DBU and Linebacker U
  ([vignettes/2026-10-31-who-produces-draftees.qmd](https://github.com/ngiangre/cfb2nfl/blob/main/vignettes/2026-10-31-who-produces-draftees.qmd)).
- New `shrink_rate()`: pulls rates for small groups toward their group's
  average (beta-binomial empirical Bayes), so a school with few players
  can't top a ranking on one lucky pick.

- New derived tables `team_season` and `team_draft` in the DuckDB bundle
  ([decision 0033](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0033-team-draft-attribution.md)).
  `team_season` has one row per team per season across every division:
  conference, tier, win-loss record, SP+ and SRS (FBS only), roster size, and
  stat-line coverage. Notre Dame is tiered Power, as decision 0003 specifies.
  `team_draft` credits draft picks and undrafted signings to the player's
  final college team, by position group, and it includes offensive linemen.
  Both are checked by new data contracts. `position_group()` is now one shared
  position map.
- New blog post on the college football landscape: the conferences and tiers,
  realignment, what the data records for each division, and how concentrated
  draft picks are
  ([vignettes/2026-10-31-conferences-landscape.qmd](https://github.com/ngiangre/cfb2nfl/blob/main/vignettes/2026-10-31-conferences-landscape.qmd)).

- Blog posts follow a revised section format
  ([decision 0025](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0025-blog-post-writing-style.md)):
  each section is a numbered assertion heading, one or two sentences, then a
  table, an explanatory figure, and an interactive exploratory figure. The
  post template and all six posts are rewritten to it, with figures and
  tables carrying the detail prose used to. Corrections made along the way:
  - The transfers post's lower-tier finding was wrong. Group of Five players
    drop to FCS more often than they climb to the Power conferences, so that
    expectation now fails.
  - The coaches post's title now counts the 418 head coaches active in the
    era (305 produced a draftee) rather than every coach since 1886.
  - The position post counts roster code `OT` as offensive line (the
    offensive-line drafted rate is now 8.4%).
  - Every post's pinned counts match the current `data-latest` release.

- New blog post: "Counting every college season instead of only the last
  changes the named head coaches for nearly half of recent draft picks"
  ([vignettes/2026-10-30-counting-coaches.qmd](https://github.com/ngiangre/cfb2nfl/blob/main/vignettes/2026-10-30-counting-coaches.qmd)),
  counting draftee-coach associations under a last-school and an
  every-season rule, with the transfer boom explaining most of the
  widening disagreement, plus position mixes and school-to-school splits
  for coaches who changed jobs. Adds `link_coaches_picks()` and
  `contract_coaches_picks()` with tests.

- Blog posts now declare `description:` (a one-sentence statement of the
  finding, also used for `<meta name="description">`) and `followups:` (open
  questions feeding later investigations and pipeline work) in their YAML;
  both are backfilled on the five existing posts, stubbed in
  `vignettes/_post-template.qmd`, displayed in the `investigations.qmd` index table,
  and documented in [AGENTS.md](https://github.com/ngiangre/cfb2nfl/blob/main/AGENTS.md).

- Removed the stale `test-beast.R` suite (it referenced parser functions that
  no longer exist) and fixed the two `R CMD check` notes: top-level
  `shiny_bookmarks/` and `the-beast-2026.txt` are now `.Rbuildignore`d, and
  the data-masked column names in `build_outcomes()` / `contract_outcomes()`
  are declared or `dplyr::`-qualified so no undefined-global note remains.
  `R CMD check` is clean again.

- The front-page hero banner gif now scales to the viewport
  (capped at 360 px wide) instead of rendering at a fixed width, so it
  fits the banner on phones as well as laptops
  ([README.md](https://github.com/ngiangre/cfb2nfl/blob/main/README.md),
  `altdoc/custom.scss`).

- Project renamed from `cfbstats` to `cfb2nfl`: package name, `theme_cfb2nfl()`
  and `cfb2nfl_root()` helpers, `CFB2NFL_{REFRESH,ROOT,DB}` environment
  variables, and `data/cfb2nfl.duckdb`. The GitHub repository moves to
  https://github.com/ngiangre/cfb2nfl (old URLs redirect).

- New blog post: "One player in five now plays a college season for a new
  school" (`vignettes/2026-10-24-transfers.qmd`), measuring transfer volume
  per season and direction across competition tiers: the post-2021
  one-time-rule climb from under five percent to 19 percent, same-tier vs
  up vs down shares, the origin-to-destination tier matrix, and transfer
  direction by position group.

- New blog post: "Offensive linemen are drafted most often and quarterbacks
  earliest" (`vignettes/2026-10-24-draft-eligibility-by-position.qmd`),
  splitting the eligible risk set by roster position: drafted and
  NFL-entry rates, round-1 shares, average draft pick over draft classes,
  per-season entry hazards, and undrafted-route shares by position group.

- Fix `outcome_signed_udfa_d` in the `outcomes` table: observed, undrafted
  player-seasons with no NFL roster match got NA instead of FALSE. A naive
  `mean(na.rm = TRUE)` over the flag then read UDFA prevalence at 35 percent
  instead of the correct 4.7. Censoring is now the only source of NA in the
  flag, guarded by a new `contract_outcomes()` assertion and pinned by unit
  tests. Reported 2026-10-24.

- New outcome-prevalence blog post: "Most draft-eligible college seasons end
  without an NFL outcome" (`vignettes/2026-10-24-outcome-prevalence.qmd`),
  measuring each outcome's prevalence over the eligible risk set with
  Wilson intervals, per-season hazards, draft-class trends, and
  entry-year rookie outcomes.

- New `outcomes` table: the person-period modeling dependent variable
  (decision 0032, https://github.com/nicholasgiangreco/cfb2nfl/blob/main/decisions/0032-outcome-table-person-period.md).
  One row per player-season in the model population, carrying the draft
  eligibility clock (`hs_grad_year`, `draft_eligible`,
  `eligible_season_index`), the drafted / NFL-entry / NFL-success labels
  (`outcome_*` columns), and survival bookkeeping (`years_to_nfl_entry`,
  `status_end_of_season`, `outcome_observed_d` right-censoring) — queryable
  directly by models with no further derivation. Published as
  `data/outcomes.parquet` on the data-latest release and bundled into
  `cfb2nfl.duckdb`, documented in `inst/dict/outcomes.yml` and guarded by a
  new `contract_outcomes()` pipeline contract.

- Site fixes for stale content (fixes the deployed site not showing edited
  post titles, reported 2026-10-24). Vignette freeze mode changed from
  `freeze: true` to `freeze: auto`: under `true`, Quarto serves the committed
  `_quarto/_freeze/` cache unconditionally — even after the source changes —
  so title edits never reached the deployed pages. The `site` workflow also
  deletes the freeze caches for the `blog` and `reference` index pages before
  rendering, because their knit-time reads of other files' YAML/metadata are
  invisible to Quarto's per-document cache check.

- Fix CI dependency resolution: `querychat` was archived off CRAN on
  2026-10-22 (check issues not corrected in time), so the `check` and `site`
  workflows failed to solve dependencies. A `Remotes: posit-dev/querychat/pkg-r`
  entry now installs it from GitHub.

- The Shiny app now works on phones: the table browser sends its server-side
  request as a POST so the full DataTables payload fits in the request body
  (the previous multi-kilobyte GET query string was rejected through proxied
  deployments, showing a DataTables ajax error), and the table tabs scroll
  sideways instead of stacking.

- The blog post "Seven quarterbacks, one database" now defines redshirt flags
  from game-level usage in the `game_player_stats` table (at most one game with
  a recorded statistic among covered games, observable positions only) instead
  of stat presence, reports a per-player redshirt verdict against each
  expectation, and trims the narrative.
- All rendered site pages now expose Quarto code tools (source toggle) via
  `code-tools: true` in the site format.

- Fix a site-build failure with two causes: the pipeline's `week_grid` target
  now derives its (season, seasonType, week) grid from the cleaned `games`
  table, which exists in both refresh and track modes, instead of the
  ingest-mode-only `raw_games` (NULL in track mode, which aborted
  `tar_make()`); and the content vignettes now attach the installed cfb2nfl
  package in their setup chunk, so `cfb2nfl_root()` resolves in the fresh
  quarto R session (previously only sourced from the checkout when the package
  was absent).

- The documentation site no longer requires the cfb2nfl package to be
  installed: vignette setup chunks source `R/*.R` from the checkout when the
  package is missing, and man-page examples render unexecuted
  ([decision 0030](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0030-site-build-no-package-install.md)).
- The ERD on the Data page is now rendered live from mermaid (mirroring
  `inst/data-model.md`) instead of a pre-rendered PNG that had drifted behind
  the new `games`, `game_team_stats`, and `game_player_stats` tables.
- `inst/data-model.md` fixes: the join-namespace count is six (the CFBD game id
  namespace was added without updating the count) and a duplicated
  `nfl_draft_picks ||--o{ nfl_rosters` edge was removed.

- The `/games` family ingest is now dynamically branched in the pipeline
  (one target branch per API call, decision 0029): an interrupted refresh
  resumes at the first un-ingested season/week instead of re-pulling the whole
  ~1,150-call sweep. Combined tables keep the same grain, so all downstream
  targets and published assets are unchanged.

First tracked release of the project scaffolding. The repo now carries the full
ingest → clean → link → features → model → report pipeline, its lineage/audit
layer, and the documentation site, all under version control.

- New game-statistics tables from the CFBD `/games` family: `games` (one row
  per game), `game_team_stats` (team-game-category-stat), and
  `game_player_stats` (player-game-category-statType-stat). All long-grain;
  `game_player_stats.playerId` joins the shared athlete-id namespace directly.
  Ships with contracts, dictionaries (`inst/dict/games*.yml`), DuckDB bundle
  membership, and data-model documentation.
- The pipeline no longer re-ingests on every run: ingest and parquet-asset
  targets track normally, and `data-raw/refresh.R` invalidates all targets
  before an explicit full refresh. New `data-raw/pull-data.R` downloads the
  latest cleaned data from the `data-latest` release so local track-mode work
  needs no CFBD API key or quota.

- New `app.R`: a Shiny app powered by
  [querychat](https://posit-dev.github.io/querychat/) for natural-language
  querying of the DuckDB bundle. All tables (plus the `player_season_inputs`
  view) are registered for cross-table SQL joins, the `inst/dict/*.yml` data
  dictionaries and the join-key rules from `inst/data-model.md` are provided as
  LLM context, and an explicit greeting avoids the single-table auto-greeting
  pitfall.

- The DuckDB bundle now carries a wide `player_season_stats` table (one row per
  player-season-team, one numeric column per `(category, statType)` pair) so
  SQL users no longer pivot the 1.5M-row long `player_stats` by hand
  ([decision 0026](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0026-wide-player-season-stats-duckdb.md)).
- The drafted-rate-by-tier example query in `inst/data-model.md` is corrected to
  aggregate the long stats to player-season grain before joining (the old query
  counted stat lines, not players).
- The DuckDB bundle is now self-documenting and self-checking
  ([decision 0027](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0027-duckdb-queryability-batch.md)):
  a name-guarded `nfl_pick_link` bridge to the NFL tables, a queryable slimmed
  `audit_log`, a generated `_schema_manifest` (grain/key from the
  dictionaries), a `_meta` row recording the last complete season/draft class,
  and a leakage-safe `player_season_inputs` view.
- Out-of-range roster heights (outside 60-85 inches) are coerced to NA and the
  roster contract now covers height, mirroring the weight precedent.
- CFBD ingest requests retry transient failures (429/5xx) with exponential
  backoff, so a temporary API outage or rate-limit window no longer fails the
  whole weekly refresh
  ([decision 0028](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0028-cfbd-retry-backoff.md)).

- The expectation-check blog post is revised into a research-article structure
  (Introduction, Data, Results, Summary, Discussion) with neutral scientific
  phrasing and corrected observations re-verified against the published data;
  the class-year audit section was removed in favor of the fix recorded in
  [decision 0024](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0024-class-year-coercion-and-fifth-year-flag.md).

- The roster backbone is now guarded against two defects surfaced by the
  expectation-check blog post
  ([decision 0024](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0024-class-year-coercion-and-fifth-year-flag.md)).
  `clean_roster()` coerces `class_year` outside the plausible 1-5 eligibility
  range to `NA` — older CFBD seasons return the queried *year* in the
  eligibility-class field (~124k rows, pre-2020) — so the derived
  `fifth_year_career` flag now measures *observed* fifth-year classes instead
  of a year-value coincidence. `contract_roster()` adds two checks:
  `(playerId, season, team)` key uniqueness (a player on two teams within one
  season stays allowed) and the `class_year` range, so future contamination
  blocks the build via the contract gate rather than publishing. The data
  was refreshed and re-published on the `data-latest` release to satisfy the
  new contract.

- The audit log is now interpretable and enforced. `audit_step()` records
  **join coverage** (`pct_keys_matched`, `keys_dropped` — distinct key
  combinations from the input that vanish, separating filtering from join
  fan-out), **per-column NA accounting** (`n_cols_with_na` plus a `na_by_col`
  profile attributing sparsity to columns), and a **schema history**:
  `update_schema_history()` appends each run's per-step hashes to
  `data/audit_history.csv`, carried across refreshes as a `data-latest` release
  asset, so `schema_hash` drift between refreshes is detectable. The Data &
  provenance page renders the new columns and the history. Data contracts now
  **block the build**: a new `contract_gate` target aborts `tar_make()` when
  any `ok_*` check fails, so failing data never publishes ([decision 0023](
  https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0023-contract-gate-blocks-build.md)).
  New contracts cover every model-path link/features step (coach link fan-out,
  tier link, reused-id filter, change features, roster weight, recruiting
  link, player-season uniqueness), and the audit's key declarations were
  corrected (`clean_picks` keys on the draft slot; mid-season transfers are
  distinct rows at `(playerId, season, team)`). CFBD athlete-id reuse is
  handled explicitly ([decision 0022](
  https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0022-cfbd-athlete-id-reuse.md)):
  `reused_ids()` flags ids spanning implausible career windows (> 7 seasons),
  `career_summary(max_span = 7L)` drops them, and a `ps_pop` target filters the
  model population.

- The Data & provenance page now embeds the entity-relationship diagram as a
  pre-rendered image (`vignettes/images/erd.png`) instead of a raw mermaid
  block, so it renders identically without client-side mermaid. The diagram's
  source of truth remains the hand-authored mermaid block in
  `inst/data-model.md`.

- The Explore hub page tiles now use a responsive fenced-div card grid
  (equal-width, whole-tile links) instead of `bslib::layout_columns()`, whose
  Bootstrap grid classes are absent from Quarto's pruned Bootstrap build and
  previously collapsed the tiles.

## Pipeline & data

- Derived feature tables are now **first-class pipeline targets** bundled into
  the DuckDB asset and documented in the data model ([decision 0021](
  https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0021-derived-feature-tables-in-pipeline.md)).
  `career_summary(roster)` (`career` target), `flag_redshirt(roster,
  player_stats)` (`roster_flags` target), and the existing `ps_change` backbone
  carry contracts and audit rows like the cleaned tables, ship in
  `data/cfb2nfl.duckdb` with new dictionaries (`inst/dict/*.yml`) and ERD
  entries, and are **not** published as standalone parquet (they rebuild from
  other cleaned tables in any mode, so no release asset is needed before a
  track-mode build). `player_dossier()` gains optional `career` /
  `roster_flags` arguments attaching a "Career & eligibility" section, and
  `explore.qmd` reads the targets instead of recomputing features per figure.

- The documentation site now navigates entirely through the top navbar
  (Home, Explore, Blog, Reference on the left; News/License/Citation + GitHub
  on the right) instead of a sidebar. New hand-wired pages: `explore.qmd` is a
  hub of value-card tiles linking to About, Analysis, Data & provenance,
  Visualizations, and Pipeline; `investigations.qmd` lists dated posts in a table built
  from their YAML; `reference.qmd` lists every non-internal function with links
  to its man page. The interactive-charts page formerly called `explore.qmd`
  is renamed `visualizations.qmd`.

- Added the third Explore question-answer pair (question 12): **redshirts,
  defined approximately**. `flag_redshirt()` derives two redshirt-*shaped*
  signals from the roster backbone — a no-stat season the player returned from
  (stat-gap rule) and an observed fifth eligibility class — `contract_redshirt()`
  sanity-checks the flags, and `viz_redshirt_by_career_length()` /
  `viz_redshirt_seasonality()` plot them. The seasonality chart is a 100%
  stacked ledger per season — stat line recorded / redshirt-shaped gap /
  uninformative final-season gap — making the confound explicit: the source
  records stats for only ~26% of roster seasons in 2010 rising to ~60% by
  2021, so the redshirt-shaped share is an upper bound dominated by missing
  data in the early years. `explore.qmd` gains a "Redshirts" section; `scales`
  joins Imports.

- Added the second Explore question-answer pair (question 5): **transfers —
  how many, and in which direction**. `transfer_counts()` aggregates the
  existing `add_change_features()` team changes into season × tier-direction
  counts, `transfer_rate()` gives the career-grain share of players with at
  least one transfer (13.7% of 135,356 roster players), and
  `viz_transfers_by_season()` plots the stacked counts. `explore.qmd` gains a
  "Movement — transfers" section with undercount caveats (stat-line players
  only; moves to/from seasons with no roster row are invisible).

- Added the first Explore question-answer pair (Explore plan, question 4):
  **college career length**. `career_summary()` collapses the roster backbone
  to one row per player — seasons on a roster, first/last season, gap seasons,
  and transfer count — `contract_career_summary()` enforces the career-length
  bounds (1–7 seasons, non-negative gaps/transfers), and `viz_career_length()`
  plots the seasons-per-player distribution. `vignettes/explore.qmd` gains a
  "Career length" section with the roster-grain caveats (redshirt / medical /
  COVID years are not separable at this grain; that disambiguation is the
  later redshirt question).
- Fixed vignette rendering outside altdoc: vignettes now resolve the project
  root via `cfb2nfl_root()`, which falls back to walking up to the nearest
  `_targets` store when `CFB2NFL_ROOT` is unset, so a direct `quarto preview`
  no longer fails with "targets data store _targets not found".

- Added a **stat-phase taxonomy** and an **interpretable player dossier** so a
  reviewer gets *interpretation*, not a raw extract (decision 0019). The long
  `player_stats` already tags each stat with a `category`, but a flattened
  extract loses it; the new `stat_taxonomy()` (hand-authored package data in
  `inst/extdata/stat_taxonomy.csv`, materialized into the DuckDB bundle) maps
  every `(category, statType)` to a game **phase** (offense / defense /
  special_teams), a plain-language `label`, and a `kind`, so a bare `TD` becomes
  "Passing touchdowns" vs "Defensive touchdowns". It is keyed at
  `(category, statType)` grain because `fumbles` is phase-ambiguous
  (`FUM`/`LOST` offense, `REC` defense); `label_stats()` applies it and
  `contract_stat_taxonomy()` fails fast if a refresh introduces an unlabeled
  stat. `resolve_nfl_outcome()` is the general college→NFL bridge — **drafted**
  via the reliable draft-slot bridge (decision 0014) or **undrafted-signed** via
  a name-guarded match against `nfl_rosters` (disambiguated by college then
  rookie-year window), refusing to guess on an unresolved name collision
  (`no-NFL-record`); it is enabled by adding `player_name` to
  `clean_nfl_rosters` (dict + `contract_nfl_rosters` updated) and stays
  outcome-side, off the model path. `player_dossier(id, …)` assembles a
  `cfb_dossier` (tidy tables + a `print()` method): identity, stats grouped and
  labeled by phase, per-player-season coaching with an explicit "head coach not
  available (non-FBS / not in CFBD feed)" flag, name-guarded recruiting (unrated
  stays unrated), the drafted/undrafted-signed outcome with right-censored
  longevity, and a provenance/caveats block. The Explore vignette renders an
  interpreted dossier (Cam Ward) so the site shows the extract, not raw rows.
  Validated on Kyle Allen (undrafted,
  9 NFL seasons) and Cam Ward (#1 overall 2025; 2021 Incarnate Word flagged as
  an FCS coach gap). Covered by `tests/testthat/test-stat-taxonomy.R`,
  `test-nfl-outcome.R`, and `test-dossier.R`. **`nfl_rosters` must be refreshed
  and republished on `data-latest` before merge** (schema change).
  See [decision 0019](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0019-stat-taxonomy-and-player-dossier.md).

- **Published parquet are now the cleaned tables** (decision 0018), so the
  `data/*.parquet` assets, the DuckDB bundle, and the data dictionaries all carry
  one identical schema per table. Ingest (`raw_*`) now happens in memory in
  refresh mode only; each `<table>_file` target writes the *cleaned* parquet and
  `<table>` reads it back, making the cleaned parquet the single source of truth
  downstream. Track-mode builds read the cleaned parquet directly (no re-clean,
  no key). See [decision 0018](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0018-cleaned-parquet-assets.md).

- **The `targets` pipeline now owns ingest → process → assets** (decision 0017).
  A single `tar_make()` in **refresh mode** (`CFB2NFL_REFRESH=true`) ingests
  every source — including `conference_tiers`, now derived in-pipeline from the
  ingested `player_stats` by the new `build_conference_tiers()` — processes it,
  and writes every data asset (raw parquet **and** `cfb2nfl.duckdb`) in one
  dependency-ordered pass. Ingestion is env-gated via `parquet_asset()`: refresh
  mode writes the parquet, the default **track mode** reads the
  committed/downloaded file with no API key (how the keyless site build runs).
  `data-raw/refresh.R` is now a thin wrapper and `data-raw/conference_tiers.R`
  is removed; the `data-refresh` workflow is a single `tar_make()` +
  publish-assets. See [decision 0017](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0017-pipeline-owns-ingest-and-assets.md).

- Added a **queryable DuckDB data asset** (`data/cfb2nfl.duckdb`) that bundles
  every cleaned, contract-checked table into one SQL-queryable file, built by the
  new `build_duckdb()` (`R/duckdb.R`) as the `duckdb_file` pipeline target
  (`format = "file"`, downstream of the clean stage) so its schema matches the
  data dictionaries. It is published alongside the parquet on the `data-latest`
  release: the `data-refresh` workflow pulls existing assets, ingests, runs
  `tar_make(duckdb_file)`, then uploads the parquet **and** the `.duckdb` file.
  Added `inst/data-model.md` — a Mermaid ERD plus the five join namespaces (and
  the two look-alike traps, `recruiting.playerId` and `picks.nflAthleteId`),
  leakage / out-of-time guidance, and example SQL — cross-linking each table to
  its `inst/dict/*.yml`. `DBI` and `duckdb` added to `Suggests`.
  See [decision 0016](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0016-duckdb-query-asset.md).

- Added **NFL outcomes for drafted players** from nflverse (`nflreadr`) as three
  first-class tables (`ingest_nfl_*()` → `clean_nfl_*()`, published on the
  `data-latest` release): `nfl_draft_picks` (the bridge + Pro-Football-Reference
  career summary), `nfl_rosters` (player-season roster presence — the longevity
  source), and `nfl_player_stats` (weekly stats aggregated to the player-season
  grain, regular season). `link_nfl_draft()` bridges CFBD `picks` to nflverse
  ids by **draft slot** — `(year, round, overall)` == `(season, round, pick)` —
  behind a normalized-name guard, because CFBD `nflAthleteId` is a *different*
  namespace (0 of 4,350 recent picks match nflverse `espn_id`) and name-only
  matching is collision-prone; the slot join matches ~97% of 2010+ picks after
  the guard. "How long they last" is defined primarily as **distinct NFL seasons
  on a roster**, complemented by career games and last active season — all
  **right-censored** for recent classes still active, so treat them as "≥"
  outcomes. NFL data is an *outcome/label* source, kept off the model input path
  (feeding it as a feature would be leakage). Enforcing the roster contract
  surfaced impossible weights (0/18/449/1794 lbs) coerced to `NA` (mirroring the
  CFBD roster placeholder handling), and 16 unattributed stat rows with a null
  `player_id` dropped. Guarded by `contract_nfl_draft_picks()` /
  `contract_nfl_rosters()` / `contract_nfl_player_stats()` / `contract_nfl_link()`,
  data dictionaries (`inst/dict/nfl_*.yml`, dict-parity test), and
  `tests/testthat/test-nfl.R`.
  See [decision 0014](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0014-nfl-outcomes-nflverse-link.md).
- Added **high-school recruiting ratings** as a first-class table
  (`ingest_recruiting()` → `data/recruiting.parquet`, published on the
  `data-latest` release): CFBD `stars`/`rating`/`ranking` per recruit.
  `clean_recruiting()` builds a per-athlete rating table and
  `link_recruiting()` attaches it to the player-season backbone behind a
  **normalized-name guard** — the recruiting `athleteId` is a *separate*
  namespace that collides across different people (Cam Ward's id maps to a
  different recruit, Xavier Ward), so a rating is trusted only when the recruit
  name agrees with the backbone name; wrong-person ratings are nulled and
  flagged by `recruit_matched`. Guarded, honest coverage of drafted players is
  ~60–72% for recent classes; genuinely unranked players (like Cam Ward) are
  absent by design. Guarded by `contract_recruiting()` (`ok_recruiting`), a data
  dictionary (`inst/dict/recruiting.yml`, dict-parity test), and
  `tests/testthat/test-recruiting.R`. Kept off the model path for now (like the
  team display dimension).
  See [decision 0013](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0013-recruiting-id-namespace-collision.md).
- Extended the data window from 2010–2025 to **2010–2026**: `ingest_player_stats()`
  and `ingest_roster()` now default to `2010:2026` (and `data-raw/refresh.R` pulls
  through 2026), with the season contracts (`contract_player_stats()`,
  `contract_conference_tiers()`) and dictionaries updated to match. Draft-facing
  bounds moved to 2027 accordingly — `link_drafted()` now defaults to a
  `2010:2027` draft window (the 2010–2026 stats window plus the following spring's
  draft), and `contract_picks()`/`contract_drafted()` widen their year checks. The
  2026 refresh adds preseason rosters and the completed 2026 draft class; 2026
  season stats are not yet available (season not started).
  See [decision 0012](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0012-extend-data-window-to-2026.md).
- `targets` pipeline (`_targets.R`) as the single source of truth for the DAG,
  with stage functions in `R/` (`ingest`, `clean`, `link`, `features`, `model`).
  See [decision 0004](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0004-adopt-targets-orchestration.md).
- Lineage/audit layer: `audit_step()` emits a per-step record (row/col counts,
  key coverage, schema hash, contract status, git SHA) into the `audit_log`
  target; data dictionaries in `inst/dict/`.
  See [decision 0005](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0005-lineage-and-audit-design.md).
- Data contracts (`pointblank`) and unit tests (`testthat`) run in the pipeline.
- Data dictionaries reconciled with the cleaned schema and now guarded by a
  test: `inst/dict/{coaches,roster,picks}.yml` were completed (coaches gains
  `conference`/`games`/`wins`/`losses`, roster gains `jersey`/`home_city`, picks
  documents all 26 pass-through columns), `contract_coaches()`/`contract_picks()`
  assert the added columns, and `tests/testthat/test-dict.R` asserts every
  `inst/dict/*.yml` matches its target's column names and types.
  See [decision 0010](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0010-reviewer-skills-and-dict-parity-test.md).
- v1 scope — weight/coaching/transfer change features and the drafted outcome.
  See [decision 0003](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0003-expand-v1-scope-weight-coaching-transfers.md).
- The `data-refresh` workflow now creates the `data-latest` release on first run
  (before uploading), so bootstrapping the data asset no longer needs a manual step.
- Roster finalized as a first-class pipeline target (`roster_file` → `raw_roster`
  → `roster`), replacing the empty-roster fallback; `add_roster_weight()` attaches
  the static roster `weight`. Between-season `weight_delta` is dropped as not
  derivable from CFBD `/roster` (weight is static per player: 0 of 64,350
  multi-season players vary). Enforcing the roster contract surfaced a
  data-quality issue the fallback had hidden: `clean_roster()` now coerces a
  placeholder `weight` of `0` to `NA`, and the contract weight range is 100–500 lb.
  See [decision 0009](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0009-finalize-roster-drop-weight-delta.md).
- Fixed a silent fan-out and false-positive draft attribution in the
  draft-outcome join: `picks` carries the full NFL draft history (back to 1936)
  and CFBD reuses `collegeAthleteId` across eras, so a modern player's id could
  match an ancient pick — duplicating a player-season and marking it `drafted`
  off a pre-window draft. `link_drafted()` now ignores picks outside the
  plausible draft window (`draft_window`, default `2010:2026`) and collapses the
  outcome to one pick per `playerId`, making the join strictly 1:1 and only ever
  marking `drafted` for an in-window pick. The new `contract_drafted()`
  (`ok_drafted`, fed into the `link_drafted` audit record) and
  `tests/testthat/test-link.R` guard against regressions.
  See [decision 0011](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0011-draft-outcome-one-pick-per-player.md).
- Team logos & colors: a `teams` display dimension sourced from CFBD `/teams`
  (`ingest_teams()`/`clean_teams()`, `data/teams.parquet`), joined by school name
  via `link_team_meta()` at the report layer only (kept off the model path).
  `contract_teams()` enforces full team-name coverage of the player-season
  backbone. See [decision 0008](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0008-team-logos-dimension.md).

## Documentation site

- Added `player_trajectory()` — assembles a subject registry's college→NFL
  spine (one row per player-season across both stages) with a **data-backed
  draft status** keyed on the nflverse `gsis_id` (presence in `nfl_draft_picks`
  ⇒ drafted; absence ⇒ undrafted, no name guard needed since both sides share
  nflverse's id namespace). The first blog post
  (`vignettes/2026-08-27-buechele-allen.qmd`) now calls it instead of inlining
  the parquet pull, and its timeline caption's "neither player was drafted"
  claim is enforced at author time (`stopifnot(!any(spine$drafted))`) rather
  than asserted in prose. `contract_player_trajectory()` guards the output
  (non-null `who`/`team`/`stage`, `stage` in `{College, NFL}`, complete logical
  `drafted`). Covered by `tests/testthat/test-link.R` and
  `tests/testthat/test-contracts.R`.
  See [decision 0015](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0015-blog-post-conventions-and-build-robustness.md).
  `player_trajectory()` and the first blog post now read the published parquet
  on its **cleaned** schema (decision 0018) rather than the raw schema they were
  written against: the helper filters roster `playerId` and NFL roster
  `nfl_team` (test fixtures updated to match), and the post's recruiting chunk
  and team-metadata join use the cleaned recruiting columns (`playerId`,
  `recruit_name`, `hs_class`, `national_rank`, `committed_to`) and `teams$team`.
  The post's committed Quarto freeze was regenerated against the fixed code.
- Added `data-raw/build-site.R`, a thin local-build wrapper mirroring the
  `site` workflow: it sets `CFB2NFL_ROOT` to the project root (so vignettes
  resolve `data/*.parquet` and `tar_read()` from altdoc's temp build dir) and
  runs `altdoc::render_docs(freeze = TRUE)` to reuse the committed freeze cache.
- Added an **NFL-outcomes exemplar** to the Explore page: `viz_nfl_roster_seasons_by_round()`
  plots career length (distinct seasons on an NFL roster) by draft round with the
  #1 overall picks highlighted against the field, noting the right-censoring of
  recent classes. The vision/question and data-source pages (`VISION.md`,
  `README.md`, `about`/`data`/`pipeline` vignettes) now cover the post-draft NFL
  question and the three nflverse tables.
  See [decision 0014](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0014-nfl-outcomes-nflverse-link.md).
- `altdoc` + Quarto website built to `docs/` and deployed to GitHub Pages;
  vignettes read the pipeline via `tar_read()`.
  See [decision 0006](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0006-quarto-site-architecture-and-viz.md).
- Site renders reuse a committed Quarto freeze cache (`_quarto/_freeze/`) so CI
  is faster and deterministic.
- Reworked the fan-facing Home (`README.md`) and About page for the
  non-technical fan in [VISION.md](https://github.com/ngiangre/cfb2nfl/blob/main/VISION.md)
  §10: added a "Where to start" fan path (About → Explore → Analysis) on the
  README, translated the About page's scope and methodology into plain football
  language, and tucked the statistical/tooling detail (the two cultures,
  out-of-time validation, decision log, `testthat`/`pointblank`) into a
  collapsible "For the stats-minded" callout so coders still have it.

## Project conventions

- Developed as an R package; `check()` is a conventions gate, not CRAN prep.
  See [decision 0002](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0002-rbuildignore-non-package-files.md)
  and [decision 0001](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0001-establish-project-vision-and-conventions.md).
- Established the feature-branch → NEWS → squash-merge workflow used for most
  work here, with this changelog linked from the site.
  See [decision 0007](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0007-feature-branch-news-merge-workflow.md).
- Set the package author/maintainer.
- Added three invocable `.claude/skills/` skills: `cfb2nfl` (slimmed to a
  pointer to `AGENTS.md`/`VISION.md`/dictionaries), `fan-experience-improver`
  (edits the fan-facing site toward the non-technical fan audience while
  protecting the technical pages), and `architecture-improver` (keeps the
  pipeline, data model, and conventions legible and auditable, works
  test/contract-first, and checks that graphics/models preserve expected counts
  and subsets).
  See [decision 0010](https://github.com/ngiangre/cfb2nfl/blob/main/decisions/0010-reviewer-skills-and-dict-parity-test.md).

The full decision log lives in
[`decisions/`](https://github.com/ngiangre/cfb2nfl/tree/main/decisions).
