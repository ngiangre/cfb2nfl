# Linking: assemble the player-season backbone and attach coach, conference-tier,
# and draft-outcome context by joining on stable keys (athlete id; school+season).
# Left joins throughout so the audit layer (decision 0005) can flag any silent
# row loss or unmatched keys.

#' Build the player-season backbone
#'
#' Collapses the long stats to one identity row per player-season-team
#' (dropping the category/statType/stat columns). This is the grain the
#' longitudinal change features and the draft outcome attach to.
#'
#' @param statistic_player_season Cleaned `statistic_player_season`
#'   (decision 0067); only the college rows build the backbone.
#' @param fact_membership_season Season membership fact, for the player's
#'   display name and position (the statistic table carries ids only).
#'
#' @return A tibble, one row per `(playerId, season, team)` with `player`,
#'   `conference` and `position`: the long stats collapsed (far fewer rows than
#'   `statistic_player_season`).
#' @seealso [link_coaches()], [link_tiers()] and
#'   [link_recruiting()], which attach context to it.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' stats <- load_fixture("statistic_player_season") # long: one row per stat
#' nrow(stats)
#' build_player_season(stats, load_fixture("fact_membership_season"))
#' }
build_player_season <- function(
  statistic_player_season,
  fact_membership_season
) {
  membership <- fact_membership_season |>
    dplyr::filter(.data$role == "college_player") |>
    dplyr::transmute(
      .data$identifier_value,
      season = as.integer(.data$season),
      player = dplyr::na_if(
        trimws(paste(
          tidyr::replace_na(.data$first_name, ""),
          tidyr::replace_na(.data$last_name, "")
        )),
        ""
      ),
      .data$position
    ) |>
    dplyr::distinct()
  statistic_player_season |>
    dplyr::filter(.data$league == "college_football_data") |>
    dplyr::left_join(
      membership,
      by = c("identifier_value", "season"),
      multiple = "all"
    ) |>
    # A season without a roster row (a walk-on year CFBD's roster misses)
    # still has a stat line; the name belongs to the person, so fill it
    # across seasons rather than blanking that year.
    dplyr::group_by(.data$identifier_value) |>
    tidyr::fill("player", .direction = "downup") |>
    dplyr::ungroup() |>
    dplyr::transmute(
      playerId = .data$identifier_value,
      .data$player,
      .data$season,
      team = .data$recorded_team_name,
      conference = .data$recorded_conference,
      .data$position
    ) |>
    dplyr::distinct()
}

#' Attach head-coach context to player-seasons
#'
#' Left-joins coaches on `school == team` and `season`. May introduce >1 row per
#' player-season if a school had multiple head coaches recorded in a year; the
#' audit layer reports any such row inflation.
#'
#' @param player_season Player-season backbone from [build_player_season()].
#' @param coaches Cleaned coaches from [clean_coaches()].
#'
#' @return `player_season` with `coach_id`, `coach_name` and the coach-season
#'   record and SP+ columns attached. One row per input row and coach, so a
#'   season with two head coaches yields two rows (`NA` coach columns where
#'   none is recorded).
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' ps <- build_player_season(
#'   load_fixture("statistic_player_season"),
#'   load_fixture("fact_membership_season")
#' )
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' out <- link_coaches(ps, coaches)
#' # Joe Burrow played for Urban Meyer at Ohio State, then Ed Orgeron at LSU.
#' out[out$playerId == "3915511", c("season", "team", "coach_name", "wins")]
#' }
link_coaches <- function(player_season, coaches) {
  # The spelled-out ps-chain column names (decision 0062): the coaches table
  # keeps its own familiar names; the player-season view renames them.
  dplyr::left_join(
    player_season,
    dplyr::rename(
      coaches,
      team = "school",
      coach_identifier = "coach_id",
      coach_conference = "conference",
      simple_rating_system = "srs",
      sp_plus_overall = "sp_overall",
      sp_plus_offense = "sp_offense",
      sp_plus_defense = "sp_defense"
    ),
    by = c("team", "season"),
    suffix = c("", "_coach"),
    # A school can have >1 head coach in a season (midseason changes); this
    # intentionally fans out and the audit layer reports the row inflation.
    relationship = "many-to-many"
  )
}

#' Attach season-aware conference tier
#'
#' Left-joins the `(season, conference) -> tier` lookup (decision 0003). Coverage
#' is guaranteed by [contract_conference_tiers()]; run that contract in the
#' pipeline so unmapped conferences fail fast rather than silently `NA`.
#'
#' @param player_season Player-season table with `season` and `conference`.
#' @param tiers Conference-tier lookup (the `conference_tiers` view schema).
#'
#' @return `player_season` with the same rows plus `tier` (integer, 3 Power /
#'   2 Group of 5 / 1 FCS and below) and `tier_label`; `NA` for a
#'   conference-season the lookup lacks.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' stats <- load_fixture("statistic_player_season")
#' tiers <- build_conference_tiers(stats)
#' out <- link_tiers(
#'   build_player_season(stats, load_fixture("fact_membership_season")),
#'   tiers
#' )
#' # Joe Burrow moves from Ohio State to LSU in 2018.
#' out[out$playerId == "3915511", c("season", "team", "conference", "tier_label")]
#' }
link_tiers <- function(player_season, tiers) {
  player_season |>
    dplyr::left_join(
      dplyr::select(tiers, "season", "conference", "tier", "tier_label"),
      by = c("season", "conference")
    )
}

#' Normalize a player name for guarded matching
#'
#' Lowercases, strips punctuation, collapses whitespace, and removes a trailing
#' generational suffix (Jr./Sr./II-V) so benign formatting differences don't
#' defeat a name-agreement check. Base R only (no new pipeline dependency).
#'
#' @param x Character vector of names.
#'
#' @return A character vector the length of `x`: lowercase, no punctuation,
#'   single spaces, trailing Jr./Sr./II-V removed (`NA` stays `NA`).
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' normalize_name(c(
#'   "T.J. Watt",
#'   "D'Andre Swift",
#'   "Will Anderson Jr.",
#'   "Jaxon Smith-Njigba"
#' ))
#' }
normalize_name <- function(x) {
  x <- tolower(x)
  # Drop periods/apostrophes so "T.J." matches "TJ" and "D'Andre" matches "DAndre".
  x <- gsub("[.'\u2019]", "", x)
  # Other separators (hyphens, etc.) become spaces so surnames still split.
  x <- gsub("[^a-z ]", " ", x)
  x <- gsub("\\s+", " ", trimws(x))
  x <- sub(" (jr|sr|ii|iii|iv|v)$", "", x)
  trimws(x)
}

