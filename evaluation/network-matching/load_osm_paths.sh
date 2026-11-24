#!/usr/bin/env bash
# Loads the OpenStreetMap paths and roads within 25 m of each route into the
# trailtrack_eval database (table osm_ways), as an independent reference for
# which routes use the same path.
#
# The Geofabrik extract of Ireland and Northern Ireland (about 420 MB) is
# downloaded into build/osm at the top of the repository if it is not there
# yet. GDAL's ogr2ogr reads every way tagged highway inside the routes'
# bounding box, and only those within 25 m of a route are kept.
#
# OpenStreetMap data is (c) OpenStreetMap contributors, ODbL 1.0.
#
# Usage: evaluation/network-matching/load_osm_paths.sh
# Needs psql and ogr2ogr (with the OSM driver) on PATH, and DB_PASSWORD set.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
EXTRACT="$HERE/../../build/osm/ireland-and-northern-ireland-latest.osm.pbf"
URL="https://download.geofabrik.de/europe/ireland-and-northern-ireland-latest.osm.pbf"
export PGPASSWORD="${DB_PASSWORD:?Set DB_PASSWORD}"
export PGHOST="${PGHOST:-localhost}"
export PGOPTIONS="-c client_min_messages=warning"

if [[ ! -f "$EXTRACT" ]]; then
    mkdir -p "$(dirname "$EXTRACT")"
    curl -fL -A "TrailTrack-evaluation/1.0" -o "$EXTRACT" "$URL"
fi

# The routes' bounding box, widened by about 100 m.
read -r XMIN YMIN XMAX YMAX < <(psql -d trailtrack_eval -At -F ' ' -c "
    SELECT ST_XMin(e) - 0.0015, ST_YMin(e) - 0.001, ST_XMax(e) + 0.0015, ST_YMax(e) + 0.001
    FROM (SELECT ST_Extent(geom) AS e FROM trails) t")

psql -q -d trailtrack_eval -c "DROP TABLE IF EXISTS osm_lines, osm_ways"
ogr2ogr -f PostgreSQL "PG:dbname=trailtrack_eval host=$PGHOST" "$EXTRACT" lines \
    -nln osm_lines -nlt LINESTRING -lco GEOMETRY_NAME=geom -lco SPATIAL_INDEX=GIST \
    -spat "$XMIN" "$YMIN" "$XMAX" "$YMAX" -where "highway IS NOT NULL" \
    -select osm_id,highway --config OSM_USE_CUSTOM_INDEXING NO \
    --config CPL_TMPDIR "$(dirname "$EXTRACT")" --config OSM_MAX_TMPFILE_SIZE 1024

psql -q -d trailtrack_eval -v ON_ERROR_STOP=1 <<'SQL'
CREATE TABLE osm_ways AS
    SELECT l.osm_id::bigint AS id, l.highway, l.geom
    FROM osm_lines l
    WHERE EXISTS (SELECT 1 FROM trails t WHERE ST_DWithin(l.geom::geography, t.geom::geography, 25));
ALTER TABLE osm_ways ADD PRIMARY KEY (id);
DROP TABLE osm_lines;
SQL
psql -d trailtrack_eval -Atc "SELECT count(*) || ' OpenStreetMap ways within 25 m of a route' FROM osm_ways"
