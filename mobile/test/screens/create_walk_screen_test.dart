import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/app_user.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/models/irish_time.dart';
import 'package:trailtrack/screens/walks_screen.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_search.dart';
import '../helpers/fake_walks.dart';

/// Opens the form from the Walks tab, as [session]'s user or, if it is null,
/// after logging in.
Future<void> _open(
  WidgetTester tester,
  FakeWalkApi api, {
  AuthSession? session,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: InMemorySessionStore(session),
  );
  await auth.restore();
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        home: WalksScreen(
          api: api,
          trailApi: FakeSearchTrailApi(),
          location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
        ),
      ),
      auth: auth,
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Create walk'));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

/// Chooses the trail, the 15th of next month at 10:00, a title and a meeting
/// point.
Future<void> _fillIn(WidgetTester tester) async {
  await _tap(tester, _field('Trail'));
  expect(find.text('Choose a trail'), findsWidgets);
  await _tap(tester, find.text('Glenbarrow - Waterfall Loop'));
  await tester.enterText(_field('Title'), 'Sunday loop');
  await tester.enterText(_field('Meeting point'), 'Glenbarrow car park');
  await _tap(tester, _field('Date'));
  // The picker is calendar only.
  expect(find.byTooltip('Switch to input'), findsNothing);
  await _tap(tester, find.byTooltip('Next month'));
  await _tap(tester, find.text('15'));
  await _tap(tester, find.text('OK'));
  await _tap(tester, _field('Irish time'));
  await _tap(tester, find.text('10:00').last);
}

Future<void> _submit(WidgetTester tester) =>
    _tap(tester, find.widgetWithText(FilledButton, 'Create walk'));

Future<void> _logIn(WidgetTester tester) async {
  await tester.enterText(_field('Email'), 'hiker@example.com');
  await tester.enterText(_field('Password'), 'correct horse');
  await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
}

