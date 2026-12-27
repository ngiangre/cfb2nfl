# Cleaning: standardize schemas and coerce join keys onto the shared athlete-id
# namespace (decision 0003). Cleaning never mutates raw inputs; it returns new
# tibbles. Keep transformations minimal and legible so the audit layer
# (decision 0005) can attribute every row change.

#' Clean a source from its dictionary
#'
#' Builds the cleaned table of a source spec from its dictionary
#' (`inst/dict/<dict>.yml`): one output column per dictionary column, in
#' dictionary order, cast to the column's `type`. A column reads the raw column
#' of the same name unless it names another in `from` (`nfl_team` reads `team`);
#' `constant: true` fills the column with `TRUE` (`picks.drafted`). Raw columns
#' the dictionary does not list are dropped, so an unexpected raw column cannot
#' reach the published parquet. Extra attributes on `data` (nflverse's pull
#' timestamp and type) carry over. A source whose spec names a `clean_hook` is
#' cleaned by that function instead.
#'
#' @param data The raw source tibble.
#' @param spec A source spec from [source_specs()].
#' @param dict_dir The dictionary directory. Defaults to `inst/dict`.
#'
#' @return A tibble with the dictionary's columns, same rows as `data`.
#'   Aborts when a raw column the dictionary needs is missing.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   season = 2024,
#'   playerId = 201,
#'   player = "Cole Dupree",
#'   position = "LB",
#'   team = "LSU",
#'   conference = "SEC",
#'   category = "defensive",
#'   statType = "TOT",
#'   stat = "88",
#'   extra = "dropped"
#' )
#' clean_source(raw, source_specs()[["player_stats"]])
#' }
clean_source <- function(data, spec, dict_dir = app_sys("dict")) {
  if (!is.null(spec$clean_hook)) {
    return(match.fun(spec$clean_hook)(data))
  }
  cols <- read_dict(spec$dict, dict_dir)$columns
  casters <- list(
    int32 = as.integer,
    double = as.double,
    string = as.character,
    logical = as.logical
  )
  out <- lapply(cols, \(col) {
    cast <- casters[[col$type]]
    if (is.null(cast)) {
      cli::cli_abort("Dictionary type {.val {col$type}} has no cast.")
    }
    if (isTRUE(col$constant)) {
      return(cast(rep(TRUE, nrow(data))))
    }
    from <- col$from %||% col$name
    if (!from %in% names(data)) {
      cli::cli_abort(
        "Raw {.field {spec$name}} lacks column {.field {from}} (for {.field {col$name}})."
      )
    }
    cast(data[[from]])
  })
  names(out) <- vapply(cols, \(col) col$name, character(1))
  out <- tibble::as_tibble(out)
  # nflverse stamps its pulls (timestamp, type); the published parquet keeps
  # them as schema metadata, as the hand-written cleaners did.
  extra <- attributes(data)
  extra <- extra[setdiff(names(extra), c("names", "row.names", "class"))]
  attributes(out)[names(extra)] <- extra
  out
}

#' Clean draft picks
#'
#' Coerces the (int) `collegeAthleteId` to a string `playerId` so picks join
#' directly to `player_stats.playerId` / `roster.id` (decision 0003). Retains
#' the original id for QA.
#'
#' @param picks Raw picks tibble from [ingest_picks()].
#'
#' @return `picks` with the same rows plus `playerId` (text; `NA` where
#'   `collegeAthleteId` is missing) and `drafted = TRUE`. Grain: one row per
#'   pick, key `year`, `round`, `pick`; `playerId` is not unique (ids are
#'   reused across eras, decision 0022).
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   collegeAthleteId = c(101L, 101L),
#'   collegeId = c(333L, 2L),
#'   nflTeamId = c(12L, 2L),
#'   nflAthleteId = c(4430101L, 3101987L),
#'   collegeTeam = c("Alabama", "Auburn"),
#'   collegeConference = c("SEC", "SEC"),
#'   nflTeam = c("Kansas City", "Buffalo"),
#'   year = c(2026L, 1985L),
#'   overall = c(40L, 87L),
#'   round = c(2L, 4L),
#'   pick = c(8L, 3L),
#'   name = c("Avery Brooks", "Lionel Watts"),
#'   position = c("Running Back", "Linebacker"),
#'   height = c(71L, 74L),
#'   weight = c(215L, 230L),
#'   preDraftRanking = c(52L, NA),
#'   preDraftPositionRanking = c(4L, NA),
#'   preDraftGrade = c(78L, NA),
#'   hometownInfo_city = c("Mobile", "Opelika"),
#'   hometownInfo_state = c("AL", "AL"),
#'   hometownInfo_country = c("USA", "USA"),
#'   hometownInfo_latitude = c(30.695, 32.645),
#'   hometownInfo_longitude = c(-88.04, -85.378),
#'   hometownInfo_countyFips = c("01097", "01081")
#' )
#' clean_picks(raw)[c("collegeAthleteId", "playerId", "year", "name", "drafted")]
#' }
clean_picks <- function(picks) {
  picks |>
    dplyr::mutate(
      playerId = dplyr::if_else(
        is.na(.data$collegeAthleteId),
        NA_character_,
        as.character(.data$collegeAthleteId)
      ),
      drafted = TRUE
    )
}

#' Clean player season stats
#'
#' Ensures key column types on the long player-season stats. Stays long; the
#' pivot to position-relevant features happens in the features stage.
#'
#' @param player_stats Raw long stats tibble from [ingest_player_stats()].
#'
#' @return `player_stats` with the same rows, `playerId` as text and `season`
#'   as integer. Long grain: one row per player-season-category-statType.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' player_stats_raw <- tibble::tibble(
#'   season = 2022:2025,
#'   playerId = c("201", "201", "201", "201"),
#'   player = c("Cole Dupree", "Cole Dupree", "Cole Dupree", "Cole Dupree"),
#'   position = c("LB", "LB", "LB", "LB"),
#'   team = c("Troy", "Troy", "LSU", "LSU"),
#'   conference = c("Sun Belt", "Sun Belt", "SEC", "SEC"),
#'   category = c("defensive", "defensive", "defensive", "defensive"),
#'   statType = c("TOT", "TOT", "TOT", "TOT"),
#'   stat = c("38", "71", "64", "88")
#' )
#' stats <- clean_player_stats(player_stats_raw)
#' dplyr::filter(stats, playerId == "201")
#' }
clean_player_stats <- function(player_stats) {
  player_stats |>
    dplyr::mutate(
      playerId = as.character(.data$playerId),
      season = as.integer(.data$season)
    )
}

#' Clean coaches
#'
#' Renames the unnested `seasons_*` columns to a tidy head-coach-season schema
#' and builds the `(school, season)` key used to join coaches to player-seasons.
#'
#' @param coaches Raw coaches tibble from [ingest_coaches()].
#'
#' @return A tibble, one row per head-coach-season (same rows as `coaches`),
#'   with `coach_id`, `coach_name`, `school`, `conference`, `season` and the
#'   record and SP+ columns. Join key `(school, season)`, not unique when a
#'   school changed coaches mid-season.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' coaches_raw <- tibble::tibble(
#'   id = c(1L, 1L, 2L, 2L),
#'   firstName = c("Nick", "Nick", "Kalen", "Kalen"),
#'   lastName = c("Saban", "Saban", "DeBoer", "DeBoer"),
#'   seasons_school = c("Alabama", "Alabama", "Alabama", "Alabama"),
#'   seasons_conference = c("SEC", "SEC", "SEC", "SEC"),
#'   seasons_year = 2022:2025,
#'   seasons_games = c(13L, 13L, 13L, 13L),
#'   seasons_wins = c(11L, 12L, 9L, 10L),
#'   seasons_losses = c(2L, 1L, 4L, 3L),
#'   seasons_srs = c(25.1, 22.4, 18.9, 21),
#'   seasons_spOverall = c(21.5, 19.8, 17.2, 19.4),
#'   seasons_spOffense = c(28.3, 25, 20.1, 24.6),
#'   seasons_spDefense = c(14.7, 14.6, 14.3, 14.2)
#' )
#' coaches <- clean_coaches(coaches_raw)
#' dplyr::filter(coaches, school == "Alabama")
#' }
clean_coaches <- function(coaches) {
  coaches |>
    dplyr::transmute(
      coach_id = .data$id,
      coach_name = paste(.data$firstName, .data$lastName),
      school = .data$seasons_school,
      conference = .data$seasons_conference,
      season = as.integer(.data$seasons_year),
      games = .data$seasons_games,
      wins = .data$seasons_wins,
      losses = .data$seasons_losses,
      srs = .data$seasons_srs,
      sp_overall = .data$seasons_spOverall,
      sp_offense = .data$seasons_spOffense,
      sp_defense = .data$seasons_spDefense
    )
}

