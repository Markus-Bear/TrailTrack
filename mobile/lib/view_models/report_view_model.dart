import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/condition_report.dart';
import '../models/waiting_report.dart';
import '../services/api_client.dart';
import '../services/location_service.dart';
import '../services/report_api.dart';
import 'auth_view_model.dart';
import 'waiting_reports.dart';

/// What a report says, to tell whether it was changed between two attempts.
typedef _Contents = ({
  ConditionType type,
  Severity? severity,
  String note,
  LatLng? location,
});

/// The report form's state: the chosen condition and severity, where it is,
/// the note and sending the report. The form belongs to the user who opened it.
class ReportViewModel extends ChangeNotifier {
  ReportViewModel({
    required this._api,
    required this._auth,
    required this._waiting,
    required this.trailId,
    required this.trailName,
    LocationService? location,
  }) : _locationService = location ?? const DeviceLocationService(),
       _userId = _auth.user?.id;

  final ReportApi _api;
  final AuthViewModel _auth;
  final WaitingReports _waiting;
  final LocationService _locationService;
  final int trailId;
  final String trailName;
  final int? _userId;

  LatLng? _location;
  bool _wholeTrail = false;
  bool _locating = false;
  String? _locationError;
  bool _settingsNeeded = false;

  ConditionType? _conditionType;
  Severity? _severity;
  String _note = '';
  bool _busy = false;
  String? _error;
  bool _sessionExpired = false;
  bool _mayExist = false;
  bool _savedForLater = false;
  bool _disposed = false;

  /// The reference each version of the report was sent with. The same version
  /// keeps its reference, so sending it again after a lost reply does not
  /// store it twice. A changed one needs its own: the backend answers a
  /// reference it knows with the report it has, so the change would be lost.
  final Map<_Contents, String> _clientRefs = {};

  ConditionType? get conditionType => _conditionType;

  /// How bad it is, or null until the user has chosen.
  Severity? get severity => _severity;
  bool get busy => _busy;

  /// Why the last attempt failed, or null.
  String? get error => _error;

  /// Whether the user must log in again before the report can be sent.
  bool get sessionExpired => _sessionExpired;

  /// Whether an attempt got no clear answer, so the report may have been stored
  /// without the user knowing.
  bool get mayExist => _mayExist;

  /// Whether the report was saved on the phone, to be sent when there is a
  /// connection.
  bool get savedForLater => _savedForLater;

  /// Whether the user logged in is still the one who opened the form.
  bool get belongsToUser => _auth.user?.id == _userId;

  /// Where the problem is, or null if the user has not added a location.
  LatLng? get location => _location;

  /// Whether the user said the problem is on the whole trail or that they are
  /// not sure where it is.
  bool get wholeTrail => _wholeTrail;

  /// Whether the phone's position is being found.
  bool get locating => _locating;

  /// Why the phone's position could not be used, or null.
  String? get locationError => _locationError;

  /// Whether location was refused for good and can only be allowed in the
  /// phone's settings.
  bool get locationSettingsNeeded => _settingsNeeded;

  /// Opens the phone's settings for this app, to allow location.
  Future<void> openLocationSettings() => _locationService.openSettings();

  /// Finds the phone's current position for the user to place on the trail
  /// and confirm. It is not the report's location until it is confirmed with
  /// [setLocation]. An older position is not used, as it would put the
  /// problem in the wrong place.
  ///
  /// @return the position, or null if it was not found (then
  ///         [locationError] says why) or is no longer needed
  Future<LocationFound?> useMyLocation() async {
    _locating = true;
    _locationError = null;
    _settingsNeeded = false;
    _notify();
    try {
      final result = await _locationService.tryPosition(
        allowLastKnown: false,
        precise: true,
      );
      if (_disposed || !needsLocation) return null;
      switch (result) {
        case LocationFound():
          return result;
        case LocationUnavailable(:final reason, :final settingsNeeded):
          _locationError = _withAdvice(reason);
          _settingsNeeded = settingsNeeded;
          return null;
      }
    } finally {
      _locating = false;
      _notify();
    }
  }

