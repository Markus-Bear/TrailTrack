import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// The island of Ireland with some sea around it. The centre of a map cannot
/// be moved outside it.
final irelandBounds = LatLngBounds(
  const LatLng(51.2, -11),
  const LatLng(55.6, -5.2),
);

/// The furthest a map can be zoomed out, which fits the whole island across a
/// narrow phone.
const irelandMinZoom = 6.3;
