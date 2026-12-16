import 'walk.dart';

/// A walk that a user wants to organise.
class NewWalk {
  /// @param title a short name, up to 100 characters
  /// @param description up to 1000 characters; blank for none
  /// @param scheduledAt when it starts
  /// @param meetingPoint up to 200 characters; blank for none
  /// @param maxAttendees the most people who can go including the organiser,
  ///        or null for no limit
  NewWalk({
    required this.trailId,
    required String title,
    required String description,
    required DateTime scheduledAt,
    required String meetingPoint,
    this.maxAttendees,
  }) : title = title.trim(),
       description = _blankToNull(description),
       scheduledAt = scheduledAt.toUtc(),
       meetingPoint = _blankToNull(meetingPoint);

  final int trailId;
  final String title;
  final String? description;
  final DateTime scheduledAt;
  final String? meetingPoint;
  final int? maxAttendees;

  /// The body of `POST /api/walks`. The time is sent in UTC.
  ///
  /// @param clientRef a UUID made once per walk
  Map<String, Object?> toJson(String clientRef) => {
    'trailId': trailId,
    'title': title,
    'description': description,
    'scheduledAt': scheduledAt.toIso8601String(),
    'meetingPoint': meetingPoint,
    'maxAttendees': maxAttendees,
    'clientRef': clientRef,
  };

  /// Whether [walk] has everything as it is here.
  bool matches(WalkDetail walk) =>
      walk.trailId == trailId &&
      walk.title == title &&
      walk.description == description &&
      walk.scheduledAt.isAtSameMomentAs(scheduledAt) &&
      walk.meetingPoint == meetingPoint &&
      walk.maxAttendees == maxAttendees;

  static String? _blankToNull(String text) =>
      text.trim().isEmpty ? null : text.trim();
}
