import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/trail_detail.dart';
import 'package:trailtrack/screens/map_screen.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/widgets/condition_style.dart';
import 'package:trailtrack/widgets/ireland_limits.dart';
import 'package:trailtrack/widgets/map_overlays.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_search.dart';

/// Fake API that fails the first call and succeeds after that.
class _FlakyTrailApi extends TrailApi {
  int calls = 0;

  @override
  Future<List<Trail>> fetchTrails() async {
    calls++;
    if (calls == 1) throw const TrailApiException('offline');
    return const [];
  }
}

class _FakeTrailApi extends TrailApi {
  _FakeTrailApi(this.trails, {this.reports = const {}});

  /// Can be changed to give different trails on the next fetch.
  List<Trail> trails;

  /// Each trail's current reports, by trail id.
  final Map<int, List<ConditionReport>> reports;
  final detailRequests = <int>[];

  @override
  Future<List<Trail>> fetchTrails() async {
    if (offline) throw const TrailApiException('offline');
    return pending?.future ?? trails;
  }

  bool offline = false;
  ({List<Trail> trails, DateTime savedAt})? saved;

  @override
  Future<({List<Trail> trails, DateTime savedAt})?> savedTrails() async =>
      saved;

  Completer<List<Trail>>? pending;
  final delays = <int, Completer<void>>{};

  @override
  Future<TrailDetail> fetchTrailDetail(int id) async {
    detailRequests.add(id);
    await delays[id]?.future;
    return TrailDetail(
      id: id,
      name: 'Trail $id',
      difficulty: Difficulty.easy,
      lengthKm: 1,
      timeToComplete: null,
      description: null,
      website: null,
      currentConditions: reports[id] ?? const [],
      recentReports: reports[id] ?? const [],
    );
  }
}

ConditionReport _located(
  int id,
  int trailId,
  LatLng at, {
  String? trailName,
  ConditionType type = ConditionType.fallenTree,
  Severity severity = Severity.high,
}) => ConditionReport(
  id: id,
  conditionType: type,
  severity: severity,
  note: null,
  reportedAt: DateTime.now().subtract(const Duration(hours: 1)),
  trailId: trailId,
  trailName: trailName,
  location: at,
);

/// After the map fits it, this trail runs through the centre.
const _vertical = [LatLng(53.0, -7.4), LatLng(53.1, -7.4)];

Finder get _reportPins => find.descendant(
  of: find.byType(MarkerLayer),
  matching: find.byIcon(Icons.location_on),
);

Trail _trail(
  int id,
  List<LatLng> line, {
  ConditionReport? worst,
  int more = 0,
  bool closed = false,
}) => Trail(
  id: id,
  name: 'Trail $id',
  difficulty: Difficulty.easy,
  lengthKm: 1,
  lines: [line],
  worstCondition: worst,
  moreConditions: more,
  closed: closed,
);

ConditionReport _current(ConditionType type, {Severity? severity}) =>
    ConditionReport(
      id: 90,
      conditionType: type,
      severity: severity,
      note: null,
      reportedAt: DateTime.now().subtract(const Duration(hours: 2)),
    );

Finder get _conditionMarkers => find.byType(ConditionMarker);

List<Polyline<Trail>> _drawnPolylines(WidgetTester tester) => tester
    .widget<PolylineLayer<Trail>>(
      find.byWidgetPredicate((w) => w is PolylineLayer<Trail>),
    )
    .polylines;

/// Whether [point] is inside the shape drawn by [outline].
bool _isInside(LatLng point, List<LatLng> outline) {
  var inside = false;
  for (var i = 0; i < outline.length; i++) {
    final a = outline[i], b = outline[(i + 1) % outline.length];
    if ((a.latitude > point.latitude) != (b.latitude > point.latitude) &&
        point.longitude <
            (b.longitude - a.longitude) *
                    (point.latitude - a.latitude) /
                    (b.latitude - a.latitude) +
                a.longitude) {
      inside = !inside;
    }
  }
  return inside;
}

