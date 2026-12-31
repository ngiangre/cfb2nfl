game_edge <- function() {
  c(
    raw_game_edge(),
    list(teams = raw_game_teams(), nfl_rosters_weekly = raw_game_weekly())
  )
}

edge_place <- function(..., e = raw_membership_edge()) {
  build_dimension_place(
    teams = e$teams,
    roster = e$roster,
    picks = e$picks,
    nfl_clubs = tibble::tibble(
      nfl_team = c("LV", "OAK"),
      city = c("Las Vegas", "Oakland"),
      state = c("NV", "CA")
    ),
    ...
  )
}

place_row <- function(d, type, city, state) {
  d[
    d$place_type == type & d$city == city & d$state == state & !is.na(d$city),
  ]
}

test_that("place_key is unique and non-null, one row per D7 key", {
  d <- edge_place()
  expect_false(anyNA(d$place_key))
  expect_equal(anyDuplicated(d$place_key), 0L)
  key <- paste(d$place_type, d$country, d$state, d$city, d$place_name)
  expect_equal(anyDuplicated(key), 0L)
})

test_that("the same hometown from roster and picks is one row", {
  d <- edge_place()
  expect_equal(nrow(place_row(d, "hometown", "Eugene", "OR")), 1L)
  expect_equal(nrow(place_row(d, "hometown", "Springfield", "MO")), 1L)
})

test_that("a city name in two states is two rows", {
  d <- edge_place()
  sp <- d[d$place_type == "hometown" & d$city == "Springfield", ]
  expect_setequal(sp$state, c("IL", "MO"))
})

test_that("a stadium and its town are two rows linked by located_in_place_key", {
  d <- edge_place()
  sun_bowl <- d[d$place_type == "stadium" & d$place_name == "Sun Bowl", ]
  expect_equal(nrow(sun_bowl), 1L)
  town <- d[d$place_key == sun_bowl$located_in_place_key, ]
  expect_equal(nrow(town), 1L)
  expect_equal(town$city, "El Paso")
  expect_equal(town$place_type, "city")
  expect_true(all(
    d$located_in_place_key[!is.na(d$located_in_place_key)] %in% d$place_key
  ))
})

test_that("conflicting coordinates flag ambiguous_place and are not averaged", {
  d <- edge_place()
  il <- place_row(d, "hometown", "Springfield", "IL")
  mo <- place_row(d, "hometown", "Springfield", "MO")
  expect_true(il$ambiguous_place)
  expect_false(mo$ambiguous_place)
  expect_equal(mo$latitude, 37.2, tolerance = 0.5)
  expect_equal(mo$coordinate_source, "picks")
})

test_that("an unambiguous stadium keeps exact source coordinates", {
  e <- raw_membership_edge()
  e$teams$latitude[1] <- 36.937856999999994
  e$teams$longitude[1] <- -80.014249922080182
  d <- edge_place(e = e)
  stadium <- d[d$place_type == "stadium" & d$place_name == e$teams$venue[1], ]
  expect_identical(stadium$latitude, e$teams$latitude[1])
  expect_identical(stadium$longitude, e$teams$longitude[1])
})

test_that("a hometown with no coordinates keeps NA, never a guess", {
  d <- edge_place()
  eu <- place_row(d, "hometown", "Eugene", "OR")
  expect_true(is.na(eu$latitude))
  expect_true(is.na(eu$coordinate_source))
  expect_false(eu$ambiguous_place)
})

test_that("string coordinates in picks are parsed to numbers", {
  e <- raw_membership_edge()
  e$picks$hometownInfo_latitude <- as.character(e$picks$hometownInfo_latitude)
  e$picks$hometownInfo_longitude <- as.character(e$picks$hometownInfo_longitude)
  d <- edge_place(e = e)
  expect_type(d$latitude, "double")
  expect_type(d$longitude, "double")
  expect_false(is.na(place_row(d, "hometown", "Springfield", "MO")$latitude))
})

test_that("NFL club cities are included, one key per city", {
  d <- edge_place()
  expect_equal(nrow(place_row(d, "city", "Las Vegas", "NV")), 1L)
  expect_equal(nrow(place_row(d, "city", "Oakland", "CA")), 1L)
})

