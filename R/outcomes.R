# Outcomes: the person-period dependent-variable table (decision 0032). One row
# per player-season in the model population, carrying the eligibility clock and
# the drafted / NFL-entry / NFL-success labels so downstream models query the
# dependent variable directly — no further derivation at model time. NFL labels
# are outcomes only, never model inputs (leakage; decision 0014).

#' Map CFBD ids to the person their labels are built on
#'
#' A transfer's earlier id folds into his linked NFL id (decision 0057);
#' every other id maps to itself.
#'
#' @param id_links Transfer id links ([link_transfer_ids()]): `playerId`,
#'   `linked_id`; `NULL` or zero rows for none.
#' @return A function from a character vector of ids to person ids.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' links <- tibble::tibble(playerId = "4567218", linked_id = "4426338")
#' transfer_person_map(links)(c("4567218", "1"))
#' }
transfer_person_map <- function(id_links) {
  if (is.null(id_links) || nrow(id_links) == 0) {
    return(identity)
  }
  function(id) {
    dplyr::coalesce(id_links$linked_id[match(id, id_links$playerId)], id)
  }
}

#' Matched early declarations as distinct person-draft-year pairs
#'
#' Feature F28 (decision 0072): unmatched declarations (no `playerId`) drop,
#' and each id is folded to its person.
#'
#' @param declarations Matched declarations ([link_declarations()]):
#'   `playerId`, `draft_year`; `NULL` or zero rows for none.
#' @param to_person An id map ([transfer_person_map()]).
#' @return A tibble of distinct `playerId`, `draft_year` (integer), or `NULL`
#'   when there are no declarations.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' decl <- tibble::tibble(playerId = c("1", NA), draft_year = c(2024, 2024))
#' declared_person_years(decl, identity)
#' }
declared_person_years <- function(declarations, to_person) {
  if (is.null(declarations)) {
    return(NULL)
  }
  declarations <- dplyr::collect(declarations)
  if (nrow(declarations) == 0) {
    return(NULL)
  }
  declarations |>
    dplyr::filter(!is.na(.data$playerId)) |>
    dplyr::mutate(
      playerId = to_person(.data$playerId),
      draft_year = as.integer(.data$draft_year)
    ) |>
    dplyr::distinct(.data$playerId, .data$draft_year)
}

#' One display name per player for the outcome name guards
#'
#' The stat-line name first; a roster-only player is named by his latest
#' roster row, else his latest pick. Players left without a name skip every
#' name-guarded match.
#'
#' @param ps_pop Stat-line player-seasons: `playerId`, `player`.
#' @param roster Optional roster: `playerId`, `season`, `first_name`,
#'   `last_name`.
#' @param picks_nfl Bridged picks: `playerId`, `year`, optional `name`.
#' @return A tibble of distinct `playerId`, `player`.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' outcomes_player_names(
#'   load_fixture("ps_pop"),
#'   load_fixture("roster_enrolled"),
#'   load_fixture("picks_nfl")
#' )
#' }
outcomes_player_names <- function(ps_pop, roster, picks_nfl) {
  has_roster_names <- !is.null(roster) &&
    all(c("first_name", "last_name") %in% names(roster))
  roster_names <- if (has_roster_names) {
    roster |>
      dplyr::filter(!is.na(.data$first_name), !is.na(.data$last_name)) |>
      dplyr::arrange(dplyr::desc(.data$season)) |>
      dplyr::transmute(
        .data$playerId,
        player = paste(.data$first_name, .data$last_name)
      )
  }
  pick_names <- if ("name" %in% names(picks_nfl)) {
    picks_nfl |>
      dplyr::filter(!is.na(.data$playerId), !is.na(.data$name)) |>
      dplyr::arrange(dplyr::desc(.data$year)) |>
      dplyr::transmute(.data$playerId, player = .data$name)
  }
  dplyr::bind_rows(
    dplyr::distinct(ps_pop, .data$playerId, .data$player),
    roster_names,
    pick_names
  ) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE)
}