void main() {
  for (final fails in [false, true]) {
    testWidgets(
      'walk fields stay locked until delayed ${fails ? "failure" : "success"}',
      (tester) async {
        final api = FakeWalkApi();
        await _open(tester, api, session: testSession());
        await _fillIn(tester);
        await tester.enterText(_field('Title'), 'Morning loop');
        await tester.pumpAndSettle();
        expect(tester.testTextInput.hasAnyClients, isTrue);
        api.hold = Completer();
        if (fails) api.refusal = const ApiException('No connection');
        final submit = find.widgetWithText(FilledButton, 'Create walk');
        await tester.tap(submit);
        await tester.pump();
        expect(tester.testTextInput.hasAnyClients, isFalse);
        final fields = tester.widgetList<TextFormField>(
          find.byType(TextFormField),
        );
        expect(fields, hasLength(7));
        expect(fields.every((field) => !field.enabled), isTrue);
        for (final label in ['Trail', 'Date', 'Irish time']) {
          await tester.tap(_field(label), warnIfMissed: false);
          await tester.pump();
        }
        expect(find.text('Choose a trail'), findsNothing);
        expect(find.byType(DatePickerDialog), findsNothing);
        expect(find.text('Start time (Irish time)'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(api.created.single.title, 'Morning loop');
        expect(find.text('Morning loop'), findsOneWidget);
        api.hold!.complete();
        await tester.pumpAndSettle();
        if (fails) {
          expect(find.text('Morning loop'), findsOneWidget);
          expect(
            tester
                .widgetList<TextFormField>(find.byType(TextFormField))
                .every((field) => field.enabled),
            isTrue,
          );
          api.refusal = null;
          await _submit(tester);
          expect(api.clientRefs, hasLength(2));
          expect(api.clientRefs.first, api.clientRefs.last);
        }
        expect(find.text('Walk created'), findsOneWidget);
        expect(find.text('When (Irish time)'), findsOneWidget);
      },
    );
  }

  testWidgets('a guest logs in, fills in the form and sees the new walk', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api);
    expect(find.text('Log in to organise a walk'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
    await _logIn(tester);
    expect(find.text('Shown to anyone with an account'), findsOneWidget);

    await _fillIn(tester);
    await tester.enterText(_field('Meeting point'), 'The car park');
    await tester.enterText(_field('Maximum number of people (optional)'), '12');
    await _submit(tester);

    final sent = api.created.single;
    final start = irishClock(sent.scheduledAt);
    expect((start.day, start.hour, start.minute), (15, 10, 0));
    expect(sent.trailId, 9);
    expect(sent.title, 'Sunday loop');
    expect(sent.meetingPoint, 'The car park');
    expect(sent.maxAttendees, 12);
    expect(find.text('Walk created'), findsOneWidget);
    expect(find.text('When (Irish time)'), findsOneWidget);
  });

  testWidgets('missing fields and a limit of one are pointed out', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api, session: testSession());
    await tester.enterText(_field('Maximum number of people (optional)'), '1');
    await _submit(tester);

    for (final message in [
      'Choose a trail',
      'Title is required',
      'Choose a date',
      'Choose a time',
      'Meeting point is required',
      'A walk needs room for at least 2 people',
    ]) {
      expect(find.text(message), findsOneWidget);
    }
    expect(api.created, isEmpty);

    await _fillIn(tester);
    expect(find.text('Choose a trail'), findsNothing);
    expect(find.text('Choose a date'), findsNothing);
    expect(find.text('Choose a time'), findsNothing);
  });

  testWidgets('the start time is chosen from a list opened where it was', (
    tester,
  ) async {
    final api = FakeWalkApi();
    await _open(tester, api, session: testSession());
    await _fillIn(tester);

    await _tap(tester, _field('Irish time'));
    expect(find.text('09:45'), findsOneWidget);
    await _tap(tester, find.text('11:00'));
    await _tap(tester, _field('Irish time'));
    expect(find.text('10:45'), findsOneWidget);
    await _tap(tester, find.text('11:45'));
    await _submit(tester);

    final start = irishClock(api.created.single.scheduledAt);
    expect((start.hour, start.minute), (11, 45));
  });

  testWidgets('a rejected field can be corrected and sent again', (
    tester,
  ) async {
    final api = FakeWalkApi()
      ..refusal = const ApiException(
        'Some fields are invalid',
        statusCode: 400,
        fieldErrors: {'title': 'Title is not allowed'},
      );
    await _open(tester, api, session: testSession());
    await _fillIn(tester);
    await _submit(tester);
    expect(find.text('Title is not allowed'), findsOneWidget);

    api.refusal = null;
    await tester.enterText(_field('Title'), 'Saturday loop');
    await tester.pump();
    expect(find.text('Title is not allowed'), findsNothing);
    await _submit(tester);
    expect(find.text('Walk created'), findsOneWidget);
  });

  testWidgets('changes made after a lost reply are said to be missing', (
    tester,
  ) async {
    final api = FakeWalkApi(detail: {'title': 'Sunday loop'})
      ..refusal = const ApiException('unreachable');
    await _open(tester, api, session: testSession());
    await _fillIn(tester);
    await _submit(tester);
    expect(find.textContaining('will not make a second one'), findsOneWidget);

    api.refusal = null;
    await tester.enterText(_field('Title'), 'Saturday loop');
    await _submit(tester);
    expect(find.textContaining('before your last changes'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    expect(find.textContaining('before your last changes'), findsOneWidget);
    expect(find.text('Walk created'), findsNothing);
  });

  testWidgets('a successful status without a walk keeps the exit warning', (
    tester,
  ) async {
    final api = FakeWalkApi()
      ..refusal = const ApiException('Unreadable', statusCode: 200);
    await _open(tester, api, session: testSession());
    await _fillIn(tester);
    await _submit(tester);
    expect(
      find.textContaining('may already have been created'),
      findsOneWidget,
    );
    await _tap(tester, find.byType(BackButton));
    expect(find.text('This walk may exist already'), findsOneWidget);
    await _tap(tester, find.text('Stay'));
    expect(find.text('Sunday loop'), findsOneWidget);
    api.refusal = null;
    await _submit(tester);
    expect(api.clientRefs.toSet(), hasLength(1));
    expect(find.text('Walk created'), findsOneWidget);
  });

  testWidgets('leaving after a lost reply warns and reloads the list', (
    tester,
  ) async {
    final api = FakeWalkApi()..refusal = const ApiException('unreachable');
    await _open(tester, api, session: testSession());
    await _fillIn(tester);
    await _submit(tester);

    await _tap(tester, find.byType(BackButton));
    expect(find.text('This walk may exist already'), findsOneWidget);
    await _tap(tester, find.text('Stay'));
    expect(find.text('Sunday loop'), findsOneWidget);

    api.upcoming = [testWalk(1, 'Sunday loop, stored')];
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('Leave'));
    expect(find.text('Sunday loop, stored'), findsOneWidget);
  });

  testWidgets('going back only asks if something was filled in', (
    tester,
  ) async {
    await _open(tester, FakeWalkApi(), session: testSession());
    await _tap(tester, find.byType(BackButton));
    expect(find.text('Community walks'), findsOneWidget);

    await _tap(tester, find.text('Create walk'));
    await tester.enterText(_field('Title'), 'Sunday loop');
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('Keep editing'));
    expect(find.text('Sunday loop'), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('Discard'));
    expect(find.text('Community walks'), findsOneWidget);
  });

  testWidgets('a walk removed meanwhile is not said to be created', (
    tester,
  ) async {
    await _open(
      tester,
      FakeWalkApi(detail: {'status': 'REMOVED', 'title': 'Removed walk'}),
      session: testSession(),
    );
    await _fillIn(tester);
    await _submit(tester);

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Removed by an administrator'), findsOneWidget);
  });

  testWidgets('after an expired login the same user finds the form as it was', (
    tester,
  ) async {
    final api = FakeWalkApi()
      ..refusal = const ApiException('expired', statusCode: 401);
    await _open(tester, api, session: testSession());
    await _fillIn(tester);
    await _submit(tester);

    api.refusal = null;
    await _tap(tester, find.text('Log in'));
    await _logIn(tester);
    expect(find.text('Sunday loop'), findsOneWidget);
    await _submit(tester);
    expect(find.text('Walk created'), findsOneWidget);
  });

  testWidgets('the form closes if somebody else logs in', (tester) async {
    final api = FakeWalkApi()
      ..refusal = const ApiException('expired', statusCode: 401);
    await _open(
      tester,
      api,
      session: AuthSession(
        accessToken: 'other-token',
        expiresAt: DateTime.now().add(const Duration(days: 7)),
        user: const AppUser(
          id: 6,
          displayName: 'Tom',
          email: 'tom@example.com',
          role: 'HIKER',
        ),
      ),
    );
    await _fillIn(tester);
    await _submit(tester);

    await _tap(tester, find.text('Log in'));
    await _logIn(tester);
    expect(find.text('Community walks'), findsOneWidget);
    expect(find.textContaining('another account'), findsOneWidget);
  });
}