#' Clean team metadata
#'
#' Standardizes the `/teams` dimension for a **name join** on `team` (= CFBD
#' `school`), which is the same namespace as `player_stats.team` and the coach
#' join (decision 0008). The key cleaning step is **deduping to one row per
#' school**: `/teams` contains duplicate school names (a real program plus a
#' phantom row with `NA` classification and no logos); a naive join would fan
#' out. We keep the row with a real `classification`, then the one that has a
#' logo, dropping the phantom. Logo URLs were flattened at ingest; a handful of
#' small programs carry no logo and are left `NA` (placeholder at display time).
#' The home-venue `latitude`/`longitude` place a program on a map; nearly every
#' FBS and FCS program has one, most lower-division and phantom rows do not.
#'
#' @param teams Raw teams tibble from [ingest_teams()] (already flat).
#'
#' @return A tibble, one row per program keyed by `team` (the CFBD school
#'   name), with ids, colors, logo URLs and home-venue location. Fewer rows
#'   than `teams` when it repeats a school.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   id = c(2653L, 99999L),
#'   school = c("Troy", "Troy"),
#'   mascot = c("Trojans", NA),
#'   abbreviation = c("TROY", NA),
#'   conference = c("Sun Belt", NA),
#'   classification = c("fbs", NA),
#'   color = c("#8a2432", NA),
#'   alternateColor = c("#c0c0c0", NA),
#'   logo_light = c("https://a.espncdn.com/i/teamlogos/ncaa/500/2653.png", NA),
#'   logo_dark = c("https://a.espncdn.com/i/teamlogos/ncaa/500-dark/2653.png", NA),
#'   venue = c("Veterans Memorial Stadium", NA),
#'   city = c("Troy", NA),
#'   state = c("AL", NA),
#'   latitude = c(31.801, NA),
#'   longitude = c(-85.952, NA)
#' ) # Troy appears twice: once as a phantom row
#' raw[c("school", "classification", "logo_light")]
#' clean_teams(raw)[c("team", "classification", "color", "latitude")]
#' }
clean_teams <- function(teams) {
  teams |>
    # Prefer the real program (non-NA classification), then the row with a logo.
    dplyr::arrange(
      .data$school,
      is.na(.data$classification),
      is.na(.data$logo_light)
    ) |>
    dplyr::distinct(.data$school, .keep_all = TRUE) |>
    dplyr::transmute(
      team = .data$school,
      team_id = .data$id,
      mascot = .data$mascot,
      abbreviation = .data$abbreviation,
      conference = .data$conference,
      classification = .data$classification,
      color = .data$color,
      alt_color = .data$alternateColor,
      logo_light = .data$logo_light,
      logo_dark = .data$logo_dark,
      venue = .data$venue,
      city = .data$city,
      state = .data$state,
      latitude = .data$latitude,
      longitude = .data$longitude
    )
}

#' Clean rosters
#'
#' Standardizes roster physicals to the athlete-id key. Column names may vary by
#' CFBD version; this selects defensively via [dplyr::any_of()].
#'
#' A listed `weight` outside the plausible 100-500 lb range is an impossible
#' value — `0` is a missing-data placeholder in `/roster`, and other out-of-range
#' entries (e.g. `23`) are data-entry errors — so all are coerced to `NA`
#' (decision 0009 Outcome; matches the roster contract's 100-500 lb range).
#'
#' @param roster Raw roster tibble from [ingest_roster()].
#'
#' @return A tibble, one row per player-season (same rows as `roster`), keyed
#'   by text `playerId` and integer `season`, with names, `team`, `position`,
#'   physicals, `jersey`, `class_year` and hometown. Out-of-range weight,
#'   height, jersey and class year become `NA`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   id = c(102L, 102L, 102L),
#'   firstName = c("Marcus", "Marcus", "Marcus"),
#'   lastName = c("Lee", "Lee", "Lee"),
#'   team = c("Alabama", "Alabama", "Alabama"),
#'   position = c("QB", "QB", "QB"),
#'   height = c(75L, 75L, 75L),
#'   weight = c(0L, 0L, 0L),
#'   jersey = c(12L, 12L, 12L),
#'   class_year = 1:3,
#'   homeCity = c("Tuscaloosa", "Tuscaloosa", "Tuscaloosa"),
#'   homeState = c("AL", "AL", "AL"),
#'   season = 2024:2026
#' )
#' roster <- clean_roster(raw)
#' # Marcus Lee's placeholder weight of 0 becomes NA.
#' roster[roster$playerId == "102", c("playerId", "season", "team", "weight")]
#' }
clean_roster <- function(roster) {
  roster |>
    dplyr::mutate(playerId = as.character(.data$id)) |>
    dplyr::select(
      "playerId",
      "season",
      dplyr::any_of(c(
        # Names give a roster-only player (no stat line) the name the
        # recruiting and undrafted-signing guards match on (decision 0050).
        first_name = "firstName",
        last_name = "lastName",
        "team",
        "position",
        "height",
        "weight",
        "jersey",
        "class_year",
        home_state = "homeState",
        home_city = "homeCity"
      ))
    ) |>
    dplyr::mutate(
      season = as.integer(.data$season),
      dplyr::across(
        dplyr::any_of("weight"),
        \(w) dplyr::if_else(w >= 100 & w <= 500, as.integer(w), NA_integer_)
      ),
      # Height (inches): same precedent as the weight/class_year coercions
      # (decision 0009) — a handful of data-entry errors (9, 50, 57 in) sit
      # outside the plausible 60-85 range and are coerced to NA.
      dplyr::across(
        dplyr::any_of("height"),
        \(h) dplyr::if_else(h >= 60 & h <= 85, as.integer(h), NA_integer_)
      ),
      # Older CFBD seasons return the queried YEAR in the eligibility-class
      # field (~124k rows with class_year == season). Anything outside the
      # plausible 1-5 class range is unmeasurable, so coerce to NA (same
      # precedent as the weight coercion, decision 0009).
      # Jersey (0-99): outside that range is a data-entry error, coerced to
      # NA (same precedent as the weight coercion, decision 0009).
      dplyr::across(
        dplyr::any_of("jersey"),
        \(j) dplyr::if_else(j >= 0 & j <= 99, as.integer(j), NA_integer_)
      ),
      dplyr::across(
        dplyr::any_of("class_year"),
        \(cy) dplyr::if_else(cy >= 1 & cy <= 5, as.integer(cy), NA_integer_)
      )
    )
}

