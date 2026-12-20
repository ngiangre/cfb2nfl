# Game, team-game and play facts (F26 slice 4, decision 0066): builders,
# contracts, lossless legacy round trips and lazy inputs. Real fixtures carry
# the cast's games and plays; the hand-made edge world (raw_game_edge()) holds
# the cases they lack (shared names, game-only teams, unplayed games).

edge_facts <- function(e = raw_game_edge()) {
  fact_game <- build_fact_game(e$games)
  fact_team_game <- build_fact_team_game(e$games)
  list(
    e = e,
    fact_game = fact_game,
    fact_team_game = fact_team_game,
    fact_play = build_fact_play(e$plays, fact_game, fact_team_game)
  )
}

edge_season <- function(e = raw_game_edge()) {
  build_dimension_season(
    college_seasons = 2025:2026,
    national_football_league_seasons = 2025L,
    games = build_fact_game(e$games),
    nfl_rosters_weekly = tibble::tibble(
      season = integer(),
      week = integer(),
      game_type = character()
    ),
    as_of = as.Date("2026-12-09")
  )
}

skip_without_games <- function() {
  skip_if_not("fact_play" %in% fixture_names(), "CFBD fixtures not built")
}

passes <- function(agent) pointblank::all_passed(agent)

# ---- fact_game ---------------------------------------------------------------

test_that("fact_game has one row per game, the dict's columns, in source order", {
  skip_without_games()
  games <- load_fixture("games")
  out <- build_fact_game(games)
  expect_named(out, fact_game_columns)
  expect_equal(out$game_identifier, games$id)
  expect_equal(out$league, rep("college", nrow(games)))
  expect_equal(out$season_type, games$seasonType)
  expect_equal(out$venue_number, games$venueId)
  expect_equal(out$excitement_index, games$excitementIndex)
  expect_equal(out$start_time_to_be_determined, games$startTimeTBD)
  expect_equal(out, load_fixture("fact_game"))
})

test_that("neutral sites, null venues and an unplayed game survive as recorded", {
  out <- build_fact_game(raw_game_edge()$games)
  bowl <- out[out$game_identifier == 803L, ]
  expect_true(bowl$neutral_site)
  expect_true(is.na(bowl$venue_number))
  expect_true(is.na(bowl$venue_name))
  expect_equal(bowl$notes, "Toy Bowl")
  unplayed <- out[out$game_identifier == 804L, ]
  expect_false(unplayed$completed)
  expect_true(is.na(unplayed$attendance))
  expect_true(is.na(unplayed$excitement_index))
})

# ---- fact_team_game ----------------------------------------------------------

test_that("fact_team_game has a home and an away row per game, in game order", {
  skip_without_games()
  games <- load_fixture("games")
  out <- build_fact_team_game(games)
  expect_named(out, fact_team_game_columns)
  expect_equal(nrow(out), 2L * nrow(games))
  expect_equal(out$game_identifier, rep(games$id, each = 2L))
  expect_equal(out$side, rep(c("home", "away"), nrow(games)))
  expect_equal(anyDuplicated(out[c("game_identifier", "side")]), 0L)
  expect_equal(out$recorded_team_name[out$side == "home"], games$homeTeam)
  expect_equal(out$points[out$side == "away"], games$awayPoints)
})

test_that("a neutral-site game keeps the source's home and away", {
  out <- build_fact_team_game(raw_game_edge()$games)
  bowl <- out[out$game_identifier == 803L, ]
  expect_equal(bowl$side, c("home", "away"))
  expect_equal(bowl$recorded_team_name, c("Pine Ridge", "Harbor State"))
})

test_that("organization keys come from source ids, never from names", {
  out <- build_fact_team_game(raw_game_edge()$games)
  harbor <- out[out$recorded_team_name == "Harbor State", ]
  # Two programs share the name; each keeps its own id's key.
  expect_setequal(
    unique(harbor$organization_key),
    c("college_program|7001", "college_program|7002")
  )
  expect_equal(
    out$organization_key[out$recorded_team_name == "Prairie Tech"],
    "college_program|9901"
  )
  expect_false(anyNA(out$organization_key))
})

test_that("recorded conference and classification are the game's, not today's", {
  out <- build_fact_team_game(raw_game_edge()$games)
  lakeview <- out[out$game_identifier == 802L & out$side == "home", ]
  expect_equal(lakeview$organization_key, "college_program|7003")
  expect_equal(lakeview$recorded_conference, "Old Valley")
  expect_equal(lakeview$recorded_classification, "fcs")
})