#' Are two names plausible variants of one person's name?
#'
#' A looser check than exact [normalize_name()] agreement, for nickname,
#' legal-name, typo, and hyphenated-surname differences ("Chris Bispham" /
#' "Christopher Bispham", "Bryce Cabledue" / "Bryce Cabeldue", "Justin
#' Evans-Jenkins" / "Justin Evans"). Both the surname and the first name must be
#' compatible: equal, one a prefix of the other, a small edit distance, or a
#' shared token; first names may also just share an initial. Too loose to trust
#' alone, so [recruit_link_method()] only accepts it with a school + class year
#' match (decision 0036).
#'
#' With `initials = FALSE` a shared first initial is not enough (Donovan and
#' Devon Smith are two people); a common nickname then counts instead ("Mo" /
#' "Maurice"). [build_outcomes()] uses that stricter form for draft picks.
#'
#' @param a,b Character vectors of names (recycled).
#' @param initials Accept first names that only share an initial?
#' @return A logical vector; `NA` where either name is missing.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' name_variant("Chris Bispham", "Christopher Bispham")
#' name_variant("Justin Evans-Jenkins", "Justin Evans")
#' # A shared initial is enough by default, not with initials = FALSE.
#' name_variant("Donovan Smith", "Devon Smith")
#' name_variant("Donovan Smith", "Devon Smith", initials = FALSE)
#' name_variant("Mo Hurst", "Maurice Hurst", initials = FALSE)
#' }
name_variant <- function(a, b, initials = TRUE) {
  compatible <- function(x, y, max_dist) {
    x == y ||
      startsWith(x, y) ||
      startsWith(y, x) ||
      utils::adist(x, y)[1, 1] <= max_dist
  }
  mapply(
    function(a, b) {
      if (is.na(a) || is.na(b)) {
        return(NA)
      }
      ta <- strsplit(normalize_name(a), " ")[[1]]
      tb <- strsplit(normalize_name(b), " ")[[1]]
      if (length(ta) == 0 || length(tb) == 0) {
        return(FALSE)
      }
      la <- ta[length(ta)]
      lb <- tb[length(tb)]
      last_ok <- compatible(la, lb, 1L) || la %in% tb || lb %in% ta
      first_ok <- compatible(ta[1], tb[1], 2L) ||
        (initials && substr(ta[1], 1, 1) == substr(tb[1], 1, 1)) ||
        nickname_of(ta[1], tb[1]) ||
        any(utils::head(ta, -1) %in% tb) ||
        any(utils::head(tb, -1) %in% ta)
      last_ok && first_ok
    },
    a,
    b,
    USE.NAMES = FALSE
  )
}

#' Do two sources' names agree on one person?
#'
#' The draft-slot name guard: exact [normalize_name()] agreement **or** a
#' benign [name_variant()] (suffix, initial, nickname, hyphenated-surname and
#' typo differences: "Josh Allen" / "Josh Hines-Allen", "Pat Surtain II" /
#' "Patrick Surtain II"). Issue #243 measured the 115 slot-joined draft picks
#' the strict guard rejected: 103 are benign variants, 12 are real
#' disagreements between the same slot's two sources.
#'
#' @param a,b Character vectors of names (recycled).
#' @return A logical vector, `FALSE` where either name is missing.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' name_agrees("Josh Hines-Allen", "Josh Allen")
#' name_agrees("Donovan Smith", "Devon Smith")
#' }
name_agrees <- function(a, b) {
  !is.na(a) &
    !is.na(b) &
    (normalize_name(a) == normalize_name(b) | as.logical(name_variant(a, b)))
}

# Nicknames that are neither a prefix nor a small edit of the given name.
nickname_pairs <- c(
  mo = "maurice",
  obo = "ogbonnia",
  mike = "michael",
  bill = "william",
  bob = "robert",
  bobby = "robert",
  jim = "james",
  jimmy = "james",
  tony = "anthony",
  ted = "edward",
  dick = "richard",
  jack = "john",
  hank = "henry"
)
#' Is one first name a common nickname of the other?
#'
#' Looks both ways up `nickname_pairs`, the nicknames that are neither a
#' prefix nor a small edit of the given name ("Mo" / "Maurice", "Bob" /
#' "Robert"). Used by [name_variant()].
#'
#' @param x,y Single normalized first names ([normalize_name()]).
#' @return A single logical.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' nickname_of("bob", "robert")
#' nickname_of("robert", "bob")
#' nickname_of("rob", "robert")
#' }
nickname_of <- function(x, y) {
  any(nickname_pairs[x] %in% y, nickname_pairs[y] %in% x)
}

#' How a recruit record is linked to a college athlete id
#'
#' The recruiting `athleteId` collides across people (decision 0013), so an
#' id-joined recruit is trusted only when a guard passes. Exact name agreement
#' is the primary guard. Many athletes have no college name on file (no stat
#' line, never drafted), and many true matches differ only by a nickname or legal
#' name, so decision 0036 adds a **school + class year** guard: the recruit
#' committed to a team the athlete is rostered at in his first two roster
#' seasons, and that first season falls 0 to 2 years after the recruiting class.
#' Scored against the name guard, school + year keeps 99.8% of exact-name links
#' and passes an estimated 0.6% wrong-person pairs. Methods, in order:
#'
#' - `"name"`: names agree after [normalize_name()].
#' - `"name_variant"`: names are [name_variant()]s **and** school + year pass.
#' - `"school_year"`: no college name to check **and** school + year pass.
#' - `NA`: not linked (a name that disagrees is never rescued by school alone).
#'
#' @param player College name of the athlete (`NA` when none is on file).
#' @param recruit_name Recruit's name.
#' @param committed_to Recruit's committed school (CFBD team name).
#' @param hs_class Recruiting class year.
#' @param first_season The athlete's first roster season.
#' @param early_teams List of character vectors: teams the athlete is rostered
#'   at in his first two roster seasons.
#' @return A character vector of link methods, `NA` where not linked.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' recruit_link_method(
#'   player = c("Avery Brooks", "Chris Bispham", NA, "Drew Hollis"),
#'   recruit_name = c(
#'     "Avery Brooks",
#'     "Christopher Bispham",
#'     "Pat Quinn",
#'     "Jordan Hollins"
#'   ),
#'   committed_to = c("Alabama", "Rice", "Troy", "Troy"),
#'   hs_class = c(2023L, 2021L, 2022L, 2022L),
#'   first_season = c(2023L, 2021L, 2022L, 2022L),
#'   early_teams = list("Alabama", "Rice", "Troy", "Troy")
#' )
#' }
recruit_link_method <- function(
  player,
  recruit_name,
  committed_to,
  hs_class,
  first_season,
  early_teams
) {
  school_year <- mapply(
    function(c, t) !is.na(c) && c %in% t,
    committed_to,
    early_teams,
    USE.NAMES = FALSE
  ) &
    dplyr::coalesce((first_season - hs_class) %in% 0:2, FALSE)
  has_name <- !is.na(player)
  exact <- has_name &
    !is.na(recruit_name) &
    normalize_name(player) == normalize_name(recruit_name)
  variant <- has_name &
    dplyr::coalesce(name_variant(player, recruit_name), FALSE)
  dplyr::case_when(
    exact ~ "name",
    variant & school_year ~ "name_variant",
    !has_name & !is.na(recruit_name) & school_year ~ "school_year",
    .default = NA_character_
  )
}