test_that("empty and 'NA' strings are null, not a place", {
  e <- raw_membership_edge()
  e$roster$home_city[1] <- ""
  e$roster$home_city[2] <- "NA"
  e$picks$hometownInfo_city[4] <- " "
  d <- edge_place(e = e)
  expect_false(any(d$city %in% c("", "NA", " "), na.rm = TRUE))
  expect_false(any(d$place_name %in% c("", "NA", " "), na.rm = TRUE))
})

test_that("contract_dimension_place passes on the edge world and catches faults", {
  passes <- \(x) {
    pointblank::all_passed(contract_dimension_place(x, stop_on_fail = FALSE))
  }
  d <- edge_place()
  expect_true(passes(d))
  bad <- d
  bad$place_key[2] <- bad$place_key[1]
  expect_false(passes(bad))
  bad <- d
  bad$latitude[1] <- 123
  expect_false(passes(bad))
  bad <- d
  bad$located_in_place_key[1] <- "no-such-key"
  expect_false(passes(bad))
  expect_error(contract_dimension_place(bad), "data contract failed")
})

# ---- Task 3: organizations -------------------------------------------------

edge_organization <- function(e = raw_membership_edge()) {
  build_dimension_organization(
    teams = e$teams,
    conference_tiers = e$conference_tiers,
    place = edge_place(e = e)
  )
}

test_that("nfl_club_crosswalk is a static one-row-per-abbreviation table", {
  x <- nfl_club_crosswalk()
  expect_true(all(
    c(
      "nfl_abbreviation",
      "current_abbreviation",
      "club_name",
      "city",
      "state"
    ) %in%
      names(x)
  ))
  expect_equal(anyDuplicated(x$nfl_abbreviation), 0L)
  expect_true(all(x$current_abbreviation %in% x$nfl_abbreviation))
  expect_equal(sum(x$nfl_abbreviation == x$current_abbreviation), 32L)
  # Relocations keep their own city but share the club's current identity.
  expect_equal(x$current_abbreviation[x$nfl_abbreviation == "OAK"], "LV")
  expect_equal(x$city[x$nfl_abbreviation == "OAK"], "Oakland")
  expect_equal(x$city[x$nfl_abbreviation == "LV"], "Las Vegas")
})

test_that("the crosswalk feeds build_dimension_place as nfl_clubs", {
  e <- raw_membership_edge()
  d <- build_dimension_place(
    e$teams,
    e$roster,
    e$picks,
    nfl_clubs = nfl_club_crosswalk()
  )
  expect_true(all(
    c("Oakland", "Las Vegas") %in% d$city[d$place_type == "city"]
  ))
  expect_true(all(pointblank::all_passed(contract_dimension_place(
    d,
    stop_on_fail = FALSE
  ))))
})

test_that("split_school_names splits ';' strings and trims", {
  expect_equal(
    split_school_names(c(
      "Oregon; UTEP",
      "Miami",
      NA,
      "",
      " Old Dominion ;Penn State"
    )),
    list(
      c("Oregon", "UTEP"),
      "Miami",
      character(),
      character(),
      c("Old Dominion", "Penn State")
    )
  )
})

test_that("every teams row is one college program organization", {
  e <- raw_membership_edge()
  org <- edge_organization(e)
  programs <- org[org$organization_type == "college_program", ]
  expect_equal(nrow(programs), nrow(e$teams))
  expect_setequal(programs$organization_name, e$teams$team)
  expect_equal(anyDuplicated(org$organization_key), 0L)
  expect_setequal(
    programs$college_football_data_team_number,
    as.character(e$teams$team_id)
  )
})

test_that("conferences are organizations, one per name, from tiers and teams", {
  org <- edge_organization()
  conf <- org[org$organization_type == "conference", ]
  expect_true(all(c("Pac-12", "Big Ten") %in% conf$organization_name))
  expect_equal(anyDuplicated(conf$organization_name), 0L)
})

test_that("program venue and home town point at place rows", {
  e <- raw_membership_edge()
  org <- edge_organization(e)
  place <- edge_place(e = e)
  utep <- org[org$organization_name == "UTEP", ]
  expect_equal(
    place$place_name[place$place_key == utep$venue_place_key],
    "Sun Bowl"
  )
  expect_equal(
    place$city[place$place_key == utep$home_place_key],
    "El Paso"
  )
})

test_that("organization_key_for resolves exact names, then the crosswalk", {
  org <- edge_organization()
  key <- \(x) organization_key_for(x, org, "college_program")
  expect_equal(
    key("Oregon"),
    org$organization_key[org$organization_name == "Oregon"]
  )
  expect_equal(key("Texas-El Paso"), key("UTEP"))
  expect_equal(key("Miami (FL)"), key("Miami"))
  expect_false(is.na(key("UTEP")))
  expect_false(identical(key("Miami"), key("Oregon")))
})

