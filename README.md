# TrailTrack

Real-time trail conditions and community walks for Ireland.

TrailTrack is an Android app for hikers in Ireland, with two main features:

- **Condition reporting:** report and view current trail conditions such as
  mud, flooding, fallen trees, and closures, so hikers know what to expect
  before they set out.
- **Community walks:** organise and join group walks on a specific trail and
  date, bringing together walks that are currently arranged across club
  websites, social media, and group chats.

Trail routes come from the Sport Ireland National Trails Register, the
authoritative record of waymarked trails in Ireland. Reporting is free.
Offline support is planned, so that reports written in areas with patchy
signal are sent later.

Final Year Project, BSc (Hons) Software Development, South East
Technological University (SETU), Carlow.

**Website:** [markus-bear.github.io/TrailTrack](https://markus-bear.github.io/TrailTrack/),
with a demo video, screenshots, the roadmap, and each release's poster.
<p align="center">
<img src="site/assets/screens/map.jpg" width="240" alt="The TrailTrack map, with routes in the colours of their trail signs">
</p>


## Status

Iterations 1 and 2 of 4 are complete. Iteration 1 was released as
[v0.1](https://github.com/Markus-Bear/TrailTrack/releases/tag/v0.1); Iteration 2
is released as v0.2 in January 2027.

| Iteration 2 feature | Status |
|---|---|
| Shared path network: routes that share a stretch of path share its located reports. Matched against OpenStreetMap with 99.5% precision and 98.8% recall ([evaluation](evaluation/network-matching/RESULTS.md)) | Done |
| Community walks: create, browse and RSVP | Done |
| Reports that say how bad and where, shown as pins on the trail | Done |
| Current conditions on the map, with routes reported closed by two different walkers drawn dashed | Done |
| Reports that expire after 3 to 30 days, depending on the condition | Done |
| Search by difficulty | Done |
| Hosted backend over HTTPS and a signed app | Done |

| Iteration 1 feature | Status |
|---|---|
| Trail data import (County Laois, 28 trails) | Done |
| User registration and login | Done |
| Map display of imported trails | Done |
| Condition report submission | Done |
| Trail search by name and distance | Done |

The mobile app shows every trail on an OpenStreetMap base map, drawn in the
colour of its trail signs. Routes that start from the same trailhead are
grouped into a site, such as the three loops at Oughaval Woods, so each route
can be picked out and its difficulty and length shown.

**Roadmap:** Iteration 3 (v0.3) adds offline report queuing and moderation
rules. Weather, suggested at the Iteration 1 interview, is planned for v0.3. Iteration 4
(v1.0) is testing and polish.

## Tech stack

| Component | Technology |
|---|---|
| Mobile client | Flutter (Android) |
| Backend API | Spring Boot 4, Java 21, Gradle |
| Database | PostgreSQL 16 or later with PostGIS 3, schema managed by Flyway migrations |
| Map tiles | OpenStreetMap via flutter_map |
| Trail data | Sport Ireland National Trails Register |
| Hosting | Heroku (backend and PostgreSQL), see [Deployment](#deployment) |

## Repository structure

```text
backend/                Spring Boot API
mobile/                 Flutter Android app
docs/design/            UML diagrams and UI wireframes
docs/specification/     Project specification
docs/diaries/           Weekly project diaries
docs/iteration-reports/ Reports at the end of each iteration
docs/posters/           Posters of each release
docs/releases/          Release notes
scripts/                Smoke test, documentation, website and release scripts
site/                   Project website, published with GitHub Pages
evaluation/             Scripts and results that measure parts of the system
.github/workflows/      Checks pull requests and publishes the website
```

## Getting started

### Prerequisites

- Java 21
- PostgreSQL 16 or later with the PostGIS extension
- Flutter SDK, plus the Android SDK and an emulator or device

### Database setup

Create a database user and the `trailtrack` database, and enable PostGIS.
The tables themselves are created by the backend's migrations when it first
starts (see [Database migrations](#database-migrations)).

```bash
sudo -u postgres createuser --createdb --login <your-username>
sudo -u postgres createdb -O <your-username> trailtrack
sudo -u postgres psql -d trailtrack -c "CREATE EXTENSION postgis;"
psql -d trailtrack -c "ALTER USER <your-username> WITH PASSWORD '<password>';"
```

The database username is set in
`backend/src/main/resources/application.properties`
(`spring.datasource.username`). The password is read from an environment
variable, so it is never stored in the repository:

```bash
export DB_PASSWORD='<password>'
```

### Login token key

Login tokens are signed with a secret key, also read from an environment
variable. It must be at least 32 characters. To generate a random one:

```bash
export JWT_SECRET="$(openssl rand -base64 48)"
```

Add both exports to your shell profile (for example `~/.zshrc`), so they are
set in every terminal. Changing `JWT_SECRET` logs everyone out.

### Administrator account

Registering only creates hiker accounts. To get an administrator, set these
before starting the backend:

```bash
export ADMIN_EMAIL='<email>'
export ADMIN_PASSWORD='<password>'
```

On startup the backend creates that account. If the email is already
registered, the account becomes an administrator only if `ADMIN_PASSWORD` is
its password; otherwise the backend logs a warning and changes nothing. The
password must be at least 8 characters. With neither variable set, no
administrator is created.

### Run the backend

```bash
cd backend
./gradlew bootRun
```

The API runs on `http://localhost:8080`. On startup the backend brings the
database up to date by running any migrations it has not run yet.

### Database migrations

The database schema is managed by [Flyway](https://flywaydb.org/). Every
change to it is a numbered SQL file in
`backend/src/main/resources/db/migration/`, starting with
`V1__initial_schema.sql`. Each file runs once, in order, and the
`flyway_schema_history` table records which have run. Hibernate only checks
that the entity classes match the schema; it never changes it.

To change the schema, add a file with the next number and a short
description, for example `V7__add_photos.sql`.
Never edit a migration that has already run: Flyway compares checksums and
refuses to start if one has changed.

A database created before migrations were introduced (release v0.1) already
has the tables, so the backend refuses to start on it. Mark it once as being
at version 1, which keeps all its data:

```bash
SPRING_FLYWAY_BASELINE_ON_MIGRATE=true ./gradlew bootRun
```

After that, start the backend normally.

### Import trail data

The import needs an administrator's login token. Log in as the administrator
(see [API](#api)), then:

```bash
curl -X POST http://localhost:8080/api/admin/trails/import \
  -H "Authorization: Bearer <token>"
```

The first run returns `{"created":28,"updated":0}`. Running it again updates
the existing trails instead of creating duplicates.

Each import also rebuilds the shared path network: the routes split into
segments, where a stretch of path used by several routes is one segment
linked to all of them. The register draws each route separately, so routes
on the same path are matched when they run within 10 m of each other for at
least 30 m; shorter overlaps, such as crossings, are ignored. The backend
also builds the network at startup if trails exist but no network does.

### Run the mobile app

```bash
cd mobile
flutter run
```

With the backend running, the Android emulator reaches it at
`http://10.0.2.2:8080` by default. To use a different address, for example
on a physical phone:

```bash
flutter run --dart-define=API_BASE_URL=http://<your-computer-ip>:8080
```

To build an app that works on any phone against the hosted backend, see
[Build the release app](#build-the-release-app).

### Run the tests

```bash
cd backend
./gradlew test
```

The backend tests need PostgreSQL running, and `DB_PASSWORD` and `JWT_SECRET`
set.

```bash
cd mobile
flutter test
```

### Run the smoke test

The smoke test checks in under a minute that the main features work together:

```bash
./scripts/smoke-test.sh
```

It starts the backend on a new, empty database, imports the trails, then
registers users, reports a condition and organises a walk. It also runs the
app's own API code against the backend. The database is deleted afterwards, so
the development data is never touched. This needs `curl`, `jq`, the Flutter
SDK, PostgreSQL running, `DB_PASSWORD` set and an internet connection.

To check a running server instead, for example after deploying, give its
address. This only reads, so nothing is created on the server:

```bash
./scripts/smoke-test.sh https://trailtrack-api-d99178422c41.herokuapp.com
```

### Checks on pull requests

GitHub Actions runs the backend tests, the app's analysis and tests and the
smoke test on every pull request and every push to `main`. The smoke test
runs once the backend tests have passed. It imports the trails from the live
register, so it can also fail when that service is down.

### Build the code documentation

The backend is documented with Doxygen and the app with `dart doc`, since
Doxygen does not support Dart. Both are built as HTML with one command, run
from the repository root:

```bash
./scripts/build-docs.sh
```

| Part | Output |
|---|---|
| Backend | `backend/build/docs/doxygen/html/index.html`, with class diagrams |
| App | `mobile/build/docs/api/index.html` |

This needs Doxygen and Graphviz (on macOS: `brew install doxygen graphviz`)
and the Flutter SDK. The generated HTML is not committed; it is attached to
each GitHub release instead.

### Package a release

After a version is tagged on `main`, this builds the files attached to its
GitHub release into `build/release`: the code at the tag as a zip, the code
documentation and signed APKs of the app that use the hosted backend.

```bash
./scripts/package-release.sh v0.2
```

The working tree must be clean and checked out at the tag, whose version must
match `mobile/pubspec.yaml` and `backend/build.gradle`. Raise the build number
(the part after `+` in `mobile/pubspec.yaml`) for every release, as Android
only updates an app to a higher one. The APKs need the upload key from
[Build the release app](#build-the-release-app).

### Build the website

The website in `site/` is published to GitHub Pages by the Publish website
workflow on every push to `main` and every release. To build it locally into
`_site`:

```bash
./scripts/build-site.sh
```

This also builds the code documentation, copies in the posters, and downloads each release's `*-screencast-site.mp4` attachment, so it
needs the same tools as the documentation plus the GitHub CLI.

## Deployment

The backend and its database run on Heroku in the EU region, at
<https://trailtrack-api-d99178422c41.herokuapp.com>. Only the `backend/`
folder is deployed; Heroku builds it with Gradle and starts it with
`backend/Procfile`. These steps need the
[Heroku CLI](https://devcenter.heroku.com/articles/heroku-cli) and a
logged-in Heroku account.

### Set up the server (once)

Run from the repository root:

```bash
heroku create trailtrack-api --region eu
heroku addons:create heroku-postgresql:essential-0 -a trailtrack-api
heroku buildpacks:set heroku/gradle -a trailtrack-api
heroku config:set JWT_SECRET="$(openssl rand -base64 48)" REQUIRE_HTTPS=true -a trailtrack-api >/dev/null
```

| Setting | Purpose |
|---|---|
| `DATABASE_URL` | Set by the Postgres add-on; Heroku turns it into Spring's datasource settings |
| `PORT` | Set by Heroku on every start |
| `JWT_SECRET` | Signing key for login tokens, separate from any local key |
| `REQUIRE_HTTPS` | Redirects plain `http` requests to `https` |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | First administrator account (below) |

The Postgres add-on includes PostGIS. The first start runs the Flyway
migrations, which enable PostGIS and create the tables.

### Deploy the backend

Back up the hosted database first, since a deploy can change its tables:

```bash
heroku pg:backups:capture -a trailtrack-api
heroku pg:backups -a trailtrack-api
```

Carry on only when the newest backup in the list is marked `Completed`. To go
back to it, use `heroku pg:backups:restore`.

Commit the changes, then push the `backend/` folder to Heroku:

```bash
git subtree push --prefix backend heroku main
```

Then check the server with the [smoke test](#run-the-smoke-test). If the
deploy changes the trail import, import the trails again as in
[Import trail data](#import-trail-data), using the hosted address: the import
updates the stored trails and keeps their reports and walks.

Heroku builds the jar (without running the tests, which need a local
database) and restarts the app. Follow the logs with
`heroku logs --tail -a trailtrack-api`.

### Create the administrator and import the trails

Set the administrator account, wait for the restart, then remove the
password; the account keeps working:

```bash
heroku config:set ADMIN_EMAIL='<email>' ADMIN_PASSWORD='<password>' -a trailtrack-api >/dev/null
heroku config:unset ADMIN_PASSWORD -a trailtrack-api
```

Log in as the administrator and run the import as in
[Import trail data](#import-trail-data), using the hosted address instead of
`http://localhost:8080`.

### Release order

A release goes out in this order:

1. Back up the hosted database and check the backup.
2. [Deploy the backend](#deploy-the-backend).
3. Import the trails again, if the import changed.
4. Run the smoke test against the hosted address.
5. Count the tests again and update them in `docs/releases/v0.x.md`.
6. Tag the version on `main`.
7. Run `./scripts/package-release.sh` for the tag ([Package a release](#package-a-release)).
8. Create the GitHub release and attach the screencast and the site video
   (`*-screencast-site.mp4`) after the packaged files.

### Build the release app

Release builds are signed with an upload key kept outside the repository. To
create it once (on macOS), with your own name and location:

```bash
./scripts/create-signing-key.sh "CN=<name>, L=<town>, ST=<county>, C=IE"
```

This writes `~/trailtrack-upload-keystore.jks` and stores its random password
in the login Keychain. Back up both: later versions of the app only install
over earlier ones when signed with the same key.

Then build release APKs, one per CPU architecture, that use the hosted
backend:

```bash
./scripts/build-release-apk.sh https://trailtrack-api-d99178422c41.herokuapp.com
```

The APKs are written to `mobile/build/app/outputs/flutter-apk/`; most phones
use `app-arm64-v8a-release.apk`. Without the key, release builds fall back to
the debug key.

## API

| Method | Path | Login   | Description |
|---|---|---------|---|
| POST | `/api/auth/register` | No      | Creates an account and returns a login token |
| POST | `/api/auth/login` | No      | Returns a login token for an email and password |
| GET | `/api/auth/me` | Yes     | Returns the logged-in user's account |
| GET | `/api/trails` | No      | Returns every trail as GeoJSON, simplified for map display, with each trail's worst condition (a closure first, then the highest severity, then the newest), how many more it has and whether two or more users have reported it closed (`closed`, `closureReporters`) |
| GET | `/api/trails/search?q=&lat=&lon=&radiusKm=&difficulty=` | No      | Finds trails by name, by one or more difficulties (`Easy`, `Moderate`, `Challenging`) and/or within a radius of a position (nearest first), with each trail's worst condition (a closure first, then the highest severity, then the newest) and how many more it has |
| GET | `/api/trails/{id}` | No      | Returns one trail's details, current conditions (closures first, then the highest severity, then the newest), the reports that have not expired (including located reports from other routes on the same stretch of path, until a later `CLEAR` on that route), the routes it shares path with and whether two or more users have reported it closed (`closed`, `closureReporters`) |
| POST | `/api/trails/{id}/reports` | Yes     | Reports a trail's condition, optionally with a `location` within 100 m of the trail (stored snapped onto it, ignored for `CLEAR`); sending the same `clientRef` again returns the stored report |
| GET | `/api/walks` | No      | Upcoming scheduled walks, soonest first; optionally `thisWeek=true`, `trailId`, or `lat`, `lon` and `radiusKm` (25 by default) for trails starting nearby |
| GET | `/api/walks/mine` | Yes     | Walks the user is going to, interested in or organising, including cancelled or removed ones and those from the last 30 days |
| POST | `/api/walks` | Yes     | Organises a walk on a trail, at most a year ahead; the organiser is going. Sending the same `clientRef` again returns the stored walk |
| GET | `/api/walks/{id}` | No      | Returns a walk with how many are going and interested, plus the meeting point and the caller's own RSVP if logged in; never the attendee list |
| PUT | `/api/walks/{id}/rsvp` | Yes     | Says the user is `GOING` or `INTERESTED`; 409 if the walk is full, cancelled or has started |
| DELETE | `/api/walks/{id}/rsvp` | Yes     | Cancels the user's answer; organisers cannot leave their own walk |
| GET | `/api/walks/{id}/attendees` | Yes     | Lists who is going or interested; only for the organiser and people who are going; 409 if the walk was removed |
| POST | `/api/walks/{id}/cancel` | Yes     | Cancels the walk; only for its organiser |
| POST | `/api/admin/trails/import` | Admin   | Imports County Laois trails from the Sport Ireland register and rebuilds the shared path network |
| POST | `/api/admin/trails/network` | Admin  | Rebuilds the shared path network on its own |
| DELETE | `/api/admin/walks/{id}` | Admin   | Takes down a walk: nobody can join it and its title, description, meeting point, organiser and attendees are hidden |
| DELETE | `/api/admin/reports/{id}` | Admin  | Takes down a condition report, so it no longer counts towards any trail's conditions |

Endpoints that need a login expect the token from register or login in an
`Authorization: Bearer <token>` header. Tokens expire after 7 days.

Some requests are limited. Over the limit the answer is 429 with a message and
a `Retry-After` header in seconds.

| Action | Limit | Counted by |
|--------|-------|------------|
| Registering | 20 an hour | Network address |
| Logging in | 30 in 15 minutes | Network address |
| Reporting a condition | 15 an hour | User |
| Organising a walk | 10 an hour | User |
| Answering or leaving walks | 30 an hour | User |

The limits are the `trailtrack.rate-limit` settings in
`application.properties`. The counts are kept in memory, so they start again
when the backend restarts and each server has its own.

## Design

Use case, domain model, sequence, and screen navigation diagrams, plus
low-fidelity wireframes, are in [docs/design](docs/design/README.md).

## Data sources and attribution

- Trail data: Sport Ireland National Trails Register, published on
  data.gov.ie under the Creative Commons Attribution 4.0 licence (CC BY 4.0).
- Map tiles: &copy; OpenStreetMap contributors, under the Open Database
  Licence (ODbL).

## Author

Mark Mukiiza, SETU Carlow.