#' Clean high-school recruiting ratings
#'
#' Standardizes the raw recruiting feed to a **per-athlete** rating table keyed
#' by the string `playerId` (from `athleteId`). Recruits with no `athleteId`
#' cannot join the athlete-id namespace (decision 0003) and are dropped here
#' (~40% of the feed: never enrolled, JUCO/international, or unlinked).
#' Deduplicates to one row per athlete, keeping the highest `rating` (then
#' `stars`, then most recent class) since a player can appear in more than one
#' record/class — the same dedupe philosophy as [clean_teams()].
#'
#' The recruiting `athleteId` is **not** a reliable member of the shared
#' athlete-id namespace: it collides across different people (decision 0013), so
#' the join this table feeds must be name-guarded — see [link_recruiting()].
#'
#' @param recruiting Raw recruiting tibble from [ingest_recruiting()].
#'
#' @return A tibble, one row per recruited athlete id (`playerId`, text),
#'   with `recruit_name`, `hs_class`, `stars`, `rating`, `national_rank`,
#'   `recruit_position` and `committed_to`. Recruits with no athlete id are
#'   dropped, and repeats of an id keep one record
#'   ([clean_recruiting_duplicates()]).
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   athleteId = c("301", NA),
#'   name = c("Jordan Hollins", "Pat Quinn"),
#'   year = c(2022L, 2022L),
#'   stars = c(3L, 3L),
#'   rating = c(0.8571, 0.8433),
#'   ranking = c(1290L, 1622L),
#'   position = c("WR", "OT"),
#'   committedTo = c("Troy", "Troy")
#' ) # Pat Quinn has no athlete id
#' clean_recruiting(raw)[c(
#'   "playerId",
#'   "recruit_name",
#'   "hs_class",
#'   "stars",
#'   "rating"
#' )]
#' }
clean_recruiting <- function(recruiting) {
  recruiting |>
    dplyr::filter(!is.na(.data$athleteId)) |>
    dplyr::transmute(
      playerId = as.character(.data$athleteId),
      recruit_name = .data$name,
      hs_class = as.integer(.data$year),
      stars = as.integer(.data$stars),
      rating = as.double(.data$rating),
      national_rank = as.integer(.data$ranking),
      recruit_position = .data$position,
      committed_to = .data$committedTo
    ) |>
    clean_recruiting_duplicates()
}

#' Keep one recruiting record per athlete
#'
#' The highest `rating`, then `stars`, then most recent class wins. Shared by
#' [clean_recruiting()] and the season-scoped refresh, which re-dedupes after
#' splicing a refreshed class into the published table ([splice_seasons()]).
#' A splice only sees each athlete's previously kept record, so it can differ
#' from a full re-clean when a refreshed record drops below one the published
#' table had already discarded; a full refresh resolves it.
#'
#' @param recruiting Cleaned recruiting rows (possibly several per athlete).
#' @return `recruiting` reduced to one row per `playerId` (the highest
#'   `rating`, then `stars`, then latest class), sorted by `playerId`.
#' @family clean stage
#' @keywords internal
#' @examples
#' \dontrun{
#' recruits <- tibble::tibble(
#'   playerId = c("101", "101", "102"),
#'   hs_class = c(2022L, 2023L, 2024L),
#'   stars = c(3L, 4L, 5L),
#'   rating = c(0.8600, 0.9512, 0.9875)
#' )
#' # Brooks was re-rated as a 2023 four-star: that record is kept.
#' clean_recruiting_duplicates(recruits)
#' }
clean_recruiting_duplicates <- function(recruiting) {
  recruiting |>
    dplyr::arrange(
      .data$playerId,
      dplyr::desc(.data$rating),
      dplyr::desc(.data$stars),
      dplyr::desc(.data$hs_class)
    ) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE)
}

# ---- NFL outcomes via nflverse (decision 0014) ------------------------------

#' Clean NFL draft picks (nflverse)
#'
#' Standardizes the nflverse draft table to a curated, stable schema: the link
#' keys (`gsis_id`, `pfr_player_id`, `cfb_player_id`, plus the draft slot) and a
#' Pro-Football-Reference **career summary** (games, `seasons_started`, last
#' active season `to`, weighted/draft AV, Pro Bowls / All-Pro / HOF, and career
#' box-score totals). The source `car_av` is dropped — it arrives all-`NA` for
#' our window (decision 0014). Stat column names are aligned with
#' [clean_nfl_player_stats()] so the career and per-season tables share a
#' vocabulary.
#'
#' @param nfl_draft_picks Raw tibble from [ingest_nfl_draft_picks()].
#'
#' @return A tibble, one row per NFL draft pick (unique on `season`, `round`,
#'   `pick`), with the link keys (`gsis_id`, `pfr_player_id`, `cfb_player_id`),
#'   the PFR career summary and career box-score totals, typed as in
#'   `inst/dict/nfl_draft_picks.yml`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' nfl_draft_picks_raw <- tibble::tibble(
#'   season = c(2026L, 2026L),
#'   round = c(2L, 2L),
#'   pick = 40:41,
#'   team = c("KC", "BUF"),
#'   gsis_id = c("00-0099101", "00-0099777"),
#'   pfr_player_id = c("BrooAv00", "SmitJa00"),
#'   cfb_player_id = c("avery-brooks-1", "jalen-smith-9"),
#'   pfr_player_name = c("Avery Brooks", "Jalen Smith"),
#'   position = c("RB", "WR"),
#'   side = c("O", "O"),
#'   college = c("Alabama", "Oregon"),
#'   age = c(22L, 22L),
#'   to = c(2026L, 2026L),
#'   hof = c(FALSE, FALSE),
#'   allpro = c(0L, 0L),
#'   probowls = c(0L, 0L),
#'   seasons_started = c(0L, 0L),
#'   w_av = c(2L, 2L),
#'   dr_av = c(2L, 2L),
#'   games = 11:10,
#'   pass_completions = c(0L, 0L),
#'   pass_attempts = c(0L, 0L),
#'   pass_yards = c(0L, 0L),
#'   pass_tds = c(0L, 0L),
#'   pass_ints = c(0L, 0L),
#'   rush_atts = c(96L, 2L),
#'   rush_yards = c(431L, 9L),
#'   rush_tds = c(3L, 0L),
#'   receptions = c(14L, 38L),
#'   rec_yards = c(102L, 512L),
#'   rec_tds = c(0L, 3L),
#'   def_solo_tackles = c(0L, 0L),
#'   def_ints = c(0L, 0L),
#'   def_sacks = c(0, 0)
#' )
#' picks <- clean_nfl_draft_picks(nfl_draft_picks_raw)
#' picks[c("season", "round", "pick", "gsis_id", "pfr_player_name", "games")]
#' }
clean_nfl_draft_picks <- function(nfl_draft_picks) {
  nfl_draft_picks |>
    dplyr::transmute(
      season = as.integer(.data$season),
      round = as.integer(.data$round),
      pick = as.integer(.data$pick),
      nfl_team = as.character(.data$team),
      gsis_id = as.character(.data$gsis_id),
      pfr_player_id = as.character(.data$pfr_player_id),
      cfb_player_id = as.character(.data$cfb_player_id),
      pfr_player_name = as.character(.data$pfr_player_name),
      position = as.character(.data$position),
      side = as.character(.data$side),
      college = as.character(.data$college),
      age = as.integer(.data$age),
      to = as.integer(.data$to),
      hof = as.logical(.data$hof),
      allpro = as.integer(.data$allpro),
      probowls = as.integer(.data$probowls),
      seasons_started = as.integer(.data$seasons_started),
      w_av = as.integer(.data$w_av),
      dr_av = as.integer(.data$dr_av),
      games = as.integer(.data$games),
      pass_completions = as.integer(.data$pass_completions),
      pass_attempts = as.integer(.data$pass_attempts),
      pass_yards = as.integer(.data$pass_yards),
      pass_tds = as.integer(.data$pass_tds),
      pass_ints = as.integer(.data$pass_ints),
      rush_atts = as.integer(.data$rush_atts),
      rush_yards = as.integer(.data$rush_yards),
      rush_tds = as.integer(.data$rush_tds),
      receptions = as.integer(.data$receptions),
      rec_yards = as.integer(.data$rec_yards),
      rec_tds = as.integer(.data$rec_tds),
      def_solo_tackles = as.integer(.data$def_solo_tackles),
      def_ints = as.integer(.data$def_ints),
      def_sacks = as.double(.data$def_sacks)
    )
}

