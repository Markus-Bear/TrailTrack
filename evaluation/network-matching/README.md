# Evaluation: matching shared paths

The shared path network (`backend/src/main/resources/network/build_network.sql`)
treats two routes as using the same path where they run within 10 m of each
other for at least 30 m. This folder measures how well that works, three
ways:

| Test | Question | Right answer known from |
|---|---|---|
| Synthetic offsets and crossings (`synthetic.sql`) | Does the matcher find routes drawn a known distance apart, and ignore crossings? | Construction |
| OpenStreetMap reference (`load_osm_paths.sh`, `osm_reference.sql`) | On the real data, does it agree with an independent map of the paths? | OpenStreetMap |
| Site maps (`site_maps.py`) | Do the shared paths look right next to the official trail maps? | Official site maps, by eye |

Results are in [RESULTS.md](RESULTS.md).

## Running it

Everything runs on a separate database, `trailtrack_eval`, copied from the
local `trailtrack` database, so the local data is never changed. From this
folder, with PostgreSQL's tools on `PATH` and `DB_PASSWORD` set:

```bash
./setup_eval_db.sh
```
```bash
psql -h localhost -d trailtrack_eval -f synthetic.sql
```
```bash
./load_osm_paths.sh
```
```bash
psql -h localhost -d trailtrack_eval -f osm_reference.sql
```
```bash
python3 site_maps.py
```

`load_osm_paths.sh` downloads the Geofabrik extract of Ireland and Northern
Ireland (about 420 MB) into `build/osm` at the top of the repository, unless
it is already there, and loads the OpenStreetMap paths and roads within 25 m
of each route. It needs GDAL's `ogr2ogr` (included with Postgres.app). The
public Overpass API was tried first, but its servers were too busy to answer
reliably.

## Method

**Synthetic test.** 2 km of each of the 8 longest real routes is copied out
to sea, far from any trail, and paired with a second copy moved sideways by
0.5 to 20 m, with up to 1 m of random jitter every 5 m. Pairs closer than
10 m should be matched along their whole length and pairs further apart not
at all. Separately, two straight 1 km paths cross at angles from 90 to 10
degrees; none of a crossing should be matched. The test runs in a
transaction that is rolled back.

**OpenStreetMap reference.** OpenStreetMap maps each physical path once, as
one or more ways. A point every 5 m along each route is matched to the
nearest way within 15 m. Two routes are taken to use the same path at a point
when the other route also passes within 15 m and is matched to the same way
there. This is compared with the network at the same points:

- **Precision:** of the route length the network calls shared, how much the
  reference agrees is shared.
- **Recall:** of the route length the reference calls shared, how much the
  network finds.

Lengths count each route of a pair separately. Points with no way within
15 m have no reference and are left out.

The reference is independent of how the register draws each route, but it is
not perfect: OpenStreetMap can miss a path, map one path as two, or have two
paths close enough that a route is matched to the wrong one.

**Site maps.** Each map draws the routes of a site in the colour of their
trail signs over the network's shared segments in grey, for comparison with
the official site maps by eye.

## Data

OpenStreetMap data is (c) OpenStreetMap contributors, available under the
Open Database Licence (ODbL 1.0). It is only downloaded for this evaluation
and is not stored in the repository.