#' Attach name-guarded high-school recruiting ratings
#'
#' Left-joins the per-athlete recruiting ratings ([clean_recruiting()]) onto the
#' player-season backbone on the string `playerId`, then **guards the join by
#' name**. The recruiting `athleteId` collides across different people
#' (decision 0013) — e.g. Cam Ward's id maps to a different recruit, Xavier Ward
#' — so a rating is trusted only when the recruiting name agrees with the
#' backbone `player` name after [normalize_name()]. Ratings from a
#' name-conflicting (wrong-person) link are set to `NA`; `recruit_matched`
#' records whether a validated rating was attached. The recruiting table is one
#' row per `playerId`, so the join is many-to-one and never inflates the
#' backbone.
#'
#' This is a display/feature enrichment kept off the model path for now;
#' wiring HS rating into the model is future work.
#'
#' @param player_season Player-season backbone from [build_player_season()]
#'   (carries the athlete `player` name).
#' @param recruiting Cleaned recruiting ratings from [clean_recruiting()].
#'
#' @return `player_season` with `hs_stars`, `hs_rating`, `hs_national_rank`,
#'   `hs_class`, and `recruit_matched` attached. Same row count as
#'   `player_season`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' ps <- build_player_season(
#'   load_fixture("statistic_player_season"),
#'   load_fixture("fact_membership_season")
#' )
#' out <- link_recruiting(ps, load_fixture("recruiting"))
#' # Id 301's recruit is Jordan Hollins, not Drew Hollis: no rating attaches.
#' dplyr::distinct(out, playerId, player, recruit_matched, hs_stars, hs_rating)
#' }
link_recruiting <- function(player_season, recruiting) {
  player_season |>
    dplyr::left_join(recruiting, by = "playerId") |>
    dplyr::mutate(
      recruit_matched = !is.na(.data$recruit_name) &
        normalize_name(.data$player) == normalize_name(.data$recruit_name),
      hs_stars = dplyr::if_else(
        .data$recruit_matched,
        .data$stars,
        NA_integer_
      ),
      hs_rating = dplyr::if_else(
        .data$recruit_matched,
        .data$rating,
        NA_real_
      ),
      hs_national_rank = dplyr::if_else(
        .data$recruit_matched,
        .data$national_rank,
        NA_integer_
      ),
      hs_class = dplyr::if_else(
        .data$recruit_matched,
        .data$hs_class,
        NA_integer_
      )
    ) |>
    dplyr::select(
      -dplyr::any_of(c(
        "recruit_name",
        "stars",
        "rating",
        "national_rank",
        "recruit_position",
        "committed_to"
      ))
    )
}

#' Assemble a player's college-through-NFL trajectory spine
#'
#' For a small registry of subjects, builds one row per player-season across
#' both stages (college roster + NFL roster) and attaches a **data-backed draft
#' status**. Draft status keys on the reliable nflverse `gsis_id`: presence in
#' `nfl_draft_picks` means drafted (with the draft year/round/overall attached),
#' absence means the player entered the NFL undrafted. Because `gsis_id` is
#' nflverse's own namespace shared by both the subject registry and the draft
#' table, this join needs no name guard (unlike the CFBD-side bridges in
#' [link_nfl_draft()] / [link_recruiting()]).
#'
#' The source tables may be lazy `arrow` Datasets (the published
#' `data/*.parquet`, read on their **cleaned** schema — decision 0018 — so
#' `roster` uses `playerId`, `nfl_rosters` uses `nfl_team`, and NFL tables key on
#' `gsis_id`) or in-memory tibbles; the pipeline runs the same dplyr verbs over
#' either and `collect()`s at the end. This encapsulates the data pull a blog
#' post would otherwise inline (decision 0015).
#'
#' @param subjects A registry tibble with `who` (display name), `cfb_athlete_id`
#'   (CFBD athlete id, string), and `gsis_id` (nflverse id, string).
#' @param roster College roster source ([membership_roster()] schema:
#'   `playerId`, `season`, `team`).
#' @param nfl_rosters NFL roster source ([membership_nfl_roster()] schema:
#'   `gsis_id`, `season`, `nfl_team`).
#' @param nfl_draft_picks NFL draft-pick source (cleaned
#'   `data/nfl_draft_picks.parquet` schema: `gsis_id`, `season`, `round`,
#'   `pick`). Lists drafted players only.
#'
#' @return A tibble, one row per subject player-season, with `who`,
#'   `cfb_athlete_id`, `season`, `team`, `stage` (`"College"`/`"NFL"`),
#'   `drafted` (logical), and `draft_year`/`draft_round`/`draft_overall`
#'   (`NA` for undrafted players), arranged by `who` then `season`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' subjects <- tibble::tibble(
#'   who = c("Joe Burrow", "Cam Ward"),
#'   cfb_athlete_id = c("3915511", "4688380"),
#'   gsis_id = c("00-0036442", "00-0040676")
#' )
#' spine <- build_player_trajectory(
#'   subjects,
#'   load_fixture("roster"),
#'   membership_nfl_roster(load_fixture("fact_membership_season")),
#'   load_fixture("nfl_draft_picks")
#' )
#' spine[c("who", "season", "team", "stage", "drafted", "draft_overall")]
#' }
build_player_trajectory <- function(
  subjects,
  roster,
  nfl_rosters,
  nfl_draft_picks
) {
  stopifnot(
    all(c("who", "cfb_athlete_id", "gsis_id") %in% names(subjects))
  )
  cfb_ids <- subjects$cfb_athlete_id
  gsis_ids <- subjects$gsis_id

  college <- roster |>
    dplyr::filter(.data$playerId %in% cfb_ids) |>
    dplyr::select(cfb_athlete_id = "playerId", "season", "team") |>
    dplyr::collect() |>
    dplyr::mutate(stage = "College")

  nfl <- nfl_rosters |>
    dplyr::filter(.data$gsis_id %in% gsis_ids) |>
    dplyr::distinct(.data$gsis_id, .data$season, .data$nfl_team) |>
    dplyr::collect() |>
    dplyr::rename(team = "nfl_team") |>
    dplyr::left_join(
      dplyr::select(subjects, "gsis_id", "cfb_athlete_id"),
      by = "gsis_id"
    ) |>
    dplyr::select("cfb_athlete_id", "season", "team") |>
    dplyr::mutate(stage = "NFL")

  # Drafted iff the nflverse gsis_id appears in the draft-pick table; collapse
  # to one row per player (a player is drafted at most once).
  draft_status <- nfl_draft_picks |>
    dplyr::filter(.data$gsis_id %in% gsis_ids) |>
    dplyr::select(
      "gsis_id",
      draft_year = "season",
      draft_round = "round",
      draft_overall = "pick"
    ) |>
    dplyr::collect() |>
    dplyr::distinct(.data$gsis_id, .keep_all = TRUE) |>
    dplyr::right_join(
      dplyr::select(subjects, "cfb_athlete_id", "gsis_id"),
      by = "gsis_id"
    ) |>
    dplyr::mutate(drafted = !is.na(.data$draft_year)) |>
    dplyr::select(
      "cfb_athlete_id",
      "drafted",
      "draft_year",
      "draft_round",
      "draft_overall"
    )

  dplyr::bind_rows(college, nfl) |>
    dplyr::left_join(
      dplyr::select(subjects, "who", "cfb_athlete_id"),
      by = "cfb_athlete_id"
    ) |>
    dplyr::left_join(draft_status, by = "cfb_athlete_id") |>
    dplyr::arrange(.data$who, .data$season)
}

