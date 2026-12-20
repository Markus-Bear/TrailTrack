import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/services/walk_api.dart';

MockClient _reply(String body, [int status = 200]) =>
    MockClient((_) async => http.Response(body, status));

void main() {
  for (final body in ['', 'null', 'true', 'not JSON', '{}', '[null]', '[{}]']) {
    test(
      'search treats an unexpected reply "$body" as a trail error',
      () async {
        final api = TrailApi(client: _reply(body));
        await expectLater(
          api.searchTrails(),
          throwsA(isA<TrailApiException>()),
        );
      },
    );
  }

  test('a valid empty search result is still a success', () async {
    expect(await TrailApi(client: _reply('[]')).searchTrails(), isEmpty);
  });

  test(
    'a broken report in the trail details rejects the whole response',
    () async {
      final api = TrailApi(
        client: _reply(
          jsonEncode({
            'id': 1,
            'name': 'Loop',
            'currentConditions': [
              {'id': 2, 'reportedAt': 'bad date'},
            ],
          }),
        ),
      );
      await expectLater(
        api.fetchTrailDetail(1),
        throwsA(isA<TrailApiException>()),
      );
    },
  );

  test(
    'an unreadable route is not cached and a later request can succeed',
    () async {
      final feature = {
        'id': 1,
        'properties': {'name': 'Loop'},
      };
      final replies = <Object>[
        [],
        [
          [-7],
        ],
        [
          [-7, 91],
        ],
        [
          [null, 53],
        ],
        [
          [-7, 53],
          [-7, 54],
        ],
      ];
      final api = TrailApi(
        baseUrl: 'http://route-retry',
        client: MockClient((_) async {
          return http.Response(
            jsonEncode({
              'features': [
                {
                  ...feature,
                  'geometry': {
                    'type': 'LineString',
                    'coordinates': replies.removeAt(0),
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
      for (var i = 0; i < 4; i++) {
        await expectLater(api.fetchRoute(1), throwsA(isA<TrailApiException>()));
      }
      expect((await api.fetchRoute(1))!.single, hasLength(2));
    },
  );

  test('a broken session cannot be returned as a successful login', () async {
    for (final body in [
      '[]',
      '{"accessToken":"x","expiresAt":"2027-01-01","user":{}}',
    ]) {
      final api = AuthApi(client: _reply(body));
      await expectLater(
        api.login(email: 'user@example.com', password: 'example'),
        throwsA(isA<AuthApiException>()),
      );
    }
  });

  test('a missing walk or broken list gives a recoverable API error', () async {
    final api = WalkApi(client: _reply(''));
    for (final call in [
      () => api.fetchWalk(1),
      () => api.fetchMine('token'),
      () => api.fetchUpcoming(),
      () => api.leave(1, 'token'),
      () => api.cancel(1, 'token'),
      () =>
          WalkApi(client: _reply('[{"displayName":3}]'))
              .fetchAttendees(1, 'token'),
    ]) {
      await expectLater(
        call(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 200)),
      );
    }
  });

  test('unreadable report replies retain the successful status', () async {
    for (final status in [200, 201, 204]) {
      for (final body in [
        '',
        'null',
        '[]',
        '{}',
        '{',
        '{"id":1,"reportedAt":"invalid"}',
      ]) {
        final api = ReportApi(client: _reply(body, status));
        await expectLater(
          api.submit(
            trailId: 1,
            token: 'token',
            conditionType: ConditionType.clear,
            severity: null,
            note: null,
            clientRef: 'ref',
          ),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', status),
          ),
        );
      }
    }
  });
}