test_that("an unplayed game still has two rows with null measures", {
  out <- build_fact_team_game(raw_game_edge()$games)
  unplayed <- out[out$game_identifier == 804L, ]
  expect_equal(nrow(unplayed), 2L)
  expect_true(all(is.na(unplayed$points)))
  expect_true(all(is.na(unplayed$pregame_elo)))
  expect_true(all(is.na(unplayed$postgame_win_probability)))
})

test_that("a missing team id is a null key, for the contract to catch", {
  e <- raw_game_edge()
  e$games$awayId[1] <- NA_integer_
  out <- build_fact_team_game(e$games)
  expect_true(is.na(out$organization_key[2]))
  expect_false(passes(contract_fact_team_game(out, stop_on_fail = FALSE)))
})

# ---- the game facts round-trip to the legacy games ---------------------------

test_that("games_from_facts rebuilds the legacy games exactly", {
  games_list <- list(raw_game_edge()$games)
  if ("games" %in% fixture_names()) {
    games_list <- c(games_list, list(load_fixture("games")))
  }
  for (games in games_list) {
    back <- games_from_facts(
      build_fact_game(games),
      build_fact_team_game(games)
    )
    expect_identical(back, tibble::as_tibble(games))
  }
})

test_that("the game builders take lazy inputs", {
  games <- raw_game_edge()$games
  expect_identical(build_fact_game(as_lazy(games)), build_fact_game(games))
  expect_identical(
    build_fact_team_game(as_lazy(games)),
    build_fact_team_game(games)
  )
})

# ---- contracts: games --------------------------------------------------------

test_that("contract_fact_game passes the edge world and the real facts", {
  f <- edge_facts()
  expect_true(passes(contract_fact_game(
    f$fact_game,
    f$fact_team_game,
    edge_season(f$e),
    stop_on_fail = FALSE
  )))
  skip_without_games()
  expect_true(passes(contract_fact_game(
    load_fixture("fact_game"),
    load_fixture("fact_team_game"),
    load_fixture("dimension_season"),
    stop_on_fail = FALSE
  )))
})

test_that("contract_fact_game catches key, vocabulary, FK and side faults", {
  f <- edge_facts()
  dim <- edge_season(f$e)
  ok <- \(g, tg = f$fact_team_game, d = dim) {
    passes(contract_fact_game(g, tg, d, stop_on_fail = FALSE))
  }
  expect_false(ok(rbind(f$fact_game, f$fact_game[1, ])))
  bad <- f$fact_game
  bad$season_type[1] <- "spring"
  expect_false(ok(bad))
  # A regular week the season dimension does not have.
  bad <- f$fact_game
  bad$week[1] <- 9L
  expect_false(ok(bad))
  # The bowl's (postseason, week 1) slot is distinct from regular week 1.
  expect_false(ok(f$fact_game, d = dim[dim$season_type != "postseason", ]))
  # A game with one team-game row.
  expect_false(ok(f$fact_game, tg = f$fact_team_game[-1, ]))
  # A team-game row whose game is missing.
  expect_false(ok(f$fact_game[-1, ]))
  expect_error(
    contract_fact_game(rbind(f$fact_game, f$fact_game[1, ])),
    "data contract failed"
  )
})

test_that("contract_fact_team_game passes and checks both foreign keys", {
  skip_without_games()
  f <- edge_facts()
  teams <- load_fixture("teams")
  place <- load_fixture("dimension_place")
  none <- tibble::tibble(conference = character())
  org <- build_dimension_organization(
    teams,
    none,
    place,
    fact_team_game = f$fact_team_game
  )
  ok <- \(tg, g = f$fact_game, o = org) {
    passes(contract_fact_team_game(tg, g, o, stop_on_fail = FALSE))
  }
  expect_true(ok(f$fact_team_game))
  # Without the game-only rows the dimension cannot resolve every key.
  without <- build_dimension_organization(teams, none, place)
  expect_false(ok(f$fact_team_game, o = without))
  bad <- f$fact_team_game
  bad$side[2] <- "home"
  expect_false(ok(bad))
  bad <- f$fact_team_game
  bad$side[2] <- "neutral"
  expect_false(ok(bad))
  expect_false(ok(f$fact_team_game, g = f$fact_game[-1, ]))
  # A many-to-many expansion: a game's rows doubled.
  expect_false(ok(rbind(f$fact_team_game, f$fact_team_game[1:2, ])))
  bad <- f$fact_team_game
  bad$postgame_win_probability[1] <- 1.5
  expect_false(ok(bad))
  # The published facts pass against the published dimension.
  expect_true(passes(contract_fact_team_game(
    load_fixture("fact_team_game"),
    load_fixture("fact_game"),
    load_fixture("dimension_organization"),
    stop_on_fail = FALSE
  )))
})

