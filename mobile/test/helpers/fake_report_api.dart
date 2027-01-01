import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/report_api.dart';

/// Records submitted reports, failing with each of [errors] in turn first.
class FakeReportApi extends ReportApi {
  FakeReportApi({List<ApiException>? errors}) : errors = errors ?? [];

  final List<ApiException> errors;
  final sent = <Map<String, Object?>>[];

  /// When set, reports are not answered until this completes.
  Completer<void>? hold;

  final votes = <({int reportId, bool stillThere})>[];

  /// Whether answers count.
  bool counted = true;

  /// Called when an answer has been stored.
  void Function()? onVote;

  @override
  Future<bool> vote({
    required int reportId,
    required String token,
    required bool stillThere,
  }) async {
    await hold?.future;
    if (errors.isNotEmpty) throw errors.removeAt(0);
    votes.add((reportId: reportId, stillThere: stillThere));
    onVote?.call();
    return counted;
  }

  @override
  Future<ConditionReport> submit({
    required int trailId,
    required String token,
    required ConditionType conditionType,
    required Severity? severity,
    required String? note,
    required String clientRef,
    LatLng? location,
    DateTime? reportedAt,
  }) async {
    sent.add({
      'trailId': trailId,
      'token': token,
      'conditionType': conditionType,
      'severity': severity,
      'note': note,
      'clientRef': clientRef,
      'location': location,
      'reportedAt': reportedAt,
    });
    await hold?.future;
    if (errors.isNotEmpty) throw errors.removeAt(0);
    return ConditionReport(
      id: 50,
      conditionType: conditionType,
      severity: severity,
      note: note,
      reportedAt: DateTime.now(),
      trailId: trailId,
      location: location,
    );
  }
}
