import 'package:latlong2/latlong.dart';

import 'condition_report.dart';

/// A report saved on the phone because it could not be sent.
class WaitingReport {
  const WaitingReport({
    required this.clientRef,
    required this.userId,
    required this.trailId,
    required this.trailName,
    required this.conditionType,
    required this.severity,
    required this.note,
    required this.madeAt,
    this.location,
    this.refusal,
  });

  /// The reference it is sent with every time, so it is stored only once.
  final String clientRef;

  /// The account that made it, the only one it may be sent from.
  final int userId;
  final int trailId;
  final String trailName;
  final ConditionType conditionType;
  final Severity? severity;
  final String note;
  final DateTime madeAt;
  final LatLng? location;

  /// Why the server refused it, or null while it can still be sent.
  final String? refusal;

  /// e.g. "Fallen tree, high".
  String get summary => conditionSummary(conditionType, severity);

  /// @param reason why the server refused the report
  /// @return the same report, marked as refused
  WaitingReport refused(String reason) => WaitingReport(
    clientRef: clientRef,
    userId: userId,
    trailId: trailId,
    trailName: trailName,
    conditionType: conditionType,
    severity: severity,
    note: note,
    madeAt: madeAt,
    location: location,
    refusal: reason,
  );
}
