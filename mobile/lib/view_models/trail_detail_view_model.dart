import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/condition_report.dart';
import '../models/trail_detail.dart';
import '../services/api_client.dart';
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
  final Map<int, bool> _answers = {};
  bool _answering = false;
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

  /// Whether an answer about a report is being sent.
  bool get answering => _answering;

  /// What the user said about a report since the page opened: true for still
  /// there, false for gone or null for nothing.
  bool? answerTo(int reportId) => _answers[reportId];

  /// Says whether a reported problem is still there, then reloads the trail.
  ///
  /// @param send sends the answer and returns whether it counts
  /// @return what to tell the user, or null if an answer is already being sent
  Future<String?> answer(
    ConditionReport report, {
    required bool stillThere,
    required Future<bool> Function() send,
  }) async {
    if (_answering) return null;
    _answering = true;
    _notify();
    try {
      final counted = await send();
      _answers[report.id] = stillThere;
      await load();
      if (_error != null) return 'Thanks, your answer was saved.';
      final stays =
          _detail?.currentConditions.any((r) => r.id == report.id) ?? false;
      return switch ((stillThere, stays)) {
        (false, false) => 'Thanks, marked as gone.',
        _ when !counted =>
          'Thanks. Answers from accounts under a day old do not count.',
        (true, _) => 'Thanks, marked as still there.',
        (false, true) =>
          'Thanks. It stays up until a second walker says it is gone.',
      };
    } on ApiException catch (e) {
      // Someone else ended it since the page loaded.
      if (e.statusCode == 404 || e.statusCode == 409) await load();
      return e.message;
    } finally {
      _answering = false;
      _notify();
    }
  }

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
