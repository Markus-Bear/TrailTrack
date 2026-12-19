import 'condition_report.dart';
import 'trail.dart';

/// One trail in the search results.
class TrailSearchResult {
  const TrailSearchResult({
    required this.id,
    required this.name,
    required this.difficulty,
    required this.lengthKm,
    required this.distanceKm,
    required this.worstCondition,
    this.moreConditions = 0,
    this.closed = false,
  });

  final int id;
  final String name;
  final Difficulty difficulty;
  final double? lengthKm;

  /// Kilometres from the searcher to the nearest point of the trail, or
  /// null when searching by name only.
  final double? distanceKm;

  /// The worst of the trail's current conditions, or null if it has none.
  final ConditionReport? worstCondition;

  /// How many other current conditions the trail has.
  final int moreConditions;

  /// Whether enough different walkers have reported a closure at one spot for
  /// the trail to be shown as closed.
  final bool closed;

  /// e.g. "Moderate | 3.2 km | 1.2 km away".
  String get summary => [
    difficulty.label,
    if (lengthKm != null) '${lengthKm!.toStringAsFixed(1)} km',
    if (distanceKm != null) '${distanceKm!.toStringAsFixed(1)} km away',
  ].join(' | ');

  /// Parses one result from `GET /api/trails/search`.
  ///
  /// @param json the result
  /// @return the result
  factory TrailSearchResult.fromJson(Map<String, dynamic> json) {
    final worst = json['worstCondition'] as Map<String, dynamic>?;
    return TrailSearchResult(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String).trim(),
      difficulty: Difficulty.parse(json['difficulty'] as String?),
      lengthKm: (json['lengthKm'] as num?)?.toDouble(),
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      worstCondition: worst == null ? null : ConditionReport.fromJson(worst),
      moreConditions: (json['moreConditions'] as num?)?.toInt() ?? 0,
      closed: json['closed'] as bool? ?? false,
    );
  }
}