# ---- fact_play ---------------------------------------------------------------

test_that("fact_play has the dict's columns, one row per play, in source order", {
  f <- edge_facts()
  expect_named(f$fact_play, fact_play_columns)
  expect_equal(f$fact_play$play_identifier, f$e$plays$id)
  # Source order, not play-number order: 8011 (play 3) precedes 8010.
  expect_equal(
    f$fact_play$play_identifier,
    c("8031", "8032", "8011", "8010", "8021")
  )
  expect_equal(f$fact_play$season, f$e$plays$season)
  expect_equal(f$fact_play$drive_source_value, f$e$plays$driveId)
  expect_equal(f$fact_play$play_type_number, f$e$plays$playTypeId)
  expect_equal(f$fact_play$predicted_points_added, f$e$plays$ppa)
  expect_false(any(
    c("week", "seasonType", "home", "away", "offenseConference") %in%
      names(f$fact_play)
  ))
})

test_that("offense resolves to a side of its own game; defense is the other", {
  f <- edge_facts()
  side <- stats::setNames(f$fact_play$offense_side, f$fact_play$play_identifier)
  expect_equal(
    side[c("8031", "8032", "8011", "8010", "8021")],
    c(
      `8031` = "away", # Harbor State, away at the neutral-site bowl
      `8032` = "home",
      `8011` = "home",
      `8010` = "away", # Prairie Tech, a game-only team
      `8021` = "away" # the other Harbor State (7002)
    )
  )
  expect_true(all(f$fact_play$offense_side != f$fact_play$defense_side))
  expect_equal(f$fact_play$recorded_offense_team_name, f$e$plays$offense)
  expect_equal(f$fact_play$recorded_defense_team_name, f$e$plays$defense)
})

test_that("on the real facts, each play's sides name its game's teams", {
  skip_without_games()
  fp <- load_fixture("fact_play")
  tg <- load_fixture("fact_team_game")
  key <- paste(tg$game_identifier, tg$side)
  named <- \(side) {
    tg$recorded_team_name[match(paste(fp$game_identifier, side), key)]
  }
  expect_equal(fp$recorded_offense_team_name, named(fp$offense_side))
  expect_equal(fp$recorded_defense_team_name, named(fp$defense_side))
  expect_true(all(fp$offense_side != fp$defense_side))
})

test_that("an unmatched offense fails the build, never a silent null", {
  e <- raw_game_edge()
  f <- edge_facts(e)
  expect_error(
    build_fact_play(e$plays_unmatched_offense, f$fact_game, f$fact_team_game),
    "not exactly one team"
  )
})

test_that("an ambiguous offense fails the build", {
  e <- raw_game_edge()
  e$games$awayTeam[e$games$id == 801L] <- "Harbor State"
  f <- edge_facts(list(games = e$games, plays = e$plays[0, ]))
  plays <- e$plays[e$plays$id == "8011", ]
  expect_error(
    build_fact_play(plays, f$fact_game, f$fact_team_game),
    "match both"
  )
})

test_that("an orphan play or a mixed-season play fails the build", {
  e <- raw_game_edge()
  f <- edge_facts(e)
  orphan <- e$plays
  orphan$gameId[1] <- 999L
  expect_error(
    build_fact_play(orphan, f$fact_game, f$fact_team_game),
    "not in"
  )
  mixed <- e$plays
  mixed$season[1] <- 2024L
  expect_error(
    build_fact_play(mixed, f$fact_game, f$fact_team_game),
    "season other than"
  )
})

test_that("fact_play from a lazy plays table equals the in-memory build", {
  e <- raw_game_edge()
  f <- edge_facts(e)
  lazy <- build_fact_play(
    as_lazy(e$plays),
    as_lazy(f$fact_game),
    as_lazy(f$fact_team_game)
  )
  expect_identical(lazy, f$fact_play)
})

