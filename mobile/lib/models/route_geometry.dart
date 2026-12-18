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
