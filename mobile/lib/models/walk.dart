import 'irish_time.dart';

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

/// A community walk, as shown in a list of walks.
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

  /// When it starts. See [walkTime] for showing it.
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

  /// The user's own answer, not known in the list of upcoming walks.
  final RsvpStatus? myRsvp;

  /// Whether the user organised it, not known in the list of upcoming walks.
  final bool organisedByMe;

  /// Whether it was cancelled or removed.
  bool get isOff =>
      status == WalkStatus.cancelled || status == WalkStatus.removed;

  /// Why the walk can no longer be joined, or null if it still can.
  ///
  /// @param now the current time
  String? closedReason(DateTime now) => switch (status) {
    WalkStatus.cancelled => 'Cancelled by the organiser',
    WalkStatus.removed => 'Removed by an administrator',
    _ when !scheduledAt.isAfter(now) => 'Already started',
    _ => null,
  };

  /// e.g. "8 going | 4 places left | 1.2 km away".
  String get summary => [
    '$going going',
    ?places,
    if (distanceKm != null) '${distanceKm!.toStringAsFixed(1)} km away',
  ].join(' | ');

  /// How many more can go, e.g. "4 places left" or "full". Null if there is no
  /// limit or the walk is off.
  String? get places => switch (placesLeft) {
    _ when isOff => null,
    null => null,
    0 => 'full',
    1 => '1 place left',
    final n => '$n places left',
  };

  /// Parses one walk from `GET /api/walks` or `GET /api/walks/mine`.
  ///
  /// @param json the walk
  WalkSummary.fromJson(Map<String, dynamic> json)
    : id = (json['id'] as num).toInt(),
      trailId = (json['trailId'] as num).toInt(),
      trailName = (json['trailName'] as String).trim(),
      title = json['title'] as String,
      scheduledAt = DateTime.parse(json['scheduledAt'] as String),
      organiserName = json['organiserName'] as String,
      going = (json['going'] as num).toInt(),
      placesLeft = (json['placesLeft'] as num?)?.toInt(),
      distanceKm = (json['distanceKm'] as num?)?.toDouble(),
      status = WalkStatus.parse(json['status'] as String?),
      myRsvp = RsvpStatus.parse(json['myRsvp'] as String?),
      organisedByMe = json['organisedByMe'] as bool? ?? false;
}

/// Everything about one walk, except who is coming.
class WalkDetail extends WalkSummary {
  /// Parses the answer of `GET /api/walks/{id}`.
  ///
  /// @param json the walk
  WalkDetail.fromJson(super.json)
    : description = json['description'] as String?,
      meetingPoint = json['meetingPoint'] as String?,
      interested = (json['interested'] as num).toInt(),
      maxAttendees = (json['maxAttendees'] as num?)?.toInt(),
      super.fromJson();

  final String? description;

  /// Where to meet, or null if it was not given or the user is a guest.
  final String? meetingPoint;

  /// How many people are interested.
  final int interested;

  /// The most people who can go, or null for no limit.
  final int? maxAttendees;

  /// Whether nobody else can go.
  bool get isFull => placesLeft == 0;

  /// Whether the user may see who is coming.
  bool get showsAttendees =>
      status != WalkStatus.removed &&
      (organisedByMe || myRsvp == RsvpStatus.going);

  /// Whether the user has a place that somebody else could take if they gave
  /// it up.
  bool get holdsLimitedPlace =>
      myRsvp == RsvpStatus.going && placesLeft != null;

  /// e.g. "8 going, 3 interested".
  String get people => '$going going, $interested interested';

  /// e.g. "8 going | 3 interested | 4 places left".
  @override
  String get summary =>
      ['$going going', '$interested interested', ?places].join(' | ');
}

/// Someone who is going on a walk or interested in it.
class Attendee {
  const Attendee({
    required this.name,
    required this.status,
    this.organiser = false,
  });

  /// Parses one person from `GET /api/walks/{id}/attendees`.
  ///
  /// @param json the person
  Attendee.fromJson(Map<String, dynamic> json)
    : name = json['displayName'] as String,
      status = RsvpStatus.parse(json['status'] as String?),
      organiser = json['organiser'] as bool;

  final String name;
  final RsvpStatus? status;

  /// Whether they organised the walk.
  final bool organiser;
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// A walk's date and time in Ireland, e.g. "Sun 3 Jan, 10:00".
///
/// @param time when the walk starts
/// @param now the current time
String walkTime(DateTime time, DateTime now) {
  final clock = irishClock(time);
  return '${dateText(clock, irishClock(now))}, ${clockText(clock)}';
}

/// A date, e.g. "Sun 3 Jan". The year is added when it is not the one of
/// [today].
String dateText(DateTime date, DateTime today) {
  final year = date.year == today.year ? '' : ' ${date.year}';
  return '${_days[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}'
      '$year';
}

/// A time of day, e.g. "09:05".
String clockText(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';
