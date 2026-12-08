-- Frozen from inst/data-model.md example queries (2026-12-03), F26 slice 1

SELECT t.tier_label,
       COUNT(*)                         AS player_seasons,
       SUM(CASE WHEN p.playerId IS NOT NULL THEN 1 ELSE 0 END) AS drafted
FROM (SELECT DISTINCT playerId, season, conference FROM player_stats) s
JOIN conference_tiers t
  ON s.conference = t.conference AND s.season = t.season
LEFT JOIN picks p
  ON s.playerId = p.playerId
GROUP BY t.tier_label
ORDER BY t.tier_label;

SELECT season, SUM(TRY_CAST(stat AS DOUBLE)) AS passing_yards
FROM player_stats
WHERE category = 'passing' AND statType = 'YDS'
GROUP BY season
ORDER BY season;

SELECT playerId,
       season,
       COUNT(DISTINCT gameId) AS games_played
FROM game_player_stats
WHERE seasonType = 'regular' AND category IN ('passing', 'rushing', 'receiving')
GROUP BY playerId, season
ORDER BY games_played DESC
LIMIT 20;

WITH linked AS (
  SELECT DISTINCT playerId, gsis_id FROM outcomes WHERE gsis_id IS NOT NULL
)
SELECT l.playerId,
       COUNT(DISTINCT r.season) AS nfl_seasons
FROM linked l
LEFT JOIN nfl_rosters r
  ON l.gsis_id = r.gsis_id
GROUP BY l.playerId
ORDER BY nfl_seasons DESC;

WITH player AS (
  SELECT DISTINCT o.gsis_id
  FROM outcomes o
  WHERE o.playerId = '4688380'  -- Cameron (Cam) Ward
    AND o.gsis_id IS NOT NULL
)
SELECT w.season, w.week, w.team, w.status, w.depth_chart_position,
       s.offense_snaps, s.offense_pct
FROM nfl_rosters_weekly w
JOIN player p ON w.gsis_id = p.gsis_id
LEFT JOIN nfl_snap_counts s
  ON s.pfr_player_id = w.pfr_id AND s.season = w.season AND s.week = w.week
WHERE w.season = 2025
ORDER BY w.week;

SELECT c.season AS combine_year, c.player_name, c.pos, c.forty,
       r.team, r.season AS final_season
FROM combine c
JOIN roster r
  ON r.playerId = c.athlete_id
 AND r.season = (SELECT MAX(season) FROM roster
                 WHERE playerId = c.athlete_id AND season < c.season)
WHERE c.forty IS NOT NULL
ORDER BY c.forty
LIMIT 20;

SELECT table_name, grain_key FROM _schema_manifest ORDER BY table_name;
SELECT * FROM _meta;  -- refreshed_at + last complete season/draft class