#' Resolve a single player's NFL outcome (drafted or undrafted-signed)
#'
#' The general college->NFL bridge used by [player_dossier()]. Answers, for one
#' player, whether they reached the NFL and how: **drafted** (via the reliable
#' draft-slot bridge already in [link_nfl_draft()]) or **undrafted-signed** (via
#' a name-guarded match against `nfl_rosters`, which is the only way to catch a
#' UDFA — there is no draft slot to key on). This is deliberately an
#' **outcome/label** resolver kept off the model input path (leakage), and it
#' **never fabricates a link**: an ambiguous name match (multiple candidate
#' players that college/entry-window can't disambiguate) resolves to
#' `no-NFL-record` rather than a guessed id.
#'
#' Longevity (distinct NFL roster seasons, first/last season, career games) is
#' computed from the matched `gsis_id`; `right_censored` flags players whose last
#' roster season is the most recent one available (possibly still active), so
#' treat their longevity as a ">=" outcome (decision 0014).
#'
#' @param subject A one-row tibble/list with `playerId` (CFBD athlete id,
#'   string), `player` (name), and optionally `college` (CFBD school name) and
#'   `last_college_season` (int) used to bound the draft window and disambiguate
#'   name collisions.
#' @param picks_nfl CFBD picks bridged to nflverse ([link_nfl_draft()]).
#' @param nfl_rosters Cleaned NFL rosters ([clean_nfl_rosters()]); must carry
#'   `player_name`.
#' @param statistic_player_season Long player-season statistics
#'   ([build_statistic_player_season()]); its NFL rows (`gsis_id` is
#'   `identifier_value`) supply career games.
#'
#' @return A one-row tibble: `nfl_status`
#'   (`drafted`/`undrafted-signed`/`no-NFL-record`), `nfl_match_method`
#'   (`slot`/`name`/`name+college`/`name+window`/`none`), `gsis_id`,
#'   `draft_year`/`draft_round`/`draft_overall`, `nfl_seasons`,
#'   `nfl_first_season`, `nfl_last_season`, `nfl_games`, `right_censored`, and a
#'   human `note`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' picks_nfl <- link_nfl_draft(load_fixture("picks"), load_fixture("nfl_draft_picks"))
#' rosters <- membership_nfl_roster(load_fixture("fact_membership_season"))
#' stats <- load_fixture("statistic_player_season")
#' cols <- c("nfl_status", "nfl_match_method", "gsis_id", "draft_overall")
#' # Drafted: bridged by draft slot.
#' brooks <- tibble::tibble(
#'   playerId = "101",
#'   player = "Avery Brooks",
#'   last_college_season = 2025L
#' )
#' resolve_nfl_outcome(brooks, picks_nfl, rosters, stats)[cols]
#' # Undrafted: matched to an NFL roster by name.
#' dupree <- tibble::tibble(playerId = "201", player = "Cole Dupree")
#' resolve_nfl_outcome(dupree, picks_nfl, rosters, stats)[cols]
#' }
resolve_nfl_outcome <- function(
  subject,
  picks_nfl,
  nfl_rosters,
  statistic_player_season
) {
  stopifnot(all(c("playerId", "player") %in% names(subject)))
  pid <- as.character(subject$playerId[[1]])
  nm <- subject$player[[1]]
  coll <- if ("college" %in% names(subject)) {
    subject$college[[1]]
  } else {
    NA_character_
  }
  last_season <- if ("last_college_season" %in% names(subject)) {
    suppressWarnings(as.integer(subject$last_college_season[[1]]))
  } else {
    NA_integer_
  }

  picks_nfl <- dplyr::collect(picks_nfl)
  rosters <- nfl_rosters |>
    dplyr::select(
      "gsis_id",
      "player_name",
      "season",
      "college",
      "rookie_year"
    ) |>
    dplyr::collect()
  max_nfl_season <- suppressWarnings(max(rosters$season, na.rm = TRUE))

  longevity <- function(gsis) {
    if (is.na(gsis)) {
      return(list(
        seasons = NA_integer_,
        first = NA_integer_,
        last = NA_integer_,
        games = NA_integer_,
        censored = NA
      ))
    }
    seas <- rosters$season[rosters$gsis_id == gsis]
    seas <- seas[!is.na(seas)]
    games <- statistic_player_season |>
      dplyr::filter(
        .data$league == "national_football_league",
        .data$statistic == "games",
        .data$identifier_value == gsis
      ) |>
      dplyr::summarise(g = sum(.data$statistic_value, na.rm = TRUE)) |>
      dplyr::collect() |>
      dplyr::pull(.data$g)
    list(
      seasons = length(unique(seas)),
      first = if (length(seas)) min(seas) else NA_integer_,
      last = if (length(seas)) max(seas) else NA_integer_,
      games = if (length(games)) as.integer(games) else NA_integer_,
      censored = length(seas) > 0 && max(seas) >= max_nfl_season
    )
  }

  outcome <- function(status, method, gsis, dy, dr, do, note) {
    lg <- longevity(gsis)
    tibble::tibble(
      nfl_status = status,
      nfl_match_method = method,
      gsis_id = gsis,
      draft_year = as.integer(dy),
      draft_round = as.integer(dr),
      draft_overall = as.integer(do),
      nfl_seasons = lg$seasons,
      nfl_first_season = lg$first,
      nfl_last_season = lg$last,
      nfl_games = lg$games,
      right_censored = lg$censored,
      note = note
    )
  }

  # ---- drafted path: reliable draft-slot bridge (decision 0014) ----
  draft_rows <- dplyr::filter(picks_nfl, .data$playerId == pid)
  if (!is.na(last_season)) {
    # A career ending in season S drafts in S+1; bound to guard against the
    # cross-era collegeAthleteId reuse the picks table carries (decision 0011).
    draft_rows <- dplyr::filter(
      draft_rows,
      is.na(.data$year) |
        (.data$year >= last_season & .data$year <= last_season + 2L)
    )
  }
  draft_rows <- draft_rows |>
    dplyr::arrange(dplyr::desc(.data$year)) |>
    utils::head(1)
  if (nrow(draft_rows) == 1) {
    gsis <- draft_rows$gsis_id[[1]]
    return(outcome(
      "drafted",
      if (!is.na(gsis)) "slot" else "slot-unmatched",
      gsis,
      draft_rows$year[[1]],
      draft_rows$round[[1]],
      draft_rows$overall[[1]],
      if (!is.na(gsis)) {
        "Drafted; bridged to nflverse by draft slot."
      } else {
        "Drafted; no nflverse match at the draft slot (longevity unavailable)."
      }
    ))
  }

  # ---- undrafted path: name-guarded match against NFL rosters ----
  cands <- rosters |>
    dplyr::distinct(
      .data$gsis_id,
      .data$player_name,
      .data$college,
      .data$rookie_year
    ) |>
    dplyr::filter(normalize_name(.data$player_name) == normalize_name(nm))

  if (nrow(cands) == 0) {
    return(outcome(
      "no-NFL-record",
      "none",
      NA_character_,
      NA,
      NA,
      NA,
      "No drafted pick and no name match on an NFL roster."
    ))
  }

  method <- "name"
  if (dplyr::n_distinct(cands$gsis_id) > 1) {
    # Disambiguate a name collision by college, then by rookie-year window;
    # refuse to guess if neither resolves to a single player.
    narrowed <- cands
    if (!is.na(coll)) {
      by_college <- dplyr::filter(
        narrowed,
        normalize_name(.data$college) == normalize_name(coll)
      )
      if (dplyr::n_distinct(by_college$gsis_id) == 1) {
        narrowed <- by_college
        method <- "name+college"
      }
    }
    if (dplyr::n_distinct(narrowed$gsis_id) > 1 && !is.na(last_season)) {
      by_window <- dplyr::filter(
        narrowed,
        !is.na(.data$rookie_year) & .data$rookie_year == last_season + 1L
      )
      if (dplyr::n_distinct(by_window$gsis_id) == 1) {
        narrowed <- by_window
        method <- "name+window"
      }
    }
    if (dplyr::n_distinct(narrowed$gsis_id) != 1) {
      return(outcome(
        "no-NFL-record",
        "none",
        NA_character_,
        NA,
        NA,
        NA,
        paste0(
          "Ambiguous NFL name match (",
          dplyr::n_distinct(cands$gsis_id),
          " candidates); not linked to avoid a false attribution."
        )
      ))
    }
    cands <- narrowed
  }

  gsis <- unique(cands$gsis_id)[[1]]
  outcome(
    "undrafted-signed",
    method,
    gsis,
    NA,
    NA,
    NA,
    paste0("Undrafted; signed to an NFL roster (matched by ", method, ").")
  )
}

