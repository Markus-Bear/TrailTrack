import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'ireland_limits.dart';
import 'map_overlays.dart';

/// A pin on a [TrailMiniMap].
class MapPin {
  const MapPin(this.point, {this.label});

  final LatLng point;

  /// Read out by screen readers, e.g. "Fallen tree, high".
  final String? label;
}

/// The phone's position on a [TrailMiniMap], with a circle showing how far
/// out it may be.
class AccuracyCircle {
  const AccuracyCircle(this.centre, this.radiusMetres);

  final LatLng centre;
  final double radiusMetres;
}

/// A map of one trail's route fitted to the route, with optional pins. With
/// [onTap] it can be panned and zoomed and reports where it was tapped;
/// without it the map stays still.
class TrailMiniMap extends StatelessWidget {
  const TrailMiniMap({
    super.key,
    required this.route,
    this.pins = const [],
    this.position,
    this.focus,
    this.onTap,
  });

  /// The route's lines.
  final List<List<LatLng>> route;
  final List<MapPin> pins;

  /// The phone's position, or null to show none.
  final AccuracyCircle? position;

  /// A point to start close up on, instead of showing the whole route.
  final LatLng? focus;
  final ValueChanged<LatLng>? onTap;

  static const _routeColour = Color(0xFF3C6939);
  static const _positionColour = Color(0xFF1E88E5);

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final points = [
      for (final line in route) ...line,
      for (final p in pins) p.point,
      ?position?.centre,
    ];
    return FlutterMap(
      options: MapOptions(
        initialCameraFit: focus == null
            ? CameraFit.coordinates(
                coordinates: points,
                padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
                maxZoom: 17,
              )
            : null,
        // About 400 m across on a phone, so a pin can be placed to the metre.
        initialCenter: focus ?? irelandBounds.center,
        initialZoom: 17,
        minZoom: irelandMinZoom,
        cameraConstraint: CameraConstraint.containCenter(bounds: irelandBounds),
        interactionOptions: InteractionOptions(
          flags: onTap == null
              ? InteractiveFlag.none
              : InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: onTap == null ? null : (_, point) => onTap!(point),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.github.markusbear.trailtrack',
        ),
        const IrelandOnlyLayer(),
        PolylineLayer(
          polylines: [
            for (final line in route)
              Polyline(
                points: line,
                strokeWidth: 5,
                color: _routeColour,
                borderStrokeWidth: 1.5,
                borderColor: Colors.white,
              ),
          ],
        ),
        if (position case final position?)
          CircleLayer(
            circles: [
              CircleMarker(
                point: position.centre,
                radius: position.radiusMetres,
                useRadiusInMeter: true,
                color: _positionColour.withValues(alpha: 0.15),
                borderColor: _positionColour.withValues(alpha: 0.6),
                borderStrokeWidth: 1.5,
              ),
              CircleMarker(
                point: position.centre,
                radius: 7,
                color: _positionColour,
                borderColor: Colors.white,
                borderStrokeWidth: 2.5,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            for (final pin in pins)
              Marker(
                point: pin.point,
                width: 40,
                height: 40,
                alignment: Alignment.topCenter,
                child: Semantics(
                  label: pin.label,
                  child: Icon(
                    Icons.location_on,
                    size: 40,
                    color: colours.error,
                  ),
                ),
              ),
          ],
        ),
        const AttributionBar(),
      ],
    );
  }
}