test_that("plays_from_facts rebuilds the legacy plays exactly, lazily too", {
  f <- edge_facts()
  back <- plays_from_facts(f$fact_play, f$fact_game, f$fact_team_game)
  expect_identical(back, tibble::as_tibble(f$e$plays))
  expect_identical(
    plays_from_facts(as_lazy(f$fact_play), f$fact_game, f$fact_team_game),
    back
  )
  # On the real plays the round trip is lossless: facts -> plays -> facts.
  skip_without_games()
  fp <- load_fixture("fact_play")
  fg <- load_fixture("fact_game")
  tg <- load_fixture("fact_team_game")
  expect_identical(
    build_fact_play(plays_from_facts(fp, fg, tg), fg, tg),
    fp
  )
})

# ---- contract: plays ---------------------------------------------------------

test_that("contract_fact_play passes the edge world, lazily too", {
  f <- edge_facts()
  expect_true(passes(contract_fact_play(
    f$fact_play,
    f$fact_game,
    f$fact_team_game,
    stop_on_fail = FALSE
  )))
  expect_true(passes(contract_fact_play(
    as_lazy(f$fact_play),
    f$fact_game,
    f$fact_team_game,
    stop_on_fail = FALSE
  )))
  skip_without_games()
  expect_true(passes(contract_fact_play(
    load_fixture("fact_play"),
    load_fixture("fact_game"),
    load_fixture("fact_team_game"),
    stop_on_fail = FALSE
  )))
})

test_that("contract_fact_play catches key, FK, side, name and range faults", {
  f <- edge_facts()
  ok <- \(p, g = f$fact_game, tg = f$fact_team_game) {
    passes(contract_fact_play(p, g, tg, stop_on_fail = FALSE))
  }
  expect_false(ok(rbind(f$fact_play, f$fact_play[1, ])))
  bad <- f$fact_play
  bad$defense_side <- bad$offense_side
  expect_false(ok(bad))
  bad <- f$fact_play
  bad$game_identifier[1] <- 999L
  expect_false(ok(bad))
  bad <- f$fact_play
  bad$season[1] <- 2024L
  expect_false(ok(bad))
  bad <- f$fact_play
  bad$recorded_offense_team_name[1] <- "Pine Ridge"
  expect_false(ok(bad))
  bad <- f$fact_play
  bad$offense_side[1] <- "home"
  bad$defense_side[1] <- "away"
  expect_false(ok(bad))
  # A team-game row missing: the composite foreign key breaks.
  expect_false(ok(f$fact_play, tg = f$fact_team_game[-1, ]))
  bad <- f$fact_play
  bad$down[1] <- 5L
  expect_false(ok(bad))
  bad <- f$fact_play
  bad$clock_seconds[1] <- 60L
  expect_false(ok(bad))
  bad <- f$fact_play
  bad$yards_to_goal[1] <- 101L
  expect_false(ok(bad))
  expect_false(ok(f$fact_play[setdiff(names(f$fact_play), "wall_clock")]))
  expect_error(
    contract_fact_play(bad, f$fact_game, f$fact_team_game),
    "data contract failed"
  )
})

# ---- dictionaries ------------------------------------------------------------

test_that("the fact dictionaries document exactly the builders' schemas", {
  skip_if_not_installed("yaml")
  typeof_of <- c(
    int32 = "integer",
    string = "character",
    double = "double",
    logical = "logical"
  )
  f <- edge_facts()
  for (table in c("fact_game", "fact_team_game", "fact_play")) {
    dict <- yaml::read_yaml(app_sys("dict", paste0(table, ".yml")))
    documented <- vapply(dict$columns, \(x) x$name, character(1))
    types <- vapply(dict$columns, \(x) x$type, character(1))
    expect_equal(documented, names(f[[table]]), info = table)
    expect_equal(
      unname(typeof_of[types]),
      unname(vapply(f[[table]], typeof, character(1))),
      info = table
    )
  }
})

# ---- the one-time converter --------------------------------------------------

test_that("convert-slice4.R writes the three facts from legacy parquet", {
  skip_without_checkout()
  e <- raw_game_edge()
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "data"))
  arrow::write_parquet(e$games, file.path(dir, "data", "games.parquet"))
  arrow::write_parquet(e$plays, file.path(dir, "data", "plays.parquet"))
  script <- normalizePath(
    file.path(pkgload::pkg_path(), "data-raw", "convert-slice4.R")
  )
  withr::with_dir(dir, {
    expect_output(
      sys.source(script, envir = new.env(parent = environment())),
      "0 CFBD calls"
    )
  })
  out <- \(x) arrow::read_parquet(file.path(dir, "data", paste0(x, ".parquet")))
  f <- edge_facts(e)
  expect_identical(tibble::as_tibble(out("fact_game")), f$fact_game)
  expect_identical(tibble::as_tibble(out("fact_team_game")), f$fact_team_game)
  expect_identical(tibble::as_tibble(out("fact_play")), f$fact_play)
  # The legacy files are untouched.
  expect_identical(
    tibble::as_tibble(arrow::read_parquet(file.path(
      dir,
      "data",
      "games.parquet"
    ))),
    tibble::as_tibble(e$games)
  )
})