test_that("organization_key_for returns NA, never a guess", {
  org <- edge_organization()
  key <- \(x) organization_key_for(x, org, "college_program")
  expect_equal(key(c("Prairie College", NA, "", "NA")), rep(NA_character_, 4))
  # A multi-school string is not one organization.
  expect_true(is.na(key("Oregon; UTEP")))
})

test_that("NFL club abbreviations resolve and a relocation is one key", {
  org <- edge_organization()
  key <- \(x) organization_key_for(x, org, "national_football_league_club")
  expect_false(is.na(key("LV")))
  expect_equal(key("OAK"), key("LV"))
  expect_equal(key("SD"), key("LAC"))
  expect_true(is.na(key("XXX")))
  clubs <- org[org$organization_type == "national_football_league_club", ]
  expect_equal(nrow(clubs), 32L)
})

test_that("organization_coverage counts unresolved strings per source", {
  org <- edge_organization()
  e <- raw_membership_edge()
  cov <- organization_coverage(
    org,
    list(
      roster = list(strings = e$roster$team, type = "college_program"),
      nfl_rosters = list(
        strings = c("LV", "OAK", "XXX"),
        type = "national_football_league_club"
      ),
      college = list(
        strings = c("Oregon; UTEP", "Prairie College", "Miami (FL)"),
        type = "college_program",
        split = TRUE
      )
    )
  )
  expect_equal(cov$source, c("roster", "nfl_rosters", "college"))
  expect_equal(cov$unresolved_strings, c(0L, 1L, 1L))
  expect_equal(cov$distinct_strings, c(length(unique(e$roster$team)), 3L, 4L))
})

test_that("contract_dimension_organization passes, reports, and catches faults", {
  e <- raw_membership_edge()
  org <- edge_organization(e)
  place <- edge_place(e = e)
  passes <- \(x, ...) {
    pointblank::all_passed(contract_dimension_organization(
      x,
      place = place,
      stop_on_fail = FALSE,
      ...
    ))
  }
  expect_true(passes(org))
  bad <- org
  bad$organization_key[2] <- bad$organization_key[1]
  expect_false(passes(bad))
  bad <- org
  bad$venue_place_key[bad$organization_name == "UTEP"] <- "no-such-place"
  expect_false(passes(bad))
  bad <- org
  bad$current_conference_organization_key[
    bad$organization_name == "Oregon"
  ] <- "no-such-org"
  expect_false(passes(bad))
})

# --- dimension_season ------------------------------------------------------

season_fixture <- function(as_of = as.Date("2026-12-09")) {
  build_dimension_season(
    college_seasons = 2024:2026,
    national_football_league_seasons = 2025:2026,
    games = raw_games(),
    nfl_rosters_weekly = raw_weekly(2026L, 1:2, "REG", "KC"),
    as_of = as_of
  )
}

test_that("dimension_season has one season row per league and season", {
  out <- season_fixture()
  seasons <- out[is.na(out$week), ]
  expect_equal(
    paste(seasons$league, seasons$season),
    c(
      paste("college", 2024:2026),
      paste("national_football_league", 2025:2026)
    )
  )
  expect_false(
    anyDuplicated(out[c("league", "season", "season_type", "week")]) > 0
  )
  expect_equal(unique(seasons$season_type), "not_applicable")
})

test_that("week rows exist only where a source has weeks", {
  out <- season_fixture()
  weeks <- out[!is.na(out$week), ]
  games <- raw_games()
  expected_college <- unique(paste(
    "college",
    games$season,
    games$seasonType,
    games$week
  ))
  expect_setequal(
    paste(weeks$league, weeks$season, weeks$season_type, weeks$week)[
      weeks$league == "college"
    ],
    expected_college
  )
  expect_equal(
    paste(weeks$league, weeks$season, weeks$season_type, weeks$week)[
      weeks$league != "college"
    ],
    paste("national_football_league 2026 regular", 1:2)
  )
  # 2024 is a listed season with no games, so it has no week rows.
  expect_false(any(weeks$league == "college" & weeks$season == 2024))
})