#' Bridge CFBD picks to nflverse ids and NFL outcomes
#'
#' Attaches nflverse player ids and headline NFL-career outcomes to CFBD `picks`
#' by **draft slot** — CFBD `(year, round, overall)` == nflverse
#' `(season, round, pick)`. This is the reliable bridge: CFBD `nflAthleteId` is a
#' different id namespace (0 of 4,350 recent picks match nflverse `espn_id`) and
#' name-only matching is collision-prone, whereas the slot join matched
#' 4,350/4,350 recent picks (99.7% carrying a `pfr_player_id`); decision 0014.
#'
#' A [name_agrees()] guard — [normalize_name()] agreement or a benign
#' [name_variant()] (issue #243) — nulls
#' the attached ids/outcomes whenever the CFBD and PFR names disagree, flagged by
#' `nfl_matched`; benign suffix/nickname differences (Will Anderson Jr. ↔ Will
#' Anderson) pass. The nflverse table is unique per slot, so the join is
#' many-to-one and never inflates `picks`. Picks outside the nflverse window
#' (e.g. pre-2010) simply find no slot and stay unmatched.
#'
#' Longevity note (decision 0014): `nfl_to` (last active NFL season) and
#' `nfl_games` are **right-censored** for recent draft classes still active —
#' treat them as "≥" outcomes, not completed careers.
#'
#' @param picks Cleaned CFBD picks from [clean_picks()].
#' @param nfl_draft_picks Cleaned nflverse draft picks from
#'   [clean_nfl_draft_picks()].
#'
#' @return `picks` with `gsis_id`, `pfr_player_id`, `nfl_to`, `nfl_games`,
#'   `nfl_seasons_started`, and the `nfl_matched` flag attached. Same row count
#'   as `picks`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' out <- link_nfl_draft(load_fixture("picks"), load_fixture("nfl_draft_picks"))
#' # The 2026 pick matches its nflverse slot and name; the 1985 pick has no slot.
#' out[c("year", "overall", "name", "gsis_id", "nfl_games", "nfl_matched")]
#' }
link_nfl_draft <- function(picks, nfl_draft_picks) {
  lookup <- nfl_draft_picks |>
    dplyr::transmute(
      year = .data$season,
      round = .data$round,
      overall = .data$pick,
      gsis_id = .data$gsis_id,
      pfr_player_id = .data$pfr_player_id,
      nfl_name = .data$pfr_player_name,
      nfl_to = .data$to,
      nfl_games = .data$games,
      nfl_seasons_started = .data$seasons_started
    )
  picks |>
    dplyr::left_join(lookup, by = c("year", "round", "overall")) |>
    dplyr::mutate(
      nfl_matched = name_agrees(.data$name, .data$nfl_name),
      dplyr::across(
        c("gsis_id", "pfr_player_id"),
        \(x) dplyr::if_else(.data$nfl_matched, x, NA_character_)
      ),
      dplyr::across(
        c("nfl_to", "nfl_games", "nfl_seasons_started"),
        \(x) dplyr::if_else(.data$nfl_matched, x, NA_integer_)
      )
    ) |>
    dplyr::select(-dplyr::any_of("nfl_name"))
}

# Pick-level coach links: the blog-analysis grain. A head coach is associated
# with a draftee, not their sole developer (CFBD has no assistant data), so the
# verb throughout is "coached under", never "produced". Two attribution rules
# are supported side by side because they answer different questions and
# disagree for a large share of picks (see plans/coaches-draftees.md).

