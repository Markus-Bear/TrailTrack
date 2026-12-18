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
}
