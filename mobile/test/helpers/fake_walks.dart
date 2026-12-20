import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/new_walk.dart';
import 'package:trailtrack/models/walk.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/walk_api.dart';

/// A walk in 3 days, or after [inTime], with 8 people going.
WalkSummary testWalk(
  int id,
  String title, {
  Duration inTime = const Duration(days: 3),
  int? placesLeft,
  double? distanceKm,
  WalkStatus status = WalkStatus.scheduled,
  RsvpStatus? myRsvp,
  bool organisedByMe = false,
}) => WalkSummary(
  id: id,
  trailId: 9,
  trailName: 'Glenbarrow - Waterfall Loop',
  title: title,
  scheduledAt: DateTime.now().add(inTime),
  organiserName: 'Mary',
  going: 8,
  placesLeft: placesLeft,
  distanceKm: distanceKm,
  status: status,
  myRsvp: myRsvp,
  organisedByMe: organisedByMe,
);

/// The walk as `GET /api/walks/{id}` returns it, 3 days from now with 8
/// people going, 3 interested and no limit. Values in [changes] replace those.
WalkDetail testWalkDetail([Map<String, Object?> changes = const {}]) =>
    WalkDetail.fromJson({
      'id': 1,
      'trailId': 9,
      'trailName': 'Glenbarrow - Waterfall Loop',
      'title': 'Sunday loop',
      'description': 'An easy loop at a chatty pace.',
      'scheduledAt': DateTime.now()
          .add(const Duration(days: 3))
          .toUtc()
          .toIso8601String(),
      'meetingPoint': 'Trailhead car park',
      'status': 'SCHEDULED',
      'organiserName': 'Mary',
      'going': 8,
      'interested': 3,
      'placesLeft': null,
      'myRsvp': null,
      'organisedByMe': false,
      ...changes,
    });

/// Records each request and answers with [upcoming], [mine], [detail] or
/// [people], or throws [error].
class FakeWalkApi extends WalkApi {
  FakeWalkApi({
    this.upcoming = const [],
    this.mine = const [],
    this.detail = const {},
    this.people = const [],
    this.error,
  });

  List<WalkSummary> upcoming;
  List<WalkSummary> mine;

  /// The opened walk's changes to [testWalkDetail]. Answering, leaving and
  /// cancelling update it.
  Map<String, Object?> detail;
  List<Attendee> people;
  ApiException? error;

  /// Thrown when the user answers, leaves or cancels.
  ApiException? refusal;

  /// Thrown when asking who is coming.
  ApiException? peopleError;

  /// When set, the answer to who is coming waits for it.
  Completer<void>? holdPeople;
  final calls = <String>[];

  /// When set, requests wait for it before answering.
  Completer<void>? hold;

  Future<T> _answer<T>(String call, T answer) async {
    calls.add(call);
    final failure = error;
    await hold?.future;
    if (failure != null) throw failure;
    return answer;
  }

  Future<WalkDetail> _change(String call, Map<String, Object?> changes) {
    if (refusal != null) {
      calls.add(call);
      return Future.error(refusal!);
    }
    detail = {...detail, ...changes};
    return _answer(call, testWalkDetail(detail));
  }

  @override
  Future<List<WalkSummary>> fetchUpcoming({
    bool thisWeek = false,
    LatLng? near,
    double? radiusKm,
  }) => _answer(
    thisWeek
        ? 'this week'
        : near == null
        ? 'upcoming'
        : 'near ${near.latitude} $radiusKm',
    upcoming,
  );

  @override
  Future<List<WalkSummary>> fetchMine(String token) =>
      _answer('mine $token', mine);

  @override
  Future<WalkDetail> fetchWalk(int id, {String? token}) => _answer(
    'walk ${token ?? 'guest'}',
    testWalkDetail({...detail, if (token == null) 'meetingPoint': null}),
  );

  /// Each walk sent to be created and its clientRef.
  final created = <NewWalk>[];
  final clientRefs = <String>[];

  /// Answers with the walk as sent, changed by [detail].
  @override
  Future<WalkDetail> create(
    NewWalk walk,
    String clientRef,
    String token,
  ) async {
    created.add(walk);
    clientRefs.add(clientRef);
    calls.add('create $token');
    await hold?.future;
    if (refusal != null) return Future.error(refusal!);
    return Future.value(
      testWalkDetail({
        ...walk.toJson(clientRef),
        'organisedByMe': true,
        'myRsvp': 'GOING',
        ...detail,
      }),
    );
  }

  @override
  Future<WalkDetail> respond(int id, RsvpStatus status, String token) =>
      _change('respond ${status.apiName}', {'myRsvp': status.apiName});

  @override
  Future<WalkDetail> leave(int id, String token) =>
      _change('leave', {'myRsvp': null});

  @override
  Future<WalkDetail> cancel(int id, String token) =>
      _change('cancel', {'status': 'CANCELLED'});

  @override
  Future<List<Attendee>> fetchAttendees(int id, String token) async {
    await holdPeople?.future;
    if (peopleError != null) throw peopleError!;
    return _answer('attendees', people);
  }
}