#' Link draft picks to the head coaches who coached them
#'
#' Joins draft picks to head-coach seasons through the roster backbone
#' (`playerId` -> `(season, team)` -> `(school, season)`), restricted to roster
#' seasons **before** the draft year. Two attribution rules:
#'
#' * `last`: only the coach(es) of the player's final roster season before the
#'   draft (credit for the finished product).
#' * `any`: every coach the player had at least one roster season with,
#'   counted once per pick (everyone who oversaw part of the development). No
#'   minimum-exposure threshold: one season is credit.
#'
#' Schools with multiple recorded head coaches in a season (mid-season
#' changes, interims) credit **all** of them; the result is association, not
#' sole attribution.
#'
#' @param picks Cleaned picks with `playerId`, `year`, `overall`, `position`,
#'   `name`. Picks without a `playerId` are dropped (id coverage is ~100%
#'   from draft year 2011 on).
#' @param roster Roster backbone (`playerId`, `season`, `team`).
#' @param coaches Cleaned coach-seasons (`school`, `season`, `coach_id`,
#'   `coach_name`).
#' @param rule Attribution rule: `"last"` or `"any"`.
#' @param reused Optional character vector of reused athlete ids (from
#'   [reused_ids()]) to exclude; NULL keeps everything.
#' @param draft_year_min Minimum draft year to include (roster coverage starts
#'   in 2010, so early classes have truncated observable careers).
#'
#' @return One row per `(year, overall, coach_id)`: the pick columns plus
#'   `team`, `season` (the crediting roster season), and coach columns.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' picks <- load_fixture("picks")
#' roster <- load_fixture("roster")
#' coaches <- membership_coaches(
#'   load_fixture("fact_membership_season"),
#'   load_fixture("dimension_organization")
#' )
#' # Credit for the finished product: the coach of Brooks's final season.
#' link_coaches_picks(picks, roster, coaches, rule = "last")[c(
#'   "year",
#'   "name",
#'   "season",
#'   "coach_name"
#' )]
#' # Everyone he played under.
#' link_coaches_picks(picks, roster, coaches, rule = "any")[c(
#'   "year",
#'   "name",
#'   "season",
#'   "coach_name"
#' )]
#' }
link_coaches_picks <- function(
  picks,
  roster,
  coaches,
  rule = c("last", "any"),
  reused = NULL,
  draft_year_min = 2011L
) {
  rule <- rlang::arg_match(rule)
  stopifnot(
    all(c("playerId", "year", "overall") %in% names(picks)),
    all(c("playerId", "season", "team") %in% names(roster)),
    all(c("school", "season", "coach_id", "coach_name") %in% names(coaches))
  )
  p <- picks |>
    dplyr::filter(!is.na(.data$playerId), .data$year >= .env$draft_year_min)
  if (!is.null(reused)) {
    p <- dplyr::filter(p, !.data$playerId %in% .env$reused)
  }
  seasons <- p |>
    dplyr::inner_join(
      dplyr::distinct(roster, .data$playerId, .data$season, .data$team),
      by = "playerId",
      relationship = "many-to-many"
    ) |>
    dplyr::filter(.data$season < .data$year)
  if (rule == "last") {
    seasons <- seasons |>
      dplyr::group_by(.data$year, .data$overall) |>
      dplyr::filter(.data$season == max(.data$season)) |>
      dplyr::ungroup()
  }
  seasons |>
    dplyr::inner_join(
      dplyr::distinct(
        coaches,
        .data$school,
        .data$season,
        .data$coach_id,
        .data$coach_name
      ),
      by = dplyr::join_by(team == school, season)
    ) |>
    dplyr::distinct(
      .data$year,
      .data$overall,
      .data$coach_id,
      .keep_all = TRUE
    ) |>
    dplyr::select(
      "year",
      "overall",
      "position",
      "name",
      "playerId",
      "team",
      "season",
      "coach_id",
      "coach_name"
    )
}

