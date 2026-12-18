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

/// A phone that gives the readings it is told to, then stops.
class _PhoneGivingReadings extends _PhoneUnderTrees {
  _PhoneGivingReadings(this.accuracies);

  /// How far out each reading is, in metres.
  final List<double> accuracies;

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      LocationAccuracyStatus.precise;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      Stream.fromIterable([
        for (final (i, accuracy) in accuracies.indexed)
          _reading(53.1 + i / 1000, accuracy),
      ]);
}

Position _reading(double latitude, double accuracy) => Position(
  latitude: latitude,
  longitude: -7.4,
  timestamp: DateTime(2026),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  setUp(() => GeolocatorPlatform.instance = _PhoneUnderTrees());

  test('a precise position is the most accurate of the readings, and one '
      'more than 30 m out is refused', () async {
    GeolocatorPlatform.instance = _PhoneGivingReadings([25, 12, 40]);
    final found = await const DeviceLocationService().currentPosition(
      allowLastKnown: false,
      precise: true,
    );
    expect((found as LocationFound).position, const LatLng(53.101, -7.4));
    expect(found.accuracyMetres, 12);

    GeolocatorPlatform.instance = _PhoneGivingReadings([45, 60]);
    final poor = await const DeviceLocationService().currentPosition(
      allowLastKnown: false,
      precise: true,
    );
    expect(
      (poor as LocationUnavailable).reason,
      'Your location is only accurate to about 45 m here, which is not '
      'enough for a pin.',
    );
  });

  test('readings stop once one is accurate enough or the time is up, '
      'skipping failed ones', () async {
    final phone = StreamController<Position>();
    addTearDown(phone.close);
    final early = bestReading(
      phone.stream,
      within: const Duration(minutes: 1),
      goodEnoughMetres: 8,
    );
    phone
      ..add(_reading(53.1, 20))
      ..addError(TimeoutException('lost'))
      ..add(_reading(53.2, 6));
    expect((await early)?.latitude, 53.2);
    expect(phone.hasListener, isFalse);

    final silent = StreamController<Position>();
    addTearDown(silent.close);
    final none = await bestReading(
      silent.stream,
      within: const Duration(milliseconds: 20),
      goodEnoughMetres: 8,
    );
    expect(none, isNull);
  });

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
