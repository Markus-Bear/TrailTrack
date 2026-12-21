# Deployment and releases

The backend and its database run on Heroku in the EU region, at
<https://trailtrack-api-d99178422c41.herokuapp.com>. Only the `backend/`
folder is deployed. Heroku builds it with Gradle and starts it with
`backend/Procfile`.

These steps need the
[Heroku CLI](https://devcenter.heroku.com/articles/heroku-cli) and a
logged-in Heroku account. The commands are for Bash: on Windows, run them in
Git Bash.

## Release order

A release goes out in this order:

1. Run the backend and app tests and the local smoke test. Update the counts
   in `docs/releases/v0.x.md` and check the version in both builds.
2. Tag the tested version on `main`.
3. [Deploy the backend](#deploy-the-backend) from the tag. Check the backup
   before pushing and import the trails again if the import changed.
4. Check the hosted version against the tag and run the
   [smoke test](development.md#run-the-smoke-test) against the hosted address.
5. Run `./scripts/package-release.sh` for the tag ([Package a release](#package-a-release)).
   It empties `build/release`, so add the screencast afterwards.
6. Create the GitHub release. Attach the packaged files, the screencast and
   the site video (`*-screencast-site.mp4`).
7. Update the README and website with the release status, download, poster
   and video. Check the links after the website has been published.

## Set up the server (once)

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

## Deploy the backend

1. Back up the hosted database, since a deploy can change its tables:

   ```bash
   heroku pg:backups:capture -a trailtrack-api
   heroku pg:backups -a trailtrack-api
   ```

   Carry on only when the newest backup in the list is marked `Completed`.
   Note its ID (such as `b008`) and the current version from
   `heroku releases -a trailtrack-api`. You need both to
   [undo the deploy](#undo-a-deploy).

2. Deploy the backend from the latest merged version. For a release, set
   `source_ref` to the release tag instead of `origin/main`.

   ```bash
   git fetch origin main --tags
   source_ref=origin/main
   commit=$(git subtree split --prefix backend "$source_ref") &&
     git push heroku "${commit}:refs/heads/main"
   ```

   Heroku builds the jar and restarts the app. It does not run the tests,
   which need a local database. Follow the logs with
   `heroku logs --tail -a trailtrack-api`.

3. If the deploy changes the trail import,
   [import the trails](getting-started.md#import-the-trail-data) again using
   the hosted address. The import updates the stored trails and keeps their
   reports and walks.

4. Check the server with the [smoke test](development.md#run-the-smoke-test).

## Undo a deploy

| Problem | Do this | Effect on the data |
|---|---|---|
| The new version misbehaves but the data is fine | Roll back the code | None |
| The deploy damaged or lost data | Roll back the code, then restore the backup | Everything saved since the backup is lost |

When there is time, revert the change in Git and deploy again instead, as the
deployed version then still matches `main`. Restoring replaces the whole database, so only the
project's owner should decide to do it.

### Roll back the code

```bash
heroku releases -a trailtrack-api
heroku rollback <version> -a trailtrack-api
```

- This brings back the code and the settings of that version, not the
  database. Check with `heroku config -a trailtrack-api` that `ADMIN_PASSWORD`
  has not come back with them.
- The older code must still fit the tables. The backend checks them when it
  starts and stops if something it needs is missing. See which migrations came
  in between with
  `git diff --name-only <old> <new> -- backend/src/main/resources/db/migration`.
  If there are any, try the older version on a local database first or fix the
  problem in a new version instead.

### Restore the backup

These steps have not been rehearsed on the hosted database. Read them through
before starting.

1. Stop new reports and walks from being saved:
   `heroku maintenance:on -a trailtrack-api`.
2. Back up the database as it is now, so that anything saved since the older
   backup can still be looked up:
   `heroku pg:backups:capture -a trailtrack-api`.
3. Roll back the code to the version that was running when the older backup was
   made. Otherwise the newer version runs its migrations again.
4. Restore the older backup by its ID. Without an ID, Heroku uses the latest
   one, which is now the damaged database.

   ```bash
   heroku pg:backups:restore <backup-id> DATABASE_URL -a trailtrack-api
   ```

5. Restart and let people back in:

   ```bash
   heroku restart -a trailtrack-api
   heroku maintenance:off -a trailtrack-api
   ```

6. Run the [smoke test](development.md#run-the-smoke-test) against the hosted
   address. Then check in the app that you can log in, all 28 trails are on the
   map and the newest reports and walks are from before the backup.

## Create the administrator and import the trails

Use the account's existing password if it is already registered. Enter it
at the prompt so it stays out of the shell history.

```bash
read -r -s -p 'Administrator password: ' ADMIN_PASSWORD
echo
heroku config:set ADMIN_EMAIL='<email>' ADMIN_PASSWORD="$ADMIN_PASSWORD" -a trailtrack-api >/dev/null
unset ADMIN_PASSWORD
```

Wait for the restart and check that the administrator can log in. Then
remove the password from the server configuration.

```bash
heroku config:unset ADMIN_PASSWORD -a trailtrack-api
```

Log in as the administrator and
[import the trails](getting-started.md#import-the-trail-data), using the
hosted address instead of `http://localhost:8080`.

## Build the release app

Release builds are signed with an upload key kept outside the repository. To
create it once on macOS, with your own name and location:

```bash
./scripts/create-signing-key.sh "CN=<name>, L=<town>, ST=<county>, C=IE"
```

This writes `~/trailtrack-upload-keystore.jks` and stores its random password
in the login Keychain. On Windows or Linux, create it with Java's `keytool`
and a password of your own instead, then set `TRAILTRACK_KEYSTORE_PASSWORD`
to that password before building:

```bash
keytool -genkeypair -keystore ~/trailtrack-upload-keystore.jks -storetype PKCS12 \
  -alias upload -keyalg RSA -keysize 2048 -validity 10000 \
  -dname "CN=<name>, L=<town>, ST=<county>, C=IE"
```

Back up the keystore and its password: later versions of the app only install
over earlier ones when signed with the same key.

Then build release APKs that use the hosted backend, one per CPU
architecture:

```bash
./scripts/build-release-apk.sh https://trailtrack-api-d99178422c41.herokuapp.com
```

The APKs are written to `mobile/build/app/outputs/flutter-apk/`. Most phones
use `app-arm64-v8a-release.apk`. Without the key, release builds fall back to
the debug key.

## Package a release

After a version is tagged on `main`, this builds the files for its GitHub
release into `build/release`:

- the code at the tag, as a zip
- the code documentation
- signed APKs of the app that use the hosted backend

```bash
./scripts/package-release.sh v0.2
```

Before you run it:

- The working tree must be clean and checked out at the tag.
- The tag's version must match `mobile/pubspec.yaml` and `backend/build.gradle`.
- Raise the build number (the part after `+` in `mobile/pubspec.yaml`) for
  every release. Android only updates an app to a higher one.
- The APKs need the upload key from [Build the release app](#build-the-release-app).
- The code documentation needs [Doxygen and Graphviz](development.md#build-the-code-documentation).
- Copy anything you still need out of `build/release`, as the script empties it.
  Add the screencast after it has finished.

The script checks the tag, the versions and the tools before it empties the
folder.