#' Build the person-period outcome table
#'
#' Assembles the modeling labels at the player-season grain. Given `roster`,
#' every row is one season `s` a player spends on a college roster, plus any
#' stat-line season without a roster row (decision 0050; [outcomes_backbone()]);
#' without it, the stat-line seasons in `ps_pop` alone. Each row carries
#' `has_stat_line`, the season tier of its team (given `team_season`), the
#' player's first roster season, and:
#'
#' - an **eligibility clock** anchored at high-school graduation `h`
#'   (`high_school_graduation_year`): the draft following `s` is `d = s + 1`, the player is
#'   draft-eligible when `d - h >= min_years_since_high_school_graduation` (3 for 2010-2026);
#' - **drafted** labels for draft `d` (event flag, round, overall pick, round
#'   group) from the one-pick-per-player lookup (decision 0011);
#' - **NFL entry** labels: `outcome_signed_undrafted_free_agent_next_draft` (name-guarded match against
#'   NFL rosters for undrafted players, decision 0013/0014) and the combined
#'   `outcome_national_football_league_entry_next_draft` / type / fixed-horizon flag;
#' - **NFL success** labels: made the regular-season roster and rookie games in
#'   the entry year;
#' - **survival bookkeeping**: event time, event indicator, end-of-season
#'   status, and administrative right-censoring (`outcome_observed_next_draft`).
#'   `status_end_of_season = "final_roster_season_without_national_football_league_entry"` marks the last observed
#'   season with no draft or NFL roster, without checking eligibility. It
#'   differs from the career-level `eligibility_exhausted` in
#'   [career_end_status()], which counts the clock across the whole career.
#'
#' An NFL entry later than the draft after the player's latest row before it
#' (a season off every roster, or a roster that skips seasons) lands on that
#' row, whose `draft_year` and eligibility clock then describe the entry's
#' draft, so every entrant has exactly one entry row. A pick whose CFBD id is outside the
#' population links by name + college team when the match is unique. The
#' undrafted name guard skips any `gsis_id` that belongs to a draft pick and
#' any NFL debut before the player's last stat season (namesakes).
#' A roster-only player has no stat-line name; a pick on his id supplies one,
#' and a player with no name gets no name-guarded match.
#'
#' Rows whose outcome year is after `last_complete_draft` carry `NA` outcomes and
#' `status_end_of_season = "censored"` — administrative right-censoring, never a
#' fabricated 0.
#'
#' `high_school_graduation_year` comes from the name-guarded recruiting link (`hs_class`,
#' decision 0013); when unavailable it is **imputed** as the first observed
#' college season (a direct HS enrollee's class, decision 0051), taking
#' the earlier of the first roster season and the first stat season, and
#' `high_school_graduation_year_imputed` is set to 1, so models can filter or flag the mis-timed
#' clock (redshirts, JUCO, late enrollees).
#'
#' @param ps_pop Stat-line population (the `ps_pop` target: player-seasons
#'   with a stat line, reused ids excluded). Must carry `playerId`, `player`,
#'   `season`; `team` enables the name + school pick fallback.
#' @param career Per-player career summary from [build_career_summary()] (roster
#'   backbone; used for the last observed college season).
#' @param recruiting Cleaned recruiting ratings (see [clean_recruiting()]).
#' @param picks_nfl CFBD picks bridged to nflverse ([link_nfl_draft()]).
#' @param nfl_rosters Cleaned NFL rosters (see [clean_nfl_rosters()]).
#' @param statistic_player_season Long player-season statistics (see
#'   [build_statistic_player_season()]); the NFL `games` rows give games by
#'   `(gsis_id, season)`.
#' @param nfl_draft_picks Optional nflverse draft picks
#'   (see [clean_source()]); their `gsis_id`s join the CFBD picks'
#'   as drafted players the undrafted name guard must never link.
#' @param k Fixed-horizon window (in draft classes) for
#'   `outcome_national_football_league_entry_by_next_draft_plus_k`.
#' @param min_years_since_high_school_graduation Required gap between HS graduation and the draft
#'   (3 for 2010-2026; stored as a column so it can vary by draft year later).
#' @param last_complete_draft Last NFL draft class with complete outcome data
#'   (default [last_complete_nfl_draft()]).
#' @param roster Optional cleaned roster ([clean_roster()]). Given, the grain
#'   is every roster player-season (decision 0050).
#' @param team_season Optional team-season table ([build_team_season()]),
#'   the source of each row's `tier`.
#' @param id_links Optional transfer id links ([link_transfer_ids()],
#'   decision 0057): each `playerId` is folded into its `linked_id`, so the
#'   labels, the eligibility clock and the survival bookkeeping are built
#'   over the person's seasons on both ids.
#' @param declarations Optional matched early-declaration records
#'   ([link_declarations()] over the committed lists, decision 0072): one row
#'   per declared player, with `playerId` (the matched CFBD id; unmatched
#'   rows carry `NA` and contribute nothing) and `draft_year`. Sets the
#'   `declared_early` label: TRUE on the row whose `draft_year` is the
#'   declaration's draft, FALSE on an observed row in a covered draft year,
#'   NA outside the covered years (no list exists) and on censored rows.
#'   Without it the column is all NA.
#'
#' @return A tibble, one row per `(playerId, season)` in
#'   [outcomes_backbone()]. Each row keeps its own CFBD `playerId`;
#'   `person_identifier` is the id the person's labels were built on (the NFL id for
#'   a folded transfer id, else `playerId`).
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' outcomes <- build_outcomes(
#'   load_fixture("ps_pop"),
#'   load_fixture("career"),
#'   load_fixture("recruiting"),
#'   load_fixture("picks_nfl"),
#'   membership_nfl_roster(load_fixture("fact_membership_season")),
#'   load_fixture("statistic_player_season"),
#'   load_fixture("nfl_draft_picks"),
#'   last_complete_draft = 2026L,
#'   roster = load_fixture("roster_enrolled"),
#'   team_season = load_fixture("team_season")
#' )
#' # Each player's latest season: drafted, signed undrafted, eligibility
#' # exhausted with no NFL, and still playing (censored).
#' cols <- c(
#'   "playerId",
#'   "season",
#'   "draft_year",
#'   "draft_eligible",
#'   "status_end_of_season"
#' )
#' dplyr::slice_max(outcomes, season, by = playerId)[cols]
#' }
build_outcomes <- function(
  ps_pop,
  career,
  recruiting,
  picks_nfl,
  nfl_rosters,
  statistic_player_season,
  nfl_draft_picks = NULL,
  k = 1L,
  min_years_since_high_school_graduation = 3L,
  last_complete_draft = last_complete_nfl_draft(),
  roster = NULL,
  team_season = NULL,
  id_links = NULL,
  declarations = NULL
) {
  # ---- backbone: one row per (playerId, season) ------------------------------
  ps_pop <- dplyr::collect(ps_pop)
  picks_nfl <- dplyr::collect(picks_nfl)
  career <- dplyr::collect(career)
  if (!is.null(roster)) {
    roster <- dplyr::collect(roster)
  }
  # Each row keeps its own CFBD id; the labels are built per person, with a
  # transfer's earlier id folded into his NFL id (decision 0057).
  row_ids <- outcomes_backbone(ps_pop, roster, career) |>
    dplyr::select("playerId", "season")
  to_person <- transfer_person_map(id_links)
  row_ids$person_identifier <- to_person(row_ids$playerId)
  if (!is.null(id_links) && nrow(id_links) > 0) {
    # One person on two rows in a season is two people, not a transfer.
    stopifnot(!anyDuplicated(row_ids[c("person_identifier", "season")]))
    ps_pop$playerId <- to_person(ps_pop$playerId)
    picks_nfl$playerId <- to_person(picks_nfl$playerId)
    recruiting <- dplyr::mutate(
      dplyr::collect(recruiting),
      playerId = to_person(.data$playerId)
    )
    if (!is.null(roster)) {
      roster$playerId <- to_person(roster$playerId)
    }
    career <- career |>
      dplyr::mutate(playerId = to_person(.data$playerId)) |>
      dplyr::summarise(
        first_season = min(.data$first_season),
        last_season = max(.data$last_season),
        .by = "playerId"
      )
  }
  # Early declarations (decision 0072 / feature F28): matched (person, draft
  # year) pairs; the folded id is the person the labels are built on.
  declared <- declared_person_years(declarations, to_person)
  has_decls <- !is.null(declared)
  decl_lo <- if (has_decls) min(declared$draft_year) else NA_integer_
  decl_hi <- if (has_decls) max(declared$draft_year) else NA_integer_

  backbone <- outcomes_backbone(ps_pop, roster, career) |>
    dplyr::left_join(
      outcomes_player_names(ps_pop, roster, picks_nfl),
      by = "playerId"
    )

  players <- backbone |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      player = dplyr::first(.data$player),
      first_row_season = min(.data$season),
      last_row_season = max(.data$season),
      first_stat_season = min_or_na(.data$season[.data$has_stat_line]),
      last_stat_season = max_or_na(.data$season[.data$has_stat_line]),
      .groups = "drop"
    ) |>
    # Roster-grain last season (may extend past the last stat season — a
    # no-stat final year still means "no further college season").
    dplyr::left_join(
      career |>
        dplyr::select(
          "playerId",
          career_first_season = "first_season",
          career_last_season = "last_season"
        ),
      by = "playerId"
    ) |>
    dplyr::mutate(
      # A third of stat players are on a roster before their first stat line
      # (redshirts, linemen, pre-2016 defenders), so the roster dates the
      # start of college better than the stats do.
      first_season = pmin(
        .data$career_first_season,
        .data$first_row_season,
        na.rm = TRUE
      ),
      # The later of the two observations is "no further college season";
      # a backbone with stats past the roster would otherwise make the
      # censored event time collapse to 0 or less.
      last_season = pmax(
        .data$career_last_season,
        .data$last_row_season,
        na.rm = TRUE
      )
    )

  # ---- eligibility clock ------------------------------------------------------
  # HS graduation year: name-guarded recruiting hs_class, else imputed.
  # A person with folded ids can have a recruiting row on each; the
  # earliest name-matched class wins.
  hs_classes <- recruiting |>
    dplyr::select("playerId", "recruit_name", "hs_class") |>
    dplyr::inner_join(
      dplyr::select(players, "playerId", "player"),
      by = "playerId"
    ) |>
    dplyr::filter(
      (normalize_name(.data$player) == normalize_name(.data$recruit_name)) %in%
        TRUE
    ) |>
    dplyr::summarise(
      hs_class_matched = min_or_na(stats::na.omit(.data$hs_class)),
      .by = "playerId"
    )
  hs <- players |>
    dplyr::left_join(hs_classes, by = "playerId") |>
    dplyr::mutate(
      high_school_graduation_year_imputed = is.na(.data$hs_class_matched),
      # A recruiting class is the year a player enrolls (96% of matched
      # recruits' first roster season), so a direct enrollee's class is his
      # first college season (decision 0051).
      high_school_graduation_year = dplyr::coalesce(
        .data$hs_class_matched,
        .data$first_season
      )
    ) |>
    dplyr::select(
      "playerId",
      "high_school_graduation_year",
      "high_school_graduation_year_imputed",
      "last_season",
      first_roster_season = "career_first_season"
    )

  backbone <- backbone |>
    dplyr::group_by(.data$playerId) |>
    dplyr::mutate(next_season = dplyr::lead(.data$season)) |>
    dplyr::ungroup() |>
    dplyr::left_join(hs, by = "playerId") |>
    dplyr::mutate(
      draft_year = .data$season + 1L,
      is_first_roster_season = (.data$season == .data$first_roster_season) %in%
        TRUE
    )

  # ---- season-aware tier from the row's team (decision 0003) -----------------
  if (!is.null(team_season)) {
    row_team <- dplyr::bind_rows(
      if ("team" %in% names(ps_pop)) {
        dplyr::distinct(ps_pop, .data$playerId, .data$season, .data$team)
      },
      if (!is.null(roster)) {
        dplyr::distinct(roster, .data$playerId, .data$season, .data$team)
      }
    ) |>
      dplyr::filter(!is.na(.data$team)) |>
      # The stat-line team first; a mid-season second team is dropped.
      dplyr::distinct(.data$playerId, .data$season, .keep_all = TRUE)
    backbone <- backbone |>
      dplyr::left_join(row_team, by = c("playerId", "season")) |>
      dplyr::left_join(
        dplyr::collect(team_season) |>
          dplyr::select("team", "season", "tier", "tier_label"),
        by = c("team", "season")
      )
  }

  # The declaration draft year rides on the person; rows that are not the
  # declared draft fall through to FALSE (observed) or NA (censored).
  if (has_decls) {
    backbone <- dplyr::left_join(
      backbone,
      dplyr::rename(declared, decl_draft_year = "draft_year"),
      by = "playerId"
    )
  } else {
    backbone$decl_draft_year <- NA_integer_
  }

  # ---- drafted labels (decision 0011: one pick per player, draft window) -----
  pick_lookup <- picks_nfl |>
    dplyr::filter(!is.na(.data$playerId), .data$year %in% 2010:2027) |>
    dplyr::arrange(.data$playerId, dplyr::desc(.data$year)) |>
    dplyr::distinct(.data$playerId, .keep_all = TRUE) |>
    dplyr::transmute(
      .data$playerId,
      pick_draft_year = as.integer(.data$year),
      pick_round = as.integer(.data$round),
      pick_overall = as.integer(.data$overall),
      gsis_id
    ) |>
    # CFBD id reuse can surface an era-collision pick (decision 0011): a draft
    # year at or before the player's first college season is impossible for a
    # real career, so the whole link is nulled rather than trusted.
    dplyr::left_join(
      dplyr::select(players, "playerId", "first_season", "last_season"),
      by = "playerId"
    ) |>
    # The same entry window as the UDFA match: a pick years after the last
    # college season is another person on a recycled id, not a late entry.
    dplyr::filter(
      .data$pick_draft_year > .data$first_season,
      .data$pick_draft_year <= .data$last_season + 2L
    ) |>
    dplyr::select(-"first_season", -"last_season")

  # A pick whose CFBD id is not in the population (the pick and the stat line
  # carry different ids, e.g. Zay Jones) links by name + college team, only
  # when exactly one player and one pick match, within the entry window.
  pop_teams <- if ("team" %in% names(ps_pop) || !is.null(roster)) {
    dplyr::bind_rows(
      if ("team" %in% names(ps_pop)) dplyr::select(ps_pop, "playerId", "team"),
      if (!is.null(roster)) dplyr::select(roster, "playerId", "team")
    ) |>
      dplyr::distinct(.data$playerId, .data$team)
  }
  if (!is.null(pop_teams)) {
    # Fail loudly rather than quietly dropping the recovered picks.
    stopifnot(all(c("name", "collegeTeam") %in% names(picks_nfl)))
    fallback <- picks_nfl |>
      dplyr::filter(
        .data$year %in% 2010:2027,
        is.na(.data$playerId) | !.data$playerId %in% players$playerId
      ) |>
      dplyr::transmute(
        pick_key = dplyr::row_number(),
        norm = normalize_name(.data$name),
        team = .data$collegeTeam,
        pick_draft_year = as.integer(.data$year),
        pick_round = as.integer(.data$round),
        pick_overall = as.integer(.data$overall),
        .data$gsis_id
      ) |>
      dplyr::inner_join(
        players |>
          dplyr::filter(
            !.data$playerId %in% pick_lookup$playerId,
            !is.na(.data$player)
          ) |>
          dplyr::transmute(
            .data$playerId,
            norm = normalize_name(.data$player),
            .data$first_season,
            .data$last_season
          ) |>
          dplyr::inner_join(pop_teams, by = "playerId"),
        by = c("norm", "team"),
        relationship = "many-to-many"
      ) |>
      dplyr::filter(
        .data$pick_draft_year > .data$first_season,
        .data$pick_draft_year <= .data$last_season + 2L
      ) |>
      dplyr::distinct(.data$pick_key, .data$playerId, .keep_all = TRUE) |>
      dplyr::filter(dplyr::n() == 1L, .by = "pick_key") |>
      dplyr::filter(dplyr::n() == 1L, .by = "playerId")
    pick_lookup <- dplyr::bind_rows(
      pick_lookup,
      dplyr::select(fallback, dplyr::all_of(names(pick_lookup)))
    )
    # A second pass for names that differ by a nickname or a spelling
    # (Mitchell / Mitch Trubisky, Dawaune / Dawuane Smoot): the same school,
    # surname and window, a strict name variant, and one candidate each way.
    pick_rows <- picks_nfl |>
      dplyr::filter(
        .data$year %in% 2010:2027,
        is.na(.data$playerId) | !.data$playerId %in% players$playerId
      ) |>
      dplyr::transmute(
        pick_key = dplyr::row_number(),
        pick_name = .data$name,
        team = .data$collegeTeam,
        pick_draft_year = as.integer(.data$year),
        pick_round = as.integer(.data$round),
        pick_overall = as.integer(.data$overall),
        .data$gsis_id
      ) |>
      dplyr::filter(!.data$pick_key %in% fallback$pick_key)
    surname <- function(x) sub(".* ", "", normalize_name(x))
    variant <- pick_rows |>
      dplyr::mutate(last = surname(.data$pick_name)) |>
      dplyr::inner_join(
        players |>
          dplyr::filter(
            !.data$playerId %in% pick_lookup$playerId,
            !is.na(.data$player)
          ) |>
          dplyr::transmute(
            .data$playerId,
            .data$player,
            last = surname(.data$player),
            .data$first_season,
            .data$last_season
          ) |>
          dplyr::inner_join(pop_teams, by = "playerId"),
        by = c("last", "team"),
        relationship = "many-to-many"
      ) |>
      dplyr::filter(
        .data$pick_draft_year > .data$first_season,
        .data$pick_draft_year <= .data$last_season + 2L
      )
    if (nrow(variant) > 0) {
      variant <- variant |>
        dplyr::filter(as.logical(name_variant(
          .data$pick_name,
          .data$player,
          initials = FALSE
        ))) |>
        dplyr::distinct(.data$pick_key, .data$playerId, .keep_all = TRUE) |>
        dplyr::filter(dplyr::n() == 1L, .by = "pick_key") |>
        dplyr::filter(dplyr::n() == 1L, .by = "playerId") |>
        dplyr::select(dplyr::all_of(names(pick_lookup)))
      pick_lookup <- dplyr::bind_rows(pick_lookup, variant)
    }
  }
  # Any gsis that belongs to a draft pick is a drafted player, never a UDFA.
  drafted_gsis <- unique(stats::na.omit(c(
    picks_nfl$gsis_id,
    if (!is.null(nfl_draft_picks)) dplyr::collect(nfl_draft_picks)$gsis_id
  )))

  # ---- UDFA entry: name-guarded roster match for undrafted players ----------
  # No draft slot to key on, so the match is by normalized name; an ambiguous
  # name (multiple candidate gsis_ids) resolves to no link rather than a guess
  # (decision 0014). Candidates are bounded to plausible entry windows.
  rosters <- nfl_rosters |>
    dplyr::distinct(.data$gsis_id, .data$player_name) |>
    dplyr::collect()
  gsis_first <- nfl_rosters |>
    dplyr::distinct(.data$gsis_id, .data$season) |>
    dplyr::collect() |>
    dplyr::filter(!is.na(.data$gsis_id)) |>
    dplyr::group_by(.data$gsis_id) |>
    dplyr::summarise(nfl_first_season = min(.data$season), .groups = "drop")

  udfa_map <- players |>
    dplyr::filter(
      !.data$playerId %in% pick_lookup$playerId,
      !is.na(.data$player)
    ) |>
    dplyr::transmute(
      .data$playerId,
      norm = normalize_name(.data$player),
      # The same person cannot debut in the NFL before his last stat season:
      # an earlier first NFL season is a namesake. Rosters can list a player
      # a season past his debut (roster lag), so the roster does not bound it.
      entry_lo = dplyr::coalesce(.data$last_stat_season, .data$last_season) +
        1L,
      entry_hi = .data$last_season + 2L
    ) |>
    dplyr::inner_join(
      dplyr::mutate(
        dplyr::filter(rosters, !.data$gsis_id %in% drafted_gsis),
        norm = normalize_name(.data$player_name)
      ) |>
        dplyr::select("norm", "gsis_id"),
      by = "norm",
      # Name candidates fan out both ways (shared names); the summarise below
      # keeps only players with exactly one candidate.
      relationship = "many-to-many"
    ) |>
    dplyr::left_join(gsis_first, by = "gsis_id") |>
    # Bound candidates to a plausible entry window by their actual first NFL
    # season (rookie_year is NA for some long-tenured players, so it cannot be
    # the gate — same-name veterans would slip through and poison the labels).
    dplyr::filter(
      .data$nfl_first_season >= .data$entry_lo &
        .data$nfl_first_season <= .data$entry_hi
    ) |>
    dplyr::group_by(.data$playerId) |>
    dplyr::summarise(
      n_candidates = dplyr::n_distinct(.data$gsis_id),
      udfa_gsis = dplyr::first(.data$gsis_id),
      .groups = "drop"
    ) |>
    dplyr::filter(.data$n_candidates == 1L) |>
    dplyr::select("playerId", "udfa_gsis") |>
    dplyr::left_join(gsis_first, by = c("udfa_gsis" = "gsis_id"))

  # ---- NFL success lookups: roster presence and games by (gsis, season) -----
  roster_seasons <- nfl_rosters |>
    dplyr::distinct(.data$gsis_id, .data$season) |>
    dplyr::collect() |>
    dplyr::filter(!is.na(.data$gsis_id)) |>
    dplyr::mutate(on_roster = TRUE)
  games_lookup <- statistic_player_season |>
    dplyr::filter(
      .data$league == "national_football_league",
      .data$statistic == "games"
    ) |>
    dplyr::select("identifier_value", "season", "statistic_value") |>
    dplyr::collect() |>
    dplyr::rename(gsis_id = "identifier_value") |>
    dplyr::filter(!is.na(.data$gsis_id)) |>
    dplyr::group_by(.data$gsis_id, .data$season) |>
    dplyr::summarise(
      entry_games = sum(.data$statistic_value, na.rm = TRUE),
      .groups = "drop"
    )

  # ---- assemble the person-period outcomes -----------------------------------
  out <- backbone |>
    dplyr::left_join(pick_lookup, by = "playerId") |>
    dplyr::left_join(udfa_map, by = "playerId") |>
    dplyr::mutate(
      gsis_id = dplyr::coalesce(.data$gsis_id, .data$udfa_gsis),
      entry_year = dplyr::coalesce(
        .data$pick_draft_year,
        .data$nfl_first_season
      )
    ) |>
    dplyr::mutate(
      is_entry_row = (.data$season ==
        max_or_na(.data$season[.data$season + 1L <= .data$entry_year])) %in%
        TRUE,
      .by = "playerId"
    ) |>
    dplyr::mutate(
      # The year this row's outcome is decided: the next draft, except on the
      # player's latest row before his NFL entry, when the entry comes later
      # (a season off every roster, or a roster that skips seasons).
      event_year = dplyr::if_else(
        .data$is_entry_row & .data$entry_year > .data$draft_year,
        .data$entry_year,
        .data$draft_year
      ),
      # The row's draft and its eligibility clock describe that same draft.
      draft_year = .data$event_year,
      years_since_high_school_graduation = .data$draft_year -
        .data$high_school_graduation_year,
      min_years_since_high_school_graduation = as.integer(
        .env$min_years_since_high_school_graduation
      ),
      draft_eligible = .data$years_since_high_school_graduation >=
        .data$min_years_since_high_school_graduation,
      outcome_observed_next_draft = .data$event_year <=
        .env$last_complete_draft,
      outcome_drafted_next_draft = dplyr::if_else(
        .data$outcome_observed_next_draft,
        !is.na(.data$pick_draft_year) &
          .data$pick_draft_year == .data$event_year,
        NA
      ),
      outcome_draft_round_next_draft = dplyr::if_else(
        .data$outcome_drafted_next_draft %in% TRUE,
        .data$pick_round,
        NA_integer_
      ),
      outcome_draft_pick_next_draft = dplyr::if_else(
        .data$outcome_drafted_next_draft %in% TRUE,
        .data$pick_overall,
        NA_integer_
      ),
      outcome_draft_round_group_next_draft = dplyr::case_when(
        !.data$outcome_observed_next_draft ~ NA_character_,
        .data$outcome_drafted_next_draft %in%
          TRUE &
          .data$pick_round == 1L ~ "round_1",
        .data$outcome_drafted_next_draft %in%
          TRUE &
          .data$pick_round <= 3L ~ "rounds_2_to_3",
        .data$outcome_drafted_next_draft %in% TRUE ~ "rounds_4_to_7",
        TRUE ~ "undrafted"
      ),
      # FALSE (not NA) for observed undrafted players with no roster match —
      # only censored rows carry NA (dict: "else 0 (NA when censored)"). A
      # drafted player is FALSE here by mutual exclusivity, even when the pick
      # year differs from this row's draft year.
      outcome_signed_undrafted_free_agent_next_draft = dplyr::case_when(
        !.data$outcome_observed_next_draft ~ NA,
        .data$outcome_drafted_next_draft %in% TRUE ~ FALSE,
        !is.na(.data$nfl_first_season) ~
          .data$event_year == .data$nfl_first_season,
        TRUE ~ FALSE
      ),
      outcome_national_football_league_entry_next_draft = dplyr::if_else(
        .data$outcome_observed_next_draft,
        dplyr::coalesce(.data$outcome_drafted_next_draft, FALSE) |
          dplyr::coalesce(
            .data$outcome_signed_undrafted_free_agent_next_draft,
            FALSE
          ),
        NA
      ),
      outcome_national_football_league_entry_type_next_draft = dplyr::case_when(
        !.data$outcome_observed_next_draft ~ NA_character_,
        .data$outcome_drafted_next_draft %in% TRUE ~ paste0(
          "drafted_",
          dplyr::case_when(
            .data$pick_round == 1L ~ "round_1",
            .data$pick_round <= 3L ~ "rounds_2_to_3",
            TRUE ~ "rounds_4_to_7"
          )
        ),
        .data$outcome_signed_undrafted_free_agent_next_draft %in%
          TRUE ~ "undrafted_free_agent",
        TRUE ~ "none"
      ),
      outcome_national_football_league_entry_by_next_draft_plus_k = dplyr::if_else(
        .data$outcome_observed_next_draft,
        !is.na(.data$entry_year) &
          .data$entry_year <= .data$event_year + as.integer(.env$k) - 1L,
        NA
      )
    ) |>
    dplyr::left_join(
      roster_seasons,
      by = c("gsis_id", "event_year" = "season")
    ) |>
    dplyr::left_join(
      games_lookup,
      by = c("gsis_id", "event_year" = "season")
    ) |>
    dplyr::mutate(
      outcome_made_roster_entry_year = dplyr::if_else(
        .data$outcome_national_football_league_entry_next_draft %in% TRUE,
        dplyr::coalesce(.data$on_roster, FALSE),
        NA
      ),
      outcome_rookie_games_entry_year = dplyr::if_else(
        .data$outcome_national_football_league_entry_next_draft %in% TRUE,
        as.integer(dplyr::coalesce(.data$entry_games, 0)),
        NA_integer_
      ),
      outcome_source = dplyr::case_when(
        .data$outcome_drafted_next_draft %in% TRUE ~ "draft_table",
        .data$outcome_signed_undrafted_free_agent_next_draft %in%
          TRUE |
          .data$outcome_made_roster_entry_year %in% TRUE ~ "roster_table",
        TRUE ~ "none"
      ),
      # Declared early for the draft this row's outcome is about (feature F28,
      # decision 0072). NA outside the covered draft years (no list exists)
      # and on censored rows, like every other label.
      declared_early = dplyr::case_when(
        !.env$has_decls |
          (!is.na(.env$decl_lo) &
            (.data$draft_year < .env$decl_lo |
              .data$draft_year > .env$decl_hi)) ~ NA,
        .data$decl_draft_year == .data$draft_year &
          .data$outcome_observed_next_draft ~ TRUE,
        .data$outcome_observed_next_draft ~ FALSE,
        TRUE ~ NA
      )
    )

  # ---- survival bookkeeping (player-level constants) -------------------------
  # Only the first two columns depend on the player's other rows; they come
  # from a stable sort rather than a grouped mutate over ~100,000 players.
  out <- eligibility_clock(out) |>
    dplyr::mutate(
      # Event time in years since HS: entry draft year for entrants (even when
      # the eligibility clock says they were never eligible — an early entrant
      # or an imputed-HS mis-timing — the positivity contract flags nonsense),
      # else the last observed draft year (right-censored).
      years_to_national_football_league_entry = dplyr::if_else(
        !is.na(.data$entry_year),
        .data$entry_year - .data$high_school_graduation_year,
        (.data$last_season + 1L) - .data$high_school_graduation_year
      ),
      national_football_league_entry_event = !is.na(.data$entry_year),
      exhausted = .data$season == .data$last_season,
      status_end_of_season = dplyr::case_when(
        !.data$outcome_observed_next_draft ~ "censored",
        .data$outcome_drafted_next_draft %in% TRUE ~ "drafted",
        .data$outcome_signed_undrafted_free_agent_next_draft %in%
          TRUE ~ "signed_undrafted_free_agent",
        .data$exhausted ~ "final_roster_season_without_national_football_league_entry",
        .data$next_season == .data$season + 1L ~ "continuing",
        TRUE ~ "left_data"
      )
    ) |>
    dplyr::select(
      -dplyr::any_of(c(
        "next_season",
        "career_first_season",
        "career_last_season",
        "first_season",
        "last_stat_season",
        "first_stat_season",
        "recruit_name",
        "hs_class",
        "hs_matched",
        "hs_class_matched",
        "pick_draft_year",
        "pick_round",
        "pick_overall",
        "udfa_gsis",
        "nfl_first_season",
        "n_candidates",
        "entry_year",
        "entry_games",
        "on_roster",
        "exhausted",
        "first_eligible_season",
        "is_entry_row",
        "first_row_season",
        "last_row_season",
        "event_year",
        "decl_draft_year"
      ))
    )

  out <- out |>
    dplyr::relocate(
      dplyr::any_of(c(
        "playerId",
        "player",
        "season",
        "has_stat_line",
        "team",
        "tier",
        "tier_label",
        "first_roster_season",
        "is_first_roster_season",
        "high_school_graduation_year",
        "high_school_graduation_year_imputed",
        "last_season",
        "draft_year",
        "years_since_high_school_graduation",
        "min_years_since_high_school_graduation",
        "draft_eligible",
        "eligible_season_index"
      ))
    )

  # No silent fan-out: the outcome join must preserve the population grain.
  stopifnot(
    nrow(out) == nrow(backbone),
    !any(duplicated(out[c("playerId", "season")]))
  )
  # Back to each row's own CFBD id, the person alongside.
  out <- row_ids |>
    dplyr::inner_join(
      dplyr::rename(out, person_identifier = "playerId"),
      by = c("person_identifier", "season")
    ) |>
    dplyr::relocate("playerId", "person_identifier")
  stopifnot(nrow(out) == nrow(row_ids))
  out
}

