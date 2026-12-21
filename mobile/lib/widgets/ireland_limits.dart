import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// The island of Ireland, from Mizen Head and the Blaskets to Malin Head and
/// the Ards. The centre of a map cannot be moved outside it.
final irelandBounds = LatLngBounds(
  const LatLng(51.38, -10.7),
  const LatLng(55.46, -5.42),
);

/// The furthest a map can be zoomed out, which fits the whole island across a
/// narrow phone.
const irelandMinZoom = 6.3;

/// A shape painted in the colour of the sea on the tiles from [minZoom] to
/// [maxZoom].
class SeaPatch {
  SeaPatch._(Map<String, dynamic> properties, this.points, this.holes)
    : minZoom = properties['minZoom'] as int,
      maxZoom = properties['maxZoom'] as int,
      width = (properties['width'] as num?)?.toDouble();

  final int minZoom;
  final int maxZoom;

  /// The width in tile pixels of a line, or null for a filled area.
  final double? width;
  final List<LatLng> points;

  /// Names and buildings in the water, left uncovered.
  final List<List<LatLng>> holes;
}

/// The parts of the map tiles that [IrelandOnlyLayer] hides. They follow the
/// water, clear of the coast and of place names, so each zoom level has its own.
class IrelandCover {
  IrelandCover._(this.outline, this.patches);

  static const _asset = 'assets/map/ireland.geojson';

  /// The cover read by [load], or null before then.
  static IrelandCover? loaded;

  /// A line around Ireland and its islands, about 3 km out to sea.
  final List<LatLng> outline;

  /// The borders drawn on the sea and the ferry routes to other countries.
  final List<SeaPatch> patches;

  /// Reads the shapes shipped with the app into [loaded].
  static Future<void> load() async {
    final json = jsonDecode(await rootBundle.loadString(_asset));
    final [ireland, ...patches] = [
      for (final feature in json['features'] as List) _patch(feature),
    ];
    loaded = IrelandCover._(ireland.points, patches);
  }

  static SeaPatch _patch(dynamic feature) {
    final geometry = feature['geometry'];
    final coordinates = geometry['coordinates'] as List;
    final [points, ...holes] = [
      for (final line
          in geometry['type'] == 'LineString' ? [coordinates] : coordinates)
        [
          for (final point in line)
            LatLng((point[1] as num).toDouble(), (point[0] as num).toDouble()),
        ],
    ];
    return SeaPatch._(feature['properties'], points, holes);
  }
}

/// Covers a map outside Ireland in the colour of the sea, with the borders and
/// the ferry routes that would lead out of it. Goes straight above the map
/// tiles and needs [IrelandCover.load] first.
class IrelandOnlyLayer extends StatelessWidget {
  const IrelandOnlyLayer({super.key});

  /// The colour of the sea on OpenStreetMap's tiles.
  static const _sea = Color(0xFFAAD3DF);

  @override
  Widget build(BuildContext context) {
    final cover = IrelandCover.loaded;
    if (cover == null) return const SizedBox.shrink();
    final zoom = MapCamera.of(context).zoom;
    final tileZoom = zoom.round();
    final patches = cover.patches.where(
      (patch) => patch.minZoom <= tileZoom && tileZoom <= patch.maxZoom,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        PolygonLayer(
          invertedFill: _sea,
          painterFillMethod: PolygonPainterFillMethod.evenOdd,
          polygons: [Polygon(points: cover.outline)],
        ),
        PolygonLayer(
          polygons: [
            for (final patch in patches)
              if (patch.width == null)
                Polygon(
                  points: patch.points,
                  holePointsList: patch.holes,
                  color: _sea,
                ),
          ],
        ),
        PolylineLayer(
          polylines: [
            for (final patch in patches)
              if (patch.width case final width?)
                Polyline(
                  points: patch.points,
                  color: _sea,
                  // The tiles are stretched between whole zoom levels.
                  strokeWidth: width * pow(2, zoom - tileZoom),
                  strokeCap: StrokeCap.butt,
                ),
          ],
        ),
      ],
    );
  }
}
