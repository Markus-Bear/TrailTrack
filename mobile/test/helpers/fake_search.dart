import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/trail_search_result.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/services/trail_api.dart';

TrailSearchResult searchResult(
  int id,
  String name, {
  double? distanceKm,
  int moreConditions = 0,
  ConditionType worst = ConditionType.mud,
  bool closed = false,
}) => TrailSearchResult(
  id: id,
  name: name,
  difficulty: Difficulty.moderate,
  lengthKm: 3.2,
  distanceKm: distanceKm,
  worstCondition: id == 9
      ? ConditionReport(
          id: 3,
          conditionType: worst,
          severity: Severity.moderate,
          note: null,
          reportedAt: DateTime.now(),
        )
      : null,
  moreConditions: moreConditions,
  closed: closed,
);

/// Records each search and answers with [results].
class FakeSearchTrailApi extends TrailApi {
  FakeSearchTrailApi([List<TrailSearchResult>? results])
    : results = results ?? [searchResult(9, 'Glenbarrow - Waterfall Loop')];

  List<TrailSearchResult> results;
  final searches =
      <
        ({
          String? query,
          Set<Difficulty> difficulties,
          LatLng? near,
          double? radiusKm,
        })
      >[];

  /// When set, searches wait for it before answering.
  Completer<void>? hold;

  @override
  Future<List<TrailSearchResult>> searchTrails({
    String? query,
    Set<Difficulty> difficulties = const {},
    LatLng? near,
    double? radiusKm,
  }) async {
    searches.add((
      query: query,
      difficulties: difficulties,
      near: near,
      radiusKm: radiusKm,
    ));
    final answer = results;
    await hold?.future;
    return answer;
  }
}

/// Answers every request for the position with [result].
class FakeLocationService implements LocationService {
  FakeLocationService(this.result);

  LocationResult result;
  int calls = 0;

  /// Whether the last request allowed an older position.
  bool? allowedLastKnown;

  /// Whether the last request asked for a precise position.
  bool? askedPrecise;

  /// How often the phone's settings were opened.
  int settingsOpened = 0;

  /// When set, the position is not returned until this completes.
  Completer<void>? hold;

  @override
  Future<LocationResult> currentPosition({
    bool allowLastKnown = true,
    bool precise = false,
  }) async {
    calls++;
    allowedLastKnown = allowLastKnown;
    askedPrecise = precise;
    await hold?.future;
    return result;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

const glenbarrowCarPark = LatLng(53.12272, -7.45026);
