import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/trail_detail.dart';
import 'package:trailtrack/services/trail_api.dart';

/// The Glenbarrow Waterfall Loop with one mud report from two hours ago.
TrailDetail testTrailDetail({
  List<ConditionReport>? reports,
  List<ConditionReport>? current,
  List<SharedPath> sharedPaths = const [],
  int closureReporters = 0,
  int openReporters = 0,
}) {
  final recent =
      reports ??
      [
        ConditionReport(
          id: 3,
          conditionType: ConditionType.mud,
          severity: Severity.moderate,
          note: 'Muddy by the waterfall steps',
          reportedAt: DateTime.now().subtract(const Duration(hours: 2)),
        ),
      ];
  return TrailDetail(
    id: 9,
    name: 'Glenbarrow - Waterfall Loop',
    difficulty: Difficulty.moderate,
    lengthKm: 3.2,
    timeToComplete: '1 hour',
    description: 'A loop past the Glenbarrow waterfall.',
    website: null,
    currentConditions: current ?? recent,
    recentReports: recent,
    sharedPaths: sharedPaths,
    closed: closureReporters >= 2,
    closureReporters: closureReporters,
    openReporters: openReporters,
  );
}

/// Answers detail requests with [detail], or throws [error].
class FakeDetailTrailApi extends TrailApi {
  FakeDetailTrailApi({this.detail, this.error, this.route = testRoute});

  TrailDetail? detail;
  TrailApiException? error;

  /// The trail's route, or null for a trail without one.
  List<List<LatLng>>? route;
  int calls = 0;

  /// When set, the details or the route are not returned until it completes.
  Completer<void>? hold;
  Completer<void>? holdRoute;

  /// The ids asked for, in order.
  final List<int> requested = [];

  @override
  Future<TrailDetail> fetchTrailDetail(int id) async {
    calls++;
    requested.add(id);
    await hold?.future;
    if (error != null) throw error!;
    return detail ?? testTrailDetail();
  }

  @override
  Future<List<List<LatLng>>?> fetchRoute(int id) async {
    await holdRoute?.future;
    return route;
  }
}

/// A straight 300 m route around 53.1225, -7.45, near Glenbarrow.
const testRoute = [
  [LatLng(53.1225, -7.4522), LatLng(53.1225, -7.4478)],
];
