import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/services/api_client.dart';
import 'package:trailtrack/services/report_api.dart';

ReportApi _apiAnswering(int status, {List<http.Request>? sent}) => ReportApi(
  baseUrl: 'http://backend',
  client: MockClient((request) async {
    sent?.add(request);
    return http.Response(
      jsonEncode({
        'id': 50,
        'conditionType': 'MUD',
        'severity': 'HIGH',
        'reportedAt': '2026-10-23T10:00:00Z',
      }),
      status,
    );
  }),
);

Future<ApiException> _errorFrom(Future<void> call) async {
  try {
    await call;
  } on ApiException catch (e) {
    return e;
  }
  fail('Expected ApiException');
}

Future<ConditionReport> _submitMud(ReportApi api, {String? note}) => api.submit(
  trailId: 9,
  token: 'signed-token',
  conditionType: ConditionType.mud,
  severity: Severity.high,
  note: note,
  clientRef: 'ref-1',
);

void main() {
  test('submit posts the report with the login token', () async {
    final sent = <http.Request>[];
    final report = await _submitMud(
      _apiAnswering(201, sent: sent),
      note: ' Deep mud ',
    );

    final request = sent.single;
    expect(request.url.toString(), 'http://backend/api/trails/9/reports');
    expect(request.headers['Authorization'], 'Bearer signed-token');
    expect(jsonDecode(request.body), {
      'conditionType': 'MUD',
      'severity': 'HIGH',
      'note': 'Deep mud',
      'clientRef': 'ref-1',
    });
    expect(report.id, 50);
  });

  test('a location is sent with the report when given', () async {
    final sent = <http.Request>[];
    await _apiAnswering(201, sent: sent).submit(
      trailId: 9,
      token: 'signed-token',
      conditionType: ConditionType.fallenTree,
      severity: Severity.high,
      note: null,
      clientRef: 'ref-2',
      location: const LatLng(53.1227, -7.4502),
    );

    expect(jsonDecode(sent.single.body)['location'], {
      'latitude': 53.1227,
      'longitude': -7.4502,
    });
  });

  test('a location too far from the trail gives the backend message', () async {
    final api = ReportApi(
      baseUrl: 'http://backend',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'status': 400,
            'errors': {
              'location': 'The location must be within 100 m of the trail',
            },
          }),
          400,
        ),
      ),
    );

    final error = await _errorFrom(_submitMud(api));

    expect(error.message, 'The location must be within 100 m of the trail');
    expect(error.loginNeeded, isFalse);
  });

  test('a report sent later says when it was made, in UTC', () async {
    final sent = <http.Request>[];
    await _apiAnswering(201, sent: sent).submit(
      trailId: 9,
      token: 'signed-token',
      conditionType: ConditionType.clear,
      severity: null,
      note: null,
      clientRef: 'ref-3',
      reportedAt: DateTime.utc(2026, 12, 22, 10, 30).toLocal(),
    );

    expect(
      jsonDecode(sent.single.body),
      containsPair('reportedAt', '2026-12-22T10:30:00.000Z'),
    );
  });

  test('a clear report is sent without a severity', () async {
    final sent = <http.Request>[];
    await _apiAnswering(201, sent: sent).submit(
      trailId: 9,
      token: 'signed-token',
      conditionType: ConditionType.clear,
      severity: Severity.moderate,
      note: null,
      clientRef: 'ref-2',
    );

    expect(jsonDecode(sent.single.body), {
      'conditionType': 'CLEAR',
      'clientRef': 'ref-2',
    });
  });

  test('a retried report already stored (200) counts as sent', () async {
    final report = await _submitMud(_apiAnswering(200));
    expect(report.conditionType, ConditionType.mud);
  });

  test('an expired login asks for a login', () async {
    final error = await _errorFrom(_submitMud(_apiAnswering(401)));
    expect(error.loginNeeded, isTrue);
  });

  test('too many reports says how long to wait', () async {
    const message =
        'You have done this too many times. Please try again in '
        '12 minutes';
    final api = ReportApi(
      baseUrl: 'http://backend',
      client: MockClient(
        (_) async => http.Response(jsonEncode({'detail': message}), 429),
      ),
    );

    expect((await _errorFrom(_submitMud(api))).message, message);
  });

  test('no connection asks the user to try again', () async {
    final api = ReportApi(
      baseUrl: 'http://backend',
      client: MockClient((_) async => throw http.ClientException('offline')),
    );

    final error = await _errorFrom(_submitMud(api));

    expect(error.message, 'No connection, try again.');
    expect(error.loginNeeded, isFalse);
  });

  test('vote sends the answer and says whether it counts', () async {
    late http.Request sent;
    final api = ReportApi(
      baseUrl: 'http://backend',
      client: MockClient((request) async {
        sent = request;
        return http.Response('{"counted": false}', 200);
      }),
    );

    expect(await api.vote(reportId: 7, token: 't', stillThere: true), isFalse);
    expect(sent.method, 'PUT');
    expect(sent.url.path, '/api/reports/7/vote');
    expect(sent.headers['Authorization'], 'Bearer t');
    expect(jsonDecode(sent.body), {'stillThere': true});
  });

  test('vote on a report that ended or was taken down says so', () async {
    for (final status in [404, 409]) {
      final error = await _errorFrom(
        _apiAnswering(status).vote(reportId: 7, token: 't', stillThere: true),
      );
      expect(error.message, 'This report is no longer current.');
    }
  });

  test('newClientRef makes distinct version 4 UUIDs', () {
    final a = newClientRef();
    final b = newClientRef();

    expect(
      a,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(a, isNot(b));
  });
}
