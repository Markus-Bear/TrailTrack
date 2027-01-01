import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:trailtrack/config.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/new_walk.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/services/walk_api.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/create_walk_view_model.dart';
import 'package:trailtrack/view_models/report_view_model.dart';

import '../test/helpers/fake_auth.dart' show InMemorySessionStore;
import '../test/helpers/fake_waiting_reports.dart';

enum _Failure { beforeDelivery, lostReply, unreadableReply }

/// Interrupts just the first write. For a lost reply the real server must
/// finish creating the record before the client sees a connection failure.
class _Interrupted extends http.BaseClient {
  _Interrupted(this.failure);
  final _Failure failure;
  final _client = http.Client();
  final refs = <String>[];
  final statuses = <int>[];
  int? acceptedId;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = jsonDecode((request as http.Request).body) as Map;
    refs.add(body['clientRef'] as String);
    if (refs.length == 1 && failure == _Failure.beforeDelivery) {
      throw http.ClientException('Not delivered');
    }
    final response = await _client.send(request);
    statuses.add(response.statusCode);
    if (refs.length > 1 || response.statusCode != 201) return response;
    final created = await http.Response.fromStream(response);
    acceptedId = jsonDecode(created.body)['id'] as int;
    if (failure == _Failure.lostReply) throw http.ClientException('Lost reply');
    return http.StreamedResponse(Stream.value(utf8.encode('{}')), 201);
  }

  @override
  void close() => _client.close();

  void checkRetry(int id) {
    expect(refs, hasLength(2));
    expect(refs.last, refs.first);
    if (failure == _Failure.beforeDelivery) {
      expect(statuses, [201]);
    } else {
      expect(statuses, [201, 200]);
      expect(id, acceptedId);
    }
  }
}

void main() {
  final local = [
    '127.0.0.1',
    'localhost',
    '::1',
  ].contains(Uri.parse(apiBaseUrl).host);
  const write = bool.fromEnvironment('SMOKE_WRITE');
  group('interrupted local submissions', () {
    late AuthViewModel auth;
    late int trailId;
    final trails = TrailApi();

    setUpAll(() async {
      final api = AuthApi();
      final session = await api.register(
        displayName: 'Retry Smoke',
        email: 'retry-${newClientRef()}@example.com',
        password: 'smoke test password',
      );
      auth = AuthViewModel(api: api, store: InMemorySessionStore(session));
      await auth.restore();
      trailId = (await trails.fetchTrails())
          .firstWhere((t) => t.trailhead != null)
          .id;
    });

    for (final failure in _Failure.values) {
      test('one report after ${failure.name}', () async {
        final client = _Interrupted(failure);
        addTearDown(client.close);
        final note = 'Retry report ${newClientRef()}';
        final api = ReportApi(client: client);
        final waiting = waitingReports(auth, api: api);
        addTearDown(waiting.dispose);
        final form =
            ReportViewModel(
                api: api,
                auth: auth,
                waiting: waiting,
                trailId: trailId,
                trailName: 'Smoke test trail',
              )
              ..selectCondition(ConditionType.mud)
              ..selectSeverity(Severity.low)
              ..chooseWholeTrail()
              ..setNote(note);
        addTearDown(form.dispose);
        Future<List<int>> matches() async => [
          for (final r in (await trails.fetchTrailDetail(
            trailId,
          )).recentReports)
            if (r.note == note) r.id,
        ];
        final answered = failure == _Failure.unreadableReply;
        expect(await form.submit(), isNull);
        expect(form.mayExist, answered);
        expect(form.savedForLater, !answered);
        expect(waiting.mine, hasLength(answered ? 0 : 1));
        expect(
          await matches(),
          failure == _Failure.beforeDelivery ? [] : [client.acceptedId],
        );
        if (answered) {
          expect(await form.submit(), isNotNull);
        } else {
          await waiting.resume();
          expect(waiting.mine, isEmpty);
        }
        final stored = await matches();
        client.checkRetry(stored.single);
      });

      test('one walk after ${failure.name}', () async {
        final client = _Interrupted(failure);
        addTearDown(client.close);
        final walk = NewWalk(
          trailId: trailId,
          title: 'Retry walk ${newClientRef()}',
          description: '',
          scheduledAt: DateTime.now().toUtc().add(const Duration(days: 2)),
          meetingPoint: 'Trailhead',
        );
        final form = CreateWalkViewModel(
          api: WalkApi(client: client),
          auth: auth,
        );
        addTearDown(form.dispose);
        Future<List<int>> matches() async => [
          for (final w in await WalkApi().fetchMine(auth.accessToken!))
            if (w.title == walk.title) w.id,
        ];
        expect(await form.create(walk), isNull);
        expect(form.mayExist, isTrue);
        expect(form.busy, isFalse);
        expect(
          await matches(),
          failure == _Failure.beforeDelivery ? [] : [client.acceptedId],
        );
        final saved = (await form.create(walk))!;
        client.checkRetry(saved.id);
        expect(await matches(), [saved.id]);
      });
    }
  }, skip: local && write ? false : 'Requires a disposable local server');
}
