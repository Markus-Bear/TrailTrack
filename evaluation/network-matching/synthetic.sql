-- Synthetic test of the shared path matching, where the right answer is
-- known. Runs in one transaction that is rolled back, so trailtrack_eval is
-- left as it was.
--
-- 1. Offset pairs: 2 km of each of the 8 longest real routes is copied out to
--    sea (EPSG:2157 x 400-430 km, y 600-650 km, far from any trail), and
--    each copy is paired with a second copy moved sideways by a known
--    distance, with up to 1 m of random jitter on every 5 m. Pairs closer
--    than 10 m should be matched along their whole length; pairs further
--    apart should not be matched at all.
-- 2. Crossings: two straight 1 km paths cross at a known angle. A crossing
--    is not a shared path, so none of it should be matched.
--
-- Usage: psql -d trailtrack_eval -f synthetic.sql

\set ON_ERROR_STOP on
\pset footer off
BEGIN;
SELECT setseed(0.42);

CREATE TEMP TABLE syn_base AS
    SELECT row_number() OVER (ORDER BY len DESC) AS base, g
    FROM (SELECT ST_LineSubstring(d.geom, 0, LEAST(2000 / ST_Length(d.geom), 1)) AS g,
                 ST_Length(d.geom) AS len
          FROM trails t, ST_Dump(ST_Transform(t.geom, 2157)) d
          WHERE ST_Length(d.geom) > 2000) t
    ORDER BY len DESC
    LIMIT 8;

-- Moves a line so its centre is at (x, y).
CREATE FUNCTION pg_temp.place(line geometry, x double precision, y double precision)
RETURNS geometry LANGUAGE sql AS $$
    SELECT ST_Translate(line, x - ST_X(ST_Centroid(line)), y - ST_Y(ST_Centroid(line)))
$$;

-- Adds up to `amount` metres of random jitter every 5 m along a line.
CREATE FUNCTION pg_temp.jitter(line geometry, amount double precision)
RETURNS geometry LANGUAGE sql VOLATILE AS $$
    SELECT ST_MakeLine(ST_Translate(p.geom, (random() - 0.5) * 2 * amount, (random() - 0.5) * 2 * amount)
                       ORDER BY p.path)
    FROM ST_DumpPoints(ST_Segmentize(line, 5)) p
$$;

CREATE TEMP TABLE syn_pair AS
    SELECT b.base, o.offset_m,
           pg_temp.place(b.g, 400000 + b.base * 4000, 600000 + o.k * 4000) AS a
    FROM syn_base b,
         unnest(ARRAY[0.5, 1, 2, 3, 5, 7, 9, 11, 13, 15, 20]) WITH ORDINALITY AS o(offset_m, k);
ALTER TABLE syn_pair ADD COLUMN b geometry;
-- ST_OffsetCurve can return several pieces on tight bends; the longest is kept.
UPDATE syn_pair SET b = pg_temp.jitter((
    SELECT d.geom FROM ST_Dump(ST_LineMerge(ST_OffsetCurve(a, offset_m, 'quad_segs=4 join=round'))) d
    ORDER BY ST_Length(d.geom) DESC LIMIT 1), 1.0);

CREATE TEMP TABLE syn_cross AS
    SELECT angle, k,
           ST_MakeLine(ST_MakePoint(x - 500, y), ST_MakePoint(x + 500, y)) AS a,
           ST_MakeLine(ST_MakePoint(x - 500 * cos(radians(angle)), y - 500 * sin(radians(angle))),
                       ST_MakePoint(x + 500 * cos(radians(angle)), y + 500 * sin(radians(angle)))) AS b
    FROM (SELECT angle, k, 400000 + 40000 AS x, 600000 + k * 4000 AS y
          FROM unnest(ARRAY[90, 60, 45, 40, 35, 30, 20, 10]) WITH ORDINALITY AS t(angle, k)) t;

-- Synthetic routes get negative source ids and names that say what they are.
INSERT INTO trails (source_trail_id, name, geom)
    SELECT -1000 - row_number() OVER (), name, ST_Multi(ST_Transform(ST_SetSRID(g, 2157), 4326))
    FROM (SELECT format('syn offset %s base %s A', offset_m, base) AS name, a AS g FROM syn_pair
          UNION ALL
          SELECT format('syn offset %s base %s B', offset_m, base), b FROM syn_pair
          UNION ALL
          SELECT format('syn cross %s A', angle), a FROM syn_cross
          UNION ALL
          SELECT format('syn cross %s B', angle), b FROM syn_cross) t;

\i ../../backend/src/main/resources/network/build_network.sql

-- Shared length between the two routes of each synthetic pair.
CREATE TEMP TABLE syn_shared AS
    SELECT regexp_replace(ta.name, ' A$', '') AS pair, ST_Length(ST_Transform(ta.geom, 2157)) AS len_a,
           COALESCE((SELECT sum(s.length_m)
                     FROM trail_segment_routes ra
                     JOIN trail_segment_routes rb ON rb.segment_id = ra.segment_id AND rb.trail_id = tb.id
                     JOIN trail_segments s ON s.id = ra.segment_id
                     WHERE ra.trail_id = ta.id), 0) AS shared_m
    FROM trails ta
    JOIN trails tb ON tb.name = regexp_replace(ta.name, ' A$', ' B')
    WHERE ta.name LIKE 'syn % A';

\echo
\echo == Offset pairs: share of each pair matched, by how far apart the copies are (8 routes, 2 km each)
SELECT split_part(pair, ' ', 3)::numeric AS offset_m,
       round(100 * avg(shared_m / len_a)) AS avg_matched_pct,
       round(100 * min(shared_m / len_a)) AS min_pct,
       round(100 * max(shared_m / len_a)) AS max_pct
FROM syn_shared WHERE pair LIKE 'syn offset%'
GROUP BY 1 ORDER BY 1;

\echo
\echo == Crossings: path matched as shared where two straight 1 km paths cross
SELECT split_part(pair, ' ', 3)::int AS angle_deg, round(shared_m) AS matched_m,
       round(20 / sin(radians(split_part(pair, ' ', 3)::int))) AS metres_within_10m
FROM syn_shared WHERE pair LIKE 'syn cross%'
ORDER BY 1 DESC;

ROLLBACK;
