import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/condition_report.dart';
import '../services/api_client.dart';
import '../services/location_service.dart';
import '../services/report_api.dart';
import 'auth_view_model.dart';

/// What a report says, to tell whether it was changed between two attempts.
typedef _Contents = ({
  ConditionType type,
  Severity? severity,
  String note,
  LatLng? location,
});

/// The report form's state: the chosen condition and severity, the optional
/// location and sending the report. The form belongs to the user who opened
/// it.
class ReportViewModel extends ChangeNotifier {
  ReportViewModel({
    required this._api,
    required this._auth,
    required this.trailId,
    LocationService? location,
  }) : _locationService = location ?? const DeviceLocationService(),
       _userId = _auth.user?.id;

  final ReportApi _api;
  final AuthViewModel _auth;
  final LocationService _locationService;
  final int trailId;
  final int? _userId;

  LatLng? _location;
  bool _locating = false;
  String? _locationError;

  ConditionType? _conditionType;
  Severity _severity = Severity.moderate;
  bool _busy = false;
  String? _error;
  bool _sessionExpired = false;
  bool _disposed = false;

  /// The reference each version of the report was sent with. The same version
  /// keeps its reference, so sending it again after a lost reply does not
  /// store it twice. A changed one needs its own: the backend answers a
  /// reference it knows with the report it has, so the change would be lost.
  final Map<_Contents, String> _clientRefs = {};

  ConditionType? get conditionType => _conditionType;
  Severity get severity => _severity;
  bool get busy => _busy;

  /// Why the last attempt failed, or null.
  String? get error => _error;

  /// Whether the user must log in again before the report can be sent.
  bool get sessionExpired => _sessionExpired;

  /// Whether the user logged in is still the one who opened the form.
  bool get belongsToUser => _auth.user?.id == _userId;

  /// Where the problem is, or null if the user has not added a location.
  LatLng? get location => _location;

  /// Whether the phone's position is being found.
  bool get locating => _locating;

  /// Why the phone's position could not be used, or null.
  String? get locationError => _locationError;

  /// Adds the phone's current position as the report's location. An older
  /// position is not used, as it would put the problem in the wrong place.
  Future<void> useMyLocation() async {
    _locating = true;
    _locationError = null;
    _notify();
    final result = await _locationService.currentPosition(
      allowLastKnown: false,
    );
    switch (result) {
      case LocationFound(:final position):
        _location = position;
      case LocationUnavailable(:final reason):
        _locationError = '$reason You can pick the place on the map instead.';
    }
    _locating = false;
    _notify();
  }

  /// Sets the report's location to a point picked on the map.
  void setLocation(LatLng point) {
    _location = point;
    _locationError = null;
    _error = null;
    _notify();
  }

  /// Removes the location, so the report is sent without one.
  void clearLocation() {
    _location = null;
    _locationError = null;
    _error = null;
    _notify();
  }

  /// Clear reports have no severity.
  bool get needsSeverity =>
      _conditionType != null && _conditionType != ConditionType.clear;

  /// Clear reports are about the whole trail.
  bool get needsLocation => _conditionType != ConditionType.clear;

  /// Whether Submit is enabled: a condition is chosen and nothing is sending.
  /// Not while the position is being found, as the report would go without it.
  bool get canSubmit => _conditionType != null && !_busy && !_locating;

  /// Chooses the condition being reported.
  void selectCondition(ConditionType type) {
    _conditionType = type;
    _error = null;
    _notify();
  }

  /// Chooses how bad the condition is.
  void selectSeverity(Severity severity) {
    _severity = severity;
    _notify();
  }

  /// Removes the request to log in, once the user has. The report is kept as
  /// it was filled in.
  void loggedInAgain() {
    _sessionExpired = false;
    _error = null;
    _notify();
  }

  /// Sends the report.
  ///
  /// @param note optional extra detail
  /// @return the stored report, or null if it could not be sent or
  ///         [canSubmit] is false
  Future<ConditionReport?> submit({String? note}) async {
    final type = _conditionType;
    if (type == null || !canSubmit) return null;
    final _Contents contents = (
      type: type,
      severity: needsSeverity ? _severity : null,
      note: (note ?? '').trim(),
      location: needsLocation ? _location : null,
    );
    final clientRef = _clientRefs.putIfAbsent(contents, newClientRef);

    _busy = true;
    _error = null;
    _sessionExpired = false;
    _notify();
    try {
      return await _auth.asUser(
        (token) => _api.submit(
          trailId: trailId,
          token: token,
          conditionType: contents.type,
          severity: contents.severity,
          note: contents.note,
          clientRef: clientRef,
          location: contents.location,
        ),
      );
    } on ApiException catch (e) {
      _error = e.message;
      _sessionExpired = e.loginNeeded;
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