#' Link a transfer's earlier CFBD id to his NFL id
#'
#' CFBD sometimes gives a transfer a new athlete id at his new school (Bo Nix
#' is `4567218` at Auburn and `4426338` at Oregon), so only the later id
#' carries his NFL outcome (issue #187, decision 0057). An id that never
#' entered the NFL is linked to an NFL entrant's id when the two share a
#' [normalize_name()] name and a hometown (city and state, ignoring case and
#' spaces), the earlier id's last season ends at most `max_gap` seasons
#' before the later id's first (a junior-college detour, never an overlap),
#' and the two together span at most `max_span` seasons (the
#' recycled-id bound of decision 0022). Only a match that is unique both ways
#' is kept; an ambiguous namesake, or a player with no hometown, is left
#' alone.
#'
#' A same-school split is the case where CFBD gives one player at one school
#' two ids, and the draft record carries the second one (Jonah Williams at
#' Alabama, `-1000822` on the roster and `4040726` on the 2019 picks). With
#' `picks`, a picks id that has no roster seasons is linked to an earlier
#' roster id by name, by the school that id last played for (the picks
#' `collegeTeam`) and by the season before the draft (`max_gap` applies to the
#' seasons between them). A hometown is compared only when both sides have one.
#' An earlier id that already links to a roster NFL id is not also linked to a
#' draft-only id: that three-id chain is left split, since a link chain is not
#' one link (decision 0057). Ids seen only in the game or play stat tables are
#' never candidates.
#'
#' @param outcomes Outcome rows built without links ([build_outcomes()]):
#'   `playerId`, `player`, `season`, `national_football_league_entry_event`.
#' @param roster Cleaned roster ([clean_roster()]) with `home_city` and
#'   `home_state`.
#' @param max_gap Most seasons off every roster between the two ids.
#' @param max_span Most seasons from the earlier id's first to the later id's
#'   last.
#' @param picks Optional cleaned picks ([clean_picks()]) for same-school
#'   splits. `NULL` links roster-to-roster splits only.
#'
#' @return A tibble, one row per linked earlier id: `playerId` (the earlier
#'   id), `linked_id` (the NFL entrant's id), `player`, `last_season`,
#'   `linked_first_season` (`NA` for a picks-only NFL id, which has no roster
#'   seasons), `gap_seasons`, `span_seasons` (first to last season over both
#'   ids; for a picks-only id, the first season to the season before the
#'   draft) and `hometown`.
#' @family link stage
#' @export
#' @examples
#' \dontrun{
#' # Joe Burrow, as if CFBD had given his Ohio State seasons their own id.
#' outcomes <- load_fixture("outcomes")
#' roster <- load_fixture("roster")
#' early <- outcomes$playerId == "3915511" & outcomes$team == "Ohio State"
#' outcomes$playerId[early] <- "3915512"
#' outcomes$national_football_league_entry_event[early] <- FALSE
#' roster$playerId[roster$playerId == "3915511" & roster$team == "Ohio State"] <- "3915512"
#' link_transfer_ids(outcomes, roster)
#' }
link_transfer_ids <- function(
  outcomes,
  roster,
  max_gap = 2L,
  max_span = 7L,
  picks = NULL
) {
  roster <- dplyr::collect(roster)
  school_key <- function(x) tolower(trimws(x))
  hometown_key <- function(city, state) {
    dplyr::if_else(
      is.na(city) | !nzchar(trimws(city)),
      NA_character_,
      paste0(
        tolower(trimws(city)),
        ", ",
        toupper(trimws(dplyr::coalesce(state, "")))
      )
    )
  }
  hometown <- roster |>
    # A blank city is no hometown; a blank state is common abroad.
    dplyr::filter(!is.na(.data$home_city), nzchar(trimws(.data$home_city))) |>
    dplyr::arrange(dplyr::desc(.data$season)) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::transmute(
      .data$playerId,
      hometown = hometown_key(.data$home_city, .data$home_state)
    )
  ids <- dplyr::collect(outcomes) |>
    dplyr::filter(!is.na(.data$player)) |>
    dplyr::summarise(
      player = dplyr::first(.data$player),
      first = min(.data$season),
      last = max(.data$season),
      nfl = any(.data$national_football_league_entry_event %in% TRUE),
      .by = "playerId"
    ) |>
    dplyr::mutate(
      norm = normalize_name(.data$player),
      # The surname buckets the name-variant candidates (#244); the exact
      # first-name compatibility is name_agrees() on the joined pairs.
      surname = sub(".* ", "", .data$norm)
    )
  with_home <- dplyr::inner_join(ids, hometown, by = "playerId")
  candidates <- dplyr::inner_join(
    dplyr::filter(with_home, !.data$nfl),
    dplyr::filter(with_home, .data$nfl),
    by = c("surname", "hometown"),
    suffix = c("", "_nfl"),
    # A shared surname and hometown fans out both ways; uniqueness below.
    relationship = "many-to-many"
  ) |>
    dplyr::filter(name_agrees(.data$player, .data$player_nfl)) |>
    # An exact name match outranks a variant: fold on a variant only when
    # no exact candidate exists for the id (#244).
    dplyr::mutate(
      .norm_nfl = normalize_name(.data$player_nfl),
      exact = .data$norm == .data$.norm_nfl
    ) |>
    dplyr::filter(.data$exact | !any(.data$exact), .by = "playerId_nfl") |>
    dplyr::transmute(
      .data$playerId,
      linked_id = .data$playerId_nfl,
      .data$player,
      last_season = .data$last,
      linked_first_season = .data$first_nfl,
      gap_seasons = .data$first_nfl - .data$last - 1L,
      span_seasons = .data$last_nfl - .data$first + 1L,
      .data$hometown
    )
  one_to_one <- function(x) {
    x |>
      dplyr::filter(
        .data$gap_seasons >= 0L,
        .data$gap_seasons <= .env$max_gap,
        .data$span_seasons <= .env$max_span
      ) |>
      dplyr::filter(dplyr::n() == 1L, .by = "playerId") |>
      dplyr::filter(dplyr::n() == 1L, .by = "linked_id")
  }
  links <- one_to_one(candidates)
  if (!is.null(picks)) {
    picks <- dplyr::collect(picks)
    picks_ids <- unique(as.character(picks$collegeAthleteId))
    # A picks id on a roster is an NFL id with college seasons, which the
    # roster-to-roster rule above handles; only draft-only ids are split here.
    draft <- picks |>
      dplyr::filter(
        !is.na(.data$collegeAthleteId),
        !as.character(.data$collegeAthleteId) %in% roster$playerId
      ) |>
      dplyr::transmute(
        linked_id = as.character(.data$collegeAthleteId),
        surname = sub(".* ", "", normalize_name(.data$name)),
        name = .data$name,
        norm = normalize_name(.data$name),
        school = school_key(.data$collegeTeam),
        year = as.integer(.data$year),
        draft_hometown = hometown_key(
          .data$hometownInfo_city,
          .data$hometownInfo_state
        )
      )
    last_school <- roster |>
      dplyr::inner_join(
        dplyr::select(ids, "playerId", "last"),
        by = "playerId"
      ) |>
      dplyr::filter(.data$season == .data$last) |>
      dplyr::transmute(.data$playerId, school = school_key(.data$team)) |>
      dplyr::distinct()
    school_candidates <- ids |>
      dplyr::select("playerId", "player", "surname", "norm", "first", "last") |>
      dplyr::filter(!.data$playerId %in% picks_ids) |>
      dplyr::inner_join(last_school, by = "playerId") |>
      dplyr::left_join(hometown, by = "playerId") |>
      dplyr::inner_join(
        draft,
        by = c("surname", "school"),
        relationship = "many-to-many"
      ) |>
      dplyr::filter(name_agrees(.data$player, .data$name)) |>
      # An exact name match outranks a variant (#244), as in the
      # roster-to-roster branch.
      dplyr::mutate(exact = .data$norm.x == .data$norm.y) |>
      dplyr::filter(.data$exact | !any(.data$exact), .by = "linked_id") |>
      dplyr::filter(
        is.na(.data$hometown) |
          is.na(.data$draft_hometown) |
          .data$hometown == .data$draft_hometown
      ) |>
      dplyr::transmute(
        .data$playerId,
        .data$linked_id,
        .data$player,
        last_season = .data$last,
        linked_first_season = NA_integer_,
        gap_seasons = .data$year - .data$last - 1L,
        span_seasons = .data$year - .data$first,
        .data$hometown
      )
    # A candidate that is a duplicate record, not a transfer: a second roster
    # id for the same man at the same school (same surname, first names within
    # a prefix like Matt/Matthew, seasons overlapping), means his real career
    # is the companion id and the pick belongs there. Linking it here would
    # re-route his draft label away from the real career (Matt Wells,
    # Mississippi State 2012 vs 2010-2014, issue #190).
    prefix_first <- function(a, b) {
      a <- tolower(trimws(a))
      b <- tolower(trimws(b))
      a == b |
        (pmin(nchar(a), nchar(b)) >= 3L &
          (startsWith(a, b) | startsWith(b, a)))
    }
    candidate_ids <- dplyr::distinct(school_candidates, .data$playerId)
    roster_names <- roster |>
      dplyr::filter(!is.na(.data$first_name), !is.na(.data$last_name)) |>
      dplyr::summarise(
        first_name = dplyr::first(.data$first_name),
        last_name = dplyr::first(.data$last_name),
        .by = "playerId"
      )
    cand_span_school <- roster |>
      dplyr::inner_join(candidate_ids, by = "playerId") |>
      dplyr::inner_join(
        dplyr::select(ids, "playerId", "first", "last"),
        by = "playerId"
      ) |>
      dplyr::transmute(
        .data$playerId,
        .data$first,
        .data$last,
        school = school_key(.data$team)
      ) |>
      dplyr::distinct()
    duplicate_records <- cand_span_school |>
      dplyr::inner_join(
        roster |>
          dplyr::transmute(
            companion_id = .data$playerId,
            companion_season = .data$season,
            school = school_key(.data$team)
          ),
        by = "school",
        relationship = "many-to-many"
      ) |>
      dplyr::filter(
        .data$companion_id != .data$playerId,
        .data$companion_season >= .data$first,
        .data$companion_season <= .data$last
      ) |>
      dplyr::inner_join(
        dplyr::rename(
          roster_names,
          companion_first = "first_name",
          companion_last = "last_name"
        ),
        by = c("companion_id" = "playerId")
      ) |>
      dplyr::inner_join(roster_names, by = "playerId") |>
      dplyr::filter(
        tolower(trimws(.data$last_name)) ==
          tolower(trimws(.data$companion_last)),
        prefix_first(.data$first_name, .data$companion_first)
      ) |>
      dplyr::distinct(.data$playerId) |>
      dplyr::pull(.data$playerId)
    school_candidates <- dplyr::filter(
      school_candidates,
      !.data$playerId %in% duplicate_records
    )
    # An earlier id already linked to an NFL id is left alone: a third id on
    # the draft table would make a chain, which the contract forbids.
    school_links <- school_candidates |>
      dplyr::filter(!.data$playerId %in% links$linked_id) |>
      one_to_one()
    links <- one_to_one(dplyr::bind_rows(links, school_links))
  }
  dplyr::arrange(links, .data$playerId)
}

