# Development

Tasks for working on TrailTrack once it runs locally (see
[Getting started](getting-started.md)).

The scripts in `scripts/` are Bash scripts. On Windows, run them from Git Bash,
which comes with [Git for Windows](https://gitforwindows.org/).

## Database migrations

The schema is managed by [Flyway](https://flywaydb.org/). Every change to it
is a numbered SQL file in `backend/src/main/resources/db/migration/`,
starting with `V1__initial_schema.sql`. For how this works, see
[Database schema](how-it-works.md#database-schema).

### Add a migration

Add a file with the next number and a short description, for example
`V7__add_photos.sql`.

Never edit a migration that has already run. Flyway compares checksums and
refuses to start if one has changed.

### Upgrade a v0.1 database

A database created before migrations were introduced (release v0.1) already
has the tables, so the backend refuses to start on it. Mark it once as being
at version 1. This keeps all its data:

```bash
SPRING_FLYWAY_BASELINE_ON_MIGRATE=true ./gradlew bootRun
```

```powershell
$env:SPRING_FLYWAY_BASELINE_ON_MIGRATE = 'true'; .\gradlew.bat bootRun
Remove-Item Env:SPRING_FLYWAY_BASELINE_ON_MIGRATE
```

After that, start the backend normally.

## Run the smoke test

The smoke test checks in under a minute that the main features work together:

```bash
./scripts/smoke-test.sh
```

It starts the backend on a new, empty database and imports the trails. Then it
registers users, reports a condition and organises a walk. It also runs the
app's own API code against the backend. The database is deleted afterwards,
so the development data is never touched.

It needs `curl`, [`jq`](https://jqlang.org/download/), the Flutter SDK,
PostgreSQL running with its `psql` tools on the path, `DB_PASSWORD` set and an
internet connection.

To check a running server instead, for example after deploying, give its
address. This only reads, so nothing is created on the server:

```bash
./scripts/smoke-test.sh https://trailtrack-api-d99178422c41.herokuapp.com
```

## Checks on pull requests

GitHub Actions runs these on every pull request and every push to `main`:

- the backend tests
- the app's analysis and tests
- the smoke test, once the backend tests have passed

The smoke test imports the trails from the live register, so it can also fail
when that service is down.

A separate Windows build builds the backend and the app and runs the app tests
on Windows. It runs on pull requests that change the build setup (the Gradle
files, `mobile/pubspec.yaml`, `mobile/pubspec.lock` or `mobile/android/`), when
a version is tagged and from the Actions tab with "Run workflow".

## Build the code documentation

The backend is documented with Doxygen and the app with `dart doc`, since
Doxygen does not support Dart. Build both as HTML with one command, run from
the repository root:

```bash
./scripts/build-docs.sh
```

| Part | Output |
|---|---|
| Backend | `backend/build/docs/doxygen/html/index.html`, with class diagrams |
| App | `mobile/build/docs/api/index.html` |

This needs [Doxygen](https://www.doxygen.nl/download.html) and
[Graphviz](https://graphviz.org/download/) plus the Flutter SDK. On macOS:
`brew install doxygen graphviz`. On Ubuntu or Debian:
`sudo apt install doxygen graphviz`. The generated HTML is not committed. It is attached to
each GitHub release instead.

## Build the website

The website in `site/` is published to GitHub Pages by the Publish website
workflow on every push to `main` and every release. To build it locally into
`_site`:

```bash
./scripts/build-site.sh
```

This also builds the code documentation, copies in the posters and downloads
each release's `*-screencast-site.mp4` attachment. It needs the same tools as
the code documentation, plus the GitHub CLI.
