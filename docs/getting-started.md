# Getting started

Set up TrailTrack on your own computer: the database, the backend, the trail data and the app.

## Prerequisites

- Java 21
- PostgreSQL 16 or later with the PostGIS extension
- Flutter SDK, plus the Android SDK and an emulator or device

## Create the database

Create a database user and the `trailtrack` database, then enable PostGIS.
The backend creates the tables itself when it first starts (see
[Database migrations](development.md#database-migrations)).

```bash
sudo -u postgres createuser --createdb --login <your-username>
sudo -u postgres createdb -O <your-username> trailtrack
sudo -u postgres psql -d trailtrack -c "CREATE EXTENSION postgis;"
psql -d trailtrack -c "ALTER USER <your-username> WITH PASSWORD '<password>';"
```

## Set the secrets

The database username is set in
`backend/src/main/resources/application.properties`
(`spring.datasource.username`). The password and the login token key are
read from environment variables, so they are never stored in the repository.

```bash
export DB_PASSWORD='<password>'
export JWT_SECRET="$(openssl rand -base64 48)"
```

- `DB_PASSWORD` is the database password.
- `JWT_SECRET` signs login tokens. It must be at least 32 characters. The
  command above generates a random one. Changing it logs everyone out.

Add both exports to your shell profile (for example `~/.zshrc`) so they are
set in every terminal.

## Create an administrator (optional)

Registering only creates ordinary accounts. To get an administrator, set
these before starting the backend:

```bash
export ADMIN_EMAIL='<email>'
export ADMIN_PASSWORD='<password>'
```

On startup the backend acts on them:

- **New email:** it creates the administrator account.
- **Email already registered:** the account becomes an administrator only if
  `ADMIN_PASSWORD` is its password. Otherwise the backend logs a warning and
  changes nothing.
- **Neither variable set:** no administrator is created.

The password must be at least 8 characters.

## Run the backend

```bash
cd backend
./gradlew bootRun
```

The API runs on `http://localhost:8080`. On startup the backend runs any
database migrations it has not run yet.

A database from release v0.1 needs one extra step first:
[Upgrade a v0.1 database](development.md#upgrade-a-v01-database).

## Import the trail data

The import needs an administrator's login token. Log in as the administrator
(see the [API reference](api.md#auth)), then:

```bash
curl -X POST http://localhost:8080/api/admin/trails/import \
  -H "Authorization: Bearer <token>"
```

The first run returns `{"created":28,"updated":0}`. Running it again updates
the existing trails instead of creating duplicates. Each import also rebuilds
the [shared path network](how-it-works.md#shared-path-network).

## Run the mobile app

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
[Build the release app](deployment.md#build-the-release-app).

## Run the tests

```bash
cd backend
./gradlew test
```

The backend tests need PostgreSQL running, plus `DB_PASSWORD` and
`JWT_SECRET` set.

```bash
cd mobile
flutter test
```

## Next

[Development](development.md) covers migrations, the smoke test and building
the documentation and website.