#' Player-seasons in the outcome population
#'
#' The `(playerId, season)` grain of [build_outcomes()]: every stat-line
#' player-season in `ps_pop`, plus, given `roster`, every roster player-season
#' of a player in `career` (which already excludes recycled ids, decision
#' 0022). `has_stat_line` marks the seasons from `ps_pop`.
#'
#' @param ps_pop Stat-line population (the `ps_pop` target).
#' @param roster Optional cleaned roster ([clean_roster()]); `NULL` keeps the
#'   stat-line population alone.
#' @param career Career summary ([build_career_summary()]); required with `roster`.
#'
#' @return A tibble of `playerId`, `season`, `has_stat_line`, one row per
#'   player-season, sorted.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' ps_pop <- load_fixture("ps_pop") # stat-line seasons only
#' backbone <- outcomes_backbone(
#'   ps_pop,
#'   load_fixture("roster"),
#'   load_fixture("career")
#' )
#' # Burrow's early roster seasons join with has_stat_line = FALSE.
#' backbone[backbone$playerId == "3915511", ]
#' }
outcomes_backbone <- function(ps_pop, roster = NULL, career = NULL) {
  stat <- dplyr::collect(ps_pop) |>
    dplyr::distinct(.data$playerId, .data$season) |>
    dplyr::mutate(has_stat_line = TRUE)
  if (!is.null(roster)) {
    stopifnot(!is.null(career))
    on_roster <- dplyr::collect(roster) |>
      dplyr::filter(.data$playerId %in% dplyr::collect(career)$playerId) |>
      dplyr::distinct(.data$playerId, .data$season)
    stat <- dplyr::full_join(stat, on_roster, by = c("playerId", "season")) |>
      dplyr::mutate(has_stat_line = dplyr::coalesce(.data$has_stat_line, FALSE))
  }
  dplyr::arrange(stat, .data$playerId, .data$season)
}