test_that("regular and postseason weeks with one number are two rows", {
  e <- game_edge()
  out <- build_dimension_season(
    college_seasons = 2025:2026,
    national_football_league_seasons = 2025L,
    games = e$games,
    nfl_rosters_weekly = e$nfl_rosters_weekly,
    as_of = as.Date("2026-12-09")
  )
  college_2025 <- out[out$league == "college" & out$season == 2025L, ]
  expect_equal(
    paste(college_2025$season_type, college_2025$week),
    c("regular 1", "regular 2", "postseason 1", "not_applicable NA")
  )
  # fact_game (season_type) gives the same dimension as cleaned games.
  expect_identical(
    build_dimension_season(
      2025:2026,
      2025L,
      build_fact_game(e$games),
      e$nfl_rosters_weekly,
      as_of = as.Date("2026-12-09")
    ),
    out
  )
})

test_that("NFL game types map to regular and postseason, all five codes", {
  e <- game_edge()
  out <- build_dimension_season(
    college_seasons = integer(),
    national_football_league_seasons = 2025L,
    games = e$games[0, ],
    nfl_rosters_weekly = e$nfl_rosters_weekly,
    as_of = as.Date("2026-12-09")
  )
  nfl <- out[out$league == "national_football_league" & !is.na(out$week), ]
  expect_equal(nfl$week, c(1L, 19L, 20L, 21L, 22L))
  expect_equal(
    nfl$season_type,
    c("regular", rep("postseason", 4))
  )
  expect_equal(
    nfl_season_type(c("REG", "WC", "DIV", "CON", "SB", "PRE", NA)),
    c("regular", rep("postseason", 4), NA, NA)
  )
})

test_that("an unknown season or game type stops the build", {
  e <- game_edge()
  weekly <- e$nfl_rosters_weekly
  weekly$game_type[1] <- "PRE"
  expect_error(
    build_dimension_season(2025L, 2025L, e$games, weekly),
    "season type"
  )
  games <- e$games
  games$seasonType[1] <- "spring_regular"
  expect_error(
    build_dimension_season(2025L, 2025L, games, e$nfl_rosters_weekly),
    "season type"
  )
})

test_that("is_current and is_completed agree with R/seasons.R", {
  out <- season_fixture()
  college <- out[out$league == "college" & is.na(out$week), ]
  as_of <- as.Date("2026-12-09")
  expect_equal(
    college$is_current,
    college$season == current_season(as_of)
  )
  expect_equal(
    college$is_completed,
    college$season <= last_complete_cfb_season(as_of)
  )
  # Before March 1 the prior season is still settling.
  early <- season_fixture(as.Date("2026-02-15"))
  early <- early[early$league == "college" & is.na(early$week), ]
  expect_equal(early$is_completed, early$season <= 2024L)
})

test_that("week rows inherit their season's flags", {
  out <- season_fixture()
  weeks <- out[!is.na(out$week), ]
  seasons <- out[is.na(out$week), ]
  m <- merge(weeks, seasons, by = c("league", "season"), suffixes = c("", ".s"))
  expect_equal(m$is_current, m$is_current.s)
  expect_equal(m$is_completed, m$is_completed.s)
})

test_that("seasons seen only in games or weekly rosters are still added", {
  out <- build_dimension_season(
    college_seasons = 2026L,
    national_football_league_seasons = integer(),
    games = raw_games(),
    nfl_rosters_weekly = raw_weekly(2026L, 1:2, "REG", "KC"),
    as_of = as.Date("2026-12-09")
  )
  expect_true(all(c(2025L, 2026L) %in% out$season[out$league == "college"]))
  expect_true(2026L %in% out$season[out$league == "national_football_league"])
})

test_that("contract_dimension_season passes, then fails on a missing season", {
  out <- season_fixture()
  expect_no_error(contract_dimension_season(
    out,
    required = list(
      college = 2024:2026,
      national_football_league = 2025:2026
    )
  ))
  expect_error(
    contract_dimension_season(out, required = list(college = 2023:2026)),
    class = "rlang_error"
  )
  dup <- rbind(out, out[1, ])
  expect_error(contract_dimension_season(dup), class = "rlang_error")
})

