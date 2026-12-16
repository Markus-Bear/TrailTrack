import 'dart:async';

import 'package:latlong2/latlong.dart';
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

/// Records each request and answers with [upcoming] or [mine], or throws
/// [error].
class FakeWalkApi extends WalkApi {
  FakeWalkApi({this.upcoming = const [], this.mine = const [], this.error});

  List<WalkSummary> upcoming;
  List<WalkSummary> mine;
  ApiException? error;
  final calls = <String>[];

  /// When set, requests wait for it before answering.
  Completer<void>? hold;

  Future<List<WalkSummary>> _answer(
    String call,
    List<WalkSummary> walks,
  ) async {
    calls.add(call);
    final failure = error;
    await hold?.future;
    if (failure != null) throw failure;
    return walks;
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
}
