# How it works

Background on how TrailTrack's data is built and why. For step-by-step tasks,
see [Getting started](getting-started.md) and [Development](development.md).

## Sites

The app shows every trail on an OpenStreetMap base map, drawn in the colour
of its trail signs. Routes that start from the same trailhead are grouped
into a site, such as the three loops at Oughaval Woods. Each route can then
be picked out with its difficulty and length shown.

## Shared path network

Routes that share a stretch of path share its located reports.

Each trail import rebuilds the network. The routes are split into segments.
A stretch of path used by several routes becomes one segment linked to all
of them.

The register draws each route separately. Routes count as the same path when
they run within 10 m of each other for at least 30 m. Shorter overlaps, such
as crossings, are ignored.

The backend also builds the network at startup if trails exist but no
network does.

Matched against OpenStreetMap, the network has 99.5% precision and 98.8%
recall ([evaluation](../evaluation/network-matching/RESULTS.md)).

## Confirming reports

Walkers can answer whether a reported problem is still there. The same rules
apply to every kind of problem:

- **Confirmed:** two different users have reported it at the same spot (within
  100 m) or said it is still there.
- **Still there** counts the problem's lifetime from that moment, so it stays
  up for as long as walkers keep seeing it.
- **It's gone** ends every report of that problem at that spot, on every trail
  that shows it. One user ends a problem that is not confirmed. A confirmed one
  needs two.
- **A clear report** does the same for every problem reported on its own trail.
- **New accounts** do not count until they are a day old. They can only end
  their own reports, while nobody has confirmed them.

Each user has one answer per report and a new one replaces it.

## Closures

A closure is confirmed once two different users have reported a closure at
the same spot (within 100 m) or said it is still there, on the trail it was
made on or on a path that trail shares. A closure without a location covers the
whole trail, so it is at the same spot as every closure on that trail. More
reports from one user count once, and only accounts that were a day old when
they reported count, so new accounts cannot close a trail. A trail counts as
closed while it shows a confirmed closure, its own or one on a path it shares.

Only a report from an account at least a day old can be the centre of a
group. For example, two reports 180 m apart stay separate if a new account
reports halfway between them. The trail page shows the report with the
most support first and counts clear reports for that same closure.

Until then a closure shows as a condition that is not confirmed. Whether a
report is confirmed or ended is decided on the trail it was made on, and every
trail that shows it agrees. A clear report ends only the reports made on its
own trail, wherever they show. A confirmed closure needs clear reports from two
different users to end, or answers from two that it is gone, or expires after
30 days.

## Reports without a signal

A report made without a connection is saved in a database on the phone. While
the app is open it tries again every minute, when it comes back to the front
and when the user logs in. Reports are sent one at a time, oldest first, and
only from the account that made them.

- **No copies:** a report keeps the same `clientRef` for every attempt. If the
  server stored it but the reply was lost, it answers with the stored report.
- **Real age:** the report carries the time it was made, so its lifetime
  starts then and it cannot undo a newer clear report.
- **Refused reports**, such as one for a trail that is gone, stay in Profile
  with the reason until the user removes them.

Each time the app downloads the trails it saves them on the phone. Opened
without a signal, it shows the saved ones and when they were last updated.
Search, walks, trail pages and logging in still need a connection.

## Database schema

[Flyway](https://flywaydb.org/) manages the schema. Each migration file runs
once, in order. The `flyway_schema_history` table records which have run.

Hibernate only checks that the entity classes match the schema. It never
changes it.

For adding a migration or upgrading an old database, see
[Database migrations](development.md#database-migrations).
