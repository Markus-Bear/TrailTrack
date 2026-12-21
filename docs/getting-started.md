# Getting started

Set up TrailTrack on your own computer: the database, the backend, the trail data and the app.
It builds on Windows, macOS and Linux. Commands are given for a Bash or Zsh terminal (macOS and
Linux) and for PowerShell (Windows) where they differ.

The map is empty until the trails are imported and only an administrator can
import them. For a working demo, follow every step in order:
[set up the administrator](#create-an-administrator) before starting the backend,
then [import the trails](#import-the-trail-data) before running the app.

## Prerequisites

- Java 21, for example [Eclipse Temurin](https://adoptium.net/)
- PostgreSQL 16 or later with the PostGIS extension
- The [Flutter SDK](https://docs.flutter.dev/get-started/install), plus Android Studio for the
  Android SDK and an emulator. The pull request checks use Flutter 3.47.6
- Git. On Windows, [Git for Windows](https://gitforwindows.org/) also gives you Git Bash, which
  runs the [scripts](development.md)

| System | PostgreSQL with PostGIS |
|---|---|
| Windows | The [installer](https://www.postgresql.org/download/windows/), then add PostGIS with its Stack Builder |
| macOS | [Postgres.app](https://postgresapp.com/), which includes PostGIS |
| Ubuntu or Debian | `sudo apt install postgresql postgis` |

## Create the database

Create a database user and the `trailtrack` database, then enable PostGIS.
The backend creates the tables itself when it first starts (see
[Database migrations](development.md#database-migrations)).

```bash
psql -U postgres -c "CREATE USER trailtrack WITH CREATEDB PASSWORD '<password>';"
psql -U postgres -c "CREATE DATABASE trailtrack OWNER trailtrack;"
psql -U postgres -d trailtrack -c "CREATE EXTENSION postgis;"
```

On Linux, run each as `sudo -u postgres psql ...` without `-U postgres`.

## Set the secrets

The backend reads the database login and the login token key from
environment variables, so they are never stored in the repository.

```bash
export DB_USERNAME=trailtrack
export DB_PASSWORD='<password>'
export JWT_SECRET="$(openssl rand -base64 48)"
```

```powershell
$env:DB_USERNAME = 'trailtrack'
$env:DB_PASSWORD = '<password>'
$key = [byte[]]::new(48)
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($key)
$env:JWT_SECRET = [Convert]::ToBase64String($key)
```

- `DB_USERNAME` is the database user. Without it, your computer's user name is used.
- `DB_PASSWORD` is its password.
- `JWT_SECRET` signs login tokens. It must be at least 32 characters. The
  commands above generate a random one. Changing it logs everyone out.

These last until the terminal closes. To keep them, add the exports to your
shell profile (for example `~/.zshrc`) or, on Windows, save each one with
`setx`, for example `setx DB_USERNAME trailtrack`, and open a new terminal.

## Create an administrator

Registering only creates ordinary accounts. To get an administrator, set
`ADMIN_EMAIL` and `ADMIN_PASSWORD` the same way before starting the backend.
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

On Windows, run `.\gradlew.bat bootRun` instead.

The API runs on `http://localhost:8080`. On startup the backend runs any
database migrations it has not run yet.

A database from release v0.1 needs one extra step first:
[Upgrade a v0.1 database](development.md#upgrade-a-v01-database).

## Import the trail data

The import needs an administrator's login token. Log in as the administrator
(see the [API reference](api.md#auth)), then:

```bash
curl -X POST http://localhost:8080/api/admin/trails/import -H "Authorization: Bearer <token>"
```

In PowerShell, type `curl.exe`, as `curl` there is a different command.

The first run returns `{"created":28,"updated":0}`. Running it again updates
the existing trails instead of creating duplicates. Each import also rebuilds
the [shared path network](how-it-works.md#shared-path-network).

To check, count the trails the app will receive. It should print 28:

```bash
curl -s http://localhost:8080/api/trails | grep -o '"type":"Feature"' | wc -l
```

On Windows, run it in Git Bash.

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

On Windows, run `.\gradlew.bat test`. The backend tests need PostgreSQL
running and the variables above set.

```bash
cd mobile
flutter test
```

## Next

[Development](development.md) covers migrations, the smoke test and building
the documentation and website.
