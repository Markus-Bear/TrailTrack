#!/usr/bin/env bash
# Creates the trailtrack_eval database: the schema and trails of the local
# trailtrack database, with the shared path network built by the backend's
# own script. The evaluation only ever writes to trailtrack_eval.
#
# Usage: evaluation/network-matching/setup_eval_db.sh
# Needs psql, pg_dump and dropdb/createdb on PATH, and DB_PASSWORD set.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD_SCRIPT="$HERE/../../backend/src/main/resources/network/build_network.sql"
export PGPASSWORD="${DB_PASSWORD:?Set DB_PASSWORD}"
export PGHOST="${PGHOST:-localhost}"
export PGOPTIONS="-c client_min_messages=warning"

dropdb --if-exists trailtrack_eval
createdb trailtrack_eval
pg_dump -d trailtrack --schema-only --no-owner | psql -q -d trailtrack_eval >/dev/null
pg_dump -d trailtrack --data-only --table=trails --no-owner | psql -q -d trailtrack_eval >/dev/null
psql -q -d trailtrack_eval -v ON_ERROR_STOP=1 -c "BEGIN;" -f "$BUILD_SCRIPT" -c "COMMIT;" >/dev/null
psql -d trailtrack_eval -Atc "SELECT count(*) || ' trails, ' || (SELECT count(*) FROM trail_segments) || ' segments' FROM trails"
