/// Where a community walk stands, matching the backend's WalkStatus.
enum WalkStatus {
  scheduled('SCHEDULED'),
  cancelled('CANCELLED'),
  completed('COMPLETED'),

  /// Taken down by an administrator; its text is hidden.
  removed('REMOVED');

  const WalkStatus(this.apiName);

  /// The name the backend uses, e.g. SCHEDULED.
  final String apiName;

  /// @param value the backend's name
  /// @return the matching status, or [WalkStatus.scheduled] if there is none
  static WalkStatus parse(String? value) => WalkStatus.values.firstWhere(
    (s) => s.apiName == value,
    orElse: () => WalkStatus.scheduled,
  );
}

/// A user's answer to a walk.
enum RsvpStatus {
  going('GOING', 'Going'),
  interested('INTERESTED', 'Interested');

  const RsvpStatus(this.apiName, this.label);

  /// The name the backend uses, e.g. GOING.
  final String apiName;
  final String label;

  /// @param value the backend's name
  /// @return the matching answer, or null for no answer or one the user has
  ///         cancelled
  static RsvpStatus? parse(String? value) {
    for (final s in RsvpStatus.values) {
      if (s.apiName == value) return s;
    }
    return null;
  }
}

/// One walk in a list of walks.
class WalkSummary {
  const WalkSummary({
    required this.id,
    required this.trailId,
    required this.trailName,
    required this.title,
    required this.scheduledAt,
    required this.organiserName,
    required this.going,
    required this.placesLeft,
    this.distanceKm,
    this.status = WalkStatus.scheduled,
    this.myRsvp,
    this.organisedByMe = false,
  });

  final int id;
  final int trailId;
  final String trailName;
  final String title;

  /// When it starts, in the phone's time zone.
  final DateTime scheduledAt;
  final String organiserName;

  /// How many people are going, including the organiser.
  final int going;

  /// How many more can go, or null for no limit.
  final int? placesLeft;

  /// Kilometres from the user to the trail's start, or null when the list is
  /// not of walks near them.
  final double? distanceKm;
  final WalkStatus status;

  /// The user's own answer, only known in the list of their own walks.
  final RsvpStatus? myRsvp;

  /// Whether the user organised it, only known in the list of their own walks.
  final bool organisedByMe;

  /// e.g. "8 going | 4 places left | 1.2 km away".
  String get summary => [
    '$going going',
    if (placesLeft != null)
      switch (placesLeft!) {
        0 => 'full',
        1 => '1 place left',
        final n => '$n places left',
      },
    if (distanceKm != null) '${distanceKm!.toStringAsFixed(1)} km away',
  ].join(' | ');

  /// Parses one walk from `GET /api/walks` or `GET /api/walks/mine`.
  ///
  /// @param json the walk
  /// @return the walk
  factory WalkSummary.fromJson(Map<String, dynamic> json) => WalkSummary(
    id: (json['id'] as num).toInt(),
    trailId: (json['trailId'] as num).toInt(),
    trailName: (json['trailName'] as String).trim(),
    title: json['title'] as String,
    scheduledAt: DateTime.parse(json['scheduledAt'] as String).toLocal(),
    organiserName: json['organiserName'] as String,
    going: (json['going'] as num).toInt(),
    placesLeft: (json['placesLeft'] as num?)?.toInt(),
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
    status: WalkStatus.parse(json['status'] as String?),
    myRsvp: RsvpStatus.parse(json['myRsvp'] as String?),
    organisedByMe: json['organisedByMe'] as bool? ?? false,
  );
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// A walk's date and time, e.g. "Sun 3 Jan, 10:00". The year is added when it
/// is not the current one.
///
/// @param time when the walk starts, in the phone's time zone
/// @param now the current time
String walkTime(DateTime time, DateTime now) {
  final year = time.year == now.year ? '' : ' ${time.year}';
  final clock =
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
  return '${_days[time.weekday - 1]} ${time.day} ${_months[time.month - 1]}'
      '$year, $clock';
}
