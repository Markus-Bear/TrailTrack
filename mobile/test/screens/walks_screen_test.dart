import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/walk.dart';
import 'package:trailtrack/screens/walks_screen.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_search.dart';
import '../helpers/fake_walks.dart';

Future<void> _open(
  WidgetTester tester,
  FakeWalkApi api, {
  bool loggedIn = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: InMemorySessionStore(loggedIn ? testSession() : null),
  );
  await auth.restore();
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        home: WalksScreen(
          api: api,
          location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
        ),
      ),
      auth: auth,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a guest can browse walks with their trail, time and places', (
    tester,
  ) async {
    final walk = testWalk(1, 'Sunday loop', placesLeft: 4);
    await _open(tester, FakeWalkApi(upcoming: [walk]));

    expect(find.text('Sunday loop'), findsOneWidget);
    expect(find.text('Glenbarrow - Waterfall Loop'), findsOneWidget);
    expect(
      find.text(walkTime(walk.scheduledAt, DateTime.now())),
      findsOneWidget,
    );
    expect(find.text('8 going | 4 places left'), findsOneWidget);
    expect(find.text('Organised by Mary'), findsOneWidget);
  });

  testWidgets('coming back from a walk shows what changed meanwhile', (
    tester,
  ) async {
    final api = FakeWalkApi(upcoming: [testWalk(1, 'Sunday loop')]);
    await _open(tester, api, loggedIn: true);

    await tester.tap(find.text('Sunday loop'));
    await tester.pumpAndSettle();
    expect(find.text('Trailhead car park'), findsOneWidget);

    api.upcoming = [testWalk(1, 'Sunday loop', placesLeft: 2)];
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('8 going | 2 places left'), findsOneWidget);
  });

  testWidgets('Near me lists nearby walks with their distance', (tester) async {
    final api = FakeWalkApi(
      upcoming: [testWalk(1, 'Sunday loop', distanceKm: 1.2)],
    );
    await _open(tester, api);

    await tester.tap(find.text('Near me'));
    await tester.pumpAndSettle();

    expect(api.calls.last, startsWith('near'));
    expect(find.text('8 going | 1.2 km away'), findsOneWidget);
    expect(find.textContaining('within 25 km'), findsOneWidget);
  });

  testWidgets('a guest is asked to log in to see their own walks', (
    tester,
  ) async {
    await _open(tester, FakeWalkApi(mine: [testWalk(2, 'My loop')]));

    await tester.tap(find.text('Mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Log in'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'hiker@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'correct horse',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('My loop'), findsOneWidget);
  });

  testWidgets('own walks say the answer and when a walk is off', (
    tester,
  ) async {
    await _open(
      tester,
      FakeWalkApi(
        mine: [
          testWalk(1, 'Going', myRsvp: RsvpStatus.going),
          testWalk(
            2,
            'Off',
            myRsvp: RsvpStatus.interested,
            status: WalkStatus.cancelled,
          ),
          testWalk(
            3,
            'Removed walk',
            myRsvp: RsvpStatus.going,
            status: WalkStatus.removed,
          ),
          testWalk(
            4,
            'Yesterday',
            inTime: const Duration(days: -1),
            myRsvp: RsvpStatus.going,
            organisedByMe: true,
          ),
        ],
      ),
      loggedIn: true,
    );

    await tester.tap(find.text('Mine'));
    await tester.pumpAndSettle();

    // Only for the walk that is still on.
    expect(find.text('You are going'), findsOneWidget);
    expect(find.text('You are interested'), findsNothing);
    expect(find.text('Cancelled by the organiser'), findsOneWidget);
    expect(find.text('Removed by an administrator'), findsOneWidget);
    expect(find.text('Organised by Mary'), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text('Yesterday'), 200);
    expect(find.text('Organised by you'), findsOneWidget);
    expect(find.text('Already started'), findsOneWidget);
  });

  testWidgets('offline it says walks need a connection, with Retry', (
    tester,
  ) async {
    final api = FakeWalkApi(
      upcoming: [testWalk(1, 'Sunday loop')],
      error: const ApiException('unreachable'),
    );
    await _open(tester, api);
    expect(find.textContaining('need an internet connection'), findsOneWidget);

    api.error = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('need an internet connection'), findsNothing);
    expect(find.text('Sunday loop'), findsOneWidget);
  });

  testWidgets('an empty list says so and can be pulled down to refresh', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api);
    expect(find.text('No walks are planned yet.'), findsOneWidget);

    api.upcoming = [testWalk(1, 'Sunday loop')];
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Sunday loop'), findsOneWidget);
  });
}