#' Plausible ranges for combine measurables
#'
#' Bounds used by [clean_combine()] to coerce data-entry errors to `NA` and by
#' the `range` fields of `inst/dict/combine.yml`, which [contract_schema()]
#' enforces (a test keeps the two equal; the roster weight/height precedent,
#' decision 0009). Units: inches, pounds, seconds, repetitions.
#'
#' @family clean stage
#' @keywords internal
#' @examples
#' \dontrun{
#' combine_ranges$forty
#' names(combine_ranges)
#' }
combine_ranges <- list(
  height = c(60, 85),
  weight = c(100, 500),
  forty = c(4.0, 6.5),
  bench = c(0, 60),
  vertical = c(10, 55),
  broad_jump = c(60, 160),
  cone = c(6.0, 10.0),
  shuttle = c(3.5, 6.0)
)

#' Clean NFL Scouting Combine results (nflverse)
#'
#' Standardizes the nflverse combine table (decision 0043): height `"6-2"` to
#' inches, numeric drills, integer draft slot. A drill the invitee did not run
#' stays `NA`, as do values outside [combine_ranges]. nflverse attaches draft
#' info by name, and a handful of invitees carry a **different year's** draft
#' slot (a namesake's pick: the combine is held in the spring of the draft year,
#' so `draft_year` must equal `season`); those draft columns and the `pfr_id`
#' that came with them are nulled rather than kept as a wrong-person label.
#'
#' @param combine Raw tibble from [ingest_combine()].
#'
#' @return A tibble, one row per combine invitee (same rows as `combine`,
#'   unique on `season`, `player_name`, `school`, `pos`), with height in
#'   inches, typed drills (out-of-range values `NA`, see [combine_ranges]), the
#'   draft slot and `pfr_id` (both nulled when they belong to another year's
#'   namesake) and `cfb_id`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   season = c(2026L, 2026L, 2026L),
#'   player_name = c("Avery Brooks", "Cole Dupree", "Sam Ortiz"),
#'   pos = c("RB", "LB", "DT"),
#'   school = c("Alabama", "Louisiana State", "Florida St."),
#'   ht = c("5-11", "6-1", "6-3"),
#'   wt = c(214, 231, 305),
#'   forty = c(4.46, 4.71, 3.2),
#'   bench = c(19L, 22L, 31L),
#'   vertical = c(36.5, 33, 29),
#'   broad_jump = c(124, 116, 104),
#'   cone = c(7.01, 7.12, NA),
#'   shuttle = c(4.22, 4.31, NA),
#'   draft_year = c(2026L, NA, 2019L),
#'   draft_round = c(2L, NA, 6L),
#'   draft_ovr = c(40L, NA, 201L),
#'   draft_team = c("Kansas City Chiefs", NA, "Denver Broncos"),
#'   pfr_id = c("BrooAv00", "DuprCo00", "OrtiSa00"),
#'   cfb_id = c("avery-brooks-1", "cole-dupree-1", "sam-ortiz-2")
#' )
#' raw[c("player_name", "ht", "forty", "draft_year")]
#' # Height to inches; an impossible 3.2 s forty and a namesake's 2019
#' # draft slot become NA.
#' clean_combine(raw)[c("player_name", "height", "forty", "draft_year", "pfr_id")]
#' }
clean_combine <- function(combine) {
  in_range <- function(x, col) {
    r <- combine_ranges[[col]]
    dplyr::if_else(x >= r[1] & x <= r[2], x, NA)
  }
  ht <- strsplit(as.character(combine$ht), "-", fixed = TRUE)
  height <- vapply(
    ht,
    \(p) {
      if (length(p) != 2) {
        return(NA_integer_)
      }
      suppressWarnings(as.integer(p[1]) * 12L + as.integer(p[2]))
    },
    integer(1)
  )
  out <- combine |>
    dplyr::transmute(
      season = as.integer(.data$season),
      player_name = as.character(.data$player_name),
      pos = as.character(.data$pos),
      school = as.character(.data$school),
      height = in_range(.env$height, "height"),
      weight = in_range(as.integer(round(.data$wt)), "weight"),
      forty = in_range(as.double(.data$forty), "forty"),
      bench = in_range(as.integer(.data$bench), "bench"),
      vertical = in_range(as.double(.data$vertical), "vertical"),
      broad_jump = in_range(as.double(.data$broad_jump), "broad_jump"),
      cone = in_range(as.double(.data$cone), "cone"),
      shuttle = in_range(as.double(.data$shuttle), "shuttle"),
      draft_year = as.integer(.data$draft_year),
      draft_round = as.integer(.data$draft_round),
      draft_ovr = as.integer(.data$draft_ovr),
      draft_team = as.character(.data$draft_team),
      pfr_id = as.character(.data$pfr_id),
      cfb_id = as.character(.data$cfb_id)
    )
  wrong_year <- !is.na(out$draft_year) & out$draft_year != out$season
  out$draft_team[wrong_year] <- NA_character_
  out$draft_year[wrong_year] <- NA_integer_
  out$draft_round[wrong_year] <- NA_integer_
  out$draft_ovr[wrong_year] <- NA_integer_
  # The PFR id arrives with the namesake's draft row, so it is wrong too.
  out$pfr_id[wrong_year] <- NA_character_
  out
}

#' Clean NFL rosters (nflverse)
#'
#' Standardizes nflverse rosters to one row per `gsis_id` × `season`, keeping
#' the fields needed to measure roster longevity and describe the player. Rows
#' with no `gsis_id` (unlinkable to the rest of nflverse) are dropped, and the
#' table is deduped to one row per player-season defensively.
#'
#' @param nfl_rosters Raw tibble from [ingest_nfl_rosters()].
#'
#' @return A tibble, one row per player-season (key `gsis_id`, `season`;
#'   fewer rows than the weekly input), with `player_name`, `nfl_team`,
#'   `position`, `status`, experience, physicals (implausible weights `NA`),
#'   `college`, the season's most common `jersey_number` and `rookie_year`.
#'   Rows with no `gsis_id` are dropped.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' raw <- tibble::tibble(
#'   season = c(2026L, 2026L, 2026L),
#'   team = c("KC", "KC", "NO"),
#'   position = c("RB", "RB", "LB"),
#'   full_name = c("Avery Brooks", "Avery Brooks", "Cole Dupree"),
#'   gsis_id = c("00-0099101", "00-0099101", "00-0099201"),
#'   status = c("ACT", "ACT", "DEV"),
#'   years_exp = c(0L, 0L, 0L),
#'   height = c(71, 71, 73),
#'   weight = c(215L, 215L, 232L),
#'   college = c("Alabama", "Alabama", "LSU"),
#'   jersey_number = c(24L, 24L, 48L),
#'   rookie_year = c(2026L, 2026L, 2026L)
#' ) # Brooks appears in two weekly rows
#' clean_nfl_rosters(raw)[c(
#'   "gsis_id",
#'   "season",
#'   "player_name",
#'   "nfl_team",
#'   "jersey_number"
#' )]
#' }
clean_nfl_rosters <- function(nfl_rosters) {
  # nflverse rosters are weekly; a traded player's jersey can change
  # mid-season. The season-level value is the most common non-NA week value,
  # ties resolved to the smaller number.
  jerseys <- nfl_rosters |>
    dplyr::filter(!is.na(.data$gsis_id), !is.na(.data$jersey_number)) |>
    dplyr::count(
      .data$gsis_id,
      .data$season,
      jersey = as.integer(.data$jersey_number)
    ) |>
    dplyr::arrange(
      .data$gsis_id,
      .data$season,
      dplyr::desc(.data$n),
      .data$jersey
    ) |>
    dplyr::summarise(
      jersey = dplyr::first(.data$jersey),
      .by = c("gsis_id", "season")
    )
  nfl_rosters |>
    dplyr::filter(!is.na(.data$gsis_id)) |>
    # The raw weekly jersey_number column is replaced by the season modal.
    dplyr::select(-"jersey_number") |>
    dplyr::left_join(jerseys, by = c("gsis_id", "season")) |>
    dplyr::transmute(
      gsis_id = as.character(.data$gsis_id),
      season = as.integer(.data$season),
      # Player name kept (unlike the other id-only bridges) so an undrafted
      # college->NFL match can be name-guarded (there is no draft slot to key on
      # for UDFAs).
      player_name = as.character(.data$full_name),
      nfl_team = as.character(.data$team),
      position = as.character(.data$position),
      status = as.character(.data$status),
      years_exp = as.integer(.data$years_exp),
      height = as.double(.data$height),
      # A weight of 0 is a missing-data placeholder (as in CFBD /roster,
      # decision 0009); a handful of other rows carry impossible values (e.g.
      # 18 or 1794 lbs). Coerce anything outside a plausible NFL range to NA.
      weight = dplyr::if_else(
        as.integer(.data$weight) < 100 | as.integer(.data$weight) > 500,
        NA_integer_,
        as.integer(.data$weight)
      ),
      college = as.character(.data$college),
      # Jersey (0-99): outside that range is a data-entry error, coerced to
      # NA (same precedent as the weight coercion, decision 0009).
      jersey_number = dplyr::if_else(
        .data$jersey >= 0 & .data$jersey <= 99,
        as.integer(.data$jersey),
        NA_integer_
      ),
      rookie_year = as.integer(.data$rookie_year)
    ) |>
    dplyr::arrange(.data$gsis_id, .data$season) |>
    dplyr::distinct(.data$gsis_id, .data$season, .keep_all = TRUE)
}

