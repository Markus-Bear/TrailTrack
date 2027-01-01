import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/app_user.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/screens/report_screen.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/location_service.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/theme/app_theme.dart';
import 'package:trailtrack/widgets/keyboard_dismissal.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_report_api.dart';
import '../helpers/fake_search.dart';
import '../helpers/fake_trail_detail.dart';
import '../helpers/large_text.dart';

/// Opens the form on top of a home page and returns what it closed with.
Future<List<ConditionReport?>> _open(
  WidgetTester tester,
  ReportApi api, {
  LocationService? location,
  TrailApi? trailApi,
  AuthSession? session,
}) async {
  // A phone-sized screen (360 x 800), so the whole form fits as on a device.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final results = <ConditionReport?>[];
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: InMemorySessionStore(session ?? testSession()),
  );
  await auth.restore();
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        theme: AppTheme.light,
        builder: (_, child) => KeyboardDismissal(child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => results.add(
                await Navigator.of(context).push<ConditionReport>(
                  MaterialPageRoute(
                    builder: (_) => ReportScreen(
                      trailId: 9,
                      trailName: 'Glenbarrow - Waterfall Loop',
                      api: api,
                      locationService: location,
                      trailApi: trailApi ?? FakeDetailTrailApi(),
                    ),
                  ),
                ),
              ),
              child: const Text('Home'),
            ),
          ),
        ),
      ),
      auth: auth,
    ),
  );
  await tester.tap(find.text('Home'));
  await tester.pumpAndSettle();
  return results;
}

/// Taps Log in on the form and logs in as the test hiker.
Future<void> _logInAgain(WidgetTester tester) async {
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
}

/// Scrolls to some text and taps it.
Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// Taps Use my location and confirms the spot on the trail map.
Future<void> _useMyLocation(WidgetTester tester) async {
  await _tap(tester, 'Use my location');
  await _tap(tester, 'Use this spot');
}

/// The car park moved onto [testRoute], which runs east to west at 53.1225.
Matcher get _onTheTrail => isA<LatLng>()
    .having((p) => p.latitude, 'latitude', closeTo(53.1225, 1e-9))
    .having((p) => p.longitude, 'longitude', closeTo(-7.45026, 1e-9));

/// Fills in a problem and how bad it is, and where it is unless told not to.
Future<void> _fillIn(
  WidgetTester tester, {
  String type = 'Mud',
  bool wholeTrail = true,
}) async {
  await _tap(tester, type);
  await _tap(tester, 'Moderate');
  if (wholeTrail) await _tap(tester, 'Whole trail or not sure');
}

bool _canSubmit(WidgetTester tester) =>
    tester.widget<FilledButton>(_submit).onPressed != null;

Finder get _submit => find.widgetWithText(FilledButton, 'Submit report');

