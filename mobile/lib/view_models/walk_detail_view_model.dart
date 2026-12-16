import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/walk.dart';
import '../services/api_client.dart';
import '../services/walk_api.dart';
import 'auth_view_model.dart';

/// Loads and holds one walk's page, with the user's answer to it and who is
/// coming.
class WalkDetailViewModel extends ChangeNotifier {
  WalkDetailViewModel({
    required this._api,
    required this._auth,
    required this.walkId,
  }) {
    _loggedIn = _auth.isLoggedIn;
    _auth.addListener(_onAuthChanged);
  }

  final WalkApi _api;
  final AuthViewModel _auth;
  final int walkId;

  WalkDetail? _walk;
  bool _seenAsGuest = false;
  List<Attendee>? _attendees;
  bool _attendeesFailed = false;
  String? _error;
  bool _notFound = false;
  bool _busy = false;
  late bool _loggedIn;
  int _latestRequest = 0;
  bool _disposed = false;

  WalkDetail? get walk => _walk;

  /// Whether [walk] is what guests see, so a missing meeting point does not
  /// mean there is none.
  bool get seenAsGuest => _seenAsGuest;

  /// Who is coming, or null if the user may not see it or it is not loaded.
  List<Attendee>? get attendees => _attendees;

  /// Whether who is coming could not be loaded.
  bool get attendeesFailed => _attendeesFailed;

  /// Why the walk could not be loaded or refreshed, or null.
  String? get error => _error;

  /// Whether there is no such walk, so retrying will not help.
  bool get notFound => _notFound;

  /// Whether an answer or a cancellation is being sent.
  bool get busy => _busy;

  /// Loads the walk, or reloads it to pick up new answers. The walk on show
  /// stays if it cannot be refreshed.
  Future<void> load() async {
    if (_busy) return;
    final request = ++_latestRequest;
    _error = null;
    _notify();
    try {
      var asGuest = false;
      final walk = await _auth.asUserOrGuest((token) {
        asGuest = token == null;
        return _api.fetchWalk(walkId, token: token);
      });
      await _show(walk, request, asGuest: asGuest);
    } on ApiException catch (e) {
      if (request != _latestRequest) return;
      _notFound = e.statusCode == 404;
      _error = e.noConnection
          ? 'Walks need an internet connection. Check yours and try again.'
          : _notFound
          ? 'This walk is no longer available.'
          : e.message;
      _notify();
    }
  }

  /// Says whether the user is going or interested.
  ///
  /// @return why the answer was not accepted, e.g. because the walk is full,
  ///         or null if it was
  Future<String?> respond(RsvpStatus status) =>
      _send((token) => _api.respond(walkId, status, token));

  /// Takes back the user's answer.
  ///
  /// @return why it failed, or null if it worked
  Future<String?> leave() => _send((token) => _api.leave(walkId, token));

  /// Cancels the walk for everyone.
  ///
  /// @return why it failed, or null if it worked
  Future<String?> cancel() => _send((token) => _api.cancel(walkId, token));

  Future<String?> _send(
    Future<WalkDetail> Function(String token) request,
  ) async {
    if (_busy) return null;
    _busy = true;
    // An older load would put back what the walk was before this change.
    final number = ++_latestRequest;
    _notify();
    try {
      final walk = await _auth.asUser(request);
      _busy = false;
      await _show(walk, number);
      return null;
    } on ApiException catch (e) {
      _busy = false;
      _notify();
      // The walk may not be as it is on screen: full by now, or answered
      // although the reply was lost.
      unawaited(load());
      return e.message;
    }
  }

  /// Puts [walk] on screen, then loads who is coming if the user may see it.
  Future<void> _show(
    WalkDetail walk,
    int request, {
    bool asGuest = false,
  }) async {
    if (request != _latestRequest) return;
    _walk = walk;
    _seenAsGuest = asGuest;
    _error = null;
    _notFound = false;
    _attendeesFailed = false;
    if (!walk.showsAttendees) _attendees = null;
    _notify();
    if (!walk.showsAttendees) return;

    List<Attendee>? attendees;
    try {
      attendees = await _auth.asUser(
        (token) => _api.fetchAttendees(walkId, token),
      );
    } on ApiException {
      // The rest of the page works without the list.
    }
    if (request != _latestRequest) return;
    _attendees = attendees;
    _attendeesFailed = attendees == null;
    _notify();
  }

  /// Guests see less of a walk than users do, so it is loaded again. After
  /// logging out nothing stays on show, in case it cannot be.
  void _onAuthChanged() {
    if (_auth.isLoggedIn == _loggedIn) return;
    _loggedIn = _auth.isLoggedIn;
    if (!_loggedIn) {
      _walk = null;
      _attendees = null;
    }
    load();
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
