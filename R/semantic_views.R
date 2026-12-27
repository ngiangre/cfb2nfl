# Semantic-layer DuckDB views (F26 slice 10): `career_summary`, `team_season`
# and `team_draft` as pure SQL over base tables, replacing the R builders'
# materialized tables. Each query rebuilds the legacy roster / coaches / games
# shapes in CTEs (the same mappings `compatibility_views()` uses) so it needs
# nothing but base tables; the R builders stay the tested source of truth.

# Position codes -> reader-facing group, mirroring position_group(); a test
# keeps the two in step.
sql_position_group <- function(col) {
  groups <- list(
    "Quarterback" = "QB",
    "Running back" = c("RB", "FB"),
    "Receiver" = "WR",
    "Tight end" = "TE",
    "Offensive line" = c("T", "G", "C", "OL", "OT"),
    "Defensive line" = c("DL", "DE", "DT", "NT", "EDGE"),
    "Linebacker" = c("LB", "ILB", "OLB"),
    "Defensive back" = c("DB", "S", "CB"),
    "Special teams" = c("PK", "P", "LS", "PR", "KR")
  )
  whens <- vapply(
    names(groups),
    \(g) {
      codes <- paste0("'", groups[[g]], "'", collapse = ", ")
      sprintf("WHEN %s IN (%s) THEN '%s'", col, codes, g)
    },
    character(1)
  )
  paste0(
    "CASE ",
    paste(whens, collapse = " "),
    " ELSE 'Position not recorded' END"
  )
}

# normalize_name() in DuckDB regex: same steps, same order.
sql_normalize_name <- function(expr) {
  paste0(
    "trim(regexp_replace(regexp_replace(trim(regexp_replace(",
    "regexp_replace(lower(",
    expr,
    "), '[.''\u2019]', '', 'g'), '[^a-z ]', ' ', 'g')), '\\s+', ' ', 'g'), ",
    "' (jr|sr|ii|iii|iv|v)$', ''))"
  )
}

# CTEs shared by all three views. `roster_enrolled` is the pipeline's
# drop_pre_enrollment(roster, recruiting, ps_pop, reused) (issue #114).
sql_roster_ctes <- function(max_span = 7L) {
  paste0(
    "roster_all AS (
  SELECT f.identifier_value AS playerId,
         CAST(f.season AS INTEGER) AS season,
         f.first_name, f.last_name,
         COALESCE(f.team_name, f.school_name, o.organization_name) AS team,
         f.position
  FROM fact_membership_season f
  LEFT JOIN dimension_organization o USING (organization_key)
  WHERE f.role = 'college_player'
),
reused AS (
  SELECT playerId FROM roster_all
  WHERE playerId IS NOT NULL
  GROUP BY playerId
  HAVING max(season) - min(season) + 1 > ",
    max_span,
    "
),
stat_seasons AS (
  SELECT DISTINCT identifier_value AS playerId, CAST(season AS INTEGER) AS season
  FROM statistic_player_season
  WHERE league = 'college_football_data'
),
recruit_classes AS (
  SELECT playerId, recruit_name, hs_class FROM recruiting
  WHERE hs_class IS NOT NULL
    AND playerId NOT IN (SELECT playerId FROM reused)
),
recruit_early_stat AS (
  SELECT DISTINCT s.playerId
  FROM stat_seasons s JOIN recruit_classes c USING (playerId)
  WHERE s.season < c.hs_class
),
recruit_effective AS (
  SELECT * FROM recruit_classes
  WHERE playerId NOT IN (SELECT playerId FROM recruit_early_stat)
),
pre_enrollment AS (
  SELECT DISTINCT r.playerId, r.season
  FROM roster_all r JOIN recruit_effective c ON c.playerId = r.playerId
  WHERE r.season < c.hs_class
    AND ",
    sql_normalize_name(
      "COALESCE(r.first_name, 'NA') || ' ' || COALESCE(r.last_name, 'NA')"
    ),
    " = ",
    sql_normalize_name("c.recruit_name"),
    "
),
roster_enrolled AS (
  SELECT r.* FROM roster_all r
  WHERE NOT EXISTS (
    SELECT 1 FROM pre_enrollment p
    WHERE p.playerId = r.playerId AND p.season = r.season
  )
)"
  )
}