# ---- pipeline consumers (slice 4, task 5) -------------------------------------

test_that("game_week_slots reads either game shape, lazily too", {
  e <- raw_game_edge()
  facts <- build_fact_game(e$games)
  legacy <- game_week_slots(e$games)
  expect_named(legacy, c("season", "seasonType", "week"))
  expect_equal(game_week_slots(facts), legacy)
  expect_equal(game_week_slots(as_lazy(facts)), legacy)
  expect_equal(game_week_slots(as_lazy(e$games)), legacy)
  # Regular and postseason weeks that share a number stay two slots.
  expect_equal(nrow(legacy), nrow(unique(legacy)))
  done <- game_week_slots(facts, completed_only = TRUE)
  expect_equal(
    nrow(done),
    nrow(dplyr::distinct(
      e$games[e$games$completed %in% TRUE, ],
      season,
      seasonType,
      week
    ))
  )
  expect_true(all(
    game_week_slots(facts, seasons = 2025L)$season == 2025L
  ))
  expect_equal(nrow(game_week_slots(facts, seasons = 1999L)), 0L)
})

test_that("build_week_grid equals the old games filter", {
  skip_without_games()
  games <- load_fixture("games")
  wanted <- 2019L
  old <- games |>
    dplyr::filter(season %in% .env$wanted, completed) |>
    dplyr::distinct(season, seasonType, week) |>
    dplyr::arrange(season, seasonType, week)
  fact <- build_fact_game(games)
  expect_gt(nrow(old), 1L)
  expect_equal(build_week_grid(fact, wanted), old)
  expect_equal(build_week_grid(as_lazy(fact), wanted), old)
})

test_that("play_games and collect_play_cols read fact_play by legacy names", {
  skip_without_games()
  fact <- load_fixture("fact_play")
  plays <- plays_from_facts(
    fact,
    load_fixture("fact_game"),
    load_fixture("fact_team_game")
  )
  cols <- c("id", "gameId", "season", "offense", "ppa", "playText", "playType")
  want <- dplyr::select(plays, dplyr::all_of(cols))
  expect_equal(collect_play_cols(fact, cols), want)
  expect_equal(collect_play_cols(as_lazy(fact), cols), want)
  # A legacy table passes through; a game-context column is simply absent.
  expect_equal(collect_play_cols(plays, cols), want)
  expect_equal(collect_play_cols(as_lazy(plays), cols), want)
  expect_false("week" %in% names(collect_play_cols(fact, c("id", "week"))))
  expect_equal(play_column(fact, "id"), "play_identifier")
  expect_equal(play_column(plays, "id"), "id")
  expect_equal(play_column(as_lazy(fact), "gameId"), "game_identifier")
  expect_equal(
    play_games(as_lazy(fact)),
    dplyr::distinct(dplyr::select(plays, season, gameId))
  )
  expect_equal(play_games(fact), play_games(as_lazy(fact)))
})

test_that("play consumers give the same answer on fact_play as on plays", {
  skip_without_games()
  fact <- load_fixture("fact_play")
  plays <- plays_from_facts(
    fact,
    load_fixture("fact_game"),
    load_fixture("fact_team_game")
  )
  args <- list(
    load_fixture("games_joined"),
    load_fixture("teams"),
    load_fixture("statistic_player_play"),
    load_fixture("explorer_player_seasons"),
    load_fixture("explorer_text_players")
  )
  from_plays <- do.call(build_explorer_plays, c(list(plays), args))
  expect_equal(do.call(build_explorer_plays, c(list(fact), args)), from_plays)
  expect_equal(
    do.call(build_explorer_plays, c(list(as_lazy(fact)), args)),
    from_plays
  )
  # The published play stats are other seasons' plays: re-key them onto the
  # fixture plays so the reference-set check has something to pass.
  roster <- load_fixture("roster")
  stats <- load_fixture("play_stats")
  stats$playId <- fact$play_identifier[seq_len(nrow(stats))]
  stats$athleteId <- roster$playerId[1]
  expect_true(passes(contract_play_stats(
    stats,
    as_lazy(fact),
    roster,
    stop_on_fail = FALSE
  )))
  # A play id the fact lacks fails the reference-set check.
  expect_false(passes(contract_play_stats(
    stats,
    fact[0, ],
    roster,
    stop_on_fail = FALSE
  )))
})

