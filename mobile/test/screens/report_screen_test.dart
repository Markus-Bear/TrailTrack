import 'dart:async';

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
                      trailApi: trailApi,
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

Finder get _submit => find.widgetWithText(FilledButton, 'Submit report');

void main() {
  testWidgets('Use my location adds the position, and it is sent', (
    tester,
  ) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
    );

    await tester.tap(find.text('Mud'));
    await tester.pump();
    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(find.text('Location added'), findsOneWidget);

    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], glenbarrowCarPark);
  });

  testWidgets('Remove takes the location off again', (tester) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
    );

    await tester.tap(find.text('Mud'));
    await tester.pump();
    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Location added'), findsNothing);
    expect(find.text('Use my location'), findsOneWidget);

    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], isNull);
  });

  testWidgets('a refused location permission is explained', (tester) async {
    await _open(
      tester,
      FakeReportApi(),
      location: FakeLocationService(
        const LocationUnavailable('Location permission was not given.'),
      ),
    );

    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Location permission was not given.'),
      findsOneWidget,
    );
    expect(find.text('Location added'), findsNothing);
  });

  testWidgets('Pick on the map adds the point tapped on the trail', (
    tester,
  ) async {
    final api = FakeReportApi();
    await _open(tester, api, trailApi: FakeDetailTrailApi());

    await tester.tap(find.text('Mud'));
    await tester.pump();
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

  testWidgets('choosing Clear hides the severity choice', (tester) async {
    await _open(tester, FakeReportApi());

    await tester.tap(find.text('Mud'));
    await tester.pump();
    expect(find.text('How bad is it?'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('How bad is it?'), findsNothing);
  });

  testWidgets('Clear says what it does and does not ask where', (tester) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(const LocationFound(glenbarrowCarPark)),
    );
    await tester.tap(find.text('Mud'));
    await tester.pump();
    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.textContaining('the whole trail is fine'), findsOneWidget);
    expect(find.text('Location added'), findsNothing);
    expect(
      find.text('For example, the flooding has gone down'),
      findsOneWidget,
    );

    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], isNull);
  });

  testWidgets('a quick report is just a tile, then Submit', (tester) async {
    final api = FakeReportApi();
    final results = await _open(tester, api);

    await tester.tap(find.text('Fallen tree'));
    await tester.pump();
    await tester.tap(_submit);
    await tester.pumpAndSettle();

    expect(api.sent.single['conditionType'], ConditionType.fallenTree);
    expect(api.sent.single['severity'], Severity.moderate);
    expect(results.single?.id, 50);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('with no connection the form stays open and can be sent again', (
    tester,
  ) async {
    final api = FakeReportApi(
      errors: [const ApiException('No connection, try again.')],
    );
    await _open(tester, api);

    await tester.tap(find.text('Mud'));
    await tester.pump();
    await tester.tap(_submit);
    await tester.pumpAndSettle();

    expect(find.text('No connection, try again.'), findsOneWidget);
    expect(find.text('Report condition'), findsOneWidget);

    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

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

    await tester.tap(find.text('Flooding'));
    await tester.pump();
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

    await tester.tap(find.text('Mud'));
    await tester.pump();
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

    await tester.tap(find.text('Mud'));
    await tester.pump();
    await tester.tap(_submit);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('What did you find?'), findsOneWidget);

    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(results.single?.id, 50);
  });

  testWidgets('Back closes the form when nothing is being sent', (
    tester,
  ) async {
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

    await tester.tap(find.text('Mud'));
    await tester.pump();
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
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    expect(api.sent.single['location'], glenbarrowCarPark);
  });

  testWidgets('a report can still be sent when the position is not found', (
    tester,
  ) async {
    final api = FakeReportApi();
    await _open(
      tester,
      api,
      location: FakeLocationService(
        const LocationUnavailable('Could not find your location.'),
      ),
    );

    await tester.tap(find.text('Mud'));
    await tester.pump();
    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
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

    await tester.ensureVisible(find.text('Use my location'));
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(find.text('Location added'), findsOneWidget);
  });
}
