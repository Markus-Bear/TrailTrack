import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/services/location_service.dart';

/// A phone that cannot find its position now, but knows an older one.
class _PhoneUnderTrees extends GeolocatorPlatform {
  LocationSettings? requested;
  bool? forcedAndroidManager;
  LocationPermission permission = LocationPermission.whileInUse;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    requested = locationSettings;
    throw TimeoutException('no position');
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async {
    forcedAndroidManager = forceLocationManager;
    return _reading(53.1, 10, at: DateTime(2026));
  }
}

/// A phone that only allows its approximate location.
class _PhoneAllowingApproximate extends _PhoneUnderTrees {
  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      LocationAccuracyStatus.reduced;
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
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    requested = locationSettings;
    return Stream.fromIterable([
      for (final (i, accuracy) in accuracies.indexed)
        _reading(53.1 + i / 1000, accuracy),
    ]);
  }
}

Position _reading(double latitude, double accuracy, {DateTime? at}) => Position(
  latitude: latitude,
  longitude: -7.4,
  timestamp: at ?? DateTime.now(),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  setUp(() {
    final original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _PhoneUnderTrees();
    addTearDown(() => GeolocatorPlatform.instance = original);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    group(platform.name, () {
      const service = DeviceLocationService();
      setUp(() {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
      });

      for (final precise in [false, true]) {
        test(
          precise
              ? 'requests a fresh report pin'
              : 'limits a map request to 15 seconds',
          () async {
            final phone = _PhoneGivingReadings([6]);
            GeolocatorPlatform.instance = phone;
            final fix = await service.currentPosition(precise: precise);
            expect(fix, isA<LocationFound>());
            final settings = phone.requested!;
            expect(
              settings.accuracy,
              precise ? LocationAccuracy.best : LocationAccuracy.medium,
            );
            expect(
              settings.timeLimit,
              precise ? null : const Duration(seconds: 15),
            );
            if (platform == TargetPlatform.iOS) {
              expect(
                (settings as AppleSettings).allowBackgroundLocationUpdates,
                isFalse,
              );
            } else {
              final android = settings as AndroidSettings;
              expect(android.forceLocationManager, isTrue);
              if (precise) {
                expect(android.intervalDuration, const Duration(seconds: 1));
              }
            }
            expect(
              phone.forcedAndroidManager,
              precise ? null : platform == TargetPlatform.android,
            );
          },
        );
      }

      for (final permission in [
        LocationPermission.denied,
        LocationPermission.deniedForever,
      ]) {
        test('${permission.name} skips the reading and cached fix', () async {
          final phone = _PhoneUnderTrees()..permission = permission;
          GeolocatorPlatform.instance = phone;
          final result = await service.currentPosition();
          expect(
            (result as LocationUnavailable).settingsNeeded,
            permission == LocationPermission.deniedForever,
          );
          expect(phone.requested, isNull);
          expect(phone.forcedAndroidManager, isNull);
        });
      }
    });
  }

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

    // A stored reading from before the wait is skipped, however accurate.
    final stored = StreamController<Position>();
    addTearDown(stored.close);
    final fresh = bestReading(
      stored.stream,
      within: const Duration(minutes: 1),
      goodEnoughMetres: 8,
    );
    stored
      ..add(
        _reading(
          53.3,
          3,
          at: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      )
      ..add(_reading(53.4, 7));
    expect((await fresh)?.latitude, 53.4);

    final silent = StreamController<Position>();
    addTearDown(silent.close);
    final none = await bestReading(
      silent.stream,
      within: const Duration(milliseconds: 20),
      goodEnoughMetres: 8,
    );
    expect(none, isNull);
  });

  test('a reading exactly 30 m out is precise enough for a pin and 31 m is '
      'not', () async {
    expect(DeviceLocationService.preciseEnough(30), isTrue);
    expect(DeviceLocationService.preciseEnough(31), isFalse);

    GeolocatorPlatform.instance = _PhoneGivingReadings([30]);
    final found = await const DeviceLocationService().currentPosition(
      allowLastKnown: false,
      precise: true,
    );
    expect((found as LocationFound).accuracyMetres, 30);

    GeolocatorPlatform.instance = _PhoneGivingReadings([31]);
    final refused = await const DeviceLocationService().currentPosition(
      allowLastKnown: false,
      precise: true,
    );
    expect(refused, isA<LocationUnavailable>());
  });

  test('approximate location only is refused for a pin and points to the '
      'settings', () async {
    GeolocatorPlatform.instance = _PhoneAllowingApproximate();
    final result = await const DeviceLocationService().currentPosition(
      precise: true,
    );

    expect((result as LocationUnavailable).settingsNeeded, isTrue);
    expect(result.reason, contains('approximate'));
  });

  test('with no current position the last known one is given, saying when '
      'the phone found it', () async {
    final result = await const DeviceLocationService().currentPosition();

    expect((result as LocationFound).position, const LatLng(53.1, -7.4));
    expect(result.fixedAt, DateTime(2026));
    expect(result.accuracyMetres, 10);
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