#' Roster seasons listed before the player enrolled
#'
#' CFBD's `/roster` sometimes lists a player in seasons before he arrived,
#' copying his static record backwards (issue #114). The copy is identical to
#' his real rows, so it can only be detected against a known high-school
#' class: a season earlier than the class on a name-matched recruiting record
#' (the name guard of decision 0013). Unrecruited players' early seasons, such
#' as Joe Burrow's 2014 at Ohio State, stay undetected. A player with a stat
#' line before his class was in college then, so it is the class that is wrong
#' (a transfer or junior-college record); none of his seasons are flagged.
#' Recycled ids ([reused_players()], decision 0022) are never flagged: their
#' early seasons belong to an earlier person on the same id, and dropping
#' them would shorten the id's span and let it past the recycled-id
#' exclusion.
#'
#' The one implementation of the `roster_enrolled` target and the roster the
#' DuckDB views build on (decision 0081): lazy tables in, lazy table out.
#'
#' @param roster Lazy roster with `playerId`, `season`, `first_name`,
#'   `last_name`; every column is kept.
#' @param recruiting Lazy recruiting with `playerId`, `recruit_name`,
#'   `hs_class`.
#' @param college_stat_lines Lazy college stat lines with `playerId` and `season`
#'   (the pipeline passes `player_stats`, so no NFL table is upstream).
#' @param max_span Longest plausible career in seasons ([reused_players()]).
#'
#' @return A lazy table: `roster` without the pre-enrollment seasons.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' # CFBD lists Joe Burrow on the 2013 roster, a year before his 2014 class: a
#' # static copy of his later record.
#' roster <- load_fixture("roster")
#' copy <- dplyr::mutate(
#'   roster[roster$playerId == "3915511" & roster$season == 2014, ],
#'   season = 2013L
#' )
#' roster <- dplyr::bind_rows(copy, roster)
#' enrolled <- compute_derived(
#'   build_roster_enrolled,
#'   roster = roster,
#'   recruiting = load_fixture("recruiting"),
#'   college_stat_lines = load_fixture("player_stats")
#' )
#' nrow(roster) - nrow(enrolled)
#' }
build_roster_enrolled <- function(
  roster,
  recruiting,
  college_stat_lines,
  max_span = 7L
) {
  check_columns(roster, c("playerId", "season", "first_name", "last_name"))
  check_columns(recruiting, c("playerId", "recruit_name", "hs_class"))
  check_columns(college_stat_lines, c("playerId", "season"))
  classes <- recruiting |>
    dplyr::filter(!is.na(.data$hs_class)) |>
    dplyr::select("playerId", "recruit_name", "hs_class") |>
    dplyr::anti_join(reused_players(roster, max_span), by = "playerId")
  early_stat <- college_stat_lines |>
    dplyr::distinct(.data$playerId, .data$season) |>
    dplyr::inner_join(classes, by = "playerId") |>
    dplyr::filter(.data$season < .data$hs_class) |>
    dplyr::distinct(.data$playerId)
  pre_enrollment <- roster |>
    dplyr::select("playerId", "season", "first_name", "last_name") |>
    dplyr::inner_join(
      dplyr::anti_join(classes, early_stat, by = "playerId"),
      by = "playerId"
    ) |>
    # R's paste() spells a missing name "NA"; keep that.
    dplyr::filter(
      .data$season < .data$hs_class,
      !!normalize_name_expr(
        paste0(
          coalesce(first_name, "NA"),
          " ",
          coalesce(last_name, "NA")
        )
      ) ==
        !!normalize_name_expr(recruit_name)
    ) |>
    dplyr::distinct(.data$playerId, .data$season)
  dplyr::anti_join(roster, pre_enrollment, by = c("playerId", "season"))
}

