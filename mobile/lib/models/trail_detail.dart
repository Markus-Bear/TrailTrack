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
  });

  final int id;
  final String name;
  final Difficulty difficulty;
  final double? lengthKm;
  final String? timeToComplete;
  final String? description;
  final String? website;

  /// The newest report of each condition type, newest first.
  final List<ConditionReport> currentConditions;

  /// The reports that have not expired, newest first.
  final List<ConditionReport> recentReports;

  /// The other routes that use part of the same path, the longest shared
  /// length first.
  final List<SharedPath> sharedPaths;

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