Future<void> _pumpMap(
  WidgetTester tester,
  TrailApi api, {
  AuthViewModel? auth,
  LocationService? location,
  Listenable? shown,
  DateTime Function() now = DateTime.now,
}) => tester.pumpWidget(
  withAuth(
    MaterialApp(
      home: MapScreen(api: api, location: location, shown: shown, now: now),
    ),
    auth: auth,
  ),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await IrelandCover.load();
  });

  testWidgets(
    'a malformed refresh leaves the previous route available for retry',
    (tester) async {
      const valid =
          '{"features":[{"id":1,"properties":{"name":"Loop"},"geometry":{"type":"LineString","coordinates":[[-7,53],[-7,54]]}}]}';
      final replies = [valid, '{"features":[null]}', valid];
      final api = TrailApi(
        client: MockClient(
          (_) async => http.Response(replies.removeAt(0), 200),
        ),
      );
      final shown = ValueNotifier(0);
      addTearDown(shown.dispose);
      await _pumpMap(tester, api, shown: shown);
      await tester.pumpAndSettle();
      shown.value++;
      await tester.pumpAndSettle();
      expect(_drawnPolylines(tester), isNotEmpty);
      expect(
        find.textContaining('Could not update conditions'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(ErrorBanner), findsNothing);
      expect(replies, isEmpty);
    },
  );

  final circles = find.byWidgetPredicate((w) => w is CircleLayer);
  final locate = find.byTooltip('Show my location');

  testWidgets('a cached fix expires after only its remaining lifetime', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 20);
    final location = FakeLocationService(
      LocationFound(
        glenbarrowCarPark,
        fixedAt: now.subtract(const Duration(seconds: 90)),
        accuracyMetres: 10,
      ),
    );
    await _pumpMap(
      tester,
      _FakeTrailApi([]),
      location: location,
      now: () => now,
    );
    await tester.pump();
    await tester.tap(locate);
    await tester.pump();
    await tester.pump(const Duration(seconds: 29));
    expect(circles, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(circles, findsNothing);
  });

  testWidgets('a replacement fix gets its own two minutes', (tester) async {
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    await _pumpMap(tester, _FakeTrailApi([]), location: location);
    await tester.pump();
    await tester.tap(locate);
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));
    await tester.tap(locate);
    await tester.pump();
    await tester.pump(const Duration(minutes: 1));
    expect(circles, findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(circles, findsNothing);
  });

  testWidgets('resume checks elapsed time even before the timer fires', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 20);
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    await _pumpMap(
      tester,
      _FakeTrailApi([]),
      location: location,
      now: () => now,
    );
    await tester.pump();
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(circles, findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    now = now.add(const Duration(minutes: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(circles, findsNothing);
  });

  testWidgets('a failed relocation clears the point and allows retry', (
    tester,
  ) async {
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    await _pumpMap(tester, _FakeTrailApi([]), location: location);
    await tester.pump();
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(circles, findsOneWidget);
    location.hold = Completer();
    await tester.tap(locate);
    location.hold!.completeError(Exception('location unavailable'));
    await tester.pumpAndSettle();
    expect(circles, findsNothing);
    expect(find.text('Could not find your location.'), findsOneWidget);
    location.hold = null;
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(circles, findsOneWidget);
    location.result = const LocationUnavailable('Location off');
    await tester.tap(locate);
    await tester.pumpAndSettle();
    expect(circles, findsNothing);
  });

  testWidgets('closing the map while locating discards the result', (
    tester,
  ) async {
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer();
    await _pumpMap(tester, _FakeTrailApi([]), location: location);
    await tester.pump();
    await tester.tap(locate);
    await tester.pumpWidget(const SizedBox());
    location.hold!.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows an error with Retry when trails fail to load, and retries',
    (tester) async {
      final api = _FlakyTrailApi();
      await _pumpMap(tester, api);
      await tester.pump();

      expect(find.textContaining('Could not load trails'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(api.calls, 2);
      expect(find.textContaining('Could not load trails'), findsNothing);
    },
  );

  testWidgets('opened without a signal, shows the saved trails and their age, '
      'which can be hidden until the next failed update', (tester) async {
    final api = _FakeTrailApi([_trail(1, _vertical)])
      ..offline = true
      ..saved = (
        trails: [_trail(1, _vertical), _trail(2, _vertical)],
        savedAt: DateTime(2026, 12, 19, 9, 21),
      );
    final shown = ValueNotifier(0);
    addTearDown(shown.dispose);
    await _pumpMap(
      tester,
      api,
      shown: shown,
      now: () => DateTime(2026, 12, 22, 10),
    );
    await tester.pumpAndSettle();

    int routes() => {
      for (final layer in tester.widgetList<PolylineLayer<Trail>>(
        find.byType(PolylineLayer<Trail>),
      ))
        for (final line in layer.polylines) line.hitValue?.id,
    }.nonNulls.length;
    expect(routes(), 2);
    expect(find.textContaining('Last updated 19/12/2026 9:21'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last updated'), findsNothing);
    expect(routes(), 2);
    shown.value++;
    await tester.pumpAndSettle();
    expect(find.textContaining('Last updated'), findsOneWidget);

    api.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(routes(), 1);
    expect(find.textContaining('Last updated'), findsNothing);
  });

  testWidgets('saved trails can be used while the current ones load', (
    tester,
  ) async {
    final api = _FakeTrailApi(const [])
      ..pending = Completer()
      ..saved = (
        trails: [_trail(1, _vertical)],
        savedAt: DateTime(2026, 12, 19),
      );
    await _pumpMap(tester, api);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SelectionCard), findsOneWidget);

    api.pending!.complete([_trail(1, _vertical)]);
    await tester.pump();
    await tester.pump();
    expect(find.byType(SelectionCard), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows the map data attribution, and no legend without trails', (
    tester,
  ) async {
    await _pumpMap(tester, _FlakyTrailApi());
    await tester.pump();

    expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);
    expect(find.textContaining('Sport Ireland (CC BY 4.0)'), findsOneWidget);
    expect(find.text('Colour of the trail signs'), findsNothing);
  });

  testWidgets(
    'tapping a trail highlights it and shows its card, tapping the map clears it',
    (tester) async {
      // After fitting, the vertical trail runs through the centre of the map
      // and the horizontal one along the bottom of the fitted area.
      final across = _trail(1, const [LatLng(53.0, -7.4), LatLng(53.2, -7.4)]);
      final edge = _trail(2, const [LatLng(53.0, -7.6), LatLng(53.0, -7.2)]);
      await _pumpMap(tester, _FakeTrailApi([across, edge]));
      await tester.pump();
      await tester.pump();

      expect(find.text('Colour of the trail signs'), findsOneWidget);

      final map = find.byType(FlutterMap);
      await tester.tapAt(tester.getCenter(map));
      await tester.pump(const Duration(milliseconds: 500));

      var drawn = _drawnPolylines(tester);
      expect(drawn.last.hitValue, across);
      expect(drawn.last.strokeWidth, greaterThan(drawn.first.strokeWidth));
      expect(drawn.first.color.a, lessThan(1));
      expect(find.text('Trail 1'), findsOneWidget);

      await tester.tapAt(tester.getTopRight(map) + const Offset(-100, 100));
      await tester.pump(const Duration(milliseconds: 500));

      drawn = _drawnPolylines(tester);
      expect(drawn.map((p) => p.strokeWidth).toSet(), hasLength(1));
      expect(drawn.every((p) => p.color.a == 1), isTrue);
      expect(find.text('Trail 1'), findsNothing);
    },
  );

  testWidgets('tapping a site pin shows its routes, and a chip selects one', (
    tester,
  ) async {
    Trail route(int id, String name, LatLng end) => Trail(
      id: id,
      name: 'Oughaval Woods - $name',
      difficulty: Difficulty.moderate,
      lengthKm: id.toDouble(),
      lines: [
        [const LatLng(53.0, -7.1), end],
      ],
      siteId: 'site-7',
      siteName: 'Oughaval Woods',
    );
    final api = _FakeTrailApi([
      route(1, 'Beech Way Walk', const LatLng(53.1, -7.0)),
      route(2, 'Mass Rock Walk', const LatLng(53.2, -7.4)),
    ]);
    await _pumpMap(tester, api);
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byType(SitePin));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('2 routes from this trailhead'), findsOneWidget);
    expect(find.byType(SitePin), findsNothing);

    await tester.tap(find.text('Beech Way Walk'));
    await tester.pump();

    expect(find.text('Moderate | 1.0 km'), findsOneWidget);
  });

  testWidgets('a tap just outside a site pin selects it and a tap on a pin '
      'never selects its neighbour', (tester) async {
    Trail route(int id, double lon) => Trail(
      id: id,
      name: 'Site $id - Loop',
      difficulty: Difficulty.easy,
      lengthKm: 2,
      lines: [
        [LatLng(53.0, lon), LatLng(53.05, lon)],
      ],
      siteId: 'site-$id',
      siteName: 'Site $id',
    );
    // The third site is far away, so the map opens with the others close.
    final api = _FakeTrailApi([
      route(1, -7.3),
      route(2, -7.225),
      route(3, -5.6),
    ]);

    Future<void> expectTap(int pin, double dx, String name) async {
      await tester.pumpWidget(const SizedBox());
      await _pumpMap(tester, api);
      await tester.pump();
      await tester.pump();
      final pins = find.byType(SitePin);
      expect(
        tester.getCenter(pins.at(1)).dx - tester.getCenter(pins.at(0)).dx,
        inInclusiveRange(29, 35),
      );
      await tester.tapAt(tester.getCenter(pins.at(pin)) + Offset(dx, 0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.widget<SelectionCard>(find.byType(SelectionCard)).site.name,
        name,
      );
    }

    await expectTap(0, 12, 'Site 1');
    await expectTap(1, -12, 'Site 2');
    await expectTap(0, -21, 'Site 1');
    await expectTap(1, 21, 'Site 2');
  });

  testWidgets(
    'a selected site shows the located reports of all its routes once each, '
    'and a chip narrows them to that route',
    (tester) async {
      Trail route(int id, String name) => Trail(
        id: id,
        name: 'Glenbarrow - $name',
        difficulty: Difficulty.moderate,
        lengthKm: 2,
        lines: [
          [const LatLng(53.0, -7.1), LatLng(53.0 + id / 10, -7.0)],
        ],
        siteId: 'site-3',
        siteName: 'Glenbarrow',
      );
      final shared = _located(31, 1, const LatLng(53.05, -7.05));
      final api = _FakeTrailApi(
        [route(1, 'Waterfall Loop'), route(2, 'Eco Walk')],
        reports: {
          1: [shared, _located(32, 1, const LatLng(53.08, -7.02))],
          // The same report, shown on the second route as on a shared path.
          2: [shared],
        },
      );
      await _pumpMap(tester, api);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byType(SitePin));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_reportPins, findsNWidgets(2));

      api.delays[2] = Completer();
      await tester.tap(find.text('Eco Walk'));
      await tester.pump();
      expect(_reportPins, findsNothing);
      api.delays[2]!.complete();
      await tester.pumpAndSettle();
      expect(_reportPins, findsOneWidget);

      api.delays[1] = Completer();
      await tester.tap(find.text('Waterfall Loop'));
      await tester.pump();
      expect(_reportPins, findsNothing);
      await tester.tap(find.text('Eco Walk'));
      await tester.pumpAndSettle();
      api.delays[1]!.complete();
      await tester.pumpAndSettle();
      expect(_reportPins, findsOneWidget);
      expect(find.text('Eco Walk'), findsWidgets);
    },
  );

  testWidgets('tapping a report pin says what was reported, and where', (
    tester,
  ) async {
    final trail = _trail(1, const [LatLng(53.0, -7.4), LatLng(53.2, -7.4)]);
    final api = _FakeTrailApi(
      [trail],
      reports: {
        1: [
          _located(
            40,
            9,
            const LatLng(53.1, -7.4),
            trailName: 'Glenbarrow - Waterfall Loop',
          ),
        ],
      },
    );
    await _pumpMap(tester, api);
    await tester.pump();
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();

    await tester.tap(_reportPins);
    await tester.pump();

    expect(
      find.textContaining('Fallen tree, high | 1 hour ago'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Reported on Glenbarrow - Waterfall Loop'),
      findsOneWidget,
    );
  });

  testWidgets('a tap on several pins at one spot shows the worst report, on '
      'one route and on all routes of a site', (tester) async {
    const spot = LatLng(53.1, -7.4);
    const line = [LatLng(53.0, -7.4), LatLng(53.2, -7.4)];
    Trail route(int id, String name) => Trail(
      id: id,
      name: 'Glenbarrow - $name',
      difficulty: Difficulty.moderate,
      lengthKm: 2,
      lines: [line],
      siteId: 'site-3',
      siteName: 'Glenbarrow',
    );
    final api = _FakeTrailApi(
      [route(1, 'Waterfall Loop'), route(2, 'Eco Walk')],
      reports: {
        1: [
          _located(50, 1, spot),
          _located(
            51,
            1,
            spot,
            type: ConditionType.mud,
            severity: Severity.low,
          ),
        ],
        2: [
          _located(
            52,
            2,
            spot,
            type: ConditionType.closure,
            severity: Severity.low,
          ),
          _located(
            53,
            2,
            spot,
            type: ConditionType.livestock,
            severity: Severity.moderate,
          ),
        ],
      },
    );
    for (final (chip, pins, worst) in [
      ('Waterfall Loop', 2, 'Fallen tree, high'),
      (null, 4, 'Closure'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await _pumpMap(tester, api);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byType(SitePin));
      await tester.pump(const Duration(milliseconds: 500));
      if (chip != null) await tester.tap(find.text(chip));
      await tester.pumpAndSettle();
      expect(_reportPins, findsNWidgets(pins));

      await tester.tapAt(tester.getCenter(_reportPins.first));
      await tester.pumpAndSettle();
      expect(find.textContaining('$worst | 1 hour ago'), findsOneWidget);
    }
  });

  testWidgets('clearing the selection removes the pins', (tester) async {
    final trail = _trail(1, const [LatLng(53.0, -7.4), LatLng(53.2, -7.4)]);
    final api = _FakeTrailApi(
      [trail],
      reports: {
        1: [_located(41, 1, const LatLng(53.15, -7.4))],
      },
    );
    await _pumpMap(tester, api);
    await tester.pump();
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    expect(_reportPins, findsOneWidget);

    // Empty map to the right of the trail, clear of the legend and buttons.
    await tester.tapAt(const Offset(700, 300));
    // The map waits to rule out a double tap before handling a single tap.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(_reportPins, findsNothing);

    api.delays[1] = Completer();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    expect(api.detailRequests, [1, 1]);
    await tester.tapAt(const Offset(700, 300));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    api.delays[1]!.complete();
    await tester.pumpAndSettle();
    expect(_reportPins, findsNothing);
  });

  testWidgets('returning from detail refreshes the selected pins just once', (
    tester,
  ) async {
    final api = _FakeTrailApi([
      _trail(1, const [LatLng(53, -7.4), LatLng(53.2, -7.4)]),
    ]);
    await _pumpMap(tester, api);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    expect(api.detailRequests, [1, 1]);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(api.detailRequests, [1, 1, 1]);
  });

  testWidgets(
    'tapping a path shared by two routes asks which route was meant',
    (tester) async {
      // Both routes run along the same line through the centre of the map.
      const shared = [LatLng(53.0, -7.4), LatLng(53.2, -7.4)];
      final first = _trail(1, shared);
      final second = _trail(2, shared);
      await _pumpMap(tester, _FakeTrailApi([first, second]));
      await tester.pump();
      await tester.pump();

      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pumpAndSettle();

      expect(find.text('Which route?'), findsOneWidget);

      await tester.tap(find.text('Trail 2'));
      await tester.pumpAndSettle();

      expect(find.text('Which route?'), findsNothing);
      expect(_drawnPolylines(tester).last.hitValue, second);
      expect(find.text('Easy | 1.0 km'), findsOneWidget);
    },
  );

  testWidgets('the search button calls onSearch when one is given', (
    tester,
  ) async {
    var searched = 0;
    await tester.pumpWidget(
      withAuth(
        MaterialApp(
          home: MapScreen(
            api: _FakeTrailApi(const []),
            onSearch: () => searched++,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Search trails'));
    await tester.pump();

    expect(searched, 1);
  });

  testWidgets('the location button marks and centres on the phone position', (
    tester,
  ) async {
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark, accuracyMetres: 20),
    );
    await _pumpMap(tester, _FakeTrailApi(const []), location: location);
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w is CircleLayer), findsNothing);

    await tester.tap(find.byTooltip('Show my location'));
    await tester.pump();
    await tester.pump();

    expect(location.calls, 1);
    final circles = tester
        .widget<CircleLayer>(find.byWidgetPredicate((w) => w is CircleLayer))
        .circles;
    expect(circles.map((c) => c.point), everyElement(glenbarrowCarPark));
    expect(circles.first.radius, 20);
    expect(circles.first.useRadiusInMeter, isTrue);
  });

  testWidgets('a position outside Ireland is explained and not drawn', (
    tester,
  ) async {
    await _pumpMap(
      tester,
      _FakeTrailApi(const []),
      location: FakeLocationService(
        const LocationFound(LatLng(51.5, -0.12), accuracyMetres: 20),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Show my location'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('You are outside Ireland'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CircleLayer), findsNothing);
  });

  testWidgets('the map cannot be moved away from Ireland or zoomed out past '
      'it', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pumpMap(tester, _FakeTrailApi(const []));
    await tester.pump();
    final controller = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;

    controller.move(const LatLng(40, 20), 1);
    await tester.pump();
    expect(controller.camera.zoom, irelandMinZoom);
    expect(controller.camera.center, irelandBounds.southEast);

    controller.move(irelandBounds.center, 1);
    await tester.pump();
    final shown = controller.camera.visibleBounds;
    // Malin Head, Mizen Head, the Dingle coast and the Ards coast.
    for (final edge in const [
      LatLng(55.45, -7.37),
      LatLng(51.45, -9.82),
      LatLng(52.1, -10.66),
      LatLng(54.5, -5.43),
    ]) {
      expect(shown.contains(edge), isTrue, reason: '$edge');
    }

    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(
      InteractiveFlag.hasRotate(map.options.interactionOptions.flags),
      isFalse,
    );
  });

  testWidgets('only Ireland and its islands are left uncovered', (
    tester,
  ) async {
    await _pumpMap(tester, _FakeTrailApi(const []));
    await tester.pump();
    final layers = tester.widget<FlutterMap>(find.byType(FlutterMap)).children;
    // Straight above the tiles, below the routes and pins.
    expect(layers[0], isA<TileLayer>());
    expect(layers[1], isA<IrelandOnlyLayer>());
    final cover = tester.widget<PolygonLayer>(
      find
          .descendant(
            of: find.byType(IrelandOnlyLayer),
            matching: find.byWidgetPredicate((w) => w is PolygonLayer),
          )
          .first,
    );
    expect(cover.invertedFill?.a, 1);
    final outline = IrelandCover.loaded!.outline;
    expect(cover.polygons.single.points, outline);

    for (final MapEntry(key: place, value: point) in const {
      'Tory Island': LatLng(55.27, -8.25),
      'Rathlin Island': LatLng(55.29, -6.17),
      'Mew Island': LatLng(54.7, -5.51),
      'Burr Point': LatLng(54.48, -5.43),
      'Tuskar Rock': LatLng(52.2, -6.21),
      'Fastnet Rock': LatLng(51.39, -9.6),
      'Great Skellig': LatLng(51.77, -10.54),
      'Tearaght Island': LatLng(52.08, -10.66),
      'Inishshark': LatLng(53.61, -10.31),
    }.entries) {
      expect(_isInside(point, outline), isTrue, reason: place);
    }
    for (final MapEntry(key: place, value: point) in const {
      'Mull of Kintyre': LatLng(55.31, -5.8),
      'Mull of Oa': LatLng(55.59, -6.33),
      'Portpatrick': LatLng(54.84, -5.12),
      "St David's Head": LatLng(51.9, -5.31),
      'Isle of Man': LatLng(54.05, -4.83),
    }.entries) {
      expect(_isInside(point, outline), isFalse, reason: place);
    }
  });

  testWidgets('the borders drawn on Lough Foyle and Carlingford Lough are '
      'covered at every zoom', (tester) async {
    await _pumpMap(tester, _FakeTrailApi(const []));
    await tester.pump();
    final controller = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    List<T> layers<T extends Widget>() => tester
        .widgetList<T>(
          find.descendant(
            of: find.byType(IrelandOnlyLayer),
            matching: find.byWidgetPredicate((w) => w is T),
          ),
        )
        .toList();

    // Zoomed out, a line as wide as the border on the stretched tiles.
    for (final (zoom, width) in [(8.0, 6.0), (9.0, 6.0), (7.5, 4.24)]) {
      controller.move(const LatLng(54.6, -6.6), zoom);
      await tester.pump();
      final lines = layers<PolylineLayer>().single.polylines;
      expect(lines, hasLength(zoom == 9 ? 3 : 2), reason: '$zoom');
      expect(lines.first.strokeWidth, closeTo(width, 0.01), reason: '$zoom');
    }

    // Zoomed in, the water around the border but not the names along it.
    controller.move(const LatLng(54.6, -6.6), 12);
    await tester.pump();
    expect(layers<PolylineLayer>().single.polylines, isEmpty);
    bool hidden(LatLng point) => layers<PolygonLayer>().last.polygons.any(
      (polygon) => _isInside(point, polygon.points),
    );
    expect(hidden(const LatLng(55.13, -7.09)), isTrue);
    expect(hidden(const LatLng(54.06, -6.18)), isTrue);
    for (final (name, point) in const [
      ('Greencastle', LatLng(55.203, -6.982)),
      ('Moville', LatLng(55.188, -7.04)),
      ('Carlingford', LatLng(54.041, -6.186)),
      ('Greenore', LatLng(54.031, -6.131)),
    ]) {
      expect(hidden(point), isFalse, reason: name);
    }
  });

  test('ferry routes to other countries are hidden at every zoom and those to '
      'Irish islands are kept', () {
    bool hidden(LatLng point, int zoom) => IrelandCover.loaded!.patches.any(
      (patch) =>
          patch.width == null &&
          patch.minZoom <= zoom &&
          zoom <= patch.maxZoom &&
          _isInside(point, patch.points) &&
          !patch.holes.any((hole) => _isInside(point, hole)),
    );
    // A name written on the water between the routes.
    expect(hidden(const LatLng(53.3435, -6.1948), 13), isFalse);
    // The tiles draw ferry routes from zoom 8.
    for (var zoom = 8; zoom <= 19; zoom++) {
      for (final (route, point) in const [
        ('Dublin to Holyhead', LatLng(53.3390, -5.9849)),
        ('Rosslare to Fishguard', LatLng(52.2413, -6.2237)),
        ('Cork to Roscoff', LatLng(51.7502, -8.2063)),
        ('Larne to Cairnryan', LatLng(54.8836, -5.7274)),
        ('Belfast to Cairnryan', LatLng(54.7635, -5.5887)),
        ('Ballycastle to Campbeltown', LatLng(55.2336, -6.0998)),
      ]) {
        expect(hidden(point, zoom), isTrue, reason: '$route at $zoom');
      }
      for (final (route, point) in const [
        ('Ballycastle to Rathlin', LatLng(55.2358, -6.2307)),
        ('Cobh to Spike Island', LatLng(51.8377, -8.2914)),
        ('Rossaveal to Inishmore', LatLng(53.2392, -9.574)),
      ]) {
        expect(hidden(point, zoom), isFalse, reason: '$route at $zoom');
      }
    }
  });

  testWidgets('an old last known position is not drawn as where the walker '
      'is now', (tester) async {
    final location = FakeLocationService(
      LocationFound(
        glenbarrowCarPark,
        fixedAt: DateTime.now().subtract(const Duration(minutes: 30)),
      ),
    );
    await _pumpMap(tester, _FakeTrailApi(const []), location: location);
    await tester.pump();

    await tester.tap(find.byTooltip('Show my location'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Could not find where you are now'), findsOne);
    expect(find.byWidgetPredicate((w) => w is CircleLayer), findsNothing);

    location.result = LocationFound(
      glenbarrowCarPark,
      fixedAt: DateTime.now().subtract(const Duration(seconds: 30)),
    );
    await tester.tap(find.byTooltip('Show my location'));
    await tester.pump();
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w is CircleLayer), findsOneWidget);
  });

  testWidgets('without a position the location button says why', (
    tester,
  ) async {
    await _pumpMap(
      tester,
      _FakeTrailApi(const []),
      location: FakeLocationService(
        const LocationUnavailable('Location permission was not given.'),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Show my location'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Location permission was not given.'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CircleLayer), findsNothing);
  });

  testWidgets('choosing a trail again shows reports added since', (
    tester,
  ) async {
    final trail = _trail(1, const [LatLng(53.0, -7.4), LatLng(53.2, -7.4)]);
    final reports = <int, List<ConditionReport>>{1: []};
    final api = _FakeTrailApi([trail], reports: reports);
    await _pumpMap(tester, api);
    await tester.pump();
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    expect(_reportPins, findsNothing);

    await tester.tapAt(const Offset(700, 300));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    reports[1] = [_located(41, 1, const LatLng(53.15, -7.4))];
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();

    expect(_reportPins, findsOneWidget);
    expect(api.detailRequests, [1, 1]);
  });

  testWidgets('a location refused for good offers the phone settings', (
    tester,
  ) async {
    final location = FakeLocationService(
      const LocationUnavailable(
        "Allow location for TrailTrack in your phone's settings.",
        settingsNeeded: true,
      ),
    );
    await _pumpMap(tester, _FakeTrailApi(const []), location: location);
    await tester.pump();

    await tester.tap(find.byTooltip('Show my location'));
    await tester.pump();
    // Lets the message slide in, so its button can be tapped.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Settings'));
    await tester.pump();

    expect(location.settingsOpened, 1);
  });

  testWidgets('zoomed out, a site pin shows its worst problem; with a site '
      'chosen, other routes with a problem have a marker halfway along, which '
      'selects the route', (tester) async {
    // Two routes 100 m apart, and one far away so the map starts zoomed out.
    final flooded = _trail(
      1,
      const [LatLng(53.001, -7.399), LatLng(53.001, -7.401)],
      worst: _current(ConditionType.flooding, severity: Severity.high),
      more: 2,
    );
    final clear = _trail(2, const [
      LatLng(53.0, -7.41),
      LatLng(53.0, -7.39),
    ], worst: _current(ConditionType.clear));
    final far = _trail(3, const [LatLng(53.5, -8.0), LatLng(53.51, -8.0)]);
    await _pumpMap(tester, _FakeTrailApi([flooded, clear, far]));
    await tester.pump();
    await tester.pump();

    expect(_conditionMarkers, findsNothing);
    expect(
      find.descendant(
        of: find.byType(SitePin),
        matching: find.byType(ConditionCircle),
      ),
      findsOneWidget,
    );
    expect(find.text('Problem reported, by how bad'), findsOneWidget);
    expect(find.text('Reported closed'), findsNothing);

    expect(
      find.bySemanticsLabel('Trail 1, 1 route, Flooding, high'),
      findsOneWidget,
    );

    // The two pins overlap at this zoom, so the clear route's is chosen
    // directly.
    tester
        .widget<SitePinArea>(
          find.byWidgetPredicate(
            (w) => w is SitePinArea && w.site.id == 'trail-2',
          ),
        )
        .onTap();
    await tester.pumpAndSettle();

    // A clear route has no marker, and the selected one is described by its
    // card instead.
    expect(_conditionMarkers, findsOneWidget);
    final marker = tester
        .widgetList<MarkerLayer>(find.byType(MarkerLayer))
        .expand((layer) => layer.markers)
        .singleWhere((m) => m.child is ConditionMarker);
    expect(marker.point.latitude, closeTo(53.001, 0.0001));
    expect(marker.point.longitude, closeTo(-7.4, 0.0001));

    expect(
      tester.getSemantics(_conditionMarkers).label,
      'Trail 1: Flooding, high',
    );
    await tester.tap(_conditionMarkers);
    await tester.pumpAndSettle();

    expect(find.text('Trail 1'), findsOneWidget);
    expect(find.text('Flooding, high'), findsOneWidget);
    expect(find.text('+2 more'), findsOneWidget);
    // The selected route's card says it, so its marker goes.
    expect(_conditionMarkers, findsNothing);
  });

  testWidgets('a route reported closed by enough walkers is drawn dashed and '
      'its card says so; a single closure report is only a condition', (
    tester,
  ) async {
    final closure = _current(ConditionType.closure, severity: Severity.high);
    final closed = _trail(
      1,
      const [LatLng(53.0, -7.4), LatLng(53.2, -7.4)],
      worst: closure,
      closed: true,
    );
    final reported = _trail(2, const [
      LatLng(53.0, -7.6),
      LatLng(53.0, -7.2),
    ], worst: closure);
    await _pumpMap(tester, _FakeTrailApi([closed, reported]));
    await tester.pump();
    await tester.pump();

    final drawn = _drawnPolylines(tester);
    expect(
      drawn.singleWhere((p) => p.hitValue == closed).pattern.segments,
      isNotNull,
    );
    expect(
      drawn.singleWhere((p) => p.hitValue == reported).pattern.segments,
      null,
    );
    expect(find.text('Reported closed by 2+ walkers'), findsOneWidget);

    // Screen readers hear whether each closure is confirmed.
    expect(
      find.bySemanticsLabel('Trail 2, 1 route, Closure, closure not confirmed'),
      findsOneWidget,
    );
    await tester.tap(
      find.bySemanticsLabel('Trail 1, 1 route, Closure, reported closed'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reported closed'), findsOneWidget);
    expect(find.text('Closure'), findsOneWidget);
  });

  testWidgets(
    'failed refresh keeps the selection and last success until retry',
    (tester) async {
      const line = [LatLng(53, -7.4), LatLng(53.2, -7.4)];
      final api = _FakeTrailApi([_trail(1, line, closed: true)]);
      final shown = ValueNotifier(0);
      addTearDown(shown.dispose);
      var now = DateTime(2026, 12, 19, 9, 21);
      await _pumpMap(tester, api, shown: shown, now: () => now);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pumpAndSettle();
      expect(find.text('Trail 1'), findsOneWidget);
      api.offline = true;
      now = now.add(const Duration(days: 1));
      shown.value++;
      await tester.pumpAndSettle();
      final warning = find.textContaining('Last updated 19/12/2026 9:21');
      expect(warning, findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(RouteLegend)).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(ErrorBanner)).dy),
      );
      expect(find.text('Trail 1'), findsOneWidget);
      expect(_drawnPolylines(tester).first.pattern.segments, isNotNull);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(warning, findsOneWidget);
      api.offline = false;
      api.trails = [_trail(1, line)];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(warning, findsNothing);
      expect(find.text('Trail 1'), findsOneWidget);
      expect(api.detailRequests, [1, 1]);
    },
  );

  testWidgets('a late refresh cannot overwrite newer conditions', (
    tester,
  ) async {
    const line = [LatLng(53, -7.4), LatLng(53.2, -7.4)];
    final api = _FakeTrailApi([_trail(1, line)]);
    final shown = ValueNotifier(0);
    addTearDown(shown.dispose);
    await _pumpMap(tester, api, shown: shown);
    await tester.pumpAndSettle();
    final slow = Completer<List<Trail>>();
    api.pending = slow;
    shown.value++;
    api.pending = null;
    shown.value++;
    await tester.pumpAndSettle();
    slow.complete([]);
    await tester.pumpAndSettle();
    expect(_drawnPolylines(tester), isNotEmpty);
  });

  testWidgets('returning to the map shows conditions and pins reported in the '
      'meantime, keeping the selection', (tester) async {
    const line = [LatLng(53.0, -7.4), LatLng(53.2, -7.4)];
    final reports = <int, List<ConditionReport>>{1: []};
    final api = _FakeTrailApi([_trail(1, line)], reports: reports);
    final shown = ValueNotifier(0);
    addTearDown(shown.dispose);
    await _pumpMap(tester, api, shown: shown);
    await tester.pump();
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle();
    expect(find.text('No current conditions'), findsOneWidget);
    expect(_reportPins, findsNothing);

    api.trails = [
      _trail(
        1,
        line,
        worst: _current(ConditionType.mud, severity: Severity.low),
      ),
    ];
    reports[1] = [_located(41, 1, const LatLng(53.15, -7.4))];
    shown.value++;
    await tester.pumpAndSettle();

    expect(find.text('Trail 1'), findsOneWidget);
    expect(find.text('Mud, low'), findsOneWidget);
    expect(_reportPins, findsOneWidget);
  });

  testWidgets('the legend and retry stay accessible at double text size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final shown = ValueNotifier(0);
    addTearDown(shown.dispose);
    final api = _FakeTrailApi([
      _trail(
        1,
        const [LatLng(53, -7.4), LatLng(53.2, -7.4)],
        closed: true,
        worst: _current(ConditionType.closure),
      ),
    ]);
    await _pumpMap(tester, api, shown: shown);
    await tester.pumpAndSettle();
    final pin = tester.getSize(find.byType(SitePin));
    expect(pin.width, greaterThan(28));
    expect(pin.width, lessThanOrEqualTo(SitePinArea.size));
    for (final icon in [Icons.search, Icons.legend_toggle, Icons.my_location]) {
      expect(tester.getSize(find.byIcon(icon)).width, greaterThan(24));
    }
    final location = find.widgetWithIcon(IconButton, Icons.my_location);
    final credits = find.textContaining('OpenStreetMap contributors');
    expect(
      tester.getBottomLeft(location).dy,
      lessThan(tester.getTopLeft(credits).dy),
    );
    api.offline = true;
    shown.value++;
    await tester.pumpAndSettle();
    expect(find.text('Retry').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Map legend'));
    await tester.pumpAndSettle();
    expect(find.text('Reported closed by 2+ walkers'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    api.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(ErrorBanner), findsNothing);
  });
}