#' Minimum or maximum, `NA` for an empty vector
#'
#' `min()` and `max()` warn and return `Inf` on an empty vector; these
#' return an integer `NA` instead, for summaries over groups that can be
#' empty (a player with no stat season).
#'
#' @param x A numeric vector.
#' @return A single value: the minimum (or maximum) of `x`, or `NA_integer_`
#'   when `x` is empty.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' min_or_na(c(2024L, 2022L))
#' min_or_na(integer())
#' max_or_na(c(2024L, 2022L))
#' }
min_or_na <- function(x) if (length(x)) min(x) else NA_integer_
#' @rdname min_or_na
max_or_na <- function(x) if (length(x)) max(x) else NA_integer_

#' Outcome rows with their person
#'
#' `outcomes` rows keep their own CFBD id; `person_identifier` groups a transfer
#' CFBD split across two ids (decision 0057). This adds `person_identifier` as a copy
#' of `playerId` when a table predates the column, so a builder can count
#' people either way.
#'
#' @param outcomes Rows of the `outcomes` table ([build_outcomes()]).
#' @return `outcomes` with a `person_identifier` column.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' with_person_id(tibble::tibble(playerId = "101", season = 2025L))
#' }
with_person_id <- function(outcomes) {
  if (!"person_identifier" %in% names(outcomes)) {
    outcomes$person_identifier <- outcomes$playerId
  }
  outcomes
}

