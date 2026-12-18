import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/route_geometry.dart';

void main() {
  test('halfwayAlong measures along every section of a route, in order', () {
    // Two sections, 1 km and 3 km long, so halfway is 1 km into the second.
    final halfway = halfwayAlong(const [
      [LatLng(53.0, -7.0), LatLng(53.009, -7.0)],
      [LatLng(53.1, -7.0), LatLng(53.127, -7.0)],
    ])!;

    expect(halfway.longitude, -7.0);
    expect(
      const Distance()(const LatLng(53.1, -7.0), halfway),
      closeTo(1000, 5),
    );
  });

  test('halfwayAlong of a route without points is null, and of a single '
      'point is that point', () {
    expect(halfwayAlong(const []), isNull);
    expect(halfwayAlong(const [[]]), isNull);
    expect(
      halfwayAlong(const [
        [LatLng(53.0, -7.0)],
      ]),
      const LatLng(53.0, -7.0),
    );
  });

  test('snapToRoute finds the nearest point of any section, stopping at the '
      'ends of a line', () {
    const route = [
      [LatLng(53.0, -7.0), LatLng(53.0, -6.99)],
      [LatLng(53.1, -7.0), LatLng(53.1, -6.99)],
    ];

    final beside = snapToRoute(route, const LatLng(53.0009, -6.995))!;
    expect(beside.point.latitude, closeTo(53.0, 1e-9));
    expect(beside.point.longitude, closeTo(-6.995, 1e-9));
    expect(beside.metresAway, closeTo(100, 1));

    final past = snapToRoute(route, const LatLng(53.0999, -6.98))!;
    expect(past.point, const LatLng(53.1, -6.99));

    expect(snapToRoute(const [], const LatLng(53.0, -7.0)), isNull);
  });
}