#' Conform a table to its data dictionary
#'
#' Selects and types exactly the columns `inst/dict/<dataset>.yml` lists, in
#' that order: a listed column the pull lacks becomes a typed `NA`, and a
#' column the dictionary does not list is dropped with a message. Used for
#' the nflverse tables kept close to their source schema (feature F23), so a
#' column nflverse adds or removes mid-season cannot make the season splice
#' ([splice_seasons()]) refuse the weekly refresh. Keep a new column by
#' regenerating the dictionary (`data-raw/make-nfl-dicts.R`).
#'
#' @param x A data frame.
#' @param dataset Dictionary name, e.g. `"nfl_pbp"`.
#' @return A tibble with the same rows as `x` and exactly the dictionary's
#'   columns, in its order and types: missing columns become typed `NA`,
#'   unlisted columns are dropped with a message.
#' @family clean stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # Two of the snap-count columns, plus one the dictionary does not list.
#' snaps <- tibble::tibble(
#'   game_id = "2026_01_KC_LAC",
#'   pfr_player_id = "BrooAv00",
#'   offense_snaps = 31,
#'   scratch = TRUE
#' )
#' out <- conform_to_dict(snaps, "nfl_snap_counts")
#' out[c("game_id", "pfr_player_id", "offense_snaps", "defense_snaps")]
#' }
conform_to_dict <- function(x, dataset) {
  dict <- yaml::read_yaml(app_sys("dict", paste0(dataset, ".yml")))
  cols <- vapply(dict$columns, \(col) col$name, character(1))
  types <- vapply(dict$columns, \(col) col$type, character(1))
  x <- tibble::as_tibble(x %||% tibble::tibble())
  extra <- setdiff(names(x), cols)
  if (length(extra) > 0L) {
    cli::cli_inform(
      "{dataset}: dropping {length(extra)} column{?s} not in its dictionary: {.val {extra}}."
    )
  }
  cast <- list(
    int32 = as.integer,
    string = as.character,
    double = as.double,
    logical = as.logical
  )
  out <- lapply(seq_along(cols), function(i) {
    v <- if (cols[[i]] %in% names(x)) x[[cols[[i]]]] else rep(NA, nrow(x))
    cast[[types[[i]]]](v)
  })
  tibble::as_tibble(stats::setNames(out, cols))
}

#' Clean NFL play-by-play (nflverse)
#'
#' Conforms the pull to `inst/dict/national_football_league_play_by_play.yml` ([conform_to_dict()]) and keeps
#' one row per `(game_id, play_id)`.
#'
#' @param nfl_pbp Raw tibble from [ingest_nfl_pbp()].
#' @return A tibble, one row per NFL play (unique on `game_id`, `play_id`),
#'   with the columns and types of `inst/dict/national_football_league_play_by_play.yml`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' pbp <- tibble::tibble(
#'   game_id = "2026_01_KC_LAC",
#'   play_id = c(55, 55, 76),
#'   season = 2026L,
#'   rusher_player_id = "00-0099101",
#'   epa = c(0.42, 0.42, -0.3)
#' )
#' # The repeated play is kept once.
#' clean_nfl_pbp(pbp)[c("game_id", "play_id", "rusher_player_id", "epa")]
#' }
clean_nfl_pbp <- function(nfl_pbp) {
  conform_to_dict(nfl_pbp, "national_football_league_play_by_play") |>
    dplyr::distinct(.data$game_id, .data$play_id, .keep_all = TRUE)
}

#' Clean NFL play participation (nflverse)
#'
#' Adds `season` (the first four characters of `nflverse_game_id`, which
#' nflverse does not ship as a column) so the table splices by season like
#' the others, then conforms to `inst/dict/national_football_league_participation.yml`.
#'
#' @param nfl_participation Raw tibble from [ingest_nfl_participation()].
#' @return A tibble, one row per NFL play (unique on `nflverse_game_id`,
#'   `play_id`), with `season` added and the columns and types of
#'   `inst/dict/national_football_league_participation.yml`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' part <- tibble::tibble(
#'   nflverse_game_id = "2026_01_KC_LAC",
#'   play_id = c(55, 76),
#'   offense_players = "00-0099101;00-0091111"
#' )
#' clean_nfl_participation(part)[c(
#'   "nflverse_game_id",
#'   "play_id",
#'   "season",
#'   "offense_players"
#' )]
#' }
clean_nfl_participation <- function(nfl_participation) {
  x <- tibble::as_tibble(nfl_participation %||% tibble::tibble())
  x$season <- as.integer(substr(x$nflverse_game_id, 1, 4))
  conform_to_dict(x, "national_football_league_participation") |>
    dplyr::distinct(.data$nflverse_game_id, .data$play_id, .keep_all = TRUE)
}

#' Clean NFL snap counts (nflverse)
#'
#' Conforms to `inst/dict/nfl_snap_counts.yml` and drops rows with no
#' `pfr_player_id` (they cannot be tied to a player).
#'
#' @param nfl_snap_counts Raw tibble from [ingest_nfl_snap_counts()].
#' @return A tibble, one row per player-game (unique on `game_id`,
#'   `pfr_player_id`), with the columns and types of
#'   `inst/dict/nfl_snap_counts.yml`; rows with no `pfr_player_id` are dropped.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' snaps <- tibble::tibble(
#'   game_id = "2026_01_KC_LAC",
#'   season = 2026L,
#'   pfr_player_id = c("BrooAv00", NA),
#'   player = c("Avery Brooks", "Unknown"),
#'   offense_snaps = c(31, 4)
#' )
#' clean_nfl_snap_counts(snaps)[c(
#'   "game_id",
#'   "pfr_player_id",
#'   "player",
#'   "offense_snaps"
#' )]
#' }
clean_nfl_snap_counts <- function(nfl_snap_counts) {
  conform_to_dict(nfl_snap_counts, "nfl_snap_counts") |>
    dplyr::filter(!is.na(.data$pfr_player_id)) |>
    dplyr::distinct(.data$game_id, .data$pfr_player_id, .keep_all = TRUE)
}

