# TrailTrack

Real-time trail conditions and community walks for Ireland.

TrailTrack is an Android app for walkers in Ireland:

- **Condition reports:** report and view current trail conditions, such as
  mud, flooding, fallen trees and closures, before you set out. Reporting is
  free.
- **Community walks:** organise and join group walks on a trail and date.
  Today these are arranged across club websites, social media and group chats.

Trail routes come from the Sport Ireland National Trails Register, the
authoritative record of waymarked trails in Ireland.

Final Year Project, BSc (Hons) Software Development, South East
Technological University (SETU), Carlow.

**Website:** [markus-bear.github.io/TrailTrack](https://markus-bear.github.io/TrailTrack/),
with a demo video, screenshots, the roadmap and each release's poster.

<p align="center">
<img src="site/assets/screens/map.jpg" width="240" alt="The TrailTrack map, with routes in the colours of their trail signs">
</p>

## Status

[v0.1](https://github.com/Markus-Bear/TrailTrack/releases/tag/v0.1) is the latest
release. The features below are on `main` for testing ahead of v0.2 in January 2027.

**v0.2 (Iteration 2), in testing:**

- Shared path network: routes that share a stretch of path share its located
  reports. Matched against OpenStreetMap with 99.5% precision and 98.8% recall
  ([evaluation](evaluation/network-matching/RESULTS.md)).
- Community walks: create, browse and RSVP.
- Reports that say how bad and where, shown as pins on the trail.
- Current conditions on the map. A dashed route means two walkers with accounts
  at least a day old reported a closure at the same spot.
- Reports that expire after 3-30 days, depending on the condition.
- Search by difficulty.
- Hosted backend over HTTPS and a signed app.

**v0.1 (Iteration 1), done:**

- Trail data import (County Laois, 28 trails)
- User registration and login
- Map display of imported trails, grouped into [sites](docs/how-it-works.md#sites)
- Condition report submission
- Trail search by name and distance

**Next:**

- v0.3 (Iteration 3): offline report queuing, so reports written with patchy
  signal are sent later. Moderation rules. Verified accounts. Weather,
  suggested at the Iteration 1 interview.
- v1.0 (Iteration 4): testing and polish.

## Privacy

Reports show the hazard location if you add one. Your name is hidden.
Anyone can see a walk organiser’s name. Anyone with an account can see
the meeting point. Everyone sees how many people are going and interested.
Only the organiser and people going can see the names in both groups, so if
you tap Interested the organiser sees your name but you see only the numbers.
Use a public meeting point and keep personal details out of the description.

Nothing is deleted automatically. A report stops showing after 3-30 days and
an administrator can hide a report or walk, but the record stays in the
database and its backups. The same goes for accounts and answers to walks.

## Documentation

| Document | What it covers |
|---|---|
| [Getting started](docs/getting-started.md) | Set up the database, backend, trail data and app on Windows, macOS or Linux |
| [Development](docs/development.md) | Migrations, the smoke test, pull request checks, code docs and the website |
| [Deployment and releases](docs/deployment.md) | Heroku, the release order, the signed app and release packages |
| [API reference](docs/api.md) | Endpoints, login tokens and rate limits |
| [How it works](docs/how-it-works.md) | Sites, the shared path network and the database schema |
| [Design](docs/design/README.md) | Use case, domain model, sequence and screen navigation diagrams, plus low-fidelity wireframes |

The [Windows build](.github/workflows/windows.yml) checks the backend and
Android app when a pull request changes the build setup, when a version is
tagged or when the workflow is run by hand.

## Tech stack

| Component | Technology |
|---|---|
| Mobile client | Flutter (Android) |
| Backend API | Spring Boot 4, Java 21, Gradle |
| Database | PostgreSQL 16 or later with PostGIS 3, schema managed by Flyway migrations |
| Map tiles | OpenStreetMap via flutter_map |
| Trail data | Sport Ireland National Trails Register |
| Hosting | Heroku (backend and PostgreSQL), see [Deployment](docs/deployment.md) |

## Repository structure

```text
backend/                Spring Boot API
mobile/                 Flutter Android app
docs/                   Guides and reference (see Documentation above)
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

## Data sources and attribution

- Trail data: Sport Ireland National Trails Register, published on
  data.gov.ie under the Creative Commons Attribution 4.0 licence (CC BY 4.0).
- Map tiles and the shapes in `mobile/assets/map/` traced from them:
  &copy; OpenStreetMap contributors, under the Open Database Licence (ODbL).

## Author

Mark Mukiiza, SETU Carlow.
