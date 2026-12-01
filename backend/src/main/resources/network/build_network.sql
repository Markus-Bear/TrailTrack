-- Rebuilds the shared path network (trail_segments, trail_segment_routes)
-- from the routes in trails.
--
-- The register draws each route separately, so two routes on the same path
-- are often a metre or two apart rather than identical. Routes are therefore
-- matched by distance, in EPSG:2157 (Irish Transverse Mercator) so that
-- distances are in metres:
--   1. A point is placed every 5 m along each route.
--   2. Each point records the other routes within 10 m of it.
--   3. Consecutive points with the same set of other routes form a run.
--   4. Runs under 30 m take the set of the run before them: a short shared
--      run is a crossing or a junction, and a short gap is a brief split.
--   5. Each stretch becomes one segment, cut from the route with the lowest
--      id that uses it, and is linked to every route that uses it.
-- The temporary tables are dropped when the transaction ends.

DROP TABLE IF EXISTS net_part, net_piece, net_sample, net_set, net_run1, net_set2, net_run;

CREATE TEMP TABLE net_part ON COMMIT DROP AS
    SELECT t.id, d.path[1] AS part, d.geom AS g, ST_Length(d.geom) AS len
    FROM trails t, ST_Dump(ST_Transform(t.geom, 2157)) d
    WHERE t.geom IS NOT NULL AND ST_Length(d.geom) > 0;

-- Short pieces of each route, indexed, so the distance checks are fast.
CREATE TEMP TABLE net_piece ON COMMIT DROP AS
    SELECT id, (ST_Dump(ST_Subdivide(ST_Transform(geom, 2157), 32))).geom AS g
    FROM trails WHERE geom IS NOT NULL;
CREATE INDEX ON net_piece USING gist (g);

-- Step 1: a point every 5 m.
CREATE TEMP TABLE net_sample ON COMMIT DROP AS
    SELECT p.id, p.part, s.m, ST_LineInterpolatePoint(p.g, LEAST(s.m / p.len, 1)) AS pt
    FROM net_part p, generate_series(0, floor(p.len)::int, 5) AS s(m);

-- Step 2: the other routes within 10 m of each point.
CREATE TEMP TABLE net_set ON COMMIT DROP AS
    SELECT s.id, s.part, s.m,
           COALESCE(array_agg(DISTINCT q.id ORDER BY q.id) FILTER (WHERE q.id IS NOT NULL), '{}') AS others
    FROM net_sample s
    LEFT JOIN net_piece q ON q.id <> s.id AND ST_DWithin(s.pt, q.g, 10)
    GROUP BY s.id, s.part, s.m;

-- Step 3: runs of points with the same set.
CREATE TEMP TABLE net_run1 ON COMMIT DROP AS
    SELECT id, part, others, min(m) AS m0, max(m) AS m1
    FROM (SELECT *, row_number() OVER (PARTITION BY id, part ORDER BY m)
                  - row_number() OVER (PARTITION BY id, part, others ORDER BY m) AS grp
          FROM net_set) t
    GROUP BY id, part, others, grp;

-- Step 4: runs under 30 m take the set of the run before them, or the run
-- after them at the start of a route, and the points are grouped again.
CREATE TEMP TABLE net_set2 ON COMMIT DROP AS
    SELECT s.id, s.part, s.m, r.others
    FROM net_set s
    JOIN (SELECT id, part, m0, m1,
                 CASE WHEN m1 - m0 + 5 < 30
                      THEN COALESCE(lag(others) OVER w, lead(others) OVER w, others)
                      ELSE others END AS others
          FROM net_run1
          WINDOW w AS (PARTITION BY id, part ORDER BY m0)) r
      ON r.id = s.id AND r.part = s.part AND s.m BETWEEN r.m0 AND r.m1;

CREATE TEMP TABLE net_run ON COMMIT DROP AS
    SELECT r.id, r.part, r.others, r.m0,
           COALESCE(lead(r.m0) OVER (PARTITION BY r.id, r.part ORDER BY r.m0), p.len) AS m1,
           p.g AS part_g, p.len
    FROM (SELECT id, part, others, min(m) AS m0
          FROM (SELECT *, row_number() OVER (PARTITION BY id, part ORDER BY m)
                        - row_number() OVER (PARTITION BY id, part, others ORDER BY m) AS grp
                FROM net_set2) t
          GROUP BY id, part, others, grp) r
    JOIN net_part p ON p.id = r.id AND p.part = r.part;

ALTER TABLE net_run ADD COLUMN g geometry, ADD COLUMN owned boolean, ADD COLUMN segment_id bigint;

-- A run is the segment's own geometry when its route has the lowest id of
-- the routes on it; the same stretch on the other routes links to it.
UPDATE net_run
SET g = ST_LineSubstring(part_g, m0 / len, LEAST(m1 / len, 1)),
    owned = cardinality(others) = 0 OR id < (SELECT min(o) FROM unnest(others) AS o);
DELETE FROM net_run WHERE ST_Length(g) = 0;
CREATE INDEX ON net_run USING gist (g);

-- Step 5: the segments and the routes that use them.
DELETE FROM trail_segment_routes;
DELETE FROM trail_segments;

UPDATE net_run
SET segment_id = nextval(pg_get_serial_sequence('trail_segments', 'id'))
WHERE owned;

INSERT INTO trail_segments (id, geom, length_m)
    SELECT segment_id, ST_Transform(g, 4326), ST_Length(g) FROM net_run WHERE owned;

INSERT INTO trail_segment_routes (segment_id, trail_id)
    SELECT segment_id, id FROM net_run WHERE owned
    UNION
    SELECT segment_id, unnest(others) FROM net_run WHERE owned;

-- A route that saw the segment's route nearby, even if the segment's route
-- did not see it, is linked when at least 30 m of it runs along the segment.
INSERT INTO trail_segment_routes (segment_id, trail_id)
    SELECT DISTINCT s.segment_id, x.id
    FROM net_run x
    JOIN net_run s ON s.owned AND s.id = ANY (x.others) AND ST_DWithin(s.g, x.g, 10)
    WHERE NOT x.owned AND ST_Length(ST_Intersection(x.g, ST_Buffer(s.g, 10))) >= 30
ON CONFLICT DO NOTHING;
