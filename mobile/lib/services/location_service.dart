import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// The result of asking for the phone's position: either the position, or
/// why it is not available.
sealed class LocationResult {
  const LocationResult();
}

/// The phone's position was found.
class LocationFound extends LocationResult {
  const LocationFound(this.position, {this.accuracyMetres});

  final LatLng position;

  /// How far out the position may be, in metres, if known.
  final double? accuracyMetres;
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

/// [LocationService] backed by the phone's location services.
class DeviceLocationService implements LocationService {
  const DeviceLocationService();

  /// How far out, in metres, a position for a pin may be.
  static const maxPinErrorMetres = 30.0;

  /// How long readings are taken for a precise position.
  static const readingTime = Duration(seconds: 10);

  /// A reading this accurate, in metres, ends the wait at once.
  static const goodEnoughMetres = 8.0;

  @override
  Future<void> openSettings() => Geolocator.openAppSettings();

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
        'enough for a pin.',
      );
    }
    if (precise) {
      final best = await bestReading(
        // Android's own location manager, rather than Google Play services,
        // which asks users to share sensor and wireless data with Google.
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.best,
            forceLocationManager: true,
            intervalDuration: const Duration(seconds: 1),
          ),
        ),
        within: readingTime,
        goodEnoughMetres: goodEnoughMetres,
      );
      if (best == null) {
        return const LocationUnavailable('Could not find your location.');
      }
      if (best.accuracy > maxPinErrorMetres) {
        return LocationUnavailable(
          'Your location is only accurate to about '
          '${best.accuracy.round()} m here, which is not enough for a pin.',
        );
      }
      return LocationFound(
        LatLng(best.latitude, best.longitude),
        accuracyMetres: best.accuracy,
      );
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 15),
          forceLocationManager: true,
        ),
      );
      return LocationFound(
        LatLng(position.latitude, position.longitude),
        accuracyMetres: position.accuracy,
      );
    } on Exception {
      // No fresh fix in time, e.g. under tree cover.
      final last = allowLastKnown
          ? await Geolocator.getLastKnownPosition(
              forceAndroidLocationManager: true,
            )
          : null;
      if (last != null) {
        return LocationFound(LatLng(last.latitude, last.longitude));
      }
      return const LocationUnavailable('Could not find your location.');
    }
  }
}

/// Listens to position readings and keeps the most accurate one. Readings
/// that fail are skipped.
///
/// @param readings the phone's position readings
/// @param within how long to listen for
/// @param goodEnoughMetres a reading at least this accurate ends the wait
/// @return the most accurate reading, or null if there was none
Future<Position?> bestReading(
  Stream<Position> readings, {
  required Duration within,
  required double goodEnoughMetres,
}) async {
  Position? best;
  final done = Completer<void>();
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  final timer = Timer(within, finish);
  final subscription = readings.listen(
    (reading) {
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