  /// Sets the report's location to a point picked on the map.
  void setLocation(LatLng point) {
    _location = point;
    _wholeTrail = false;
    _locationError = null;
    _settingsNeeded = false;
    _error = null;
    _notify();
  }

  /// Answers that the problem has no one place, so the report is sent without
  /// a location.
  void chooseWholeTrail() {
    _location = null;
    _wholeTrail = true;
    _locationError = null;
    _settingsNeeded = false;
    _error = null;
    _notify();
  }

  /// Takes back where the problem is, so the user has to choose again.
  void clearLocation() {
    _location = null;
    _wholeTrail = false;
    _locationError = null;
    _settingsNeeded = false;
    _error = null;
    _notify();
  }

  /// Clear reports have no severity and a closure always stops walkers, so
  /// neither is asked how bad it is.
  bool get needsSeverity =>
      _conditionType != null &&
      _conditionType != ConditionType.clear &&
      _conditionType != ConditionType.closure;

  /// Clear reports are about the whole trail.
  bool get needsLocation => _conditionType != ConditionType.clear;

  /// "Other" says nothing by itself.
  bool get needsNote => _conditionType == ConditionType.other;

  /// Whether the report has to wait for the phone's position.
  bool get waitingForLocation => _locating && needsLocation;

  /// What must still be filled in, e.g. "how bad it is", in the form's order.
  List<String> get missing => [
    if (_conditionType == null) 'what you found',
    if (needsSeverity && _severity == null) 'how bad it is',
    if (needsLocation && !_locating && _location == null && !_wholeTrail)
      'where it is',
    if (needsNote && _note.trim().isEmpty) 'a note',
  ];

  /// Whether Submit is enabled: nothing is missing and nothing is sending or
  /// waited for.
  bool get canSubmit => missing.isEmpty && !_busy && !waitingForLocation;

  /// Whether nothing has been filled in.
  bool get isEmpty =>
      _conditionType == null &&
      _location == null &&
      !_wholeTrail &&
      _note.trim().isEmpty;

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

  /// Sets the note, which may be empty unless [needsNote].
  void setNote(String note) {
    _note = note;
    _notify();
  }

  /// Removes the request to log in, once the user has. The report is kept as
  /// it was filled in.
  void loggedInAgain() {
    _sessionExpired = false;
    _error = null;
    _notify();
  }

  /// Sends the report. Without a connection it is saved on the phone instead,
  /// then [savedForLater] is true.
  ///
  /// @return the stored report, or null if it could not be sent or
  ///         [canSubmit] is false
  Future<ConditionReport?> submit() async {
    final type = _conditionType;
    if (type == null || !canSubmit) return null;
    final _Contents contents = (
      type: type,
      severity: needsSeverity ? _severity : null,
      note: _note.trim(),
      location: needsLocation ? _location : null,
    );
    final clientRef = _clientRefs.putIfAbsent(contents, newClientRef);
    final madeAt = DateTime.now();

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
      final userId = _userId;
      if (e.noConnection && userId != null) {
        _savedForLater = await _waiting.add(
          WaitingReport(
            clientRef: clientRef,
            userId: userId,
            trailId: trailId,
            trailName: trailName,
            conditionType: contents.type,
            severity: contents.severity,
            note: contents.note,
            madeAt: madeAt,
            location: contents.location,
          ),
        );
        if (_savedForLater) return null;
      }
      final badLocation = e.fieldErrors['location'];
      if (badLocation != null) {
        // The place cannot be used, so the user chooses where it is again.
        _location = null;
        _wholeTrail = false;
        _locationError = _withAdvice(
          badLocation.endsWith('.') ? badLocation : '$badLocation.',
        );
        return null;
      }
      _mayExist = _mayExist || e.writeUncertain;
      _error = e.message;
      _sessionExpired = e.loginNeeded;
      return null;
    } finally {
      _busy = false;
      _notify();
    }
  }

  static String _withAdvice(String reason) =>
      '$reason Pick the place on the map or choose "Whole trail or not sure".';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