#' The person-season unit: backbone, eligibility clock and person key
#'
#' `person_season` is the modeling unit under its ontology name (F26 slice 9,
#' decision 0062): [build_outcomes()] without the label columns — one row per
#' `(playerId, season)` of the outcome population, carrying `has_stat_line`,
#' the row's team and season tier, the eligibility clock
#' (`high_school_graduation_year` through `eligible_season_index`, including
#' the `draft_year` the row's outcome is decided in) and the player's
#' `person_key` resolved through [build_dimension_identifier()] (CFBD athlete
#' namespace; one key across a split transfer's two ids). `person_identifier`
#' (decision 0057) stays alongside; group by `person_key` to count people.
#'
#' A DERIVED table: materialized into the DuckDB bundle, not published as a
#' standalone parquet (decision 0041). The labels live only in `outcomes`, so
#' a feature table can be built from `person_season` with no leakage path.
#'
#' @param outcomes The outcome table ([build_outcomes()]).
#' @param dimension_identifier The identifier dimension
#'   ([build_dimension_identifier()]).
#'
#' @return A tibble, one row per `(playerId, season)` in `outcomes`, with
#'   `person_key` and no label columns.
#' @family outcomes stage
#' @export
#' @examples
#' \dontrun{
#' ps <- build_person_season(
#'   load_fixture("outcomes"),
#'   load_fixture("dimension_identifier")
#' )
#' names(ps)
#' }
build_person_season <- function(outcomes, dimension_identifier) {
  n <- nrow(dplyr::collect(outcomes))
  out <- dplyr::collect(outcomes) |>
    dplyr::select(dplyr::any_of(c(
      "playerId",
      "person_identifier",
      "player",
      "season",
      "has_stat_line",
      "team",
      "tier",
      "tier_label",
      "first_roster_season",
      "is_first_roster_season",
      "high_school_graduation_year",
      "high_school_graduation_year_imputed",
      "last_season",
      "draft_year",
      "years_since_high_school_graduation",
      "min_years_since_high_school_graduation",
      "draft_eligible",
      "eligible_season_index"
    )))
  keys <- dplyr::collect(dimension_identifier) |>
    dplyr::filter(
      .data$namespace == "college_football_data_athlete",
      .data$identifier_value %in% out$playerId
    ) |>
    dplyr::select(playerId = "identifier_value", "person_key") |>
    dplyr::distinct()
  stopifnot(!anyDuplicated(keys$playerId))
  out <- out |>
    dplyr::left_join(keys, by = "playerId") |>
    dplyr::relocate("person_key", .after = "person_identifier")
  stopifnot(nrow(out) == n)
  out
}

