import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/services/location_service.dart';

/// A phone that cannot find its position now, but knows an older one.
class _PhoneUnderTrees extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      throw TimeoutException('no position');

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => Position(
    latitude: 53.1,
    longitude: -7.4,
    timestamp: DateTime(2026),
    accuracy: 10,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  setUp(() => GeolocatorPlatform.instance = _PhoneUnderTrees());

  test('with no current position the last known one is given', () async {
    final result = await const DeviceLocationService().currentPosition();

    expect((result as LocationFound).position, const LatLng(53.1, -7.4));
  });

  test('the last known position is not given when it is not allowed', () async {
    final result = await const DeviceLocationService().currentPosition(
      allowLastKnown: false,
    );

    expect(
      (result as LocationUnavailable).reason,
      'Could not find your location.',
    );
  });
}
