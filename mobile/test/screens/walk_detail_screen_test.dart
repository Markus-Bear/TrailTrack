import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/walk.dart';
import 'package:trailtrack/screens/walk_detail_screen.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/theme/app_theme.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_trail_detail.dart';
import '../helpers/fake_walks.dart';
import '../helpers/large_text.dart';
import '../helpers/navigation_buttons.dart';

Future<void> _open(
  WidgetTester tester,
  FakeWalkApi api, {
  bool loggedIn = true,
}) async {
  // Tall enough for the whole page, so that nothing has to be scrolled to.
  tester.view.physicalSize = const Size(1080, 3600);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: InMemorySessionStore(loggedIn ? testSession() : null),
  );
  await auth.restore();
  final screen = WalkDetailScreen(
    walkId: 1,
    api: api,
    trailApi: FakeDetailTrailApi(),
  );
  await tester.pumpWidget(
    withAuth(
      MaterialApp(theme: AppTheme.light, home: screen),
      auth: auth,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fillIn(WidgetTester tester, Map<String, String> fields) async {
  for (final MapEntry(key: label, value: text) in fields.entries) {
    await tester.enterText(find.widgetWithText(TextFormField, label), text);
  }
}

void main() {
  const people = [
    Attendee(name: 'Mary', status: RsvpStatus.going, organiser: true),
    Attendee(name: 'Tom', status: RsvpStatus.interested),
  ];

  testWidgets('it shows the walk and links to its trail', (tester) async {
    await _open(tester, FakeWalkApi());
    for (final shown in [
      'Sunday loop',
      'Trailhead car park',
      'Mary',
      'An easy loop at a chatty pace.',
      '8 going, 3 interested',
    ]) {
      expect(find.text(shown), findsOneWidget);
    }

    await _tap(tester, find.text('View trail'));
    expect(find.text('Current conditions'), findsOneWidget);
  });

  testWidgets('a guest who answers logs in first and is then going', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api, loggedIn: false);
    expect(find.text('Trailhead car park'), findsNothing);
    expect(find.text('Shown when you are logged in'), findsOneWidget);

    await _tap(tester, find.text('Going'));
    expect(find.text('Log in to join walks'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
    await _fillIn(tester, {
      'Email': 'hiker@example.com',
      'Password': 'correct horse',
    });
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));

    expect(api.calls, contains('respond GOING'));
    expect(find.text('Trailhead car park'), findsOneWidget);
    expect(find.text('Leave walk'), findsOneWidget);
  });

  testWidgets('a guest who creates an account to answer is then going', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api, loggedIn: false);

    await _tap(tester, find.text('Going'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
    await _tap(tester, find.text('Create account'));
    await _fillIn(tester, {
      'Display name': 'Markus',
      'Email': 'hiker@example.com',
      'Password': 'correct horse',
    });
    await _tap(tester, find.widgetWithText(FilledButton, 'Create account'));

    expect(api.calls, contains('respond GOING'));
    expect(find.text('Leave walk'), findsOneWidget);
  });

  testWidgets('a guest who turns out to be the organiser sends no answer', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api, loggedIn: false);
    await _tap(tester, find.text('Interested'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
    api.detail = {'organisedByMe': true, 'myRsvp': 'GOING'};
    await _fillIn(tester, {
      'Email': 'hiker@example.com',
      'Password': 'correct horse',
    });
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));

    expect(api.calls, isNot(contains('respond INTERESTED')));
    expect(find.text('Cancel walk'), findsOneWidget);
  });

  testWidgets('giving up one of a limited number of places is confirmed', (
    tester,
  ) async {
    final api = FakeWalkApi(detail: {'placesLeft': 2, 'myRsvp': 'GOING'});
    await _open(tester, api);

    await _tap(tester, find.text('Interested'));
    await _tap(tester, find.text('Keep my place'));
    await _tap(tester, find.text('Leave walk'));
    await _tap(tester, find.text('Keep my place'));
    expect(api.calls, ['walk signed-token', 'attendees']);

    await _tap(tester, find.text('Interested'));
    await _tap(tester, find.text('Give it up'));
    expect(api.calls, contains('respond INTERESTED'));
  });

  testWidgets('a removed walk hides its organiser and who answered', (
    tester,
  ) async {
    final api = FakeWalkApi(
      detail: {'status': 'REMOVED', 'organiserName': '?', 'myRsvp': 'GOING'},
    );
    await _open(tester, api);

    expect(find.text('Removed by an administrator'), findsOneWidget);
    expect(find.text('Organiser'), findsNothing);
    expect(find.text('Who answered'), findsNothing);
  });

  testWidgets('who is coming shows only while the user is going', (
    tester,
  ) async {
    await _open(tester, FakeWalkApi(people: people));
    expect(find.textContaining('can see the names'), findsOneWidget);

    await _tap(tester, find.text('Going'));
    expect(find.text('Who is coming'), findsOneWidget);
    expect(find.text('Tom'), findsOneWidget);

    await _tap(tester, find.text('Leave walk'));
    expect(find.text('Tom'), findsNothing);
  });

  testWidgets('a full walk only takes people who are interested', (
    tester,
  ) async {
    final api = FakeWalkApi(detail: {'placesLeft': 0});
    await _open(tester, api);

    await _tap(tester, find.text('Going'));
    expect(api.calls, isNot(contains('respond GOING')));
    await _tap(tester, find.text('Interested'));
    expect(api.calls, contains('respond INTERESTED'));
  });

  testWidgets('a refused answer says why', (tester) async {
    final api = FakeWalkApi()
      ..refusal = const ApiException('This walk is full', statusCode: 409);
    await _open(tester, api);

    await _tap(tester, find.text('Going'));
    expect(find.text('This walk is full'), findsOneWidget);
  });

  testWidgets('the organiser cancels after confirming', (tester) async {
    final api = FakeWalkApi(detail: {'organisedByMe': true, 'myRsvp': 'GOING'});
    await _open(tester, api);
    expect(find.text('Interested'), findsNothing);

    await _tap(tester, find.text('Cancel walk'));
    await _tap(tester, find.text('Keep it'));
    expect(api.calls, isNot(contains('cancel')));

    await _tap(tester, find.text('Cancel walk'));
    await _tap(tester, find.widgetWithText(TextButton, 'Cancel walk'));
    expect(find.text('Cancelled by the organiser'), findsOneWidget);
    expect(find.text('Cancel walk'), findsNothing);
    expect(find.text('Who answered'), findsOneWidget);
  });

  testWidgets('the tiles say how many places are left, or only who is coming', (
    tester,
  ) async {
    useLargeText(tester);
    Future<void> expectTile(
      Map<String, Object?> changes,
      String label,
      String value,
    ) async {
      await tester.pumpWidget(const SizedBox());
      await _open(tester, FakeWalkApi(detail: changes));
      expect(find.text(label), findsOneWidget);
      expect(find.text(value), findsOneWidget);
    }

    const people = '8 going, 3 interested';
    await expectTile({'placesLeft': 4}, people, '4 places left');
    await expectTile({'placesLeft': 0}, people, 'Full');
    await expectTile({}, 'People', people);
    await expectTile(
      {'placesLeft': 4, 'status': 'CANCELLED'},
      'People',
      people,
    );
  });

  testWidgets('the last person is not behind the navigation buttons', (
    tester,
  ) async {
    await _open(
      tester,
      FakeWalkApi(
        detail: {'myRsvp': 'GOING'},
        people: [
          for (var i = 1; i <= 30; i++)
            Attendee(name: 'Walker $i', status: RsvpStatus.going),
        ],
      ),
    );
    await expectAboveNavigationButtons(tester, find.text('Walker 30'));
  });

  testWidgets(
    'the trail action fits beside long walk details at large text sizes',
    (tester) async {
      await _open(tester, FakeWalkApi());
      tester.view.physicalSize = const Size(960, 3600);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.text('View trail'), findsOneWidget);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('View trail'), 200);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextButton, 'View trail').hitTestable(),
        findsOneWidget,
      );
    },
  );
}
