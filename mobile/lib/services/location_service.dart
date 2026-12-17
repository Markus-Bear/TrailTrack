import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// The result of asking for the phone's position: either the position, or
/// why it is not available.
sealed class LocationResult {
  const LocationResult();
}

/// The phone's position was found.
class LocationFound extends LocationResult {
  const LocationFound(this.position);

  final LatLng position;
}

/// The position could not be found, e.g. location is off or permission was
/// refused.
class LocationUnavailable extends LocationResult {
  const LocationUnavailable(this.reason);

  /// A message that can be shown to the user.
  final String reason;
}

/// Finds the phone's current position, asking for permission the first time.
abstract interface class LocationService {
  /// @param allowLastKnown whether the last position the phone knew may be
  ///        given when the current one cannot be found. It can be of any age,
  ///        so it only suits uses where being far off does no harm
  /// @return the position, or why it is not available
  Future<LocationResult> currentPosition({bool allowLastKnown = true});
}

/// [LocationService] backed by the phone's location services.
class DeviceLocationService implements LocationService {
  const DeviceLocationService();

  @override
  Future<LocationResult> currentPosition({bool allowLastKnown = true}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationUnavailable('Location is turned off on this phone.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever ||
        permission == LocationPermission.unableToDetermine) {
      return const LocationUnavailable('Location permission was not given.');
    }
    try {
      // Android's own location manager, rather than Google Play services,
      // which asks users to share sensor and wireless data with Google.
      final position = await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 15),
          forceLocationManager: true,
        ),
      );
      return LocationFound(LatLng(position.latitude, position.longitude));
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