#' Each player's running count of draft-eligible seasons
#'
#' Adds `eligible_season_index` (the player's n-th draft-eligible season, in
#' row order, `NA` on ineligible rows) and `first_eligible_season` to rows
#' of one or more players, without grouping.
#'
#' @param data Tibble with `playerId`, `season` and logical `draft_eligible`.
#' @return `data` with the two columns added, in its original row order.
#' @family outcomes stage
#' @keywords internal
#' @examples
#' \dontrun{
#' eligibility_clock(
#'   data.frame(
#'     playerId = c("a", "a", "b"),
#'     season = c(2020L, 2021L, 2020L),
#'     draft_eligible = c(FALSE, TRUE, TRUE)
#'   )
#' )
#' }
eligibility_clock <- function(data) {
  eligible <- data$draft_eligible
  if (anyNA(eligible) || anyNA(data$playerId)) {
    return(
      data |>
        dplyr::mutate(
          eligible_season_index = dplyr::if_else(
            .data$draft_eligible,
            cumsum(.data$draft_eligible),
            NA_integer_
          ),
          first_eligible_season = dplyr::first(
            .data$season[.data$draft_eligible]
          ),
          .by = "playerId"
        )
    )
  }
  # Radix order is stable, so ties keep the player's row order.
  ord <- order(data$playerId, method = "radix")
  back <- integer(length(ord))
  back[ord] <- seq_along(ord)
  runs <- player_runs(data$playerId[ord])
  flag <- eligible[ord]
  counted <- run_cumsum(as.integer(flag), runs)
  first_of_group <- data$season[ord][flag][match(
    seq_len(max(runs$group, 0L)),
    runs$group[flag]
  )]
  data$eligible_season_index <- dplyr::if_else(
    flag,
    counted,
    NA_integer_
  )[back]
  data$first_eligible_season <- first_of_group[runs$group][back]
  data
}
