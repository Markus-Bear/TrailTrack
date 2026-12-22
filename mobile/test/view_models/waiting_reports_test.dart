import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/waiting_report.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/waiting_reports.dart';

import '../helpers/fake_auth.dart';
import '../helpers/fake_report_api.dart';
import '../helpers/fake_waiting_reports.dart';

const _noConnection = ApiException('No connection');

void main() {
  late AuthViewModel auth;
  late InMemoryReportQueue queue;
  late FakeReportApi api;
  late WaitingReports waiting;
  late List<(int, int)> outcomes;

  Future<void> start(
    List<WaitingReport> reports, {
    List<ApiException>? errors,
  }) async {
    auth = AuthViewModel(
      api: FakeAuthApi(),
      store: InMemorySessionStore(testSession()),
    );
    await auth.restore();
    queue = InMemoryReportQueue(reports);
    api = FakeReportApi(errors: errors);
    outcomes = [];
    waiting = waitingReports(auth, queue: queue, api: api)
      ..onSent = (sent, refused) => outcomes.add((sent, refused));
    addTearDown(() => waiting.dispose());
    await waiting.load();
  }

  List<Object?> sentRefs() => [for (final r in api.sent) r['clientRef']];

  test('sends the oldest first with its reference and the time it was made, '
      'then forgets it', () async {
    final old = waitingReport('old', hoursAgo: 5);
    await start([waitingReport('new', hoursAgo: 1), old]);

    await waiting.resume();

    expect(sentRefs(), ['old', 'new']);
    expect(api.sent.first['reportedAt'], old.madeAt);
    expect(waiting.mine, isEmpty);
    expect(queue.saved, isEmpty);
    expect(outcomes, [(2, 0)]);
  });

  test('still without a connection, stops at the first and keeps '
      'them all', () async {
    await start(
      [waitingReport('a', hoursAgo: 3), waitingReport('b')],
      errors: [_noConnection],
    );

    await waiting.resume();

    expect(sentRefs(), ['a']);
    expect(waiting.mine, hasLength(2));
    expect(outcomes, isEmpty);
  });

  test('a refused report is kept with the reason and not sent again, and the '
      'others go', () async {
    await start(
      [waitingReport('gone', hoursAgo: 3), waitingReport('fine')],
      errors: [
        const ApiException(
          'This trail is no longer available.',
          statusCode: 404,
        ),
      ],
    );

    await waiting.resume();
    await waiting.send();

    expect(sentRefs(), ['gone', 'fine']);
    expect(waiting.mine.single.refusal, 'This trail is no longer available.');
    expect(queue.saved['gone']!.refusal, isNotNull);
    expect(waiting.canSend, isFalse);
    expect(outcomes, [(1, 1)]);
  });

  test('a server error keeps the report to try again', () async {
    await start(
      [waitingReport('a')],
      errors: [const ApiException('Down', statusCode: 503)],
    );

    await waiting.resume();
    expect(waiting.mine.single.refusal, isNull);
    await waiting.send();

    expect(sentRefs(), ['a', 'a']);
    expect(waiting.mine, isEmpty);
  });

  test('only sends reports from the account that made them', () async {
    await start([waitingReport('mine'), waitingReport('theirs', userId: 6)]);

    await waiting.resume();

    expect(sentRefs(), ['mine']);
    expect(waiting.fromOtherAccounts, 1);
    expect(queue.saved.keys, ['theirs']);
  });

  test('an expired login keeps the report until the user logs in '
      'again', () async {
    await start(
      [waitingReport('a')],
      errors: [const ApiException('Expired', statusCode: 401)],
    );

    await waiting.resume();
    expect(auth.isLoggedIn, isFalse);
    expect(waiting.mine, isEmpty);
    expect(waiting.fromOtherAccounts, 1);

    await auth.login(email: 'hiker@example.com', password: 'secret');
    await pumpEventQueue();

    expect(sentRefs(), ['a', 'a']);
    expect(queue.saved, isEmpty);
  });

  test(
    'stops when another user logs in while a report is being sent',
    () async {
      await start([waitingReport('a', hoursAgo: 3), waitingReport('b')]);
      api.hold = Completer();
      final sending = waiting.resume();
      await auth.logout();
      api.hold!.complete();
      await sending;

      expect(sentRefs(), ['a']);
      expect(queue.saved.keys, ['b']);
    },
  );

  test('a report removed while another is being sent is not sent', () async {
    await start([waitingReport('a', hoursAgo: 3), waitingReport('b')]);
    api.hold = Completer();
    final sending = waiting.resume();
    await waiting.discard(waiting.mine.last);
    api.hold!.complete();
    await sending;

    expect(sentRefs(), ['a']);
    expect(queue.saved, isEmpty);
  });

  test('reports the phone cannot read do not stop the app', () async {
    await start([waitingReport('a')]);
    queue.broken = true;
    await waiting.load();

    expect(waiting.mine, isEmpty);
    expect(await waiting.add(waitingReport('b')), isFalse);
  });

  testWidgets('tries again every minute while the app is in front', (
    tester,
  ) async {
    await start([waitingReport('a')], errors: [_noConnection, _noConnection]);
    await waiting.resume();
    expect(api.sent, hasLength(1));

    await tester.pump(const Duration(minutes: 1));
    expect(api.sent, hasLength(2));
    waiting.pause();
    await tester.pump(const Duration(minutes: 10));
    expect(api.sent, hasLength(2));

    await waiting.resume();
    expect(api.sent, hasLength(3));
    expect(waiting.mine, isEmpty);
  });

  testWidgets('waits 15 minutes after too many reports', (tester) async {
    await start(
      [waitingReport('a', hoursAgo: 3), waitingReport('b')],
      errors: [const ApiException('Too many', statusCode: 429)],
    );
    await waiting.resume();
    expect(sentRefs(), ['a']);

    await tester.pump(const Duration(minutes: 14));
    expect(api.sent, hasLength(1));
    await tester.pump(const Duration(minutes: 1));
    expect(sentRefs(), ['a', 'a', 'b']);
  });
}
