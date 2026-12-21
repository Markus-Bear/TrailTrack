import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// The result of asking for the phone's position: either the position, or
/// why it is not available.
sealed class LocationResult {
  const LocationResult();
}

/// The phone's position was found.
class LocationFound extends LocationResult {
  const LocationFound(this.position, {this.accuracyMetres, this.fixedAt});

  final LatLng position;

  /// How far out the position may be, in metres, if known.
  final double? accuracyMetres;

  /// When the phone measured this position, if known.
  final DateTime? fixedAt;
}

/// The position could not be found, e.g. location is off or permission was
/// refused.
class LocationUnavailable extends LocationResult {
  const LocationUnavailable(this.reason, {this.settingsNeeded = false});

  /// A message that can be shown to the user.
  final String reason;

  /// Whether location was refused for good, so it can now only be allowed in
  /// the phone's settings.
  final bool settingsNeeded;
}

/// Finds the phone's current position, asking for permission the first time.
abstract interface class LocationService {
  /// @param allowLastKnown whether the last position the phone knew may be
  ///        given when the current one cannot be found. It can be of any age,
  ///        so it only suits uses where being far off does no harm
  /// @param precise whether the position must be precise enough for a pin on
  ///        the trail: readings are taken for up to 10 seconds and the most
  ///        accurate is given, and approximate location, or a best reading
  ///        more than 30 m out, is refused
  /// @return the position, or why it is not available
  Future<LocationResult> currentPosition({
    bool allowLastKnown = true,
    bool precise = false,
  });

  /// Opens this app's page in the phone's settings, where location can be
  /// allowed.
  Future<void> openSettings();
}

extension LocationRequest on LocationService {
  /// Converts platform failures during permission checks or readings into
  /// the same result as an unavailable fix.
  Future<LocationResult> tryPosition({
    bool allowLastKnown = true,
    bool precise = false,
  }) async {
    try {
      return await currentPosition(
        allowLastKnown: allowLastKnown,
        precise: precise,
      );
    } on Exception {
      return const LocationUnavailable('Could not find your location.');
    }
  }
}

/// [LocationService] backed by the phone's location services.
class DeviceLocationService implements LocationService {
  const DeviceLocationService();

  /// How far out, in metres, a position for a pin may be.
  static const maxPinErrorMetres = 30.0;

  /// How long readings are taken for a precise position.
  static const readingTime = Duration(seconds: 10);

  /// A reading this accurate, in metres, ends the wait at once.
  static const goodEnoughMetres = 8.0;

  /// Whether a reading is accurate enough for a pin on the trail.
  ///
  /// @param accuracyMetres how far out the reading may be
  /// @return true when it is at most [maxPinErrorMetres] out
  static bool preciseEnough(double accuracyMetres) =>
      accuracyMetres <= maxPinErrorMetres;

  @override
  Future<void> openSettings() => Geolocator.openAppSettings();

  static LocationSettings _settings({required bool precise}) {
    final accuracy = precise ? LocationAccuracy.best : LocationAccuracy.medium;
    // The precise stream has its own deadline so it can return its best fix.
    final limit = precise ? null : const Duration(seconds: 15);
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => AppleSettings(
        accuracy: accuracy,
        timeLimit: limit,
        allowBackgroundLocationUpdates: false,
      ),
      // Use Android's location manager to avoid the Google Play services
      // prompt to share sensor and wireless data.
      TargetPlatform.android => AndroidSettings(
        accuracy: accuracy,
        timeLimit: limit,
        forceLocationManager: true,
        intervalDuration: precise ? const Duration(seconds: 1) : null,
      ),
      _ => LocationSettings(accuracy: accuracy, timeLimit: limit),
    };
  }

  @override
  Future<LocationResult> currentPosition({
    bool allowLastKnown = true,
    bool precise = false,
  }) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationUnavailable('Location is turned off on this phone.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return const LocationUnavailable(
        "Allow location for TrailTrack in your phone's settings.",
        settingsNeeded: true,
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      return const LocationUnavailable('Location permission was not given.');
    }
    if (precise &&
        await Geolocator.getLocationAccuracy() ==
            LocationAccuracyStatus.reduced) {
      return const LocationUnavailable(
        'Only your approximate location is allowed, which is not precise '
        'enough for a pin. Allow precise location in settings.',
        settingsNeeded: true,
      );
    }
    if (precise) {
      final asked = DateTime.now();
      final best = await bestReading(
        Geolocator.getPositionStream(
          locationSettings: _settings(precise: true),
        ),
        within: readingTime,
        goodEnoughMetres: goodEnoughMetres,
        since: asked,
      );
      if (best == null) {
        return const LocationUnavailable('Could not find your location.');
      }
      if (!preciseEnough(best.accuracy)) {
        return LocationUnavailable(
          'Your location is only accurate to about '
          '${best.accuracy.round()} m here, which is not enough for a pin.',
        );
      }
      return LocationFound(
        LatLng(best.latitude, best.longitude),
        accuracyMetres: best.accuracy,
        fixedAt: best.timestamp,
      );
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: _settings(precise: false),
      );
      return LocationFound(
        LatLng(position.latitude, position.longitude),
        accuracyMetres: position.accuracy,
        fixedAt: position.timestamp,
      );
    } on Exception {
      // No fresh fix in time, e.g. under tree cover.
      final last = allowLastKnown
          ? await Geolocator.getLastKnownPosition(
              forceAndroidLocationManager:
                  defaultTargetPlatform == TargetPlatform.android,
            )
          : null;
      if (last != null) {
        return LocationFound(
          LatLng(last.latitude, last.longitude),
          accuracyMetres: last.accuracy,
          fixedAt: last.timestamp,
        );
      }
      return const LocationUnavailable('Could not find your location.');
    }
  }
}

/// Listens to position readings and keeps the most accurate one. Readings
/// that fail, and readings the phone made before the wait began, are skipped:
/// a stored reading can arrive first and would end the wait with an old
/// position.
///
/// @param readings the phone's position readings
/// @param within how long to listen for
/// @param goodEnoughMetres a reading at least this accurate ends the wait
/// @param since readings made before this are skipped; defaults to now
/// @return the most accurate reading, or null if there was none
Future<Position?> bestReading(
  Stream<Position> readings, {
  required Duration within,
  required double goodEnoughMetres,
  DateTime? since,
}) async {
  final start = since ?? DateTime.now();
  Position? best;
  final done = Completer<void>();
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  final timer = Timer(within, finish);
  final subscription = readings.listen(
    (reading) {
      if (reading.timestamp.isBefore(start)) return;
      if (best == null || reading.accuracy < best!.accuracy) best = reading;
      if (reading.accuracy <= goodEnoughMetres) finish();
    },
    onError: (Object _) {},
    onDone: finish,
  );
  await done.future;
  timer.cancel();
  await subscription.cancel();
  return best;
}