# The enrolled roster as a lazy table: the CTE chain above as a subquery.
# A bridge until the chain is ported to dbplyr with the team views (slice 4).
tbl_roster_enrolled <- function(con, max_span = 7L) {
  dplyr::tbl(
    con,
    dbplyr::sql(paste0(
      "WITH ",
      sql_roster_ctes(max_span),
      " SELECT * FROM roster_enrolled"
    ))
  )
}

# team_season CTEs; ends with a `team_season` CTE of the 17 published columns.
sql_team_season_ctes <- function() {
  paste0(
    sql_roster_ctes(),
    ",
coaches AS (
  SELECT COALESCE(f.team_name, f.school_name, o.organization_name) AS school,
         CAST(f.season AS INTEGER) AS season,
         f.simple_rating_system AS srs,
         f.sp_plus_overall AS sp_overall
  FROM fact_membership_season f
  LEFT JOIN dimension_organization o USING (organization_key)
  WHERE f.role = 'college_head_coach'
),
tiers AS (
  SELECT DISTINCT CAST(f.season AS INTEGER) AS season,
         o.organization_name AS conference,
         CAST(f.tier AS INTEGER) AS tier
  FROM fact_organization_membership f
  JOIN dimension_organization o ON f.conference_organization_key = o.organization_key
  WHERE f.tier IS NOT NULL
),
games AS (
  SELECT CAST(g.season AS INTEGER) AS season, g.completed,
         h.recorded_team_name AS home_team, h.recorded_conference AS home_conf,
         h.recorded_classification AS home_class, h.points AS home_points,
         a.recorded_team_name AS away_team, a.recorded_conference AS away_conf,
         a.recorded_classification AS away_class, a.points AS away_points
  FROM fact_game g
  LEFT JOIN fact_team_game h
    ON h.game_identifier = g.game_identifier AND h.side = 'home'
  LEFT JOIN fact_team_game a
    ON a.game_identifier = g.game_identifier AND a.side = 'away'
),
sides AS (
  SELECT season, home_team AS team, home_conf AS conference,
         home_class AS classification, home_points AS pf, away_points AS pa,
         COALESCE(completed, FALSE) AND home_points IS NOT NULL
           AND away_points IS NOT NULL AS done
  FROM games
  UNION ALL
  SELECT season, away_team, away_conf, away_class, away_points, home_points,
         COALESCE(completed, FALSE) AND away_points IS NOT NULL
           AND home_points IS NOT NULL
  FROM games
),
-- mode_chr(): most frequent non-missing value, ties to the first by name.
conf_mode AS (
  SELECT season, team, conference FROM (
    SELECT season, team, conference,
           row_number() OVER (
             PARTITION BY season, team ORDER BY count(*) DESC, conference
           ) AS rn
    FROM sides WHERE conference IS NOT NULL
    GROUP BY season, team, conference
  ) WHERE rn = 1
),
class_mode AS (
  SELECT season, team, classification FROM (
    SELECT season, team, classification,
           row_number() OVER (
             PARTITION BY season, team ORDER BY count(*) DESC, classification
           ) AS rn
    FROM sides WHERE classification IS NOT NULL
    GROUP BY season, team, classification
  ) WHERE rn = 1
),
record AS (
  SELECT s.season, s.team, cm.conference, km.classification,
         CAST(sum(CASE WHEN s.done THEN 1 ELSE 0 END) AS INTEGER) AS games_played,
         CAST(sum(CASE WHEN s.done AND s.pf > s.pa THEN 1 ELSE 0 END) AS INTEGER) AS wins,
         CAST(sum(CASE WHEN s.done AND s.pf < s.pa THEN 1 ELSE 0 END) AS INTEGER) AS losses,
         CAST(sum(CASE WHEN s.done AND s.pf = s.pa THEN 1 ELSE 0 END) AS INTEGER) AS ties
  FROM sides s
  LEFT JOIN conf_mode cm
    ON cm.season = s.season AND cm.team IS NOT DISTINCT FROM s.team
  LEFT JOIN class_mode km
    ON km.season = s.season AND km.team IS NOT DISTINCT FROM s.team
  GROUP BY s.season, s.team, cm.conference, km.classification
),
ros AS (
  SELECT season, team, CAST(count(DISTINCT playerId) AS INTEGER) AS n_roster
  FROM roster_enrolled WHERE team IS NOT NULL
  GROUP BY season, team
),
stat AS (
  SELECT CAST(season AS INTEGER) AS season, recorded_team_name AS team,
         CAST(count(DISTINCT identifier_value) AS INTEGER) AS n_stat_players
  FROM statistic_player_season
  WHERE league = 'college_football_data'
  GROUP BY 1, 2
),
-- Mid-season coaching changes repeat a (school, season); ratings are team
-- properties, so min() takes the one non-missing value.
rating AS (
  SELECT school AS team, season, min(srs) AS srs, min(sp_overall) AS sp_overall
  FROM coaches GROUP BY school, season
),
joined AS (
  SELECT COALESCE(r.team, o.team) AS team, COALESCE(r.season, o.season) AS season,
         r.conference, r.classification, r.games_played, r.wins, r.losses,
         r.ties, o.n_roster
  FROM record r
  FULL JOIN ros o ON o.season = r.season AND o.team IS NOT DISTINCT FROM r.team
),
-- Roster-only team-seasons (no games) borrow conference and classification
-- from the nearest season: previous non-missing value, else the next one.
nearest AS (
  SELECT *,
         conference IS NULL AND COALESCE(games_played, 0) = 0 AS filled,
         COALESCE(
           last_value(conference IGNORE NULLS) OVER (
             PARTITION BY team ORDER BY season
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
           first_value(conference IGNORE NULLS) OVER (
             PARTITION BY team ORDER BY season
             ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING)
         ) AS conf_near,
         COALESCE(
           last_value(classification IGNORE NULLS) OVER (
             PARTITION BY team ORDER BY season
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
           first_value(classification IGNORE NULLS) OVER (
             PARTITION BY team ORDER BY season
             ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING)
         ) AS class_near
  FROM joined
),
resolved AS (
  SELECT team, season,
         CASE WHEN filled THEN conf_near ELSE conference END AS conference,
         CASE WHEN filled THEN class_near ELSE classification END AS classification,
         filled, COALESCE(games_played, 0) AS games_played,
         COALESCE(wins, 0) AS wins, COALESCE(losses, 0) AS losses,
         COALESCE(ties, 0) AS ties, COALESCE(n_roster, 0) AS n_roster,
         CASE WHEN COALESCE(games_played, 0) > 0
              THEN (wins + 0.5 * ties) / games_played END AS win_pct
  FROM nearest
),
team_season AS (
  SELECT x.team, x.season, x.conference, x.classification,
         x.filled AND x.conference IS NOT NULL AS conference_filled,
         t.tier AS tier0, x.games_played, x.wins, x.losses, x.ties, x.win_pct,
         rt.srs, rt.sp_overall, x.n_roster,
         COALESCE(st.n_stat_players, 0) AS n_stat_players
  FROM resolved x
  LEFT JOIN stat st ON st.season = x.season AND st.team IS NOT DISTINCT FROM x.team
  LEFT JOIN rating rt ON rt.season = x.season AND rt.team IS NOT DISTINCT FROM x.team
  LEFT JOIN tiers t ON t.season = x.season AND t.conference = x.conference
)"
  )
}

sql_team_season <- function() {
  paste0(
    "WITH ",
    sql_team_season_ctes(),
    ",
tiered AS (
  SELECT *,
         CASE
           WHEN team = 'Notre Dame' AND conference = 'FBS Independents' THEN 3
           WHEN tier0 IS NULL AND ((classification IS NOT NULL AND classification <> 'fbs')
                OR (classification IS NULL AND games_played > 0)) THEN 1
           ELSE tier0
         END AS tier
  FROM team_season
)
SELECT team, CAST(season AS INTEGER) AS season, conference, classification,
       conference_filled, CAST(tier AS INTEGER) AS tier,
       CASE tier WHEN 1 THEN 'FCS and below' WHEN 2 THEN 'Group of 5'
                 WHEN 3 THEN 'Power' END AS tier_label,
       games_played, wins, losses, ties, win_pct, srs, sp_overall,
       n_roster, n_stat_players, n_stat_players > 0 AS has_stat_lines
FROM tiered
ORDER BY season, team"
  )
}

sql_team_draft <- function() {
  paste0(
    "WITH ",
    sql_team_season_ctes(),
    ",
tiered AS (
  SELECT team, season, conference,
         CASE
           WHEN team = 'Notre Dame' AND conference = 'FBS Independents' THEN 3
           WHEN tier0 IS NULL AND ((classification IS NOT NULL AND classification <> 'fbs')
                OR (classification IS NULL AND games_played > 0)) THEN 1
           ELSE tier0
         END AS tier
  FROM team_season
),
-- One pick per player: the most recent in the draft window (decision 0011).
pk AS (
  SELECT playerId, year AS draft_year, round AS draft_round FROM picks
  WHERE playerId IS NOT NULL AND year BETWEEN 2010 AND 2027
    AND playerId NOT IN (SELECT playerId FROM reused)
  QUALIFY row_number() OVER (PARTITION BY playerId ORDER BY year DESC, round) = 1
),
udfa AS (
  SELECT DISTINCT playerId FROM outcomes
  WHERE outcome_signed_undrafted_free_agent_next_draft
),
-- One team per player-season (alphabetical tie-break), kept while before the draft.
player_seasons AS (
  SELECT r.playerId, r.season, r.team, r.position, p.draft_year, p.draft_round
  FROM roster_enrolled r LEFT JOIN pk p USING (playerId)
  WHERE r.team IS NOT NULL AND r.playerId NOT IN (SELECT playerId FROM reused)
    AND (p.draft_year IS NULL OR r.season < p.draft_year)
  QUALIFY row_number() OVER (
    PARTITION BY r.playerId, r.season ORDER BY r.team, r.position) = 1
),
exits0 AS (
  SELECT playerId, team, position, season AS last_season, draft_year, draft_round,
         count(*) OVER (PARTITION BY playerId) AS seasons
  FROM player_seasons
  QUALIFY row_number() OVER (PARTITION BY playerId ORDER BY season DESC) = 1
),
exits AS (
  SELECT e.*, e.draft_year IS NOT NULL AS drafted,
         e.draft_year IS NULL AND e.playerId IN (SELECT playerId FROM udfa) AS udfa,
         ",
    sql_position_group("e.position"),
    " AS position_group
  FROM exits0 e
  WHERE e.draft_year IS NOT NULL
     OR e.last_season < (SELECT max(season) FROM roster_enrolled)
),
agg AS (
  SELECT team, last_season AS season, position_group,
         CAST(count(*) AS INTEGER) AS n_exits,
         CAST(sum(CASE WHEN drafted OR udfa OR seasons >= 3 THEN 1 ELSE 0 END) AS INTEGER) AS n_eligible,
         CAST(sum(CASE WHEN drafted THEN 1 ELSE 0 END) AS INTEGER) AS n_drafted,
         CAST(sum(CASE WHEN draft_round = 1 THEN 1 ELSE 0 END) AS INTEGER) AS n_round1,
         CAST(sum(CASE WHEN udfa THEN 1 ELSE 0 END) AS INTEGER) AS n_udfa
  FROM exits
  GROUP BY team, last_season, position_group
)
SELECT a.team, CAST(a.season AS INTEGER) AS season, t.conference,
       CAST(t.tier AS INTEGER) AS tier,
       CASE t.tier WHEN 1 THEN 'FCS and below' WHEN 2 THEN 'Group of 5'
                   WHEN 3 THEN 'Power' END AS tier_label,
       a.position_group, a.n_exits, a.n_eligible, a.n_drafted, a.n_round1, a.n_udfa
FROM agg a
LEFT JOIN tiered t ON t.team = a.team AND t.season = a.season"
  )
}

#' SQL for the semantic-layer DuckDB views
#'
#' `career_summary`, `team_season` and `team_draft` as plain `SELECT` queries
#' over base tables of the bundle (F26 slice 10). They reproduce
#' [build_career_summary()], [build_team_season()] and [build_team_draft()]
#' (with [build_exit_cohort()]): roster, coaches, games and tier lookup are
#' rebuilt in CTEs from `fact_membership_season`, `fact_game` and friends, so
#' a view needs only its `requires` tables. [create_semantic_view()] wraps each
#' `sql` in `CREATE VIEW`. `career_summary` is a dbplyr function of the
#' connection (decision 0081); the other two are still SQL strings until the
#' rest of slice 4.
#'
#' @return A named list, one element per view, each a list with `name`, `sql`
#'   (a full `SELECT` statement, or a function of the connection that returns
#'   a lazy query) and `requires` (base tables it reads).
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' views <- semantic_views()
#' names(views)
#' views$career_summary$requires
#' }
semantic_views <- function() {
  list(
    career_summary = list(
      name = "career_summary",
      sql = \(con) build_career_summary(tbl_roster_enrolled(con)),
      requires = c(
        "fact_membership_season",
        "dimension_organization",
        "statistic_player_season",
        "recruiting"
      )
    ),
    team_season = list(
      name = "team_season",
      sql = sql_team_season(),
      requires = c(
        "fact_membership_season",
        "dimension_organization",
        "statistic_player_season",
        "recruiting",
        "fact_game",
        "fact_team_game",
        "fact_organization_membership"
      )
    ),
    team_draft = list(
      name = "team_draft",
      sql = sql_team_draft(),
      requires = c(
        "fact_membership_season",
        "dimension_organization",
        "statistic_player_season",
        "recruiting",
        "fact_game",
        "fact_team_game",
        "fact_organization_membership",
        "picks",
        "outcomes"
      )
    )
  )
}

#' Create one semantic view in a DuckDB connection
#'
#' A view's `sql` is either a SELECT string or a function of the connection
#' that returns a lazy dbplyr query over the tables already in `con`, which
#' is rendered with [dbplyr::sql_render()] (decision 0081).
#'
#' @param con An open DBI connection to DuckDB that holds the view's
#'   `requires` tables.
#' @param view One element of [semantic_views()].
#' @return The view's name, invisibly. The view exists in `con`.
#' @family data assets
#' @keywords internal
#' @examples
#' \dontrun{
#' con <- DBI::dbConnect(duckdb::duckdb(), fixture_duckdb(), read_only = TRUE)
#' DBI::dbGetQuery(con, "SELECT count(*) FROM career_summary")
#' DBI::dbDisconnect(con, shutdown = TRUE)
#' }
create_semantic_view <- function(con, view) {
  sql <- if (is.function(view$sql)) {
    as.character(dbplyr::sql_render(view$sql(con)))
  } else {
    view$sql
  }
  DBI::dbExecute(con, sprintf("CREATE VIEW %s AS %s", view$name, sql))
  invisible(view$name)
}

#' Run a dbplyr derived-table builder on in-memory data
#'
#' Registers each data frame (or Arrow dataset) in `...` in a throwaway
#' in-memory DuckDB without copying, calls `.fn` with them as lazy tables, and
#' collects the result once. Other arguments (a `max_span`, say) pass through
#' unchanged. This is how the pipeline and the tests run the builders that the
#' DuckDB views also render (decision 0081).
#'
#' @param .fn A builder taking lazy tables and returning a lazy table, such as
#'   [build_career_summary()].
#' @param ... Named arguments for `.fn`. Data frames and Arrow datasets become
#'   lazy tables; anything else is passed as is.
#' @return A tibble, the collected result of `.fn`.
#' @family data assets
#' @export
#' @examples
#' \dontrun{
#' compute_derived(build_career_summary, roster = load_fixture("roster"))
#' }
compute_derived <- function(.fn, ...) {
  args <- rlang::list2(...)
  if (length(args) && !rlang::is_named(args)) {
    cli::cli_abort("Every argument in {.arg ...} must be named.")
  }
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  lazy <- Map(
    \(name, x) {
      if (is.data.frame(x)) {
        duckdb::duckdb_register(con, name, x)
        dplyr::tbl(con, name)
      } else if (inherits(x, "Dataset")) {
        duckdb::duckdb_register_arrow(con, name, x)
        dplyr::tbl(con, name)
      } else {
        x
      }
    },
    names(args),
    args
  )
  dplyr::collect(rlang::exec(.fn, !!!lazy))
}