void main() {
  testWidgets('the note keyboard closes without losing the report', (
    tester,
  ) async {
    final api = FakeReportApi();
    await _open(tester, api);
    await _tap(tester, 'Clear');
    final note = find.byType(TextField);
    for (final dismiss in [
      () => tester.tap(find.text('Report condition')),
      () => tester.drag(find.text('Clear'), const Offset(0, -80)),
      () => tester.testTextInput.receiveAction(TextInputAction.done),
    ]) {
      await tester.enterText(note, 'Dry path');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await dismiss();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('Dry path'), findsOneWidget);
      expect(_submit.hitTestable(), findsOneWidget);
      expect(api.sent, isEmpty);
    }
  });

  testWidgets('the initial note field fits above the fixed footer', (
    tester,
  ) async {
    await _open(tester, FakeReportApi());
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.padding = const FakeViewPadding(top: 141, bottom: 102);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    final bottom = tester.getBottomLeft(find.byType(TextField)).dy;
    final footer = tester.getTopLeft(find.textContaining('Still needed')).dy;
    expect(bottom, lessThanOrEqualTo(footer));
  });

  testWidgets('a broken creation reply keeps the report and its reference', (
    tester,
  ) async {
    final sent = <Object?>[];
    final api = ReportApi(
      client: MockClient((request) async {
        sent.add(jsonDecode(request.body));
        if (sent.length == 1) return http.Response('{}', 201);
        return http.Response(
          jsonEncode({
            'id': 42,
            'conditionType': 'MUD',
            'severity': 'MODERATE',
            'note': 'Footbridge',
            'reportedAt': '2026-12-20T12:00:00Z',
          }),
          200,
        );
      }),
    );
    final results = await _open(tester, api);
    await _fillIn(tester);
    await tester.enterText(find.byType(TextField), 'Footbridge');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('may already have been saved'), findsOneWidget);
    expect(_canSubmit(tester), isTrue);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('This report may exist already'), findsOneWidget);
    await _tap(tester, 'Stay');
    expect(find.text('Footbridge'), findsOneWidget);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(sent, hasLength(2));
    expect(sent.first, sent.last);
    expect(results.single?.id, 42);
  });

  testWidgets(
    'a pending report locks the note, choices and pin until failure',
    (tester) async {
      final api = FakeReportApi(
        errors: [const ApiException('Down', statusCode: 503)],
      )..hold = Completer();
      final results = await _open(
        tester,
        api,
        location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
      );
      await _fillIn(tester, wholeTrail: false);
      await _useMyLocation(tester);
      final note = find.byType(TextField);
      await tester.enterText(note, 'Wet ground');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.hasAnyClients, isTrue);
      await tester.tap(_submit);
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isFalse);
      expect(tester.widget<TextField>(note).enabled, isFalse);
      for (final label in ['Change', 'Remove']) {
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, label))
              .onPressed,
          isNull,
        );
      }
      for (final label in ['Clear', 'High', 'Change', 'Remove']) {
        await tester.ensureVisible(find.text(label));
        await tester.pump();
        await tester.tap(find.text(label), warnIfMissed: false);
        await tester.pump();
      }
      expect(find.text('Location added'), findsOneWidget);
      expect(api.sent, hasLength(1));
      expect(results, isEmpty);
      api.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Wet ground'), findsOneWidget);
      expect(tester.widget<TextField>(note).enabled, isTrue);
      await tester.tap(_submit);
      await tester.pumpAndSettle();
      expect(api.sent.last, api.sent.first);
      expect(api.sent, hasLength(2));
      expect(results.single?.id, 50);
    },
  );

  testWidgets('a delayed success closes only the report form', (tester) async {
    final api = FakeReportApi()..hold = Completer();
    final results = await _open(tester, api);
    await _fillIn(tester);
    await tester.tap(_submit);
    await tester.pump();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Change'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Change'), warnIfMissed: false);
    await tester.pump();
    expect(find.text('Pick on the map'), findsNothing);
    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(results.single?.id, 50);
    expect(api.sent, hasLength(1));
  });

  testWidgets('Remove takes the location off, and where it is has to be '
      'answered again', (tester) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
    );

    await _fillIn(tester, wholeTrail: false);
    await _useMyLocation(tester);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Location added'), findsNothing);
    expect(_canSubmit(tester), isFalse);

    await _tap(tester, 'Whole trail or not sure');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], isNull);
  });

  testWidgets('Pick on the map adds the point tapped on the trail', (
    tester,
  ) async {
    final api = FakeReportApi();
    await _open(tester, api, trailApi: FakeDetailTrailApi());

    await _fillIn(tester, wholeTrail: false);
    await tester.ensureVisible(find.text('Pick on the map'));
    await tester.tap(find.text('Pick on the map'));
    await tester.pumpAndSettle();
    expect(find.text('Use this spot'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Use this spot'),
          )
          .onPressed,
      isNull,
    );

    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.text('Use this spot'));
    await tester.pumpAndSettle();
    expect(find.text('Location added'), findsOneWidget);

    // Change opens the map close up on the chosen spot.
    await tester.ensureVisible(find.text('Change'));
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    final reopened = tester.widget<FlutterMap>(find.byType(FlutterMap)).options;
    expect(reopened.initialCameraFit, isNull);
    expect(reopened.initialCenter.latitude, closeTo(53.1225, 0.002));
    await tester.tap(find.text('Use this spot'));
    await tester.pumpAndSettle();

    await tester.tap(_submit);
    await tester.pumpAndSettle();
    final sent = api.sent.single['location'] as LatLng;
    expect(sent.latitude, closeTo(53.1225, 0.002));
    expect(sent.longitude, closeTo(-7.45, 0.002));
  });

  testWidgets(
    'shows a tile for every condition and starts with nothing chosen',
    (tester) async {
      await _open(tester, FakeReportApi());

      for (final type in ConditionType.values) {
        expect(find.text(type.label), findsOneWidget);
      }
      expect(tester.widget<FilledButton>(_submit).onPressed, isNull);
      expect(find.text('How bad is it?'), findsNothing);
    },
  );

  testWidgets('says what is still needed until Submit is on', (tester) async {
    await _open(tester, FakeReportApi());
    expect(
      find.text('Still needed: what you found and where it is'),
      findsOneWidget,
    );

    await _tap(tester, 'Other');
    expect(
      find.text('Still needed: how bad it is, where it is and a note'),
      findsOneWidget,
    );
    await _tap(tester, 'Low');
    await _tap(tester, 'Whole trail or not sure');
    expect(find.text('Shown without a pin'), findsOneWidget);
    expect(find.text('Still needed: a note'), findsOneWidget);
    expect(_canSubmit(tester), isFalse);

    await tester.enterText(find.byType(TextField), 'Broken stile');
    await tester.pump();
    expect(find.textContaining('Still needed'), findsNothing);
    expect(_canSubmit(tester), isTrue);

    await _tap(tester, 'Change');
    expect(find.text('Still needed: where it is'), findsOneWidget);
  });

  testWidgets('the chosen severity says what it means', (tester) async {
    await _open(tester, FakeReportApi());
    await _tap(tester, 'Mud');
    expect(find.text('Slow going or wet feet'), findsNothing);

    await _tap(tester, 'Moderate');
    expect(find.text('Slow going or wet feet'), findsOneWidget);
    await _tap(tester, 'High');
    expect(find.text('Dangerous or not passable'), findsOneWidget);
    expect(find.text('Slow going or wet feet'), findsNothing);
    await _tap(tester, 'Low');
    expect(find.text('Passable, take care'), findsOneWidget);
  });

  testWidgets('Clear says what it does and asks neither how bad nor '
      'where', (tester) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
    );
    await _fillIn(tester, wholeTrail: false);
    await _useMyLocation(tester);

    await _tap(tester, 'Clear');
    expect(find.textContaining('the whole trail is fine'), findsOneWidget);
    expect(find.text('How bad is it?'), findsNothing);
    expect(find.text('Where is it?'), findsNothing);
    expect(find.text('Location added'), findsNothing);
    expect(
      find.text('For example, the flooding has gone down'),
      findsOneWidget,
    );
    expect(_canSubmit(tester), isTrue);

    await _tap(tester, 'Mud');
    expect(find.textContaining('the whole trail is fine'), findsNothing);
    expect(find.text('Location added'), findsOneWidget);

    await _tap(tester, 'Clear');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], isNull);
  });

  testWidgets('a quick report is three taps, then Submit', (tester) async {
    final api = FakeReportApi();
    final results = await _open(tester, api);

    await _fillIn(tester, type: 'Fallen tree');
    await tester.tap(_submit);
    await tester.pumpAndSettle();

    expect(api.sent.single['conditionType'], ConditionType.fallenTree);
    expect(api.sent.single['severity'], Severity.moderate);
    expect(api.sent.single['location'], isNull);
    expect(results.single?.id, 50);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets(
    'after a server error the form stays open and can be sent again',
    (tester) async {
      final api = FakeReportApi(
        errors: [
          const ApiException(
            'The report could not be sent. Please try again.',
            statusCode: 503,
          ),
        ],
      );
      await _open(tester, api);

      await _fillIn(tester);
      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(
        find.text('The report could not be sent. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Report condition'), findsOneWidget);

      await tester.tap(_submit);
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    },
  );

  testWidgets('after an expired login the user logs in again and sends the '
      'report they filled in', (tester) async {
    final api = FakeReportApi(
      errors: [
        const ApiException(
          'Your login has expired. Please log in again.',
          statusCode: 401,
        ),
      ],
    );
    final results = await _open(tester, api);

    await _fillIn(tester, type: 'Flooding');
    await tester.enterText(find.byType(TextField), 'Stepping stones covered');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(
      find.text('Your login has expired. Please log in again.'),
      findsOneWidget,
    );

    await _logInAgain(tester);

    expect(find.text('Stepping stones covered'), findsOneWidget);
    expect(find.textContaining('login has expired'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Log in'), findsNothing);

    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(results.single?.conditionType, ConditionType.flooding);
    expect(api.sent.last['note'], 'Stepping stones covered');
    expect(api.sent.last['clientRef'], api.sent.first['clientRef']);
  });

  testWidgets('the form closes if somebody else logs in', (tester) async {
    final api = FakeReportApi(
      errors: [const ApiException('expired', statusCode: 401)],
    );
    final results = await _open(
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
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    await _logInAgain(tester);

    expect(find.text('Home'), findsOneWidget);
    expect(find.textContaining('another account'), findsOneWidget);
    expect(results.single, isNull);
    expect(api.sent, hasLength(1));
  });

  testWidgets('Back does nothing while the report is being sent', (
    tester,
  ) async {
    final api = FakeReportApi()..hold = Completer();
    final results = await _open(tester, api);

    await _fillIn(tester);
    await tester.tap(_submit);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Report condition'), findsOneWidget);

    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(results.single?.id, 50);
  });

  testWidgets('Back asks before a filled-in report is lost', (tester) async {
    final results = await _open(tester, FakeReportApi());
    await _tap(tester, 'Mud');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('How bad is it?'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(results.single, isNull);
  });

  testWidgets('Back says that a report without an answer may exist', (
    tester,
  ) async {
    await _open(
      tester,
      FakeReportApi(
        errors: [
          const ApiException(
            'The report could not be sent. Please try again.',
            statusCode: 503,
          ),
        ],
      ),
    );
    await _fillIn(tester);
    await tester.tap(_submit);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('This report may exist already'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Back closes an empty form without asking', (tester) async {
    final results = await _open(tester, FakeReportApi());

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(results.single, isNull);
  });

  testWidgets('Submit says the position is being found and waits for it', (
    tester,
  ) async {
    final api = FakeReportApi();
    final location = FakeLocationService(const LocationFound(glenbarrowCarPark))
      ..hold = Completer();
    await _open(tester, api, location: location);

    await _fillIn(tester, wholeTrail: false);
    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pump();
    final waiting = find.widgetWithText(
      FilledButton,
      'Finding your location...',
    );
    expect(tester.widget<FilledButton>(waiting).onPressed, isNull);

    location.hold!.complete();
    await tester.pumpAndSettle();
    await _tap(tester, 'Use this spot');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], _onTheTrail);
  });

  testWidgets('without a position the other two answers still work', (
    tester,
  ) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      trailApi: FakeDetailTrailApi(),
      location: FakeLocationService(
        const LocationUnavailable('Could not find your location.'),
      ),
    );

    await _fillIn(tester, wholeTrail: false);
    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not find your location.'),
      findsOneWidget,
    );
    expect(_canSubmit(tester), isFalse);

    await _tap(tester, 'Pick on the map');
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await _tap(tester, 'Use this spot');
    expect(_canSubmit(tester), isTrue);

    await _tap(tester, 'Remove');
    await _tap(tester, 'Whole trail or not sure');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], isNull);
  });

  testWidgets('the form fits with large text, with a location and a severity', (
    tester,
  ) async {
    useLargeText(tester);
    await _open(
      tester,
      FakeReportApi(),
      location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
    );
    await tester.tap(find.text('Forestry work'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('High'));
    await tester.tap(find.text('High'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);

    await _useMyLocation(tester);
    expect(find.text('Location added'), findsOneWidget);
  });

  testWidgets('a location the server refuses is taken off with advice, and '
      'where it is has to be answered again', (tester) async {
    final location = FakeLocationService(
      const LocationFound(glenbarrowCarPark),
    );
    final api = FakeReportApi(
      errors: [
        const ApiException(
          'Some fields are invalid',
          statusCode: 400,
          fieldErrors: {
            'location': 'The location must be within 100 m of the trail',
          },
        ),
      ],
    );
    await _open(tester, api, location: location);

    await _fillIn(tester, wholeTrail: false);
    await _useMyLocation(tester);
    expect(location.askedPrecise, isTrue);
    await tester.tap(_submit);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The location must be within 100 m of the trail. Pick the place on '
        'the map or choose "Whole trail or not sure".',
      ),
      findsOneWidget,
    );
    expect(find.text('Location added'), findsNothing);
    expect(find.text('Use my location'), findsOneWidget);
    expect(find.text('Some fields are invalid'), findsNothing);
    expect(_canSubmit(tester), isFalse);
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
    await _open(tester, FakeReportApi(), location: location);

    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(find.textContaining("in your phone's settings."), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Open settings'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(location.settingsOpened, 1);
  });

  testWidgets('Use my location puts the pin on the trail nearest to the '
      'phone, with a circle for its accuracy, and a tap moves it along the '
      'trail', (tester) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(
        const LocationFound(glenbarrowCarPark, accuracyMetres: 12),
      ),
    );
    await _fillIn(tester, wholeTrail: false);

    await _tap(tester, 'Use my location');

    expect(find.textContaining('The blue circle shows'), findsOneWidget);
    final circle = tester
        .widget<CircleLayer>(find.byType(CircleLayer))
        .circles
        .first;
    expect(circle.point, glenbarrowCarPark);
    expect(circle.radius, 12);
    LatLng pin() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;
    expect(pin(), _onTheTrail);

    // Off the trail, to the north-east of the car park.
    final map = find.byType(FlutterMap);
    await tester.tapAt(tester.getCenter(map) + const Offset(60, -40));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(pin().latitude, closeTo(53.1225, 1e-9));
    expect(pin().longitude, greaterThan(-7.45026));

    final moved = pin();
    await _tap(tester, 'Use this spot');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], moved);
  });

  testWidgets('a position more than 100 m from the trail gets no pin and '
      'says how far it is', (tester) async {
    await _open(
      tester,
      FakeReportApi(),
      location: FakeLocationService(
        const LocationFound(LatLng(53.1245, -7.45), accuracyMetres: 10),
      ),
    );
    await _fillIn(tester, wholeTrail: false);

    await _tap(tester, 'Use my location');

    expect(
      find.textContaining('You seem to be about 223 m from this trail.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Use this spot'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('severity stays selected when text size changes', (tester) async {
    await _open(tester, FakeReportApi());
    await _tap(tester, 'Mud');
    await _tap(tester, 'Moderate');
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final scale in [2.0, 1.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Moderate'),
        scale == 2 ? 180 : -180,
        scrollable: find.byType(Scrollable).first,
      );
      final buttons = tester.widget<SegmentedButton<Severity>>(
        find.byType(SegmentedButton<Severity>),
      );
      expect(buttons.selected, {Severity.moderate});
      expect(buttons.direction, scale == 2 ? Axis.vertical : Axis.horizontal);
    }
  });

  for (final width in [320, 360, 412]) {
    testWidgets(
      'a report can be sent at double text size on a $width pixel screen',
      (tester) async {
        final api = FakeReportApi();
        await _open(tester, api);
        tester.view.physicalSize = Size(width * 3.0, 2400);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        for (final label in [
          'Forestry work',
          'Moderate',
          'Whole trail or not sure',
        ]) {
          await tester.scrollUntilVisible(
            find.text(label),
            180,
            scrollable: find.byType(Scrollable).first,
          );
          if (label == 'Moderate') {
            expect(
              tester.getSize(find.text('Moderate')).height,
              tester.getSize(find.text('Low')).height,
            );
          }
          await _tap(tester, label);
        }
        expect(_canSubmit(tester), isTrue);
        await tester.tap(_submit);
        await tester.pumpAndSettle();
        expect(api.sent.single['conditionType'], ConditionType.forestryWork);
      },
    );
  }

  testWidgets(
    'changed requirements share a single live region and typing does not repeat them',
    (tester) async {
      await _open(tester, FakeReportApi());
      final missing = find.textContaining('Still needed');
      final before = tester.getSemantics(missing);
      expect(before, isSemantics(isLiveRegion: true));
      final initial = before.label;
      await _tap(tester, 'Mud');
      final updated = tester.getSemantics(missing);
      expect(updated.id, before.id);
      expect(updated.label, isNot(initial));
      expect(updated.label, contains('how bad it is'));
      final wording = updated.label;
      await tester.scrollUntilVisible(
        find.byType(TextField),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField), 'Footbridge');
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(missing),
        isSemantics(isLiveRegion: true, label: wording),
      );
    },
  );

  testWidgets('the failure is a live message and retry stays available', (
    tester,
  ) async {
    const message = 'The report could not be sent. Please try again.';
    final api = FakeReportApi(
      errors: [const ApiException(message, statusCode: 503)],
    )..hold = Completer();
    final results = await _open(tester, api);
    await _tap(tester, 'Clear');
    await tester.tap(_submit);
    await tester.pump();
    expect(find.text(message), findsNothing);
    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(message), findsOneWidget);
    expect(
      tester.getSemantics(find.text(message)),
      isSemantics(isLiveRegion: true, label: message),
    );
    expect(_canSubmit(tester), isTrue);
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(results.single?.id, 50);
  });

  testWidgets('without a connection the form closes and says the report is '
      'saved', (tester) async {
    final results = await _open(
      tester,
      FakeReportApi(errors: [const ApiException('No connection')]),
    );
    await _fillIn(tester);
    await tester.tap(_submit);
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.textContaining('saved on this phone'), findsOneWidget);
    expect(results.single, isNull);
  });
}