test_that("contract_dimension_season enforces the season-type vocabulary", {
  out <- season_fixture()
  ok <- \(x) {
    pointblank::all_passed(contract_dimension_season(x, stop_on_fail = FALSE))
  }
  bad <- out
  bad$season_type[!is.na(bad$week)][1] <- "not_applicable"
  expect_false(ok(bad))
  bad <- out
  bad$season_type[is.na(bad$week)][1] <- "regular"
  expect_false(ok(bad))
  bad <- out
  bad$season_type[1] <- "spring"
  expect_false(ok(bad))
  # The same week in two season types is two keys, not a duplicate.
  both <- rbind(
    out,
    transform(
      out[out$league == "college" & out$season == 2026L & !is.na(out$week), ][
        1,
      ],
      season_type = "postseason"
    )
  )
  expect_true(ok(both))
})

# --- game-only organizations (decision 0066) -------------------------------

game_only_fixture <- function(e = game_edge()) {
  m <- raw_membership_edge()
  place <- build_dimension_place(e$teams, m$roster, m$picks)
  list(
    e = e,
    place = place,
    base = build_dimension_organization(
      e$teams,
      tibble::tibble(conference = character()),
      place
    ),
    org = build_dimension_organization(
      e$teams,
      tibble::tibble(conference = character()),
      place,
      fact_team_game = build_fact_team_game(e$games)
    )
  )
}

test_that("a game-only CFBD team id becomes one flagged program row", {
  fx <- game_only_fixture()
  only <- fx$org[fx$org$game_only, ]
  expect_setequal(
    only$organization_key,
    c("college_program|7002", "college_program|9901")
  )
  expect_true(all(only$organization_type == "college_program"))
  expect_equal(
    only$organization_name[only$organization_key == "college_program|9901"],
    "Prairie Tech"
  )
  expect_equal(
    only$college_football_data_team_number,
    sub("college_program[|]", "", only$organization_key)
  )
  expect_false(any(fx$org$game_only[
    !fx$org$organization_key %in% only$organization_key
  ]))
  expect_equal(anyDuplicated(fx$org$organization_key), 0L)
})

test_that("game-only rows leave every teams-based row unchanged", {
  fx <- game_only_fixture()
  kept <- fx$org[!fx$org$game_only, ]
  expect_identical(kept, fx$base)
  # A teams id seen in games is enriched, never given a second key.
  expect_equal(sum(fx$org$organization_key == "college_program|7001"), 1L)
})

test_that("a game-only namesake never changes name resolution", {
  fx <- game_only_fixture()
  key <- \(x, org) organization_key_for(x, org, "college_program")
  names <- c("Harbor State", "Lakeview", "Pine Ridge", "Prairie Tech")
  expect_identical(key(names, fx$org), key(names, fx$base))
  # Harbor State stays 7001, never the game-only 7002 or NA (ambiguous).
  expect_equal(key("Harbor State", fx$org), "college_program|7001")
  expect_true(is.na(key("Prairie Tech", fx$org)))
})

test_that("existing name resolution is unchanged on the membership edge world", {
  e <- raw_membership_edge()
  place <- edge_place(e = e)
  base <- build_dimension_organization(e$teams, e$conference_tiers, place)
  # A game-only program named like a teams program (the Charlotte pattern).
  team_game <- tibble::tibble(
    game_identifier = 1L,
    side = c("home", "away"),
    organization_key = c("college_program|2638", "college_program|424242"),
    recorded_team_name = c("UTEP", "UTEP")
  )
  org <- build_dimension_organization(
    e$teams,
    e$conference_tiers,
    place,
    fact_team_game = team_game
  )
  strings <- c(e$roster$team, "Texas-El Paso", "Miami (FL)", "Prairie College")
  expect_identical(
    organization_key_for(strings, org, "college_program"),
    organization_key_for(strings, base, "college_program")
  )
  expect_equal(nrow(org), nrow(base) + 1L)
})

test_that("the most often recorded name names a game-only program", {
  team_game <- tibble::tibble(
    organization_key = "college_program|9901",
    recorded_team_name = c("Prairie Tech", "Prairie Tech", "Prairie Inst")
  )
  e <- game_edge()
  org <- build_dimension_organization(
    e$teams,
    tibble::tibble(conference = character()),
    game_only_fixture(e)$place,
    fact_team_game = as_lazy(team_game)
  )
  expect_equal(
    org$organization_name[org$organization_key == "college_program|9901"],
    "Prairie Tech"
  )
})

