import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/trail_search_result.dart';
import 'package:trailtrack/screens/home_screen.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_search.dart';
import '../helpers/fake_walks.dart';

/// Counts how often the map loads its trails and records each search.
class _CountingTrailApi extends TrailApi {
  int mapLoads = 0;
  final queries = <String?>[];
  bool closed = false;

  @override
  Future<List<Trail>> fetchTrails() async {
    mapLoads++;
    return [
      Trail(
        id: 1,
        name: 'Loop',
        difficulty: Difficulty.easy,
        lengthKm: 1,
        lines: const [
          [LatLng(53, -7), LatLng(53.1, -7)],
        ],
      ),
    ];
  }

  @override
  Future<List<TrailSearchResult>> searchTrails({
    String? query,
    Set<Difficulty> difficulties = const {},
    LatLng? near,
    double? radiusKm,
  }) async {
    queries.add(query);
    return [
      searchResult(
        9,
        'Glenbarrow - Waterfall Loop',
        worst: ConditionType.closure,
        closed: closed,
      ),
      for (var i = 10; i < 30; i++) searchResult(i, 'Trail $i'),
    ];
  }
}

Future<_CountingTrailApi> _open(
  WidgetTester tester, {
  AuthViewModel? auth,
  FakeWalkApi? walks,
}) async {
  final api = _CountingTrailApi();
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        home: HomeScreen(
          api: api,
          walkApi: walks ?? FakeWalkApi(),
          location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
        ),
      ),
      auth: auth,
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Finder _tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  testWidgets('a failed logout stays on Profile with a retry button', (
    tester,
  ) async {
    final store = FailingSessionStore(testSession())..failClear = true;
    final auth = AuthViewModel(api: FakeAuthApi(), store: store);
    await auth.restore();
    await _open(tester, auth: auth);
    await tester.tap(_tab('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Markus'), findsNothing);
    expect(find.textContaining('Log out incomplete'), findsOneWidget);
    store.failClear = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Log out incomplete'), findsNothing);
    expect(store.saved, isNull);
  });

  testWidgets(
    'resume refreshes only the visible map and returning refreshes it',
    (tester) async {
      final api = await _open(tester);
      expect(find.byTooltip('Show my location'), findsOneWidget);

      Future<void> resume() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
      }

      await resume();
      expect(api.mapLoads, 2);
      await tester.tap(_tab('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Glenbarrow - Waterfall Loop'), findsOneWidget);

      await resume();
      expect(api.mapLoads, 2);
      await tester.tap(_tab('Map'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Show my location'), findsOneWidget);
      expect(api.mapLoads, 3);
    },
  );

  testWidgets('walks are loaded when the Walks tab is first opened', (
    tester,
  ) async {
    final walks = FakeWalkApi(upcoming: [testWalk(1, 'Sunday loop')]);
    await _open(tester, walks: walks);
    expect(walks.calls, isEmpty);

    await tester.tap(_tab('Walks'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday loop'), findsOneWidget);

    await tester.tap(_tab('Map'));
    await tester.pumpAndSettle();
    await tester.tap(_tab('Walks'));
    await tester.pumpAndSettle();
    expect(walks.calls, ['upcoming']);
  });

  testWidgets('the map search button opens the Search tab', (tester) async {
    await _open(tester);

    await tester.tap(find.byTooltip('Search trails'));
    await tester.pumpAndSettle();

    expect(find.text('Search by name'), findsOneWidget);
  });

  testWidgets('coming back to Search repeats the same search with the '
      'current conditions', (tester) async {
    final api = await _open(tester);
    await tester.tap(_tab('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'glen');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Closure not confirmed'), findsOneWidget);

    await tester.tap(_tab('Map'));
    await tester.pumpAndSettle();
    final searches = api.queries.length;
    api.closed = true;
    await tester.tap(_tab('Search'));
    await tester.pumpAndSettle();

    expect(api.queries.length, searches + 1);
    expect(api.queries.last, 'glen');
    expect(find.text('Reported closed'), findsOneWidget);
    expect(find.text('Closure not confirmed'), findsNothing);
  });

  testWidgets('tapping the open Search tab again returns to the top, but '
      'coming back to it does not', (tester) async {
    await _open(tester);
    await tester.tap(_tab('Search'));
    await tester.pumpAndSettle();
    final box = find.byType(TextField).hitTestable();
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(box, findsNothing);

    await tester.tap(_tab('Map'));
    await tester.pumpAndSettle();
    await tester.tap(_tab('Search'));
    await tester.pumpAndSettle();
    expect(box, findsNothing);

    await tester.tap(_tab('Search'));
    await tester.pumpAndSettle();
    expect(box, findsOneWidget);
  });

  testWidgets('a guest profile offers to log in or create an account', (
    tester,
  ) async {
    await _open(tester);

    await tester.tap(_tab('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('You are browsing as a guest'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Continue as guest'), findsOneWidget);
  });

  testWidgets(
    'a logged-in profile shows the account, and Log out returns to the map',
    (tester) async {
      final store = InMemorySessionStore(testSession());
      final auth = AuthViewModel(api: FakeAuthApi(), store: store);
      await auth.restore();
      await _open(tester, auth: auth);

      await tester.tap(_tab('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Markus'), findsOneWidget);
      expect(find.text('hiker@example.com'), findsOneWidget);

      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();

      expect(auth.isLoggedIn, isFalse);
      expect(store.saved, isNull);
      expect(find.byTooltip('Show my location'), findsOneWidget);

      await tester.tap(_tab('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('You are browsing as a guest'), findsOneWidget);
    },
  );
}