#' Clean NFL weekly rosters (nflverse)
#'
#' Drops rows with no `gsis_id` (missing or empty: unlinkable), conforms to
#' `inst/dict/nfl_rosters_weekly.yml`, and keeps one row per
#' `(season, week, team, gsis_id)`. A player who changes teams keeps a row for
#' each team in the week of the move.
#'
#' @param nfl_rosters_weekly Raw tibble from [ingest_nfl_rosters_weekly()].
#' @return A tibble, one row per player-team-week (unique on `season`,
#'   `week`, `team`, `gsis_id`), with the columns and types of
#'   `inst/dict/nfl_rosters_weekly.yml`; rows with a missing or empty `gsis_id`
#'   are dropped.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' weekly <- tibble::tibble(
#'   season = 2026L,
#'   week = c(1L, 2L, 2L),
#'   team = c("NO", "NO", "NO"),
#'   gsis_id = c("00-0099201", "00-0099201", ""),
#'   full_name = c("Cole Dupree", "Cole Dupree", "Unsigned"),
#'   status = c("DEV", "ACT", "CUT")
#' )
#' # Dupree moves from the practice squad to the active roster in week 2.
#' clean_nfl_rosters_weekly(weekly)[c(
#'   "season",
#'   "week",
#'   "team",
#'   "gsis_id",
#'   "status"
#' )]
#' }
clean_nfl_rosters_weekly <- function(nfl_rosters_weekly) {
  x <- tibble::as_tibble(nfl_rosters_weekly %||% tibble::tibble())
  if ("gsis_id" %in% names(x)) {
    x <- x[!is.na(x$gsis_id) & nzchar(x$gsis_id), , drop = FALSE]
  }
  conform_to_dict(x, "nfl_rosters_weekly") |>
    dplyr::distinct(
      .data$season,
      .data$week,
      .data$team,
      .data$gsis_id,
      .keep_all = TRUE
    )
}

