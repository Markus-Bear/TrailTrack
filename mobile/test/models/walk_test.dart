import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/walk.dart';

const _json = {
  'id': 70,
  'trailId': 9,
  'trailName': 'Glenbarrow - Waterfall Loop ',
  'title': 'Saturday waterfall walk',
  'scheduledAt': '2027-07-03T09:00:00Z',
  'organiserName': 'Mary',
  'going': 3,
  'placesLeft': 1,
  'distanceKm': 1.2,
};

void main() {
  test('a walk from the browse list is parsed, with its time made local', () {
    final walk = WalkSummary.fromJson(_json);

    expect(walk.trailName, 'Glenbarrow - Waterfall Loop');
    expect(walk.scheduledAt.isUtc, isFalse);
    expect(walk.scheduledAt.toUtc(), DateTime.utc(2027, 7, 3, 9));
    expect(walk.summary, '3 going | 1 place left | 1.2 km away');
    expect(walk.status, WalkStatus.scheduled);
    expect(walk.myRsvp, isNull);
  });

  test('a walk from the own list has its status and the answer', () {
    final walk = WalkSummary.fromJson({
      ..._json,
      'placesLeft': null,
      'distanceKm': null,
      'status': 'REMOVED',
      'myRsvp': 'INTERESTED',
      'organisedByMe': true,
    });

    expect(walk.status, WalkStatus.removed);
    expect(walk.myRsvp, RsvpStatus.interested);
    expect(walk.organisedByMe, isTrue);
    expect(walk.summary, '3 going');
  });

  test('a cancelled answer counts as no answer', () {
    expect(RsvpStatus.parse('CANCELLED'), isNull);
    expect(RsvpStatus.parse(null), isNull);
    expect(RsvpStatus.parse('GOING'), RsvpStatus.going);
  });

  test('a full walk says so', () {
    expect(
      WalkSummary.fromJson({..._json, 'placesLeft': 0}).summary,
      contains('full'),
    );
  });

  test('walkTime gives the day, date and time, with the year if needed', () {
    final now = DateTime(2026, 12, 16);
    expect(walkTime(DateTime(2026, 12, 20, 9, 5), now), 'Sun 20 Dec, 09:05');
    expect(
      walkTime(DateTime(2027, 1, 3, 18, 30), now),
      'Sun 3 Jan 2027, 18:30',
    );
  });
}
