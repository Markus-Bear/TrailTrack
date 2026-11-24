# Results: matching shared paths

Run on 30 November 2026 against the 28 County Laois routes (329 km), with
the network built by `build_network.sql` (10 m tolerance, 30 m minimum
run). See [README.md](README.md) for the method.

## Synthetic offsets

Share of each pair of copies matched as shared, for 8 routes of 2 km each,
by how far apart the copies are drawn (with up to 1 m of random jitter):

| Distance apart | Average matched | Lowest | Highest |
|---|---|---|---|
| 0.5 m | 100% | 100% | 100% |
| 1 m | 100% | 100% | 100% |
| 2 m | 100% | 100% | 100% |
| 3 m | 100% | 100% | 100% |
| 5 m | 100% | 100% | 100% |
| 7 m | 100% | 100% | 100% |
| 9 m | 100% | 100% | 100% |
| 11 m | 1% | 0% | 3% |
| 13 m | 0% | 0% | 0% |
| 15 m | 0% | 0% | 0% |
| 20 m | 0% | 0% | 0% |

Routes drawn up to 9 m apart are matched along their whole length, and
routes 11 m or more apart almost never are, so the 10 m tolerance behaves as
designed, including with jitter. In the register, 95% of the shared path is
drawn within about 3-9 m depending on the pair, so the tolerance covers it.

## Synthetic crossings

Path matched as shared where two straight 1 km paths cross at an angle:

| Angle | Matched | Length within 10 m of each other |
|---|---|---|
| 90° | 0 m | 20 m |
| 60° | 0 m | 23 m |
| 45° | 0 m | 28 m |
| 40° | 35 m | 31 m |
| 35° | 35 m | 35 m |
| 30° | 40 m | 40 m |
| 20° | 55 m | 58 m |
| 10° | 115 m | 115 m |

Crossings at 45° or more are never matched, because the paths are within
10 m of each other for less than the 30 m minimum. Below about 42° they stay
close for over 30 m, so the stretch around the crossing is matched as shared:
35 m at 40°, 115 m at 10°. This is a limitation of matching by distance
alone. Real paths that meet at a shallow angle usually do merge, so most such
matches are at junctions rather than true crossings, but a check on the
direction of the two lines would remove the rest.

## OpenStreetMap reference

1,561 OpenStreetMap paths and roads lie within 25 m of a route (Geofabrik
extract of 30 November 2026).

| Measure | Result |
|---|---|
| Route length with an OpenStreetMap way within 15 m | 315.6 of 329.0 km (96%) |
| Shared according to both | 125.0 km |
| Shared according to the network only | 0.5 km |
| Shared according to the reference only | 1.6 km |
| Precision | 99.5% |
| Recall | 98.8% |

Lengths count each route of a pair separately.

Where the two disagree, it is almost always over a short stretch:

| Disagreement | Under 30 m | 30-100 m | Longer |
|---|---|---|---|
| Network only | 57 stretches, 0.45 km | 3 stretches, 0.09 km | none |
| Reference only | 109 stretches, 1.16 km | 10 stretches, 0.40 km | none |

These are the ends of shared stretches, where two routes join or split: the
network decides in 5 m steps and absorbs runs under 30 m, while the
reference changes as soon as the nearest OpenStreetMap way changes. Only two
pairs disagree on 100 m or more in total, both with the Slieve Bloom Way at
Monicknew (Valley Walk 0.37 km, Riverside Walk 0.17 km). Nearly all of it
is shared according to the reference only, so these stretches are the first
to check against the official Monicknew map.

The network never looks at OpenStreetMap, so the reference is an independent
check of which paths are the same. It shares one assumption with the
network: two routes must pass within 15 m of each other to count as sharing.
A shared path drawn more than 15 m apart in the register would be missed by
both, but the synthetic test and the earlier analysis (95% of shared path
within about 3-9 m) suggest this is rare.

## Site maps

`maps/glenbarrow.svg`, `maps/monicknew.svg` and `maps/oughaval.svg` draw
each site's routes over the shared segments, for comparison with the
official site maps.
