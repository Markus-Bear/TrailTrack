import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _distance = Distance();

/// The point halfway along a route, measured along its lines in order.
///
/// @param lines the route's lines; a route can have separate sections
/// @return the halfway point, or null for a route without points
LatLng? halfwayAlong(List<List<LatLng>> lines) {
  final points = [for (final line in lines) ...line];
  if (points.isEmpty) return null;
  double length(List<LatLng> line) {
    var total = 0.0;
    for (var i = 1; i < line.length; i++) {
      total += _distance(line[i - 1], line[i]);
    }
    return total;
  }

  var left = lines.fold(0.0, (sum, line) => sum + length(line)) / 2;
  for (final line in lines) {
    for (var i = 1; i < line.length; i++) {
      final step = _distance(line[i - 1], line[i]);
      if (step >= left && step > 0) {
        final t = left / step;
        return LatLng(
          line[i - 1].latitude + (line[i].latitude - line[i - 1].latitude) * t,
          line[i - 1].longitude +
              (line[i].longitude - line[i - 1].longitude) * t,
        );
      }
      left -= step;
    }
  }
  return points.first;
}

/// A position moved onto the nearest point of a route.
class SnappedPoint {
  const SnappedPoint(this.point, this.metresAway);

  /// The nearest point of the route.
  final LatLng point;

  /// How far the position was from the route, in metres.
  final double metresAway;
}

/// Moves a position onto the nearest point of a route, as the backend does
/// with a report's location.
///
/// @param lines the route's lines
/// @param position the position to move
/// @return the nearest point and how far away it is, or null for a route
///         without points
SnappedPoint? snapToRoute(List<List<LatLng>> lines, LatLng position) {
  // Flat x and y in degrees of latitude: near enough over a few hundred metres.
  final scale = math.cos(position.latitudeInRad);
  LatLng? nearest;
  var nearestSquared = double.infinity;
  void consider(LatLng candidate) {
    final dx = (candidate.longitude - position.longitude) * scale;
    final dy = candidate.latitude - position.latitude;
    final squared = dx * dx + dy * dy;
    if (squared < nearestSquared) {
      nearestSquared = squared;
      nearest = candidate;
    }
  }

  for (final line in lines) {
    if (line.length == 1) consider(line.single);
    for (var i = 1; i < line.length; i++) {
      final a = line[i - 1];
      final b = line[i];
      final abx = (b.longitude - a.longitude) * scale;
      final aby = b.latitude - a.latitude;
      final apx = (position.longitude - a.longitude) * scale;
      final apy = position.latitude - a.latitude;
      final lengthSquared = abx * abx + aby * aby;
      final t = lengthSquared == 0
          ? 0.0
          : ((apx * abx + apy * aby) / lengthSquared).clamp(0.0, 1.0);
      consider(
        LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        ),
      );
    }
  }
  final point = nearest;
  return point == null ? null : SnappedPoint(point, _distance(position, point));
}
