import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/new_walk.dart';
import 'package:trailtrack/models/walk.dart';
import 'package:trailtrack/services/walk_api.dart';

void main() {
  late List<http.Request> sent;
  late WalkApi api;
  late String answer;

  setUp(() {
    sent = [];
    answer = '[]';
    api = WalkApi(
      baseUrl: 'http://backend',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(answer, 200);
      }),
    );
  });

  test('upcoming walks are asked for without a login', () async {
    expect(await api.fetchUpcoming(), isEmpty);
    expect(sent.single.url.toString(), 'http://backend/api/walks');
    expect(sent.single.headers, isNot(contains('Authorization')));
  });

  test('the filters are sent as parameters, with the position rounded to '
      'about 100 m', () async {
    await api.fetchUpcoming(thisWeek: true);
    expect(sent.last.url.queryParameters, {'thisWeek': 'true'});

    await api.fetchUpcoming(
      near: const LatLng(53.12272, -7.45026),
      radiusKm: 25,
    );
    expect(sent.last.url.queryParameters, {
      'lat': '53.123',
      'lon': '-7.450',
      'radiusKm': '25.0',
    });
  });

  test("the user's own walks are asked for with the login token", () async {
    await api.fetchMine('signed-token');
    expect(sent.single.url.path, '/api/walks/mine');
    expect(sent.single.headers['Authorization'], 'Bearer signed-token');
  });

  group('one walk', () {
    setUp(() {
      answer = jsonEncode({
        'id': 70,
        'trailId': 9,
        'trailName': 'Glenbarrow - Waterfall Loop',
        'title': 'Saturday waterfall walk',
        'scheduledAt': '2027-07-03T09:00:00Z',
        'organiserName': 'Mary',
        'going': 3,
        'interested': 2,
        'placesLeft': null,
        'status': 'SCHEDULED',
      });
    });

    test('is opened with the login token only if there is one', () async {
      expect((await api.fetchWalk(70)).interested, 2);
      expect(sent.last.url.path, '/api/walks/70');
      expect(sent.last.headers, isNot(contains('Authorization')));

      await api.fetchWalk(70, token: 'signed-token');
      expect(sent.last.headers['Authorization'], 'Bearer signed-token');
    });

    test('is created with its time in UTC and blank text left out', () async {
      final walk = NewWalk(
        trailId: 9,
        title: ' Saturday waterfall walk ',
        description: ' ',
        scheduledAt: DateTime.utc(2027, 7, 3, 9).toLocal(),
        meetingPoint: '',
      );
      final created = await api.create(walk, 'ref-1', 'signed-token');

      expect(sent.last.url.path, '/api/walks');
      expect(sent.last.headers['Authorization'], 'Bearer signed-token');
      expect(jsonDecode(sent.last.body), {
        'trailId': 9,
        'title': 'Saturday waterfall walk',
        'description': null,
        'scheduledAt': '2027-07-03T09:00:00.000Z',
        'meetingPoint': null,
        'maxAttendees': null,
        'clientRef': 'ref-1',
      });
      expect(walk.matches(created), isTrue);
    });

    test('is answered, left and cancelled with the login token', () async {
      await api.respond(70, RsvpStatus.interested, 'signed-token');
      expect(jsonDecode(sent.last.body), {'status': 'INTERESTED'});
      await api.leave(70, 'signed-token');
      await api.cancel(70, 'signed-token');

      expect(
        [for (final r in sent) '${r.method} ${r.url.path}'],
        [
          'PUT /api/walks/70/rsvp',
          'DELETE /api/walks/70/rsvp',
          'POST /api/walks/70/cancel',
        ],
      );
      for (final request in sent) {
        expect(request.headers['Authorization'], 'Bearer signed-token');
      }
    });
  });

  test('the people coming are parsed', () async {
    answer = jsonEncode([
      {'displayName': 'Mary', 'status': 'GOING', 'organiser': true},
      {'displayName': 'Tom', 'status': 'INTERESTED', 'organiser': false},
    ]);

    final people = await api.fetchAttendees(70, 'signed-token');

    expect(sent.single.url.path, '/api/walks/70/attendees');
    expect([for (final p in people) p.name], ['Mary', 'Tom']);
    expect(people.first.organiser, isTrue);
    expect(people.last.status, RsvpStatus.interested);
  });
}
