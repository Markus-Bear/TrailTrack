import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/screens/search_screen.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/theme/app_theme.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_search.dart';
import '../helpers/large_text.dart';
import '../helpers/navigation_buttons.dart';

Future<void> _open(
  WidgetTester tester,
  TrailApi api, {
  LocationService? location,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        theme: AppTheme.light,
        home: SearchScreen(
          api: api,
          location:
              location ??
              FakeLocationService(const LocationFound(glenbarrowCarPark)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('nearby search shows no matches above the keyboard', (
    tester,
  ) async {
    await _open(tester, FakeSearchTrailApi(const []));
    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Waterfall/');
    tester.view.viewInsets = const FakeViewPadding(bottom: 990);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    final message = find.text('No trails found.');
    expect(tester.getBottomLeft(message).dy, lessThan(800 - 330));
    final advice = find.text('Try a wider radius.');
    expect(tester.getBottomLeft(advice).dy, lessThan(800 - 330));
  });

  testWidgets('lists trails A to Z with their worst condition', (tester) async {
    await _open(
      tester,
      FakeSearchTrailApi([
        searchResult(10, 'Glenbarrow - Eco Walk'),
        searchResult(9, 'Glenbarrow - Waterfall Loop'),
      ]),
    );

    expect(find.text('2 trails, A to Z'), findsOneWidget);
    expect(find.text('Mud, moderate'), findsOneWidget);
    expect(find.text('No current conditions'), findsOneWidget);
    expect(find.text('Moderate | 3.2 km'), findsNWidgets(2));
  });

  testWidgets('near me shows distances, radius choices and nearest first', (
    tester,
  ) async {
    final api = FakeSearchTrailApi([
      searchResult(9, 'Glenbarrow - Waterfall Loop', distanceKm: 0.08),
    ]);
    await _open(tester, api);

    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();

    expect(find.text('1 trail, nearest first'), findsOneWidget);
    expect(find.text('Moderate | 3.2 km | 0.1 km away'), findsOneWidget);
    expect(find.text('10 km'), findsOneWidget);

    await tester.tap(find.text('5 km'));
    await tester.pumpAndSettle();
    expect(api.searches.last.radiusKm, 5);
  });

  testWidgets('with location refused it explains and still searches by name', (
    tester,
  ) async {
    await _open(
      tester,
      FakeSearchTrailApi(),
      location: FakeLocationService(
        const LocationUnavailable('Location permission was not given.'),
      ),
    );

    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();

    expect(
      find.text('Location permission was not given. Searching by name only.'),
      findsOneWidget,
    );
    expect(find.text('Glenbarrow - Waterfall Loop'), findsOneWidget);
  });

  testWidgets('near me refused for good offers the phone settings', (
    tester,
  ) async {
    final location = FakeLocationService(
      const LocationUnavailable(
        "Allow location for TrailTrack in your phone's settings.",
        settingsNeeded: true,
      ),
    );
    await _open(tester, FakeSearchTrailApi(), location: location);

    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();

    expect(location.settingsOpened, 1);
  });

  testWidgets('no results near me suggests a wider radius', (tester) async {
    final api = FakeSearchTrailApi();
    await _open(tester, api);
    api.results = const [];

    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();

    expect(find.text('No trails found.'), findsOneWidget);
    expect(find.text('Try a wider radius.'), findsOneWidget);
  });

  testWidgets('a name that finds nothing suggests a shorter one', (
    tester,
  ) async {
    useLargeText(tester);
    final api = FakeSearchTrailApi();
    await _open(tester, api);
    api.results = const [];

    await tester.enterText(find.byType(TextField), 'Waterfal loop');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.text('Try a shorter name.'), findsOneWidget);
  });

  testWidgets('tapping a result opens its trail page', (tester) async {
    await _open(tester, FakeSearchTrailApi());

    await tester.tap(find.text('Glenbarrow - Waterfall Loop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Report condition'), findsOneWidget);
  });

  testWidgets('difficulty chips filter the search, also with near me', (
    tester,
  ) async {
    final api = FakeSearchTrailApi();
    await _open(tester, api);
    expect(find.byType(FilterChip), findsNWidgets(3));
    expect(find.text('Unknown'), findsNothing);

    await tester.tap(find.text('Easy'));
    await tester.tap(find.text('Challenging'));
    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();

    final chosen = {Difficulty.easy, Difficulty.challenging};
    expect(api.searches.last.difficulties, chosen);
    expect(api.searches.last.near, glenbarrowCarPark);
    expect(
      tester
          .widgetList<FilterChip>(find.byType(FilterChip))
          .map((chip) => chip.selected),
      [true, false, true],
    );

    await tester.tap(find.text('Easy'));
    await tester.tap(find.text('Challenging'));
    await tester.pumpAndSettle();
    expect(api.searches.last.difficulties, isEmpty);
  });

  testWidgets('no results with a difficulty chosen suggests choosing more', (
    tester,
  ) async {
    await _open(tester, FakeSearchTrailApi(const []));
    expect(find.text('No trails found.'), findsOneWidget);
    expect(find.textContaining('Try'), findsNothing);

    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    expect(find.text('Try more difficulties.'), findsOneWidget);

    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();
    expect(
      find.text('Try a wider radius or choose more difficulties.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Moderate'));
    await tester.tap(find.text('Challenging'));
    await tester.pumpAndSettle();
    expect(find.text('Try a wider radius.'), findsOneWidget);
  });

  testWidgets('a trail can be picked with a difficulty chosen', (tester) async {
    final api = FakeSearchTrailApi();
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = (await SearchScreen.pick(
              context,
              api: api,
              location: FakeLocationService(
                const LocationFound(glenbarrowCarPark),
              ),
            ))?.name,
            child: const Text('Pick'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Moderate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Glenbarrow - Waterfall Loop'));
    await tester.pumpAndSettle();

    expect(api.searches.last.difficulties, {Difficulty.moderate});
    expect(picked, 'Glenbarrow - Waterfall Loop');
  });

  testWidgets('a result says how many conditions its trail has besides the '
      'worst', (tester) async {
    useLargeText(tester);
    final api = FakeSearchTrailApi([
      searchResult(9, 'Glenbarrow - Waterfall Loop', moreConditions: 2),
    ]);
    await _open(tester, api);
    expect(find.text('Mud, moderate'), findsOneWidget);
    expect(find.text('+2 more'), findsOneWidget);

    api.results = [searchResult(9, 'Glenbarrow - Waterfall Loop')];
    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    expect(find.text('Mud, moderate'), findsOneWidget);
    expect(find.textContaining('more'), findsNothing);
  });

  testWidgets('a closure says whether enough walkers confirmed it', (
    tester,
  ) async {
    final api = FakeSearchTrailApi([
      searchResult(
        9,
        'Glenbarrow - Waterfall Loop',
        worst: ConditionType.closure,
      ),
    ]);
    await _open(tester, api);
    expect(find.text('Closure not confirmed'), findsOneWidget);
    expect(find.text('Reported closed'), findsNothing);

    api.results = [
      searchResult(
        9,
        'Glenbarrow - Waterfall Loop',
        worst: ConditionType.closure,
        closed: true,
      ),
    ];
    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    expect(find.text('Reported closed'), findsOneWidget);
    expect(find.text('Closure'), findsOneWidget);
  });

  testWidgets('the last trail is not behind the navigation buttons', (
    tester,
  ) async {
    await _open(
      tester,
      FakeSearchTrailApi([
        for (var i = 1; i <= 20; i++) searchResult(i, 'Trail $i'),
      ]),
    );
    await expectAboveNavigationButtons(
      tester,
      find.text('No current conditions').last,
    );
  });

  testWidgets('the search box can be cleared, which searches again at once', (
    tester,
  ) async {
    final api = FakeSearchTrailApi();
    await _open(tester, api);
    expect(find.byTooltip('Clear search'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Glen');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(api.searches.last.query, 'Glen');
    final searches = api.searches.length;

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(api.searches.length, searches + 1);
    expect(api.searches.last.query, '');
    expect(find.text('Glen'), findsNothing);
    expect(find.byTooltip('Clear search'), findsNothing);

    // The typing delay does not search a second time.
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(api.searches.length, searches + 1);
  });

  testWidgets('a button returns to the top of a long list', (tester) async {
    await _open(
      tester,
      FakeSearchTrailApi([
        for (var i = 1; i <= 40; i++) searchResult(i, 'Trail $i'),
      ]),
    );
    expect(find.byTooltip('Back to top'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsNothing);

    await tester.tap(find.byTooltip('Back to top'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(find.byTooltip('Back to top'), findsNothing);
  });

  testWidgets('coming back from a trail page or pulling the list down '
      'searches again', (tester) async {
    final api = FakeSearchTrailApi();
    await _open(tester, api);
    final searches = api.searches.length;

    await tester.tap(find.text('Glenbarrow - Waterfall Loop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(api.searches.length, searches + 1);

    await tester.fling(
      find.text('Glenbarrow - Waterfall Loop'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(api.searches.length, searches + 2);
  });
}
