-- Compares the shared path network with an independent reference built from
-- OpenStreetMap (osm_ways, loaded by fetch_osm_paths.py).
--
-- OpenStreetMap maps each physical path once. A point every 5 m along each
-- route is matched to the nearest OpenStreetMap way within 15 m. Two routes
-- use the same path at a point when the other route also passes within 15 m
-- and is matched to the same way there. The network says they share the
-- point when the segment of the route at that point is linked to both.
-- Points with no OpenStreetMap way within 15 m have no reference and are
-- left out of the scores.
--
-- Scores are lengths, counting each route of a pair separately:
--   precision = of the length the network calls shared, how much the
--               reference agrees is shared;
--   recall    = of the length the reference calls shared, how much the
--               network finds.
--
-- Usage: psql -d trailtrack_eval -f osm_reference.sql
-- OpenStreetMap data is (c) OpenStreetMap contributors, ODbL 1.0.

\set ON_ERROR_STOP on
\pset footer off
BEGIN;

CREATE TEMP TABLE ev_way AS
    SELECT id, (ST_Dump(ST_Subdivide(ST_Transform(geom, 2157), 32))).geom AS g FROM osm_ways;
CREATE INDEX ON ev_way USING gist (g);

CREATE TEMP TABLE ev_part AS
    SELECT t.id, d.path[1] AS part, d.geom AS g, ST_Length(d.geom) AS len
    FROM trails t, ST_Dump(ST_Transform(t.geom, 2157)) d
    WHERE ST_Length(d.geom) > 0;

-- Each 5 m point, its nearest OpenStreetMap way and its network segment.
CREATE TEMP TABLE ev_sample AS
    SELECT p.id, p.part, s.m, ST_LineInterpolatePoint(p.g, LEAST(s.m / p.len, 1)) AS pt
    FROM ev_part p, generate_series(0, floor(p.len)::int, 5) AS s(m);
CREATE INDEX ON ev_sample USING gist (pt);

ALTER TABLE ev_sample ADD COLUMN way bigint, ADD COLUMN segment bigint;
UPDATE ev_sample s SET way = (
    SELECT w.id FROM ev_way w WHERE ST_DWithin(w.g, s.pt, 15) ORDER BY w.g <-> s.pt LIMIT 1);
UPDATE ev_sample s SET segment = (
    SELECT r.segment_id FROM trail_segment_routes r JOIN trail_segments g ON g.id = r.segment_id
    WHERE r.trail_id = s.id
    ORDER BY ST_Transform(g.geom, 2157) <-> s.pt LIMIT 1);

-- For each point and each other route within 15 m: does the reference say
-- they share the path, and does the network?
CREATE TEMP TABLE ev_pair AS
    SELECT a.id, a.part, a.m, b.other,
           bool_or(b.way = a.way) AS osm_shared,
           EXISTS (SELECT 1 FROM trail_segment_routes r
                   WHERE r.segment_id = a.segment AND r.trail_id = b.other) AS net_shared
    FROM ev_sample a
    JOIN LATERAL (SELECT q.id AS other, q.way FROM ev_sample q
                  WHERE q.id <> a.id AND ST_DWithin(q.pt, a.pt, 15)) b ON true
    WHERE a.way IS NOT NULL
    GROUP BY a.id, a.part, a.m, a.segment, b.other;

-- Points the network calls shared with a route that is not within 15 m
-- (cannot happen if the network is right) are added as false matches.
INSERT INTO ev_pair (id, part, m, other, osm_shared, net_shared)
    SELECT a.id, a.part, a.m, r.trail_id, false, true
    FROM ev_sample a JOIN trail_segment_routes r ON r.segment_id = a.segment AND r.trail_id <> a.id
    WHERE a.way IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM ev_pair e
                      WHERE e.id = a.id AND e.part = a.part AND e.m = a.m AND e.other = r.trail_id);

\echo
\echo == Coverage: route length with an OpenStreetMap way within 15 m
SELECT round(count(*) FILTER (WHERE way IS NOT NULL) * 5 / 1000.0, 1) AS km_with_reference,
       round(count(*) * 5 / 1000.0, 1) AS km_total,
       round(100.0 * count(*) FILTER (WHERE way IS NOT NULL) / count(*)) AS pct
FROM ev_sample;

\echo
\echo == Agreement (km, each route of a pair counted separately)
SELECT round(count(*) FILTER (WHERE net_shared AND osm_shared) * 5 / 1000.0, 1) AS both_shared_km,
       round(count(*) FILTER (WHERE net_shared AND NOT osm_shared) * 5 / 1000.0, 1) AS network_only_km,
       round(count(*) FILTER (WHERE osm_shared AND NOT net_shared) * 5 / 1000.0, 1) AS reference_only_km,
       round(100.0 * count(*) FILTER (WHERE net_shared AND osm_shared)
             / NULLIF(count(*) FILTER (WHERE net_shared), 0), 1) AS precision_pct,
       round(100.0 * count(*) FILTER (WHERE net_shared AND osm_shared)
             / NULLIF(count(*) FILTER (WHERE osm_shared), 0), 1) AS recall_pct
FROM ev_pair;

\echo
\echo == Pairs with the most disagreement (km, both directions added together)
SELECT ta.name || '  +  ' || tb.name AS pair,
       round(count(*) FILTER (WHERE net_shared AND osm_shared) * 5 / 1000.0, 2) AS both_km,
       round(count(*) FILTER (WHERE net_shared AND NOT osm_shared) * 5 / 1000.0, 2) AS network_only_km,
       round(count(*) FILTER (WHERE osm_shared AND NOT net_shared) * 5 / 1000.0, 2) AS reference_only_km
FROM ev_pair e
JOIN trails ta ON ta.id = LEAST(e.id, e.other)
JOIN trails tb ON tb.id = GREATEST(e.id, e.other)
GROUP BY ta.name, tb.name
HAVING count(*) FILTER (WHERE net_shared <> osm_shared) * 5 >= 100
ORDER BY count(*) FILTER (WHERE net_shared <> osm_shared) DESC
LIMIT 12;

\echo
\echo == Disagreements by stretch length (runs of consecutive 5 m points)
WITH d AS (
    SELECT id, part, other, net_shared, m,
           m / 5 - row_number() OVER (PARTITION BY id, part, other, net_shared ORDER BY m) AS grp
    FROM ev_pair WHERE net_shared <> osm_shared),
runs AS (SELECT net_shared, count(*) * 5 AS len FROM d GROUP BY id, part, other, net_shared, grp)
SELECT CASE WHEN net_shared THEN 'network only' ELSE 'reference only' END AS kind,
       CASE WHEN len < 30 THEN '1: under 30 m' WHEN len < 100 THEN '2: 30-100 m'
            WHEN len < 500 THEN '3: 100-500 m' ELSE '4: 500 m or more' END AS run_length,
       count(*) AS runs, round(sum(len) / 1000.0, 2) AS km
FROM runs GROUP BY 1, 2 ORDER BY 1, 2;

ROLLBACK;
