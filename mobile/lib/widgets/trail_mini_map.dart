import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'map_overlays.dart';

/// A pin on a [TrailMiniMap].
class MapPin {
  const MapPin(this.point, {this.label});

  final LatLng point;

  /// Read out by screen readers, e.g. "Fallen tree, high".
  final String? label;
}

/// A map of one trail's route fitted to the route, with optional pins. With
/// [onTap] it can be panned and zoomed and reports where it was tapped;
/// without it the map stays still.
class TrailMiniMap extends StatelessWidget {
  const TrailMiniMap({
    super.key,
    required this.route,
    this.pins = const [],
    this.onTap,
  });

  /// The route's lines.
  final List<List<LatLng>> route;
  final List<MapPin> pins;
  final ValueChanged<LatLng>? onTap;

  static const _routeColour = Color(0xFF3C6939);

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final points = [
      for (final line in route) ...line,
      for (final p in pins) p.point,
    ];
    return FlutterMap(
      options: MapOptions(
        initialCameraFit: CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
          maxZoom: 17,
        ),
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
