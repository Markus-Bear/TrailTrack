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

Iterations 1 and 2 of 4 are complete.
[v0.1](https://github.com/Markus-Bear/TrailTrack/releases/tag/v0.1) is
released. v0.2 will be released in January 2027.

**v0.2 (Iteration 2), done:**

- Shared path network: routes that share a stretch of path share its located
  reports. Matched against OpenStreetMap with 99.5% precision and 98.8% recall
  ([evaluation](evaluation/network-matching/RESULTS.md)).
- Community walks: create, browse and RSVP.
- Reports that say how bad and where, shown as pins on the trail.
- Current conditions on the map. Routes reported closed by two different
  walkers are drawn dashed.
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

## Documentation

| Document | What it covers |
|---|---|
| [Getting started](docs/getting-started.md) | Set up the database, backend, trail data and app on Windows, macOS or Linux |
| [Development](docs/development.md) | Migrations, the smoke test, pull request checks, code docs and the website |
| [Deployment and releases](docs/deployment.md) | Heroku, the release order, the signed app and release packages |
| [API reference](docs/api.md) | Endpoints, login tokens and rate limits |
| [How it works](docs/how-it-works.md) | Sites, the shared path network and the database schema |
| [Design](docs/design/README.md) | Use case, domain model, sequence and screen navigation diagrams, plus low-fidelity wireframes |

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
- Map tiles: &copy; OpenStreetMap contributors, under the Open Database
  Licence (ODbL).

## Author

Mark Mukiiza, SETU Carlow.
