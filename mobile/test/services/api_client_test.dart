import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trailtrack/services/api_client.dart';

ApiClient _answering(int status, String body, {List<http.Request>? sent}) =>
    ApiClient(
      baseUrl: 'http://backend',
      client: MockClient((request) async {
        sent?.add(request);
        return http.Response(body, status);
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

void main() {
  test('sends the method, query, token and JSON body', () async {
    final sent = <http.Request>[];
    final answer = await _answering(200, '{"id": 7}', sent: sent).send(
      'PUT',
      '/api/walks/7/rsvp',
      query: {'a': 'b c'},
      token: 'signed-token',
      body: {'status': 'GOING'},
    );

    expect(answer, {'id': 7});
    final request = sent.single;
    expect(request.method, 'PUT');
    expect(request.url.toString(), 'http://backend/api/walks/7/rsvp?a=b+c');
    expect(request.headers['Authorization'], 'Bearer signed-token');
    expect(request.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(request.body), {'status': 'GOING'});
  });

  test('a guest request has no Authorization header', () async {
    final sent = <http.Request>[];
    await _answering(200, '[]', sent: sent).send('GET', '/api/walks');
    expect(sent.single.headers, isNot(contains('Authorization')));
  });

  test('an empty answer is null', () async {
    expect(await _answering(204, '').send('DELETE', '/x'), isNull);
  });

  test("an error has the backend's message and field errors", () async {
    final error = await _errorFrom(
      _answering(
        400,
        '{"detail": "Some fields are invalid", "errors": {"title": "Title is required"}}',
      ).send('POST', '/api/walks'),
    );

    expect(error.message, 'Some fields are invalid');
    expect(error.fieldErrors, {'title': 'Title is required'});
    expect(error.statusCode, 400);
    expect(error.loginNeeded, isFalse);
    expect(error.noConnection, isFalse);
  });

  test('an error page that is not JSON gives a general message', () async {
    for (final body in ['<html>Application error</html>', '', '"text"']) {
      final error = await _errorFrom(_answering(503, body).send('GET', '/x'));
      expect(error.message, 'Something went wrong. Please try again.');
      expect(error.statusCode, 503);
    }
  });

  test('a refused token means the login has expired', () async {
    final error = await _errorFrom(
      _answering(401, '').send('GET', '/x', token: 'old-token'),
    );
    expect(error.loginNeeded, isTrue);
    expect(error.message, 'Your login has expired. Please log in again.');
  });

  test('an unreachable backend gives a connection message', () async {
    final api = ApiClient(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    final error = await _errorFrom(api.send('GET', '/x'));
    expect(error.noConnection, isTrue);
    expect(error.message, contains('Check your connection'));
  });
}
