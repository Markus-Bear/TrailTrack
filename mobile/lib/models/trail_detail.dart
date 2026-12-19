import 'condition_report.dart';
import 'trail.dart';

/// Everything on a trail's detail page: the register's information, the
/// trail's recent condition reports and the routes it shares path with.
class TrailDetail {
  const TrailDetail({
    required this.id,
    required this.name,
    required this.difficulty,
    required this.lengthKm,
    required this.timeToComplete,
    required this.description,
    required this.website,
    required this.currentConditions,
    required this.recentReports,
    this.sharedPaths = const [],
    this.closed = false,
    this.closureReporters = 0,
    this.openReporters = 0,
  });

  final int id;
  final String name;
  final Difficulty difficulty;
  final double? lengthKm;
  final String? timeToComplete;
  final String? description;
  final String? website;

  /// The conditions now: closures, then the highest severity, then the newest.
  final List<ConditionReport> currentConditions;

  /// The reports that have not expired, newest first.
  final List<ConditionReport> recentReports;

  /// The other routes that use part of the same path, the longest shared
  /// length first.
  final List<SharedPath> sharedPaths;

  /// Whether enough different walkers have reported a closure at one spot for
  /// the trail to be shown as closed.
  final bool closed;

  /// The most different walkers who have reported a closure at one spot.
  final int closureReporters;

  /// How many different walkers have said the trail is open again since it
  /// was confirmed closed: 0 or 1, as two open it.
  final int openReporters;

  /// Parses the backend's `GET /api/trails/{id}` response.
  ///
  /// @param json the response body
  /// @return the trail detail
  factory TrailDetail.fromJson(Map<String, dynamic> json) {
    List<ConditionReport> reports(String field) => [
      for (final r in (json[field] as List? ?? const []))
        ConditionReport.fromJson(r as Map<String, dynamic>),
    ];
    String? text(String field) {
      final value = (json[field] as String?)?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    return TrailDetail(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String).trim(),
      difficulty: Difficulty.parse(json['difficulty'] as String?),
      lengthKm: (json['lengthKm'] as num?)?.toDouble(),
      timeToComplete: text('timeToComplete'),
      description: text('description'),
      website: text('website'),
      currentConditions: reports('currentConditions'),
      recentReports: reports('recentReports'),
      sharedPaths: [
        for (final p in (json['sharedPaths'] as List? ?? const []))
          SharedPath.fromJson(p as Map<String, dynamic>),
      ],
      closed: json['closed'] as bool? ?? false,
      closureReporters: (json['closureReporters'] as num?)?.toInt() ?? 0,
      openReporters: (json['openReporters'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Another route that uses part of the same path as a trail.
class SharedPath {
  const SharedPath({
    required this.trailId,
    required this.name,
    required this.lengthKm,
  });

  final int trailId;
  final String name;

  /// How much path the two routes share, in kilometres.
  final double lengthKm;

  /// Parses one entry of the detail response's `sharedPaths`.
  ///
  /// @param json the entry
  /// @return the shared path
  factory SharedPath.fromJson(Map<String, dynamic> json) => SharedPath(
    trailId: (json['trailId'] as num).toInt(),
    name: (json['name'] as String).trim(),
    lengthKm: (json['lengthKm'] as num).toDouble(),
  );
}

final _hours = RegExp(r'^(\d+) hours?$');
final _minutes = RegExp(r'^(\d+) mins?$');
final _hoursAndMinutes = RegExp(r'^(\d+) hours? (\d+) minutes?$');
final _halfHours = RegExp(r'^(\d+)\.5 hours$');

/// Shortens how long the register says a trail takes, e.g. "1 hour 30
/// minutes" to "1 h 30 min". Text in any other form stays as it is.
///
/// @param text the register's text, or null
/// @return the shorter text, or "-" if there is none
String shortDuration(String? text) {
  final time = text?.trim() ?? '';
  if (time.isEmpty) return '-';
  return time
      .replaceFirstMapped(_hours, (m) => '${m[1]} h')
      .replaceFirstMapped(_minutes, (m) => '${m[1]} min')
      .replaceFirstMapped(_hoursAndMinutes, (m) => '${m[1]} h ${m[2]} min')
      .replaceFirstMapped(_halfHours, (m) => '${m[1]} h 30 min');
}
