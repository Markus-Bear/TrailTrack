import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/waiting_report.dart';
import 'package:trailtrack/screens/home_screen.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_report_api.dart';
import '../helpers/fake_waiting_reports.dart';

class _NoTrails extends TrailApi {
  @override
  Future<List<Trail>> fetchTrails() async => [];
}

/// Opens the app's Profile tab with [reports] waiting on the phone.
Future<InMemoryReportQueue> _open(
  WidgetTester tester,
  List<WaitingReport> reports, {
  List<ApiException>? errors,
  bool loggedIn = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final auth = AuthViewModel(
    api: FakeAuthApi(),
    store: InMemorySessionStore(loggedIn ? testSession() : null),
  );
  await auth.restore();
  final queue = InMemoryReportQueue(reports);
  final waiting = waitingReports(
    auth,
    queue: queue,
    api: FakeReportApi(errors: errors),
  );
  await waiting.load();
  addTearDown(waiting.dispose);
  await tester.pumpWidget(
    withAuth(
      MaterialApp(home: HomeScreen(api: _NoTrails())),
      auth: auth,
      waiting: waiting,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Profile'));
  await tester.pumpAndSettle();
  return queue;
}

void main() {
  const noConnection = ApiException('No connection');

  testWidgets('a waiting report is listed and counted on the tab, and Send now '
      'sends it', (tester) async {
    final queue = await _open(
      tester,
      [waitingReport('a')],
      errors: [noConnection],
    );

    expect(find.bySemanticsLabel(RegExp('1 report not sent')), findsWidgets);
    expect(find.text('Fallen tree, high'), findsOneWidget);
    expect(find.text('Glenbarrow - Waterfall Loop'), findsOneWidget);
    expect(find.text('Made 2 hours ago'), findsOneWidget);

    await tester.tap(find.text('Send now'));
    await tester.pumpAndSettle();

    expect(find.text('Your waiting report was sent.'), findsOneWidget);
    expect(find.text('Reports not sent yet'), findsNothing);
    expect(queue.saved, isEmpty);
  });

  testWidgets('a refused report says why and can only be removed', (
    tester,
  ) async {
    final queue = await _open(tester, [
      waitingReport('a', refusal: 'This trail is no longer available.'),
    ]);

    expect(
      find.text('Not accepted: This trail is no longer available.'),
      findsOneWidget,
    );
    expect(find.text('Send now'), findsNothing);
    await tester.tap(find.byTooltip('Remove report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(queue.saved, isEmpty);
    expect(find.text('Reports not sent yet'), findsNothing);
  });

  testWidgets('a guest is told that a report waits for its account, not what '
      'it says', (tester) async {
    await _open(tester, [waitingReport('a')], loggedIn: false);

    expect(find.textContaining('1 report is waiting'), findsOneWidget);
    expect(find.text('Fallen tree, high'), findsNothing);
  });
}
