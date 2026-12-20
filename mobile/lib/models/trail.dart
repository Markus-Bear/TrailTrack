import 'package:latlong2/latlong.dart';

import 'condition_report.dart';
import 'route_geometry.dart';

/// Trail difficulty, as graded by the Sport Ireland register.
enum Difficulty {
  easy('Easy'),
  moderate('Moderate'),
  challenging('Challenging'),
  unknown('Unknown');

  const Difficulty(this.label);

  final String label;

  /// Parses a difficulty from the register's text value.
  ///
  /// @param value the register's difficulty, e.g. "Moderate"
  /// @return the matching difficulty, or [Difficulty.unknown]
  static Difficulty parse(String? value) {
    final normalised = value?.trim().toLowerCase();
    return Difficulty.values.firstWhere(
      (d) => d.name == normalised,
      orElse: () => Difficulty.unknown,
    );
  }
}

/// Colour of a route's trail signs, as recorded in the Sport Ireland register.
enum WaymarkColour {
  green,
  blue,
  red,
  purple,
  yellow,
  orange,
  unknown;

  /// Parses the backend's colour name, e.g. "blue".
  ///
  /// @param value the colour name
  /// @return the matching colour, or [WaymarkColour.unknown]
  static WaymarkColour parse(String? value) => WaymarkColour.values.firstWhere(
    (c) => c.name == value?.trim().toLowerCase(),
    orElse: () => WaymarkColour.unknown,
  );
}

/// A trail as shown on the map: display attributes plus its route.
class Trail {
  const Trail({
    required this.id,
    required this.name,
    required this.difficulty,
    required this.lengthKm,
    required this.lines,
    this.waymarkColour = WaymarkColour.unknown,
    String? siteId,
    String? siteName,
    this.trailhead,
    this.worstCondition,
    this.moreConditions = 0,
    this.closed = false,
  }) : siteId = siteId ?? 'trail-$id',
       siteName = siteName ?? name;

  final int id;
  final String name;
  final Difficulty difficulty;
  final double? lengthKm;

  /// The route as one or more lines. Some trails have disconnected sections.
  final List<List<LatLng>> lines;

  /// Colour of the route's trail signs.
  final WaymarkColour waymarkColour;

  /// Identifies the site (trailhead) the route starts from. Routes from one
  /// car park share it.
  final String siteId;

  /// Display name of the site, e.g. "Oughaval Woods".
  final String siteName;

  /// Official start point of the route, if the register records one.
  final LatLng? trailhead;

  /// The worst of the route's current conditions, or null if it has none. It
  /// can be a clear report.
  final ConditionReport? worstCondition;

  /// How many other current conditions the route has.
  final int moreConditions;

  /// The route's worst current problem, or null if it has none or was last
  /// reported clear.
  ConditionReport? get worstProblem =>
      worstCondition?.conditionType == ConditionType.clear
      ? null
      : worstCondition;

  /// Whether enough different walkers have reported the route closed, on the
  /// route or on a path it shares, for it to be shown as closed. One report
  /// alone only shows as a condition.
  final bool closed;

  /// Where on the map a marker for the whole route goes: halfway along it,
  /// away from the trailhead's pin.
  LatLng? get halfway => halfwayAlong(lines);

  /// The route name without its site prefix, e.g. "Mass Rock Walk" rather
  /// than "Oughaval Woods - Mass Rock Walk".
  String get shortName => name.startsWith('$siteName - ')
      ? name.substring(siteName.length + 3)
      : name;

  /// Parses a trail from a GeoJSON Feature returned by `GET /api/trails`.
  ///
  /// @param feature the GeoJSON Feature
  /// @return the trail
  /// @throws FormatException if the geometry is not a line
  factory Trail.fromFeature(Map<String, dynamic> feature) {
    final properties = feature['properties'] as Map<String, dynamic>;
    return Trail(
      id: (feature['id'] as num).toInt(),
      // Some register names end with a stray space.
      name: (properties['name'] as String).trim(),
      difficulty: Difficulty.parse(properties['difficulty'] as String?),
      lengthKm: (properties['lengthKm'] as num?)?.toDouble(),
      lines: _parseLines(feature['geometry'] as Map<String, dynamic>),
      waymarkColour: WaymarkColour.parse(
        properties['waymarkColour'] as String?,
      ),
      siteId: properties['siteId'] as String?,
      siteName: properties['siteName'] as String?,
      trailhead: properties['trailhead'] == null
          ? null
          : _point(properties['trailhead'] as List),
      worstCondition: switch (properties['worstCondition']) {
        final Map<String, dynamic> worst => ConditionReport.fromJson(worst),
        null => null,
        _ => throw const FormatException('Invalid condition'),
      },
      moreConditions: (properties['moreConditions'] as num?)?.toInt() ?? 0,
      closed: properties['closed'] as bool? ?? false,
    );
  }

  static LatLng _point(List position) {
    if (position.length < 2) throw const FormatException('Incomplete position');
    final lon = (position[0] as num).toDouble();
    final lat = (position[1] as num).toDouble();
    if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180) {
      throw const FormatException('Invalid position');
    }
    return LatLng(lat, lon);
  }

  /// Parses every feature in a GeoJSON FeatureCollection.
  ///
  /// @param collection the GeoJSON FeatureCollection
  /// @return one trail per feature
  static List<Trail> listFromFeatureCollection(
    Map<String, dynamic> collection,
  ) {
    return (collection['features'] as List)
        .map((f) => Trail.fromFeature(f as Map<String, dynamic>))
        .toList();
  }

  static List<List<LatLng>> _parseLines(Map<String, dynamic> geometry) {
    final coordinates = geometry['coordinates'] as List;
    if (coordinates.isEmpty) throw const FormatException('Empty geometry');
    switch (geometry['type']) {
      case 'LineString':
        return [_parseLine(coordinates)];
      case 'MultiLineString':
        return coordinates.map((line) => _parseLine(line as List)).toList();
      default:
        throw FormatException(
          'Unsupported trail geometry: ${geometry['type']}',
        );
    }
  }

  // GeoJSON positions are [longitude, latitude], the reverse of LatLng.
  static List<LatLng> _parseLine(List positions) {
    if (positions.isEmpty) throw const FormatException('Empty line');
    return [for (final p in positions) _point(p as List)];
  }
}