test_that("contract_dimension_organization checks the game_only flag", {
  fx <- game_only_fixture()
  ok <- \(x) {
    pointblank::all_passed(contract_dimension_organization(
      x,
      fx$place,
      stop_on_fail = FALSE
    ))
  }
  expect_true(ok(fx$org))
  bad <- fx$org
  bad$game_only[bad$organization_type == "national_football_league_club"][
    1
  ] <- TRUE
  expect_false(ok(bad))
  bad <- fx$org
  bad$game_only[1] <- NA
  expect_false(ok(bad))
})

# --- fact_organization_membership ------------------------------------------

stat_rows <- function(team, conference, season) {
  tibble::tibble(
    season = as.integer(season),
    recorded_team_name = team,
    recorded_conference = conference
  )
}

membership_fixture <- function(player_stats, coaches = NULL, tiers = NULL) {
  e <- raw_membership_edge()
  tiers <- tiers %||% e$conference_tiers
  place <- build_dimension_place(e$teams, e$roster, e$picks)
  organization <- build_dimension_organization(e$teams, tiers, place)
  fact <- build_fact_organization_membership(
    organization = organization,
    conference_tiers = tiers,
    coaches = coaches %||% e$coaches,
    statistic_player_season = player_stats
  )
  list(fact = fact, organization = organization)
}

test_that("membership has one row per program and season, with tier spelled out", {
  stats <- dplyr::bind_rows(
    stat_rows("Oregon", "Pac-12", 2022:2023),
    stat_rows("Oregon", "Big Ten", 2024:2025)
  )
  out <- membership_fixture(stats)$fact
  oregon <- out[out$organization_key == "college_program|2483", ]
  expect_equal(oregon$season, 2022:2025)
  expect_equal(
    oregon$conference_organization_key,
    c(rep("conference|Pac-12", 2), rep("conference|Big Ten", 2))
  )
  expect_equal(oregon$tier, c(3L, 3L, 3L, 3L))
  expect_equal(oregon$tier_label[1], "power")
  expect_false(anyDuplicated(out[c("organization_key", "season")]) > 0)
  expect_true(all(
    out$tier_label %in%
      c(
        "power",
        "group_of_five",
        "football_championship_subdivision_and_below"
      )
  ))
})

test_that("tiers equal conference_tiers for every program-season (Pac-12 collapse)", {
  e <- raw_membership_edge()
  stats <- dplyr::bind_rows(
    stat_rows("Oregon", "Pac-12", 2022:2025)
  )
  out <- membership_fixture(stats)$fact
  expect_equal(out$tier, c(3L, 3L, 1L, 1L))
  expect_equal(out$tier_label[3], "football_championship_subdivision_and_below")
  joined <- merge(
    transform(
      out,
      conference = sub("^conference\\|", "", conference_organization_key)
    ),
    e$conference_tiers,
    by = c("season", "conference"),
    suffixes = c("", ".source")
  )
  expect_equal(nrow(joined), nrow(out))
  expect_equal(joined$tier, joined$tier.source)
})

test_that("the statistic table wins a disagreement, and the row says so", {
  stats <- stat_rows("Oregon", "Pac-12", 2022:2025)
  # Coaches say Big Ten in 2024-2025, player_stats say Pac-12.
  out <- membership_fixture(stats)$fact
  late <- out[out$season >= 2024, ]
  expect_equal(late$conference_organization_key, rep("conference|Pac-12", 2))
  expect_true(all(late$conference_source == "player_stats"))
  expect_true(all(late$source_disagreement))
  expect_false(any(out$source_disagreement[out$season < 2024]))
})

test_that("coaches fill program-seasons with no stat line", {
  stats <- stat_rows("Oregon", "Pac-12", 2022:2023)
  out <- membership_fixture(stats)$fact
  filled <- out[out$season >= 2024, ]
  expect_equal(filled$conference_organization_key, rep("conference|Big Ten", 2))
  expect_true(all(filled$conference_source == "coaches"))
  expect_false(any(filled$source_disagreement))
})

test_that("a conference that left FBS keeps its earlier rows", {
  e <- raw_membership_edge()
  tiers <- dplyr::bind_rows(
    e$conference_tiers,
    tibble::tibble(
      season = 2012:2013,
      conference = "Conference USA",
      tier = c(2L, 1L),
      tier_label = c("Group of 5", "FCS and below")
    )
  )
  stats <- stat_rows("UTEP", "Conference USA", 2012:2013)
  out <- membership_fixture(stats, tiers = tiers)$fact
  utep <- out[out$organization_key == "college_program|2638", ]
  expect_equal(utep$season, 2012:2013)
  expect_equal(
    utep$tier_label,
    c("group_of_five", "football_championship_subdivision_and_below")
  )
})

