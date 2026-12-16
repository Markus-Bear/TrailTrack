import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/walk.dart';
import '../services/api_client.dart';
import '../services/location_service.dart';
import '../services/walk_api.dart';
import 'auth_view_model.dart';

/// Which walks the Walks tab lists.
enum WalkFilter {
  upcoming('Upcoming'),
  nearMe('Near me'),
  thisWeek('This week'),
  mine('Mine');

  const WalkFilter(this.label);

  final String label;
}

/// The Walks tab's state: the chosen filter and its walks.
class WalksViewModel extends ChangeNotifier {
  WalksViewModel({
    required this._api,
    required this._auth,
    required this._location,
  }) {
    _loggedIn = _auth.isLoggedIn;
    _auth.addListener(_onAuthChanged);
  }

  /// How far away walks are looked for with "Near me", in kilometres.
  static const nearbyKm = 25.0;

  final WalkApi _api;
  final AuthViewModel _auth;
  final LocationService _location;

  WalkFilter _filter = WalkFilter.upcoming;
  List<WalkSummary> _walks = const [];
  bool _loading = false;
  String? _error;
  String? _locationMessage;

  /// Where "Near me" looks, kept only in memory and only while it is chosen.
  LatLng? _position;
  late bool _loggedIn;
  int _latestRequest = 0;
  bool _disposed = false;

  WalkFilter get filter => _filter;
  List<WalkSummary> get walks => _walks;
  bool get loading => _loading;

  /// Why the walks could not be loaded or refreshed, or null.
  String? get error => _error;

  /// Why "Near me" could not be used, or null.
  String? get locationMessage => _locationMessage;

  /// Whether the user has to log in to see the chosen list.
  bool get loginNeeded => _filter == WalkFilter.mine && !_auth.isLoggedIn;

  /// Chooses which walks to list and loads them. Choosing "Near me" finds the
  /// phone's position, also when it was already chosen.
  Future<void> setFilter(WalkFilter filter) async {
    if (filter != _filter) _walks = const [];
    _filter = filter;
    _locationMessage = null;
    _position = null;
    await load();
  }

  /// Loads the chosen list again, from where the phone is now for "Near me".
  Future<void> refresh() async {
    _position = null;
    await load();
  }

  /// Loads the chosen list again, from the same position for "Near me". The
  /// walks on show stay until the new ones arrive, or if they cannot be
  /// loaded. An answer to an older request is ignored.
  Future<void> load() async {
    final request = ++_latestRequest;
    _error = null;
    if (loginNeeded) {
      _walks = const [];
      _loading = false;
      _notify();
      return;
    }
    _loading = true;
    _notify();
    try {
      final walks = await _fetch(request);
      if (request == _latestRequest) _walks = walks;
    } on ApiException catch (e) {
      if (request != _latestRequest) return;
      _error = e.noConnection
          ? 'Walks need an internet connection. Check yours and try again.'
          : e.message;
    } finally {
      if (request == _latestRequest) {
        _loading = false;
        _notify();
      }
    }
  }

  Future<List<WalkSummary>> _fetch(int request) async {
    switch (_filter) {
      case WalkFilter.upcoming:
        return _api.fetchUpcoming();
      case WalkFilter.thisWeek:
        return _api.fetchUpcoming(thisWeek: true);
      case WalkFilter.mine:
        return _auth.asUser(_api.fetchMine);
      case WalkFilter.nearMe:
        final position = _position ?? await _findPosition();
        // Another filter was chosen while the position was being found.
        if (request != _latestRequest) return const [];
        _position = position;
        if (position == null) _filter = WalkFilter.upcoming;
        return _api.fetchUpcoming(
          near: position,
          radiusKm: position == null ? null : nearbyKm,
        );
    }
  }

  Future<LatLng?> _findPosition() async {
    final request = _latestRequest;
    switch (await _location.currentPosition()) {
      case LocationFound(:final position):
        return position;
      case LocationUnavailable(:final reason):
        if (request == _latestRequest) {
          _locationMessage = '$reason Showing all upcoming walks.';
        }
        return null;
    }
  }

  /// The user's own walks are loaded or cleared when they log in or out.
  void _onAuthChanged() {
    if (_auth.isLoggedIn == _loggedIn) return;
    _loggedIn = _auth.isLoggedIn;
    if (_filter == WalkFilter.mine) load();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