#' Link draft early declarations to CFBD athlete ids
#'
#' Declaration lists (one row per declared player, from the annual NFL
#' underclassmen releases; decision 0072) carry only a name, a school and a
#' draft year, so linking goes through the same guarded name + school
#' pattern as [link_combine()]'s second tier (decision 0013): the
#' declaration's name must match a college player's name, the player's
#' final pre-draft season must be within two years of the draft, the
#' school must agree with that final season's team via
#' [link_school_key()], a recycled id must have plausible seasons
#' (decision 0022), and a row links only when exactly one candidate
#' survives. Ambiguity is never guessed away: unmatched rows stay
#' unmatched.
#'
#' @param declarations A data frame with `draft_year` (integer), `name` and
#'   `school` (character); extra columns pass through.
#' @param rosters A data frame of college player-seasons with `playerId`
#'   (string CFBD athlete id), `season`, `team` (recorded team name) and
#'   `player` (display name).
#' @param reused Player ids flagged by [reused_ids()]; only trusted within
#'   three seasons of the draft year.
#' @return `declarations` with `playerId` (NA when unmatched) and
#'   `link_method` (`name_school` or `unmatched`).
#' @family link stage
#' @examples
#' \dontrun{
#' # Declaration lists carry only names; the link resolves the athlete id.
#' rosters <- tibble::tibble(
#'   playerId = "10",
#'   season = 2025L,
#'   team = "Ohio State",
#'   player = "Caleb Downs"
#' )
#' link_declarations(
#'   tibble::tibble(draft_year = 2026, name = "Caleb Downs", school = "Ohio State"),
#'   rosters
#' )
#' }
link_declarations <- function(declarations, rosters, reused = character()) {
  if (!nrow(declarations)) {
    return(
      declarations |>
        dplyr::mutate(playerId = character(0), link_method = character(0))
    )
  }
  ros <- rosters |>
    dplyr::filter(!is.na(.data$playerId)) |>
    dplyr::transmute(
      .data$playerId,
      .data$season,
      team = .data$team,
      player = .data$player
    ) |>
    dplyr::distinct() |>
    dplyr::collect()
  plausible <- function(ids, dy) {
    near <- ros |>
      dplyr::filter(.data$playerId %in% ids[ids %in% reused]) |>
      dplyr::distinct(.data$playerId, .data$season)
    vapply(
      seq_along(ids),
      \(i) {
        if (is.na(ids[i]) || !ids[i] %in% reused) {
          return(TRUE)
        }
        s <- near$season[near$playerId == ids[i]]
        any(s >= dy[i] - 3L & s <= dy[i] - 1L)
      },
      logical(1)
    )
  }
  name_ids <- ros |>
    dplyr::mutate(.name = normalize_name(.data$player)) |>
    dplyr::distinct(.data$playerId, .data$.name)
  d <- declarations |>
    dplyr::mutate(
      .row = dplyr::row_number(),
      .dy = as.integer(.data$draft_year),
      .name = normalize_name(.data$name),
      .school = link_school_key(.data$school)
    )
  linked <- d |>
    dplyr::select(".row", ".dy", ".name", ".school") |>
    dplyr::inner_join(name_ids, by = ".name", relationship = "many-to-many") |>
    dplyr::inner_join(
      dplyr::select(ros, "playerId", "season", "team"),
      by = "playerId",
      relationship = "many-to-many"
    ) |>
    dplyr::filter(.data$season < .data$.dy) |>
    dplyr::group_by(.data$.row, .data$playerId, .data$.dy) |>
    dplyr::summarise(
      last_pre = max(.data$season),
      school_ok = any(
        link_school_key(.data$team)[.data$season == .data$last_pre] ==
          .data$.school[1]
      ),
      .groups = "drop"
    ) |>
    dplyr::filter(.data$last_pre >= .data$.dy - 2L, .data$school_ok) |>
    dplyr::filter(plausible(.data$playerId, .data$.dy)) |>
    dplyr::group_by(.data$.row) |>
    dplyr::filter(dplyr::n_distinct(.data$playerId) == 1L) |>
    dplyr::ungroup() |>
    dplyr::distinct(.data$.row, playerId = .data$playerId)
  d |>
    dplyr::left_join(linked, by = ".row") |>
    dplyr::mutate(
      link_method = dplyr::if_else(
        is.na(.data$playerId),
        "unmatched",
        "name_school"
      )
    ) |>
    dplyr::select(-".row", -".dy", -".name", -".school")
}

#' Read the committed early-declaration lists
#'
#' Binds the per-draft-year CSVs produced by `data-raw/scrape-declarations.R`
#' (decision 0072: Wikipedia CC BY-SA lists 2011-2019, official-release facts
#' 2020-2026) into one tibble. The files are committed, so this reads no
#' source and costs no API call; each January's new list is appended as
#' another `<year>.csv`.
#'
#' @return A tibble with `name`, `position`, `school`, `declaration_type`,
#'   `drafted_by`, `draft_pick`, `draft_year`, `source_url`, `source_kind`,
#'   `official_url`, `retrieved`.
#' @param path Directory holding the per-draft-year `<year>.csv` files.
#' @family link stage
#' @keywords internal
#' @examples
#' \dontrun{
#' # The committed lists, ready for link_declarations(). The guard keeps the
#' # example offline-safe: the CSVs live only in the repo checkout.
#' if (dir.exists("data-raw/declarations")) {
#'   declarations <- read_declarations()
#'   table(declarations$draft_year)
#' }
#' }
read_declarations <- function(path = "data-raw/declarations") {
  files <- sort(list.files(path, pattern = "[.]csv$", full.names = TRUE))
  files <- files[!grepl("manifest", basename(files))]
  if (!length(files)) {
    cli::cli_abort("No declaration CSVs in {.path {path}}.")
  }
  dplyr::bind_rows(lapply(files, \(f) {
    tibble::as_tibble(utils::read.csv(f))
  }))
}
