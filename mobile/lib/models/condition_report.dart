import 'package:latlong2/latlong.dart';

/// What a hiker found on the trail, matching the backend's ConditionType.
enum ConditionType {
  clear('CLEAR', 'Clear'),
  mud('MUD', 'Mud'),
  flooding('FLOODING', 'Flooding'),
  fallenTree('FALLEN_TREE', 'Fallen tree'),
  stormDamage('STORM_DAMAGE', 'Storm damage'),
  closure('CLOSURE', 'Closure'),
  forestryWork('FORESTRY_WORK', 'Forestry work'),
  livestock('LIVESTOCK', 'Livestock'),
  other('OTHER', 'Other');

  const ConditionType(this.apiName, this.label);

  /// The name the backend uses, e.g. FALLEN_TREE.
  final String apiName;
  final String label;

  /// @param value the backend's name, e.g. "MUD"
  /// @return the matching type, or [ConditionType.other] if unrecognised
  static ConditionType parse(String? value) => ConditionType.values.firstWhere(
    (t) => t.apiName == value,
    orElse: () => ConditionType.other,
  );
}

/// How badly a condition affects the trail.
enum Severity {
  low('LOW', 'Low', 'Passable, take care'),
  moderate('MODERATE', 'Moderate', 'Slow going or wet feet'),
  high('HIGH', 'High', 'Dangerous or not passable');

  const Severity(this.apiName, this.label, this.meaning);

  final String apiName;
  final String label;

  /// What the severity means for someone walking the trail.
  final String meaning;

  /// @param value the backend's name, e.g. "HIGH"
  /// @return the matching severity, or null for none or an unknown value
  static Severity? parse(String? value) {
    for (final s in Severity.values) {
      if (s.apiName == value) return s;
    }
    return null;
  }
}

/// A condition report as shown to other hikers. It never says who sent it.
class ConditionReport {
  const ConditionReport({
    required this.id,
    required this.conditionType,
    required this.severity,
    required this.note,
    required this.reportedAt,
    this.trailId,
    this.trailName,
    this.location,
    this.reporters = 0,
    this.lastConfirmedAt,
    this.saidGone = 0,
  });

  final int id;
  final ConditionType conditionType;

  /// Null for clear reports.
  final Severity? severity;
  final String? note;
  final DateTime reportedAt;

  /// The trail the report was made on.
  final int? trailId;
  final String? trailName;

  /// Where on the trail the problem is, or null if the reporter did not say.
  final LatLng? location;

  /// How many different walkers reported this problem or said it is still
  /// there. Accounts under a day old are not counted.
  final int reporters;

  /// When a walker last said it is still there, or null.
  final DateTime? lastConfirmedAt;

  /// How many walkers said a confirmed problem is gone: 0 or 1, as two end it.
  final int saidGone;

  /// When a walker last saw it.
  DateTime get lastSeenAt => lastConfirmedAt ?? reportedAt;

  /// Whether enough walkers saw it that one alone cannot end it.
  bool get isConfirmed => reporters >= 2;

  /// Where to show the report's pin, or null for none. A clear report is about
  /// the whole trail and a pin would mark a hazard, so it never has one.
  LatLng? get pin => conditionType == ConditionType.clear ? null : location;

  /// e.g. "Fallen tree, high", "Closure" or "Clear". A closure always stops
  /// walkers, so its severity is left out.
  String get summary => conditionSummary(conditionType, severity);

  /// Orders reports like the backend does: closures first, then the highest
  /// severity, then the newest.
  ///
  /// @param a a report
  /// @param b another report
  /// @return a negative number if a comes before b
  static int worstFirst(ConditionReport a, ConditionReport b) {
    int closure(ConditionReport report) =>
        report.conditionType == ConditionType.closure ? 1 : 0;
    int severity(ConditionReport report) => report.severity?.index ?? -1;
    return [
      closure(b) - closure(a),
      severity(b) - severity(a),
      b.reportedAt.compareTo(a.reportedAt),
    ].firstWhere((order) => order != 0, orElse: () => 0);
  }

  /// Parses one of the backend's report objects.
  ///
  /// @param json the report
  /// @return the report
  factory ConditionReport.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as Map<String, dynamic>?;
    final lastConfirmedAt = json['lastConfirmedAt'] as String?;
    return ConditionReport(
      id: (json['id'] as num).toInt(),
      conditionType: ConditionType.parse(json['conditionType'] as String?),
      severity: Severity.parse(json['severity'] as String?),
      note: json['note'] as String?,
      reportedAt: DateTime.parse(json['reportedAt'] as String),
      trailId: (json['trailId'] as num?)?.toInt(),
      trailName: (json['trailName'] as String?)?.trim(),
      location: location == null
          ? null
          : LatLng(
              (location['latitude'] as num).toDouble(),
              (location['longitude'] as num).toDouble(),
            ),
      reporters: (json['reporters'] as num?)?.toInt() ?? 0,
      lastConfirmedAt: lastConfirmedAt == null
          ? null
          : DateTime.parse(lastConfirmedAt),
      saidGone: (json['saidGone'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Describes a condition, e.g. "Fallen tree, high", "Closure" or "Clear".
///
/// @param type what was found
/// @param severity how bad it is, left out for a closure
String conditionSummary(ConditionType type, Severity? severity) =>
    severity == null || type == ConditionType.closure
    ? type.label
    : '${type.label}, ${severity.label.toLowerCase()}';

/// How long ago something happened, e.g. "just now", "3 hours ago",
/// "yesterday" or "4 days ago".
///
/// @param time when it happened
/// @param now the current time
String timeAgo(DateTime time, DateTime now) {
  final age = now.difference(time);
  if (age.inMinutes < 1) return 'just now';
  if (age.inHours < 1) {
    return age.inMinutes == 1 ? '1 minute ago' : '${age.inMinutes} minutes ago';
  }
  if (age.inDays < 1) {
    return age.inHours == 1 ? '1 hour ago' : '${age.inHours} hours ago';
  }
  if (age.inDays == 1) return 'yesterday';
  return '${age.inDays} days ago';
}
