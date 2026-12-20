import 'package:flutter/foundation.dart';

import '../models/new_walk.dart';
import '../models/walk.dart';
import '../services/api_client.dart';
import '../services/report_api.dart' show newClientRef;
import '../services/walk_api.dart';
import 'auth_view_model.dart';

/// Sending the form for a new walk. The form belongs to the user who opened
/// it.
class CreateWalkViewModel extends ChangeNotifier {
  CreateWalkViewModel({required this._api, required this._auth})
    : _userId = _auth.user?.id;

  final WalkApi _api;
  final AuthViewModel _auth;
  final int? _userId;

  /// Kept for as long as the form is open, so a walk whose reply was lost is
  /// not created twice.
  final String _clientRef = newClientRef();

  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};
  bool _loginNeeded = false;
  bool _mayExist = false;
  bool _disposed = false;

  bool get busy => _busy;

  /// Why the last attempt failed, or null.
  String? get error => _error;

  /// Messages for fields the backend rejected in the last attempt.
  Map<String, String> get fieldErrors => _fieldErrors;

  /// Whether the user must log in again before the walk can be created.
  bool get loginNeeded => _loginNeeded;

  /// Whether an attempt got no clear answer, so the walk may have been created
  /// without the user knowing.
  bool get mayExist => _mayExist;

  /// Whether the user logged in is still the one who opened the form.
  bool get belongsToUser => _auth.user?.id == _userId;

  /// Forgets the last attempt's errors, e.g. when the form is changed or the
  /// user has logged in again.
  void clearErrors() {
    if (_error == null && _fieldErrors.isEmpty && !_loginNeeded) return;
    _error = null;
    _fieldErrors = const {};
    _loginNeeded = !_auth.isLoggedIn;
    _notify();
  }

  /// Creates the walk.
  ///
  /// @return the stored walk, or null if it could not be created. After an
  ///         attempt whose reply was lost this is the walk as it was sent then
  Future<WalkDetail?> create(NewWalk walk) async {
    if (_busy) return null;
    _busy = true;
    _error = null;
    _fieldErrors = const {};
    _loginNeeded = false;
    _notify();
    try {
      return await _auth.asUser(
        (token) => _api.create(walk, _clientRef, token),
      );
    } on ApiException catch (e) {
      _mayExist = _mayExist || e.writeUncertain;
      _loginNeeded = e.loginNeeded;
      _fieldErrors = e.fieldErrors;
      _error = switch (e) {
        ApiException(unreadableSuccess: true) =>
          'Your walk may already have been created. You can safely try again.',
        ApiException(noConnection: true) =>
          'Could not reach the server, so the walk may or may not have been '
              'created. It is safe to send it again: that will not make a '
              'second one.',
        _ => e.message,
      };
      return null;
    } finally {
      _busy = false;
      _notify();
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
