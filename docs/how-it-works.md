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

## Closures

A trail counts as closed once two different users have reported a closure at
the same spot (within 100 m), on the trail or on a path it shares. A closure
without a location covers the whole trail, so it counts with every closure on
that trail. More reports from one user count once, and only accounts that were
a day old when they reported count, so new accounts cannot close a trail.

Until then a closure shows as a condition that is not confirmed. A closed
trail needs clear reports from two different users to open again, or the
closures to expire after 30 days. A clear report ends only the reports made on
its own trail, wherever they show.

## Database schema

[Flyway](https://flywaydb.org/) manages the schema. Each migration file runs
once, in order. The `flyway_schema_history` table records which have run.

Hibernate only checks that the entity classes match the schema. It never
changes it.

For adding a migration or upgrading an old database, see
[Database migrations](development.md#database-migrations).
