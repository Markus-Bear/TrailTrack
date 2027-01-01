import 'dart:async';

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
  int _latestRequest = 0;
  bool _disposed = false;

  TrailDetail? get detail => _detail;

  /// The trail's route, for the map of report locations, or null if it is
  /// still loading or could not be loaded.
  List<List<LatLng>>? get route => _route;
  bool get loading => _loading;

  /// Why the trail could not be loaded or refreshed, or null.
  String? get error => _error;

  /// Whether the trail no longer exists, so retrying will not help.
  bool get notFound => _notFound;

  /// Loads the trail, or reloads it to pick up new reports. What is on show
  /// stays if it cannot be refreshed. The route is loaded on the side, so the
  /// conditions never wait for it.
  Future<void> load() async {
    final request = ++_latestRequest;
    _loading = true;
    _error = null;
    _notify();
    if (_route == null) unawaited(_loadRoute());
    try {
      final detail = await _api.fetchTrailDetail(trailId);
      if (request != _latestRequest) return;
      _detail = detail;
      _notFound = false;
    } on TrailApiException catch (e) {
      if (request != _latestRequest) return;
      _notFound = e.notFound;
      _error = e.notFound
          ? 'This trail is no longer available.'
          : _detail == null
          ? 'Could not load this trail. Check your connection and try again. '
                'You can still report its condition.'
          : 'Could not refresh this trail, so its conditions may be out of '
                'date. Check your connection and try again.';
    } finally {
      if (request == _latestRequest) {
        _loading = false;
        _notify();
      }
    }
  }

  Future<void> _loadRoute() async {
    try {
      _route = await _api.fetchRoute(trailId);
      _notify();
    } on TrailApiException {
      // The page works without the map; it is left out.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