test_that("the played-week coverage contract reads the game facts", {
  skip_without_games()
  fact_game <- load_fixture("fact_game")
  team <- load_fixture("fact_team_game")
  play <- load_fixture("fact_play")
  # The plays cover some of the schedule's completed games, not every week.
  expect_false(fact_play_cover_played_weeks(play, fact_game, team))
  expect_false(fact_play_cover_played_weeks(as_lazy(play), fact_game, team))
  # Narrow the schedule to the games the plays cover: every week is covered.
  played <- fact_game[fact_game$game_identifier %in% play$game_identifier, ]
  expect_true(fact_play_cover_played_weeks(play, played, team))
  expect_true(passes(contract_fact_play(
    play,
    fact_game,
    team,
    stop_on_fail = FALSE
  )))
  expect_false(passes(contract_fact_play(
    play,
    fact_game,
    team,
    cover_weeks = TRUE,
    stop_on_fail = FALSE
  )))
  expect_false(passes(contract_fact_play(
    as_lazy(play),
    fact_game,
    team,
    cover_weeks = TRUE,
    stop_on_fail = FALSE
  )))
})

test_that("estimate_refresh_calls counts the same weeks from fact_game", {
  skip_without_games()
  games <- load_fixture("games")
  wanted <- 2019L
  seasons <- list(
    games = wanted,
    player_stats = wanted,
    roster = wanted,
    recruiting = wanted
  )
  expect_equal(
    estimate_refresh_calls(seasons, build_fact_game(games)),
    estimate_refresh_calls(seasons, games)
  )
  expect_equal(
    estimate_refresh_calls(seasons, as_lazy(build_fact_game(games))),
    estimate_refresh_calls(seasons, games)
  )
})

test_that("game_facts_asset writes both facts together and tracks them", {
  games <- raw_game_edge()$games
  dir <- withr::local_tempdir()
  paths <- c(
    fact_game = file.path(dir, "fact_game.parquet"),
    fact_team_game = file.path(dir, "fact_team_game.parquet")
  )
  # Track mode needs both files.
  withr::local_envvar(CFB2NFL_REFRESH = NA)
  expect_error(game_facts_asset(paths, games), "not found")
  withr::with_envvar(
    c(CFB2NFL_REFRESH = "true"),
    expect_equal(game_facts_asset(paths, games), paths)
  )
  expect_equal(
    arrow::read_parquet(paths[["fact_game"]]),
    build_fact_game(games)
  )
  expect_equal(
    arrow::read_parquet(paths[["fact_team_game"]]),
    build_fact_team_game(games)
  )
  expect_length(list.files(dir, pattern = "tmp$"), 0L)
  expect_equal(game_facts_asset(paths, games), paths)
  # One missing file is still an error.
  unlink(paths[["fact_team_game"]])
  expect_error(game_facts_asset(paths, games), "not found")
  # The pair's names do not survive a file target: select by file name.
  expect_equal(
    game_fact_path(unname(rev(paths)), "fact_game"),
    paths[["fact_game"]]
  )
  expect_error(game_fact_path(unname(paths), "fact_play"), "Expected one")
})

test_that("games_from_facts feeds the feature builders the old games", {
  skip_without_games()
  games <- load_fixture("games_joined")
  joined <- games_from_facts(
    build_fact_game(games),
    build_fact_team_game(games)
  )
  expect_identical(joined, tibble::as_tibble(games))
  gps <- load_fixture("statistic_player_game")
  args <- list(
    load_fixture("statistic_player_season"),
    load_fixture("fact_membership_season")
  )
  expect_equal(
    do.call(build_player_game, c(list(gps, joined), args)),
    do.call(build_player_game, c(list(gps, games), args))
  )
  expect_equal(
    build_explorer_meta(joined),
    build_explorer_meta(games)
  )
})

test_that("the organization dimension holds every team-game key", {
  skip_without_games()
  org <- load_fixture("dimension_organization")
  team <- load_fixture("fact_team_game")
  expect_true(all(team$organization_key %in% org$organization_key))
})
