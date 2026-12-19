import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail_detail.dart';
import 'package:trailtrack/screens/trail_detail_screen.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/theme/app_theme.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/widgets/condition_style.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_report_api.dart';
import '../helpers/fake_trail_detail.dart';
import '../helpers/large_text.dart';

Future<void> _open(
  WidgetTester tester,
  TrailApi api, {
  AuthViewModel? auth,
  ReportApi? reportApi,
}) async {
  await tester.pumpWidget(
    withAuth(
      MaterialApp(
        theme: AppTheme.light,
        home: TrailDetailScreen(
          trailId: 9,
          trailName: 'Glenbarrow - Waterfall Loop',
          api: api,
          reportApi: reportApi,
        ),
      ),
      auth: auth,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the trail facts and its recent reports', (tester) async {
    await _open(tester, FakeDetailTrailApi());

    expect(find.text('3.2 km'), findsOneWidget);
    // The trail's difficulty and the severity of the mud.
    expect(find.text('Moderate'), findsNWidgets(2));
    expect(find.text('1 h'), findsOneWidget);
    expect(find.bySemanticsLabel('Mud, moderate, 2 hours ago'), findsOneWidget);
    expect(find.textContaining('Muddy by the waterfall steps'), findsOneWidget);
    expect(find.text('Closure reported'), findsNothing);
    expect(find.text('Reported closed'), findsNothing);
  });

  testWidgets(
    'lists the routes it shares path with, and opens one when tapped',
    (tester) async {
      final api = FakeDetailTrailApi(
        detail: testTrailDetail(
          sharedPaths: const [
            SharedPath(
              trailId: 10,
              name: 'Glenbarrow - Eco Walk',
              lengthKm: 2.5,
            ),
          ],
        ),
      );
      await _open(tester, api);

      expect(find.text('Shares the path with'), findsOneWidget);
      expect(find.text('2.5 km shared'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Glenbarrow - Eco Walk'), 100);
      await tester.tap(find.text('Glenbarrow - Eco Walk'));
      await tester.pumpAndSettle();

      expect(api.requested, [9, 10]);
    },
  );

  testWidgets(
    'current reports with a location are pinned on a map of the trail',
    (tester) async {
      final located = ConditionReport(
        id: 7,
        conditionType: ConditionType.fallenTree,
        severity: Severity.high,
        note: null,
        reportedAt: DateTime.now().subtract(const Duration(hours: 1)),
        trailId: 9,
        location: const LatLng(53.1225, -7.45),
      );
      await _open(
        tester,
        FakeDetailTrailApi(detail: testTrailDetail(reports: [located])),
      );

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MarkerLayer),
          matching: find.byIcon(Icons.location_on),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('a clear report stored with a location has no pin', (
    tester,
  ) async {
    final clear = ConditionReport(
      id: 7,
      conditionType: ConditionType.clear,
      severity: null,
      note: null,
      reportedAt: DateTime.now().subtract(const Duration(hours: 1)),
      trailId: 9,
      location: const LatLng(53.1225, -7.45),
    );
    await _open(
      tester,
      FakeDetailTrailApi(detail: testTrailDetail(reports: [clear])),
    );

    expect(find.text('Recent reports'), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.byIcon(Icons.location_on), findsNothing);
  });

  testWidgets('without located reports there is no map', (tester) async {
    await _open(tester, FakeDetailTrailApi());

    expect(find.byType(FlutterMap), findsNothing);
  });

  testWidgets('a report from another route on the same path says so', (
    tester,
  ) async {
    final shared = ConditionReport(
      id: 8,
      conditionType: ConditionType.flooding,
      severity: Severity.moderate,
      note: null,
      reportedAt: DateTime.now().subtract(const Duration(hours: 2)),
      trailId: 10,
      trailName: 'Glenbarrow - Eco Walk',
      location: const LatLng(53.1225, -7.451),
    );
    await _open(
      tester,
      FakeDetailTrailApi(detail: testTrailDetail(reports: [shared])),
    );

    await tester.scrollUntilVisible(
      find.textContaining('On the shared path with Glenbarrow - Eco Walk'),
      100,
    );
  });

  testWidgets('a trail that shares no path has no shared path section', (
    tester,
  ) async {
    await _open(tester, FakeDetailTrailApi());

    expect(find.text('Shares the path with'), findsNothing);
  });

  testWidgets('a trail without reports says so', (tester) async {
    await _open(
      tester,
      FakeDetailTrailApi(detail: testTrailDetail(reports: const [])),
    );

    expect(find.text('No recent reports'), findsOneWidget);
    expect(find.text('Recent reports'), findsNothing);
  });

  testWidgets(
    'a trail whose reports no longer apply has no current conditions',
    (tester) async {
      await _open(
        tester,
        FakeDetailTrailApi(detail: testTrailDetail(current: const [])),
      );

      expect(find.text('No current conditions'), findsOneWidget);
      expect(find.text('No recent reports'), findsNothing);
      expect(find.text('Recent reports'), findsOneWidget);
    },
  );

  testWidgets('a trail that no longer exists says so, with no Retry', (
    tester,
  ) async {
    await _open(
      tester,
      FakeDetailTrailApi(
        error: const TrailApiException('No such trail', notFound: true),
      ),
    );

    expect(find.text('This trail is no longer available.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Report condition'), findsNothing);
  });

  testWidgets('a guest who taps Report condition logs in, then gets the form', (
    tester,
  ) async {
    await _open(tester, FakeDetailTrailApi());

    await tester.tap(find.text('Report condition'));
    await tester.pumpAndSettle();
    expect(find.text('Log in to report conditions'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Continue as guest'), findsOneWidget);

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
    expect(find.text('What did you find?'), findsOneWidget);
  });

  testWidgets('a guest who does not log in goes back to the trail', (
    tester,
  ) async {
    await _open(tester, FakeDetailTrailApi());

    await tester.tap(find.text('Report condition'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();

    expect(find.text('What did you find?'), findsNothing);
    expect(find.text('Report condition'), findsOneWidget);
  });

  testWidgets(
    'a logged-in user reports a condition and sees the page refresh',
    (tester) async {
      final auth = AuthViewModel(
        api: FakeAuthApi(),
        store: InMemorySessionStore(testSession()),
      );
      await auth.restore();
      final trails = FakeDetailTrailApi();
      final reports = FakeReportApi();
      await _open(tester, trails, auth: auth, reportApi: reports);

      await tester.tap(find.text('Report condition'));
      await tester.pumpAndSettle();
      expect(find.text('What did you find?'), findsOneWidget);

      for (final answer in ['Flooding', 'High', 'Whole trail or not sure']) {
        await tester.ensureVisible(find.text(answer));
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Submit report'));
      await tester.pumpAndSettle();

      expect(reports.sent.single['trailId'], 9);
      expect(find.text('Thanks, report submitted'), findsOneWidget);
      expect(trails.calls, 2);
    },
  );

  testWidgets('a refresh that fails says so and can be tried again', (
    tester,
  ) async {
    final api = FakeDetailTrailApi();
    await _open(tester, api);

    api.error = const TrailApiException('offline');
    await tester.fling(find.text('3.2 km'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.textContaining('may be out of date'), findsOneWidget);
    expect(find.bySemanticsLabel('Mud, moderate, 2 hours ago'), findsOneWidget);

    api.error = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('may be out of date'), findsNothing);
  });

  testWidgets('a trail removed since the page opened says so', (tester) async {
    final api = FakeDetailTrailApi();
    await _open(tester, api);

    api.error = const TrailApiException('No such trail', notFound: true);
    await tester.fling(find.text('3.2 km'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('This trail is no longer available.'), findsOneWidget);
    expect(find.text('Report condition'), findsNothing);
  });

  testWidgets('conditions are in two columns and an odd one fills its row, '
      'also with large text', (tester) async {
    useLargeText(tester);
    ConditionReport report(int id, ConditionType type, Severity? severity) =>
        ConditionReport(
          id: id,
          conditionType: type,
          severity: severity,
          note: null,
          reportedAt: DateTime.now().subtract(const Duration(hours: 2)),
        );
    final reports = [
      report(1, ConditionType.stormDamage, Severity.moderate),
      report(2, ConditionType.mud, Severity.high),
      report(3, ConditionType.clear, null),
    ];

    Future<List<Rect>> tiles(int count) async {
      await tester.pumpWidget(const SizedBox());
      await _open(
        tester,
        FakeDetailTrailApi(
          detail: testTrailDetail(reports: reports.sublist(0, count)),
        ),
      );
      final found = find.byType(ConditionTile);
      return [for (var i = 0; i < count; i++) tester.getRect(found.at(i))];
    }

    const full = 360 - 2 * 16;
    expect((await tiles(1)).single.width, full);

    final two = await tiles(2);
    expect(two[0].width, (full - 10) / 2);
    expect(two[1].topLeft, two[0].topRight + const Offset(10, 0));
    expect(two[1].size, two[0].size);

    final three = await tiles(3);
    expect(three[2].width, full);
    expect(three[2].top, three[0].bottom + 10);
  });

  testWidgets('a single closure report says it is not confirmed, naming '
      'the route it was made on when that is another one; two walkers make it '
      'reported closed, and one may say it is open again', (tester) async {
    ConditionReport closure({int? trailId, String? trailName}) =>
        ConditionReport(
          id: 7,
          conditionType: ConditionType.closure,
          severity: Severity.high,
          note: 'Bridge down',
          reportedAt: DateTime.now().subtract(const Duration(hours: 3)),
          trailId: trailId,
          trailName: trailName,
        );
    final api = FakeDetailTrailApi(
      detail: testTrailDetail(
        reports: [
          closure(trailId: 4, trailName: 'Glenbarrow - Ridge of Capard'),
        ],
        closureReporters: 1,
      ),
    );
    await _open(tester, api);

    expect(find.text('Closure reported'), findsOneWidget);
    expect(
      find.textContaining(
        'A closure was reported on the path this route shares with '
        'Glenbarrow - Ridge of Capard 3 hours ago.\n'
        'It is not confirmed yet.',
      ),
      findsOneWidget,
    );

    api.detail = testTrailDetail(
      reports: [closure(trailId: 9)],
      closureReporters: 2,
      openReporters: 1,
    );
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();

    expect(find.text('Reported closed'), findsOneWidget);
    expect(
      find.textContaining(
        '2 walkers have reported this route closed, most recently 3 hours '
        'ago.\nOne walker says it is open again.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('not confirmed'), findsNothing);
  });
}
