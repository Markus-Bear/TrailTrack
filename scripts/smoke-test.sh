#!/usr/bin/env bash
# A quick check that TrailTrack works from end to end.
#
#   ./scripts/smoke-test.sh       tests this checkout: starts the backend on a
#                                 new, empty database, imports the trails and
#                                 uses every main feature, then deletes the
#                                 database
#   ./scripts/smoke-test.sh <url> checks a running server without creating
#                                 anything on it, e.g. the hosted backend
#
# Both modes also run the app's own API code against the server. Needs curl,
# jq and Flutter. Testing this checkout also needs Java 21, PostgreSQL with
# PostGIS running, DB_PASSWORD and an internet connection for the import.

set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
port="${SMOKE_PORT:-8099}"
database=trailtrack_smoke
passed=0
failed=0
server=""
work="$(mktemp -d)"

if [ $# -gt 0 ]; then
  base="${1%/}"
  full=false
else
  base="http://localhost:$port"
  full=true
fi

# Git Bash on Windows has no uuidgen, so a random version 4 UUID is made there.
new_uuid() {
  if command -v uuidgen > /dev/null; then
    uuidgen
  else
    printf '%04x%04x-%04x-4%03x-%04x-%04x%04x%04x\n' $RANDOM $RANDOM $RANDOM \
      $((RANDOM & 0xfff)) $(((RANDOM & 0x3fff) | 0x8000)) $RANDOM $RANDOM $RANDOM
  fi
}

clean_up() {
  if [ -n "$server" ]; then
    kill "$server" 2> /dev/null
    wait "$server" 2> /dev/null
    dropdb -h localhost --if-exists --force "$database"
  fi
  rm -rf "$work"
}
trap clean_up EXIT
trap 'exit 130' INT TERM

stop() {
  echo "$1" >&2
  exit 1
}

# call METHOD PATH [TOKEN] [JSON]: sets $status and $body to the response.
call() {
  local args=(-s -m 60 -o "$work/body" -w '%{http_code}' -X "$1")
  [ -n "${3:-}" ] && args+=(-H "Authorization: Bearer $3")
  [ -n "${4:-}" ] && args+=(-H 'Content-Type: application/json' -d "$4")
  : > "$work/body"
  status="$(curl "${args[@]}" "$base$2")"
  body="$(cat "$work/body")"
}

# json FILTER: reads a value from the last response.
json() {
  jq -r "$1" <<< "$body" 2> /dev/null
}

# check DESCRIPTION EXPECTED ACTUAL
check() {
  if [ "$2" = "$3" ]; then
    passed=$((passed + 1))
    echo "  ok    $1"
  else
    failed=$((failed + 1))
    echo "  FAIL  $1 (expected $2, got ${3:-nothing})"
  fi
}

start_backend() {
  : "${DB_PASSWORD:?Set DB_PASSWORD first}"
  export PGPASSWORD="$DB_PASSWORD"
  if curl -s -o /dev/null "$base"; then
    stop "Port $port is already in use. Set SMOKE_PORT to another one."
  fi
  echo "Building the backend"
  (cd "$root/backend" && ./gradlew bootJar -q) || stop "The backend does not build."
  dropdb -h localhost --if-exists --force "$database" 2> /dev/null
  createdb -h localhost "$database" || stop "Could not create the $database database."

  echo "Starting it on an empty database"
  admin_email=smoke-admin@example.com
  admin_password="$(openssl rand -hex 16)"
  JWT_SECRET="$(openssl rand -hex 32)" ADMIN_EMAIL="$admin_email" ADMIN_PASSWORD="$admin_password" \
    PORT="$port" REQUIRE_HTTPS=false \
    SPRING_DATASOURCE_URL="jdbc:postgresql://localhost:5432/$database" \
    java -jar "$root"/backend/build/libs/*.jar > "$work/server.log" 2>&1 &
  server=$!
  for _ in $(seq 60); do
    kill -0 "$server" 2> /dev/null || break
    call GET /api/trails
    [ "$status" = 200 ] && break
    sleep 1
  done
  # The server answers before its startup tasks finish, one of which creates
  # the administrator.
  for _ in $(seq 30); do
    [ "$status" = 200 ] || break
    grep -q "Created the administrator account" "$work/server.log" && return
    sleep 1
  done
  tail -20 "$work/server.log" >&2
  stop "The backend did not start."
}

import_trails() {
  echo "Trail import"
  call POST /api/auth/login "" "{\"email\": \"$admin_email\", \"password\": \"$admin_password\"}"
  check "the administrator can log in" 200 "$status"
  admin="$(json .accessToken)"
  call POST /api/admin/trails/import "$admin"
  check "trails are imported from the Sport Ireland register" 200 "$status"
}

check_reading() {
  echo "Trails"
  call GET /api/trails
  check "the map data loads" 200 "$status"
  check "it contains trails" true "$(json '.features | length > 0')"
  check "it gives each trail's current conditions" true \
    "$(json 'all(.features[]; .properties | has("worstCondition") and has("moreConditions") and has("closed"))')"
  trail="$(json '[.features[] | select(.properties.name | test("Waterfall Loop"))][0].id')"
  lon="$(json ".features[] | select(.id == $trail) | .properties.trailhead[0]")"
  lat="$(json ".features[] | select(.id == $trail) | .properties.trailhead[1]")"
  call GET "/api/trails/$trail"
  check "a trail page loads" 200 "$status"
  check "it lists the routes sharing its path" true "$(json '.sharedPaths | length > 0')"
  shared="$(json '[.sharedPaths[].trailId] | join(" ")')"
  call GET "/api/trails/search?q=waterfall"
  check "search by name finds it" true "$(json "any(.[]; .id == $trail)")"
  check "search results give each trail's current conditions" true \
    "$(json 'length > 0 and all(.[]; has("worstCondition") and has("moreConditions") and has("closed"))')"
  call GET "/api/trails/search?lat=$lat&lon=$lon&radiusKm=5"
  check "search near its start finds it" true "$(json "any(.[]; .id == $trail and .distanceKm < 0.1)")"
  call GET "/api/trails/search?difficulty=Easy,Challenging"
  check "search by difficulty finds only those" "Challenging Easy" \
    "$(json '[.[].difficulty] | unique | join(" ")')"
  call GET /api/trails/999999999
  check "an unknown trail is not found" 404 "$status"
  call GET "/api/trails/search?lat=53"
  check "half a position is refused" 400 "$status"

  echo "Walks"
  call GET /api/walks
  check "upcoming walks can be browsed without an account" 200 "$status"

  echo "Access"
  call POST "/api/trails/$trail/reports" "" '{}'
  check "a guest cannot report a condition" 401 "$status"
  call POST /api/walks "" '{}'
  check "a guest cannot organise a walk" 401 "$status"
  call POST /api/admin/trails/network
  check "a guest cannot use the admin endpoints" 401 "$status"
  call GET /api/auth/me not-a-real-token
  check "a made-up login token is refused" 401 "$status"
  case "$base" in https://*)
    check "plain http is redirected to https" 302 \
      "$(curl -s -m 60 -o /dev/null -w '%{http_code}' "http://${base#https://}/api/trails")" ;;
  esac
}

# register NAME: creates an account and prints its login token.
register() {
  call POST /api/auth/register "" \
    "{\"displayName\": \"$1\", \"email\": \"smoke-$1@example.com\", \"password\": \"smoke test password\"}"
  json .accessToken
}

check_writing() {
  echo "Accounts"
  mary="$(register Mary)"
  tom="$(register Tom)"
  call POST /api/auth/login "" '{"email": "smoke-Mary@example.com", "password": "smoke test password"}'
  check "a new user can log in" 200 "$status"
  call POST /api/auth/login "" '{"email": "smoke-Mary@example.com", "password": "wrong password"}'
  check "a wrong password is refused" 401 "$status"
  call GET /api/auth/me "$mary"
  check "the login token identifies the user" Mary "$(json .displayName)"
  call POST /api/admin/trails/network "$mary"
  check "an ordinary user cannot use the admin endpoints" 403 "$status"

  echo "Condition reports"
  local report="{\"conditionType\": \"FALLEN_TREE\", \"severity\": \"HIGH\", \"clientRef\": \"$(new_uuid)\",
    \"location\": {\"latitude\": $lat, \"longitude\": $lon}}"
  call POST "/api/trails/$trail/reports" "$mary" "$report"
  check "a located report is stored" 201 "$status"
  local id other sharing=none
  id="$(json .id)"
  call POST "/api/trails/$trail/reports" "$mary" "$report"
  check "sending it again does not store a copy" "200 $id" "$status $(json .id)"
  call GET "/api/trails/$trail"
  check "it shows on the trail page" true "$(json "any(.currentConditions[]; .id == $id)")"
  for other in $shared; do
    call GET "/api/trails/$other"
    [ "$(json "any(.currentConditions[]; .id == $id)")" = true ] && sharing="$other"
  done
  check "it shows on a route sharing that path" true "$([ "$sharing" != none ] && echo true)"
  call GET /api/trails/search
  check "search shows it for that route too" "$id" \
    "$(json ".[] | select(.id == $sharing) | .worstCondition.id")"
  call GET /api/trails
  check "the map shows it for that route too" "$id" \
    "$(json ".features[] | select(.id == $sharing) | .properties.worstCondition.id")"
  call POST "/api/trails/$trail/reports" "$mary" "{\"conditionType\": \"MUD\", \"severity\": \"LOW\",
    \"clientRef\": \"$(new_uuid)\", \"location\": {\"latitude\": 52, \"longitude\": -9}}"
  check "a location far from the trail is refused" 400 "$status"
  call PUT "/api/reports/$id/vote" "" '{"stillThere": true}'
  check "a guest cannot say whether it is still there" 401 "$status"
  call PUT "/api/reports/$id/vote" "$mary" '{"stillThere": true}'
  check "a user can, but a new account does not count" "200 false" "$status $(json .counted)"

  echo "Community walks"
  local walk new_walk
  new_walk="{\"trailId\": $trail, \"title\": \"Smoke test walk\", \"maxAttendees\": 2,
    \"meetingPoint\": \"The car park\",
    \"clientRef\": \"$(new_uuid)\", \"scheduledAt\": \"$(jq -rn 'now + 3 * 86400 | todate')\"}"
  call POST /api/walks "$mary" "$new_walk"
  check "a user can organise a walk" 201 "$status"
  walk="$(json .id)"
  call POST /api/walks "$mary" "$new_walk"
  check "sending it again does not create a copy" "200 $walk" "$status $(json .id)"
  call GET "/api/walks?trailId=$trail"
  check "it is listed" true "$(json "any(.[]; .id == $walk)")"
  call GET "/api/walks/$walk/attendees" "$tom"
  check "its attendee list is private" 403 "$status"
  call PUT "/api/walks/$walk/rsvp" "$tom" '{"status": "GOING"}'
  check "another user can take the last place" "200 0" "$status $(json .placesLeft)"
  call GET "/api/walks/$walk/attendees" "$tom"
  check "people going can see the attendee list" "Mary Tom" "$(json '[.[].displayName] | join(" ")')"
  call PUT "/api/walks/$walk/rsvp" "$(register Ann)" '{"status": "GOING"}'
  check "a full walk cannot be joined" 409 "$status"
  call POST "/api/walks/$walk/cancel" "$tom"
  check "only the organiser can cancel it" 403 "$status"
  call POST "/api/walks/$walk/cancel" "$mary"
  check "the organiser can cancel it" "200 CANCELLED" "$status $(json .status)"
  call GET "/api/walks?trailId=$trail"
  check "a cancelled walk is no longer listed" false "$(json "any(.[]; .id == $walk)")"
  call GET /api/walks/mine "$tom"
  check "people who joined it still see that it is cancelled" CANCELLED \
    "$(json ".[] | select(.id == $walk) | .status")"
  local sam
  sam="$(register Sam)"
  for _ in {1..10}; do call POST /api/walks "$sam" '{}'; done
  check "ten walks can be tried in an hour" 400 "$status"
  call POST /api/walks "$sam" '{}'
  check "the next is refused for now" 429 "$status"

  echo "Moderation"
  call DELETE "/api/admin/reports/$id" "$mary"
  check "an ordinary user cannot take down a report" 403 "$status"
  call DELETE "/api/admin/reports/$id" "$admin"
  check "an administrator can" 204 "$status"
  call GET "/api/trails/$trail"
  check "it is gone from the trail page" false "$(json "any(.currentConditions[]; .id == $id)")"
  call DELETE "/api/admin/walks/$walk" "$admin"
  check "an administrator can take down a walk" 204 "$status"
  call GET "/api/walks/$walk" "$mary"
  check "its text is hidden" "REMOVED Removed walk" "$(json '"\(.status) \(.title)"')"
}

check_app() {
  echo "App"
  (cd "$root/mobile" && flutter test smoke --dart-define=API_BASE_URL="$base" \
    --dart-define=SMOKE_WRITE="$full") > "$work/app.log" 2>&1
  local result=$?
  check "the app's own code can use the server" 0 "$result"
  [ "$result" = 0 ] || tail -40 "$work/app.log"
}

for tool in curl jq flutter; do
  command -v "$tool" > /dev/null || stop "$tool is not installed."
done
if $full; then
  start_backend
  import_trails
else
  # A server that has been idle can take a while to answer the first time.
  call GET /api/trails
  [ "$status" = 000 ] && stop "Nothing is answering at $base"
fi
echo "Testing $base"
check_reading
$full && check_writing
check_app

echo
if [ "$failed" -gt 0 ]; then
  echo "$failed of $((passed + failed)) checks FAILED"
  exit 1
fi
echo "All $passed checks passed"
