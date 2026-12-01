import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/trail_detail.dart';
import '../services/trail_api.dart';

/// Loads and holds one trail's detail page.
class TrailDetailViewModel extends ChangeNotifier {
  TrailDetailViewModel({required this._api, required this.trailId});

  final TrailApi _api;
  final int trailId;

  TrailDetail? _detail;
  List<List<LatLng>>? _route;
  bool _loading = false;
  String? _error;
  bool _notFound = false;

  TrailDetail? get detail => _detail;

  /// The trail's route, for the map of report locations, or null if it
  /// could not be loaded.
  List<List<LatLng>>? get route => _route;
  bool get loading => _loading;

  /// Why loading failed, or null.
  String? get error => _error;

  /// Whether the trail no longer exists, so retrying will not help.
  bool get notFound => _notFound;

  /// Loads the trail, or reloads it to pick up new reports.
  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _detail = await _api.fetchTrailDetail(trailId);
      _notFound = false;
      try {
        _route ??= await _api.fetchRoute(trailId);
      } on TrailApiException {
        // The page works without the map; it is left out.
      }
    } on TrailApiException catch (e) {
      _notFound = e.notFound;
      _error = e.notFound
          ? 'This trail is no longer available.'
          : 'Could not load this trail. Check your connection and try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