test_that("seasons before the first conference_tiers season are not kept", {
  coaches <- raw_membership_edge()$coaches
  coaches$season[1] <- 1950L
  out <- membership_fixture(
    stat_rows("Oregon", "Pac-12", 2022:2025),
    coaches = coaches
  )$fact
  expect_equal(min(out$season), 2022L)
  expect_false(is.na(out$tier) |> any())
})

test_that("unresolved schools and conferences are reported, never silently dropped", {
  stats <- dplyr::bind_rows(
    stat_rows("Oregon", "Pac-12", 2022L),
    stat_rows("Nowhere State", "Pac-12", 2022L),
    stat_rows("Oregon", "Mystery League", 2023L)
  )
  out <- membership_fixture(stats)$fact
  unresolved <- attr(out, "unresolved")
  expect_s3_class(unresolved, "data.frame")
  expect_true("Nowhere State" %in% unresolved$name)
  expect_true("Mystery League" %in% unresolved$name)
  expect_true(all(c("source", "name", "season") %in% names(unresolved)))
  expect_false(any(grepl("Nowhere|Mystery", out$organization_key)))
})

test_that("contract_fact_organization_membership checks keys, links and tier coverage", {
  stats <- stat_rows("Oregon", "Pac-12", 2022:2025)
  fx <- membership_fixture(stats)
  expect_no_error(contract_fact_organization_membership(
    fx$fact,
    fx$organization,
    last_season = 2025L
  ))
  dup <- rbind(fx$fact, fx$fact[1, ])
  expect_error(
    contract_fact_organization_membership(dup, fx$organization, 2025L),
    class = "rlang_error"
  )
  dangling <- fx$fact
  dangling$conference_organization_key[1] <- "conference|Nope"
  expect_error(
    contract_fact_organization_membership(dangling, fx$organization, 2025L),
    class = "rlang_error"
  )
  # Every season through the last completed one must be present.
  expect_error(
    contract_fact_organization_membership(fx$fact, fx$organization, 2026L),
    class = "rlang_error"
  )
})

test_that("team_display rebuilds the legacy teams shape from the dimensions", {
  m <- raw_membership_edge()
  teams <- m$teams
  place <- build_dimension_place(teams, m$roster, m$picks)
  org <- build_dimension_organization(teams, m$conference_tiers, place)
  db <- withr::local_tempfile(fileext = ".duckdb")
  build_duckdb(list(dimension_organization = org, dimension_place = place), db)
  con <- DBI::dbConnect(duckdb::duckdb(), db, read_only = TRUE)
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  display <- team_display(con)
  expect_setequal(
    names(display),
    c(
      "team",
      "team_id",
      "mascot",
      "abbreviation",
      "conference",
      "classification",
      "color",
      "alt_color",
      "logo_light",
      "logo_dark",
      "venue",
      "city",
      "state",
      "latitude",
      "longitude"
    )
  )
  joined <- dplyr::arrange(
    dplyr::left_join(display, teams, by = "team"),
    .data$team
  )
  expect_equal(joined$color.x, joined$color.y)
  expect_equal(joined$venue.x, joined$venue.y)
  expect_equal(joined$conference.x, joined$conference.y)
  expect_equal(joined$latitude.x, joined$latitude.y)
})

test_that("build_dimension_organization keeps its columns on zero rows", {
  e <- raw_membership_edge()
  place <- edge_place(e = e)
  full <- build_dimension_organization(e$teams, e$conference_tiers, place)
  empty <- build_dimension_organization(
    e$teams[0, ],
    e$conference_tiers[0, ],
    place[0, ],
    nfl_clubs = nfl_club_crosswalk()[0, ]
  )
  expect_identical(nrow(empty), 0L)
  expect_identical(names(empty), names(full))
})

test_that("organization_coverage keeps its columns on zero rows", {
  org <- edge_organization()
  sources <- list(
    nfl_rosters = list(
      strings = c("LV", "OAK", "XXX"),
      type = "national_football_league_club"
    )
  )
  empty_sources <- list(
    nfl_rosters = list(
      strings = character(),
      type = "national_football_league_club"
    )
  )
  full <- organization_coverage(org, sources)
  empty <- organization_coverage(org[0, ], empty_sources)
  expect_identical(names(empty), names(full))
  expect_true(all(empty$distinct_strings == 0L))
})
