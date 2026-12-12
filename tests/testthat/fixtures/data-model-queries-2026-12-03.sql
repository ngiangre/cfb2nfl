-- Frozen from inst/data-model.md example queries (2026-12-03), F26 slice 1.
-- Slice 10 retired the compatibility views, so each query now reads the
-- base tables that replaced them (same question, same answer).

SELECT t.tier_label,
       COUNT(*)                         AS player_seasons,
       SUM(CASE WHEN p.playerId IS NOT NULL THEN 1 ELSE 0 END) AS drafted
FROM (SELECT DISTINCT identifier_value AS playerId, season,
             recorded_conference AS conference
      FROM statistic_player_season
      WHERE league = 'college_football_data') s
JOIN (SELECT DISTINCT CAST(f.season AS INTEGER) AS season,
             o.organization_name AS conference, f.tier_label
      FROM fact_organization_membership f
      JOIN dimension_organization o
        ON f.conference_organization_key = o.organization_key
      WHERE f.tier IS NOT NULL) t
  ON s.conference = t.conference AND s.season = t.season
LEFT JOIN picks p
  ON s.playerId = p.playerId
GROUP BY t.tier_label
ORDER BY t.tier_label;

SELECT season, SUM(statistic_value) AS passing_yards
FROM statistic_player_season
WHERE league = 'college_football_data'
  AND statistic_category = 'passing' AND statistic = 'yds'
GROUP BY season
ORDER BY season;

SELECT g.identifier_value AS playerId,
       g.season,
       COUNT(DISTINCT g.game_identifier) AS games_played
FROM statistic_player_game g
JOIN fact_game f ON CAST(f.game_identifier AS VARCHAR) = CAST(g.game_identifier AS VARCHAR)
WHERE f.season_type = 'regular'
  AND g.statistic_category IN ('passing', 'rushing', 'receiving')
GROUP BY g.identifier_value, g.season
ORDER BY games_played DESC
LIMIT 20;

WITH linked AS (
  SELECT DISTINCT playerId, gsis_id FROM outcomes WHERE gsis_id IS NOT NULL
)
SELECT l.playerId,
       COUNT(DISTINCT r.season) AS nfl_seasons
FROM linked l
LEFT JOIN fact_membership_season r
  ON l.gsis_id = r.identifier_value
 AND r.role = 'national_football_league_player'
GROUP BY l.playerId
ORDER BY nfl_seasons DESC;

WITH player AS (
  SELECT DISTINCT o.gsis_id
  FROM outcomes o
  WHERE o.playerId = '4688380'  -- Cameron (Cam) Ward
    AND o.gsis_id IS NOT NULL
)
SELECT w.season, w.week, w.team_code AS team, w.status_code AS status,
       w.depth_chart_position, s.offense_snaps, s.offense_pct
FROM fact_membership_week w
JOIN player p ON w.identifier_value = p.gsis_id
LEFT JOIN nfl_snap_counts s
  ON s.pfr_player_id = w.pro_football_reference_identifier
 AND s.season = w.season AND s.week = w.week
WHERE w.season = 2025
ORDER BY w.week;

SELECT c.season AS combine_year, c.player_name, c.pos, c.forty,
       r.team_name AS team, r.season AS final_season
FROM combine c
JOIN fact_membership_season r
  ON r.identifier_value = CAST(c.athlete_id AS VARCHAR)
 AND r.role = 'college_player'
 AND r.season = (SELECT MAX(season) FROM fact_membership_season
                 WHERE identifier_value = CAST(c.athlete_id AS VARCHAR)
                   AND role = 'college_player' AND season < c.season)
WHERE c.forty IS NOT NULL
ORDER BY c.forty
LIMIT 20;

SELECT table_name, grain_key FROM _schema_manifest ORDER BY table_name;
SELECT * FROM _meta;  -- refreshed_at + last complete season/draft class
