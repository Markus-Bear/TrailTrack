import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/waiting_report.dart';
import '../services/api_client.dart';
import '../services/report_api.dart';
import '../services/report_queue.dart';
import 'auth_view_model.dart';

/// The reports waiting on this phone. While the app is open they are sent one
/// at a time, each only from the account that made it.
class WaitingReports extends ChangeNotifier {
  WaitingReports({
    required this._queue,
    required this._api,
    required this._auth,
  }) : _userId = _auth.user?.id {
    _auth.addListener(_onAuthChanged);
  }

  static const _retryAfter = Duration(minutes: 1);

  /// The wait after sending too many reports, as the limit is per hour.
  static const _retryAfterLimit = Duration(minutes: 15);

  /// The answers that will be the same however often the report is sent.
  static const _refusals = {400, 404, 409};

  final ReportQueue _queue;
  final ReportApi _api;
  final AuthViewModel _auth;

  List<WaitingReport> _reports = [];
  int? _userId;
  bool _sending = false;
  bool _open = false;
  bool _disposed = false;
  Timer? _retry;

  /// Called after sending with how many reports were stored and refused, when
  /// there were any.
  void Function(int sent, int refused)? onSent;

  /// The logged-in user's waiting and refused reports, oldest first.
  List<WaitingReport> get mine => [
    for (final r in _reports)
      if (r.userId == _userId) r,
  ];

  /// How many reports wait for another account to log in.
  int get fromOtherAccounts => _reports.length - mine.length;

  /// Whether reports are being sent.
  bool get sending => _sending;

  List<WaitingReport> get _unsent => [
    for (final r in mine)
      if (r.refusal == null) r,
  ];

  /// Whether any of the user's reports can still be sent.
  bool get canSend => _unsent.isNotEmpty;

  /// Reads the reports saved by earlier launches. If they cannot be read they
  /// stay on the phone for the next launch.
  Future<void> load() async {
    try {
      _reports = await _queue.load();
      _notify();
    } on Exception {
      _reports = [];
    }
  }

  /// Saves a report to be sent later.
  ///
  /// @return whether it was saved
  Future<bool> add(WaitingReport report) async {
    try {
      await _queue.save(report);
    } on Exception {
      return false;
    }
    _replace(report.clientRef, report);
    _scheduleRetry(_retryAfter);
    return true;
  }

  /// Removes a report without sending it.
  Future<void> discard(WaitingReport report) => _forget(report.clientRef);

  /// Starts sending when the app is opened or comes back to the front.
  Future<void> resume() {
    _open = true;
    return send();
  }

  /// Stops trying again while the app is not in front.
  void pause() {
    _open = false;
    _retry?.cancel();
  }

  /// Sends the user's waiting reports, oldest first. Those that do not get
  /// through are tried again later.
  Future<void> send() async {
    final userId = _userId;
    if (_sending || userId == null || !canSend) return;
    _retry?.cancel();
    _sending = true;
    _notify();
    var sent = 0;
    var refused = 0;
    var wait = _retryAfter;
    try {
      for (final report in _unsent) {
        // The user may have logged out or removed it since.
        if (_auth.user?.id != userId) break;
        if (!_reports.contains(report)) continue;
        try {
          await _auth.asUser(
            (token) => _api.submit(
              trailId: report.trailId,
              token: token,
              conditionType: report.conditionType,
              severity: report.severity,
              note: report.note,
              clientRef: report.clientRef,
              location: report.location,
              reportedAt: report.madeAt,
            ),
          );
          sent++;
          await _forget(report.clientRef);
        } on ApiException catch (e) {
          if (_refusals.contains(e.statusCode)) {
            refused++;
            await _refuse(report.refused(e.message));
          } else if (e.statusCode == 429) {
            wait = _retryAfterLimit;
            break;
          } else if (e.noConnection || e.loginNeeded) {
            break;
          }
        }
      }
    } finally {
      _sending = false;
      _notify();
    }
    if (_disposed) return;
    if (sent + refused > 0) onSent?.call(sent, refused);
    if (_userId != userId) return send();
    _scheduleRetry(wait);
  }

  void _scheduleRetry(Duration wait) {
    _retry?.cancel();
    if (_open && !_disposed && canSend) _retry = Timer(wait, send);
  }

  void _onAuthChanged() {
    if (_auth.user?.id == _userId) return;
    _userId = _auth.user?.id;
    _notify();
    send();
  }

  /// If the phone cannot delete it, the next launch sends it again and the
  /// server answers with the report it has.
  Future<void> _forget(String clientRef) async {
    _replace(clientRef, null);
    try {
      await _queue.remove(clientRef);
    } on Exception {
      return;
    }
  }

  Future<void> _refuse(WaitingReport report) async {
    if (!_reports.any((r) => r.clientRef == report.clientRef)) return;
    _replace(report.clientRef, report);
    try {
      await _queue.save(report);
    } on Exception {
      return;
    }
  }

  void _replace(String clientRef, WaitingReport? report) {
    _reports = [
      for (final r in _reports)
        if (r.clientRef != clientRef) r,
      ?report,
    ]..sort((a, b) => a.madeAt.compareTo(b.madeAt));
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