#' Clean NFL player stats (nflverse)
#'
#' Aggregates the long weekly nflverse stats to the **player-season** grain,
#' **regular season only** (decision 0014): one row per `gsis_id` × `season`
#' with season totals for the common passing / rushing / receiving / defensive
#' box-score categories, plus `games` (weeks with a recorded stat line — an
#' approximation of games played, not roster games). Stat column names match
#' [clean_nfl_draft_picks()]' career totals.
#'
#' @param nfl_player_stats Raw weekly tibble from [ingest_nfl_player_stats()].
#'
#' @return A tibble, one row per player-season (key `gsis_id`, `season`;
#'   regular season only, so fewer rows than the weekly input), with
#'   `player_name`, `games` (weeks with a stat line) and season totals named as
#'   in [clean_nfl_draft_picks()].
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' nfl_player_stats_raw <- tibble::tibble(
#'   player_id = c("00-0099101", "00-0099101", "00-0099101"),
#'   player_display_name = c("Avery Brooks", "Avery Brooks", "Avery Brooks"),
#'   season = c(2026L, 2026L, 2026L),
#'   week = 1:3,
#'   season_type = c("REG", "REG", "REG"),
#'   completions = c(0L, 0L, 0L),
#'   attempts = c(0L, 0L, 0L),
#'   passing_yards = c(0, 0, 0),
#'   passing_tds = c(0L, 0L, 0L),
#'   passing_interceptions = c(0L, 0L, 0L),
#'   carries = c(8L, 11L, 14L),
#'   rushing_yards = c(31, 52, 66),
#'   rushing_tds = c(0L, 1L, 0L),
#'   targets = c(1L, 2L, 2L),
#'   receptions = c(1L, 2L, 1L),
#'   receiving_yards = c(6, 14, 9),
#'   receiving_tds = c(0L, 0L, 0L),
#'   def_tackles_solo = c(0L, 0L, 0L),
#'   def_sacks = c(0, 0, 0),
#'   def_interceptions = c(0L, 0L, 0L)
#' )
#' weekly <- nfl_player_stats_raw # three regular-season weeks
#' clean_nfl_player_stats(weekly)[c(
#'   "gsis_id",
#'   "season",
#'   "games",
#'   "rush_atts",
#'   "rush_yards"
#' )]
#' }
clean_nfl_player_stats <- function(nfl_player_stats) {
  nfl_player_stats |>
    dplyr::filter(.data$season_type == "REG", !is.na(.data$player_id)) |>
    dplyr::group_by(
      gsis_id = as.character(.data$player_id),
      season = as.integer(.data$season)
    ) |>
    dplyr::summarise(
      player_name = dplyr::first(.data$player_display_name),
      games = dplyr::n_distinct(.data$week),
      pass_completions = sum(.data$completions, na.rm = TRUE),
      pass_attempts = sum(.data$attempts, na.rm = TRUE),
      pass_yards = sum(.data$passing_yards, na.rm = TRUE),
      pass_tds = sum(.data$passing_tds, na.rm = TRUE),
      pass_ints = sum(.data$passing_interceptions, na.rm = TRUE),
      rush_atts = sum(.data$carries, na.rm = TRUE),
      rush_yards = sum(.data$rushing_yards, na.rm = TRUE),
      rush_tds = sum(.data$rushing_tds, na.rm = TRUE),
      targets = sum(.data$targets, na.rm = TRUE),
      receptions = sum(.data$receptions, na.rm = TRUE),
      rec_yards = sum(.data$receiving_yards, na.rm = TRUE),
      rec_tds = sum(.data$receiving_tds, na.rm = TRUE),
      def_solo_tackles = sum(.data$def_tackles_solo, na.rm = TRUE),
      def_sacks = sum(.data$def_sacks, na.rm = TRUE),
      def_ints = sum(.data$def_interceptions, na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::transmute(
      .data$gsis_id,
      .data$player_name,
      .data$season,
      games = as.integer(.data$games),
      pass_completions = as.integer(.data$pass_completions),
      pass_attempts = as.integer(.data$pass_attempts),
      pass_yards = as.integer(.data$pass_yards),
      pass_tds = as.integer(.data$pass_tds),
      pass_ints = as.integer(.data$pass_ints),
      rush_atts = as.integer(.data$rush_atts),
      rush_yards = as.integer(.data$rush_yards),
      rush_tds = as.integer(.data$rush_tds),
      targets = as.integer(.data$targets),
      receptions = as.integer(.data$receptions),
      rec_yards = as.integer(.data$rec_yards),
      rec_tds = as.integer(.data$rec_tds),
      def_solo_tackles = as.integer(.data$def_solo_tackles),
      def_sacks = as.double(.data$def_sacks),
      def_ints = as.integer(.data$def_ints)
    )
}

# ---- game statistics (see R/ingest.R for the /games family) -----------------

#' Clean game metadata
#'
#' Coerces period/identifier columns to integer and flag columns to logical so
#' the parquet schema matches inst/dict/games.yml. `stat`-like columns are not
#' present here; Elo, win probability, and excitement remain double.
#'
#' @param games Raw games tibble from [ingest_games_chunk()] (one chunk per season and season type, row-bound by the pipeline).
#'
#' @return A tibble, one row per game (same rows as `games`), keyed by
#'   integer `id`, with season and week, kickoff, venue, both teams' ids,
#'   conferences, points and Elo, and win probability, typed as in
#'   `inst/dict/games.yml`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' games_raw <- tibble::tibble(
#'   id = 401:402,
#'   season = c(2025L, 2025L),
#'   week = 10:11,
#'   seasonType = c("regular", "regular"),
#'   startDate = c("2025-11-08T19:30:00.000Z", "2025-11-15T17:00:00.000Z"),
#'   startTimeTBD = c(FALSE, FALSE),
#'   completed = c(TRUE, TRUE),
#'   neutralSite = c(FALSE, FALSE),
#'   conferenceGame = c(TRUE, FALSE),
#'   attendance = c(102321, 21004),
#'   venueId = c(3958L, 3929L),
#'   venue_name = c("Tiger Stadium", "Veterans Memorial Stadium"),
#'   homeId = c(99L, 2653L),
#'   homeTeam = c("LSU", "Troy"),
#'   homeClassification = c("fbs", "fbs"),
#'   homeConference = c("SEC", "Sun Belt"),
#'   homePoints = c(24L, 17L),
#'   homePregameElo = c(1712, 1468),
#'   homePostgameElo = c(1698, 1450),
#'   homePostgameWinProbability = c(0.41, 0.22),
#'   awayId = c(333L, 333L),
#'   awayTeam = c("Alabama", "Alabama"),
#'   awayClassification = c("fbs", "fbs"),
#'   awayConference = c("SEC", "SEC"),
#'   awayPoints = c(27L, 38L),
#'   awayPregameElo = c(1801, 1815),
#'   awayPostgameElo = c(1815, 1833),
#'   awayPostgameWinProbability = c(0.59, 0.78),
#'   excitementIndex = c(6.1, 2.4),
#'   notes = c(NA_character_, NA_character_)
#' )
#' games <- clean_games(games_raw)
#' games[c("id", "week", "homeTeam", "homePoints", "awayTeam", "awayPoints")]
#' }
clean_games <- function(games) {
  games |>
    dplyr::transmute(
      id = as.integer(.data$id),
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      seasonType = as.character(.data$seasonType),
      startDate = as.character(.data$startDate),
      startTimeTBD = as.logical(.data$startTimeTBD),
      completed = as.logical(.data$completed),
      neutralSite = as.logical(.data$neutralSite),
      conferenceGame = as.logical(.data$conferenceGame),
      attendance = as.numeric(.data$attendance),
      venueId = as.integer(.data$venueId),
      venue_name = as.character(.data$venue_name),
      homeId = as.integer(.data$homeId),
      homeTeam = as.character(.data$homeTeam),
      homeClassification = as.character(.data$homeClassification),
      homeConference = as.character(.data$homeConference),
      homePoints = as.integer(.data$homePoints),
      homePregameElo = as.numeric(.data$homePregameElo),
      homePostgameElo = as.numeric(.data$homePostgameElo),
      homePostgameWinProbability = as.numeric(.data$homePostgameWinProbability),
      awayId = as.integer(.data$awayId),
      awayTeam = as.character(.data$awayTeam),
      awayClassification = as.character(.data$awayClassification),
      awayConference = as.character(.data$awayConference),
      awayPoints = as.integer(.data$awayPoints),
      awayPregameElo = as.numeric(.data$awayPregameElo),
      awayPostgameElo = as.numeric(.data$awayPostgameElo),
      awayPostgameWinProbability = as.numeric(.data$awayPostgameWinProbability),
      excitementIndex = as.numeric(.data$excitementIndex),
      notes = as.character(.data$notes)
    )
}

#' Clean team game statistics
#'
#' Coerces keys/counts to integer; `stat` stays string (same convention as
#' `player_stats`, whose values also arrive as strings from CFBD).
#'
#' @param game_team_stats Raw flattened team game stats from
#'   [ingest_game_team_stats_chunk()] (row-bound across weeks).
#'
#' @return A tibble, one row per team-game-category (same rows as the input),
#'   with integer `gameId`, `season`, `week`, `teamId` and `points`, and `stat`
#'   kept as text.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' game_teams_raw <- tibble::tibble(
#'   id = 401L,
#'   teams = list(tibble::tibble(
#'     teamId = 333L,
#'     team = "Alabama",
#'     conference = "SEC",
#'     homeAway = "away",
#'     points = 27L,
#'     stats = list(tibble::tibble(
#'       category = c("rushingYards", "totalYards"),
#'       stat = c("187", "402")
#'     ))
#'   ))
#' )
#' flat <- ingest_flatten_game_team_stats(
#'   game_teams_raw,
#'   2025L,
#'   10L,
#'   "regular"
#' )
#' clean_game_team_stats(flat)[c("gameId", "team", "category", "stat")]
#' }
clean_game_team_stats <- function(game_team_stats) {
  game_team_stats |>
    dplyr::transmute(
      gameId = as.integer(.data$gameId),
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      seasonType = as.character(.data$seasonType),
      teamId = as.integer(.data$teamId),
      team = as.character(.data$team),
      conference = as.character(.data$conference),
      homeAway = as.character(.data$homeAway),
      points = as.integer(.data$points),
      category = as.character(.data$category),
      stat = as.character(.data$stat)
    )
}

#' Clean player game statistics
#'
#' Coerces keys/counts to integer; `playerId` is already the string athlete id
#' (the shared namespace, decision 0003) from the flatten step.
#'
#' @param game_player_stats Raw flattened player game stats from
#'   [ingest_game_player_stats_chunk()] (row-bound across weeks).
#'
#' @return A tibble, one row per player-game-category-statType (same rows as
#'   the input), with integer keys, text `playerId` (the shared athlete
#'   namespace) and `stat` kept as text.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' game_players_raw <- tibble::tibble(
#'   id = 401L,
#'   teams = list(tibble::tibble(
#'     team = "Alabama",
#'     conference = "SEC",
#'     homeAway = "away",
#'     points = 27L,
#'     categories = list(tibble::tibble(
#'       name = "rushing",
#'       types = list(tibble::tibble(
#'         name = c("CAR", "YDS"),
#'         athletes = list(
#'           tibble::tibble(id = 101L, name = "Avery Brooks", stat = "18"),
#'           tibble::tibble(id = 101L, name = "Avery Brooks", stat = "112")
#'         )
#'       ))
#'     ))
#'   ))
#' )
#' flat <- ingest_flatten_game_player_stats(
#'   game_players_raw,
#'   2025L,
#'   10L,
#'   "regular"
#' )
#' clean_game_player_stats(flat)[c(
#'   "gameId",
#'   "playerId",
#'   "player",
#'   "statType",
#'   "stat"
#' )]
#' }
clean_game_player_stats <- function(game_player_stats) {
  game_player_stats |>
    dplyr::transmute(
      gameId = as.integer(.data$gameId),
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      seasonType = as.character(.data$seasonType),
      team = as.character(.data$team),
      conference = as.character(.data$conference),
      homeAway = as.character(.data$homeAway),
      points = as.integer(.data$points),
      category = as.character(.data$category),
      statType = as.character(.data$statType),
      playerId = as.character(.data$playerId),
      player = as.character(.data$player),
      stat = as.character(.data$stat)
    )
}

# ---- play-by-play (see R/ingest.R for the /plays family) --------------------

#' Add any missing columns as `NA`
#'
#' Older seasons' `/plays` responses can omit a field entirely, and an unpulled
#' table (`NULL`) has no columns at all; padding first lets the cleaners'
#' `transmute()` always produce the full, typed schema (zero rows for `NULL`).
#'
#' @param x A data frame or `NULL`.
#' @param cols Column names the cleaner reads.
#' @return A tibble with the rows of `x` (none for `NULL`) and every column
#'   in `cols`; added columns are all `NA`.
#' @family clean stage
#' @keywords internal
#' @examples
#' \dontrun{
#' with_cols(tibble::tibble(id = 1:2), c("id", "wallclock"))
#' with_cols(NULL, c("id", "name"))
#' }
with_cols <- function(x, cols) {
  x <- tibble::as_tibble(x %||% tibble::tibble())
  for (col in setdiff(cols, names(x))) {
    x[[col]] <- rep(NA, nrow(x))
  }
  x
}

#' Clean the play-type dimension
#'
#' Keeps CFBD's `Uncategorized` (999) and `placeholder` (70) rows: they are
#' part of the vocabulary plays are tagged with, so dropping them would orphan
#' those plays' `playTypeId`.
#'
#' @param play_types Raw tibble from [ingest_play_types()].
#' @return A tibble, one row per play type sorted by integer `id`, with
#'   `text` and `abbreviation`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' play_types_raw <- tibble::tibble(
#'   id = c(3L, 5L),
#'   text = c("Pass Incompletion", "Rush"),
#'   abbreviation = c(NA, "RUSH")
#' )
#' clean_play_types(play_types_raw)
#' }
clean_play_types <- function(play_types) {
  play_types |>
    with_cols(c("id", "text", "abbreviation")) |>
    dplyr::transmute(
      id = as.integer(.data$id),
      text = as.character(.data$text),
      abbreviation = as.character(.data$abbreviation)
    ) |>
    dplyr::arrange(.data$id)
}

#' Clean the play-stat-type dimension
#'
#' @param play_stat_types Raw tibble from [ingest_play_stat_types()].
#' @return A tibble, one row per play-stat type sorted by integer `id`, with
#'   `name`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' play_stat_types_raw <- tibble::tibble(id = c(7L, 6L), name = c("Rush", "Tackle"))
#' clean_play_stat_types(play_stat_types_raw)
#' }
clean_play_stat_types <- function(play_stat_types) {
  play_stat_types |>
    with_cols(c("id", "name")) |>
    dplyr::transmute(
      id = as.integer(.data$id),
      name = as.character(.data$name)
    ) |>
    dplyr::arrange(.data$id)
}

#' Clean plays
#'
#' Types every column to the schema in inst/dict/plays.yml. Play and drive ids
#' stay strings (CFBD concatenates the game id into them, past integer range);
#' `gameId` is an integer like `games.id`. `/plays` names the play type only
#' by text, so `playTypeId` is looked up from the dimension (`NA` for a text
#' the dimension does not carry).
#'
#' Situational fields are normalized to what the contract enforces: CFBD
#' marks non-scrimmage plays (kickoffs, extra points) `down = -1` through 2013
#' and `0` after, so `-1` becomes `0`; the few impossible values left
#' (`down` 5, `yardsToGoal` outside 0 to 100, `period` 0, more than 15
#' minutes on the clock; about 125 of 3.1 million plays) become `NA`.
#'
#' @param plays Raw plays from [ingest_plays_chunk()] (bound across weeks).
#' @param play_types Cleaned play-type dimension ([clean_play_types()]).
#' @return A tibble, one row per play (same rows as `plays`), keyed by text
#'   `id`, typed as in `inst/dict/plays.yml`, with `playTypeId` looked up from
#'   `play_types` and impossible situational values set to `NA`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' plays_raw <- tibble::tibble(
#'   gameId = 401L,
#'   id = c("40111", "40112"),
#'   offense = "Alabama",
#'   defense = "LSU",
#'   period = 1L,
#'   clock = data.frame(minutes = c(14L, 13L), seconds = c(31L, 52L)),
#'   down = c(2L, 1L),
#'   distance = 10L,
#'   playType = "Rush",
#'   playText = c("Avery Brooks run for 12 yds", "A.Brooks rush for 3 yards"),
#'   ppa = c(1.31, 0.12)
#' )
#' raw <- ingest_flatten_plays(plays_raw, 2025L, 10L, "regular")
#' play_types_raw <- tibble::tibble(
#'   id = c(3L, 5L),
#'   text = c("Pass Incompletion", "Rush"),
#'   abbreviation = c(NA, "RUSH")
#' )
#' plays <- clean_plays(raw, clean_play_types(play_types_raw))
#' plays[c("id", "gameId", "down", "playType", "playTypeId", "ppa")]
#' }
clean_plays <- function(plays, play_types) {
  cols <- c(
    "id",
    "gameId",
    "driveId",
    "season",
    "week",
    "seasonType",
    "driveNumber",
    "playNumber",
    "offense",
    "offenseConference",
    "offenseScore",
    "defense",
    "defenseConference",
    "defenseScore",
    "home",
    "away",
    "period",
    "clock_minutes",
    "clock_seconds",
    "offenseTimeouts",
    "defenseTimeouts",
    "yardline",
    "yardsToGoal",
    "down",
    "distance",
    "yardsGained",
    "scoring",
    "playType",
    "playText",
    "ppa",
    "wallclock"
  )
  na_outside <- function(x, lo, hi) replace(x, x < lo | x > hi, NA)
  plays |>
    with_cols(cols) |>
    dplyr::transmute(
      id = as.character(.data$id),
      gameId = as.integer(.data$gameId),
      driveId = as.character(.data$driveId),
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      seasonType = as.character(.data$seasonType),
      driveNumber = as.integer(.data$driveNumber),
      playNumber = as.integer(.data$playNumber),
      offense = as.character(.data$offense),
      offenseConference = as.character(.data$offenseConference),
      offenseScore = as.integer(.data$offenseScore),
      defense = as.character(.data$defense),
      defenseConference = as.character(.data$defenseConference),
      defenseScore = as.integer(.data$defenseScore),
      home = as.character(.data$home),
      away = as.character(.data$away),
      period = na_outside(as.integer(.data$period), 1L, Inf),
      clock_minutes = na_outside(as.integer(.data$clock_minutes), 0L, 15L),
      clock_seconds = na_outside(as.integer(.data$clock_seconds), 0L, 59L),
      offenseTimeouts = as.integer(.data$offenseTimeouts),
      defenseTimeouts = as.integer(.data$defenseTimeouts),
      yardline = as.integer(.data$yardline),
      yardsToGoal = na_outside(as.integer(.data$yardsToGoal), 0L, 100L),
      down = na_outside(pmax(as.integer(.data$down), 0L), 0L, 4L),
      distance = as.integer(.data$distance),
      yardsGained = as.integer(.data$yardsGained),
      scoring = as.logical(.data$scoring),
      playTypeId = play_types$id[match(.data$playType, play_types$text)],
      playType = as.character(.data$playType),
      playText = as.character(.data$playText),
      ppa = as.double(.data$ppa),
      wallclock = as.character(.data$wallclock)
    )
}

#' Clean play stats
#'
#' Types every column to the schema in inst/dict/play_stats.yml. `athleteId`
#' is the shared CFBD athlete id (a string, like `roster$playerId`).
#' `/plays/stats` names the stat type only by text, so `statTypeId` is looked
#' up from the dimension. `NULL` (no season pulled yet) gives the empty,
#' typed table that is published until the first per-game pull.
#'
#' @param play_stats Raw play stats from [ingest_play_stats_chunk()], or
#'   `NULL`.
#' @param play_stat_types Cleaned dimension ([clean_play_stat_types()]).
#' @return A tibble, one row per athlete-play-stat (same rows as
#'   `play_stats`, none for `NULL`), keyed by `playId`, `athleteId` and
#'   `statTypeId`, typed as in `inst/dict/play_stats.yml`.
#' @family clean stage
#' @export
#' @examples
#' \dontrun{
#' play_stats_raw <- tibble::tibble(
#'   gameId = 401L,
#'   season = 2025L,
#'   week = 10L,
#'   team = c("Alabama", "LSU"),
#'   opponent = c("LSU", "Alabama"),
#'   playId = "40111",
#'   clock = data.frame(minutes = c(14L, 14L), seconds = c(31L, 31L)),
#'   athleteId = c("101", "201"),
#'   athleteName = c("Avery Brooks", "Cole Dupree"),
#'   statType = c("Rush", "Tackle"),
#'   stat = c(12L, 1L)
#' )
#' raw <- unnest_clock(play_stats_raw)
#' play_stat_types_raw <- tibble::tibble(id = c(7L, 6L), name = c("Rush", "Tackle"))
#' types <- clean_play_stat_types(play_stat_types_raw)
#' clean_play_stats(raw, types)[c(
#'   "playId",
#'   "athleteId",
#'   "statType",
#'   "statTypeId",
#'   "stat"
#' )]
#' nrow(clean_play_stats(NULL, types)) # the empty, typed table
#' }
clean_play_stats <- function(play_stats, play_stat_types) {
  cols <- c(
    "gameId",
    "season",
    "week",
    "team",
    "conference",
    "opponent",
    "teamScore",
    "opponentScore",
    "driveId",
    "playId",
    "period",
    "clock_minutes",
    "clock_seconds",
    "yardsToGoal",
    "down",
    "distance",
    "athleteId",
    "athleteName",
    "statType",
    "stat"
  )
  play_stats |>
    with_cols(cols) |>
    dplyr::transmute(
      gameId = as.integer(.data$gameId),
      season = as.integer(.data$season),
      week = as.integer(.data$week),
      team = as.character(.data$team),
      conference = as.character(.data$conference),
      opponent = as.character(.data$opponent),
      teamScore = as.integer(.data$teamScore),
      opponentScore = as.integer(.data$opponentScore),
      driveId = as.character(.data$driveId),
      playId = as.character(.data$playId),
      period = as.integer(.data$period),
      clock_minutes = as.integer(.data$clock_minutes),
      clock_seconds = as.integer(.data$clock_seconds),
      yardsToGoal = as.integer(.data$yardsToGoal),
      down = as.integer(.data$down),
      distance = as.integer(.data$distance),
      athleteId = as.character(.data$athleteId),
      athleteName = as.character(.data$athleteName),
      statTypeId = play_stat_types$id[
        match(.data$statType, play_stat_types$name)
      ],
      statType = as.character(.data$statType),
      stat = as.double(.data$stat)
    )
}
