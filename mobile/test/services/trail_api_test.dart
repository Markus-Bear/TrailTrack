import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/services/trail_api.dart';

import '../helpers/fake_trail_store.dart';

void main() {
  const body = {
    'type': 'FeatureCollection',
    'features': [
      {
        'type': 'Feature',
        'id': 1,
        'properties': {
          'name': 'Waterfall Loop',
          'difficulty': 'Easy',
          'lengthKm': 2.0,
        },
        'geometry': {
          'type': 'MultiLineString',
          'coordinates': [
            [
              [-7.5, 53.1],
              [-7.6, 53.2],
            ],
          ],
        },
      },
    ],
  };

  test('fetchTrails calls /api/trails and parses the response', () async {
    late Uri requested;
    final api = TrailApi(
      baseUrl: 'http://example.test',
      client: MockClient((request) async {
        requested = request.url;
        return http.Response(jsonEncode(body), 200);
      }),
    );

    final trails = await api.fetchTrails();

    expect(requested.toString(), 'http://example.test/api/trails');
    expect(trails.single.name, 'Waterfall Loop');
  });

  test('fetchTrails throws TrailApiException on a server error or when the '
      'server is unreachable', () async {
    final failing = TrailApi(
      baseUrl: 'http://example.test',
      client: MockClient((_) async => http.Response('oops', 500)),
    );
    await expectLater(failing.fetchTrails(), throwsA(isA<TrailApiException>()));

    final unreachable = TrailApi(
      baseUrl: 'http://example.test',
      client: MockClient((_) async => throw http.ClientException('no route')),
    );
    await expectLater(
      unreachable.fetchTrails(),
      throwsA(isA<TrailApiException>()),
    );
  });

  test(
    'fetchTrailDetail calls /api/trails/{id} and parses the detail',
    () async {
      Uri? requested;
      final api = TrailApi(
        baseUrl: 'http://backend',
        client: MockClient((request) async {
          requested = request.url;
          return http.Response(
            jsonEncode({
              'id': 9,
              'name': 'Glenbarrow - Waterfall Loop',
              'difficulty': 'Moderate',
              'currentConditions': [],
              'recentReports': [],
              'sharedPaths': [
                {
                  'trailId': 10,
                  'name': 'Glenbarrow - Eco Walk',
                  'lengthKm': 2.5,
                },
              ],
              'closed': true,
              'closureReporters': 3,
            }),
            200,
          );
        }),
      );

      final detail = await api.fetchTrailDetail(9);

      expect(requested.toString(), 'http://backend/api/trails/9');
      expect(detail.name, 'Glenbarrow - Waterfall Loop');
      expect(detail.sharedPaths.single.trailId, 10);
      expect(detail.sharedPaths.single.name, 'Glenbarrow - Eco Walk');
      expect(detail.sharedPaths.single.lengthKm, 2.5);
      expect(detail.closed, isTrue);
      expect(detail.closureReporters, 3);
    },
  );

  test('fetchTrailDetail reports a trail that does not exist', () async {
    final api = TrailApi(
      baseUrl: 'http://backend',
      client: MockClient((_) async => http.Response('{}', 404)),
    );

    expect(
      api.fetchTrailDetail(999),
      throwsA(
        isA<TrailApiException>().having((e) => e.notFound, 'notFound', true),
      ),
    );
  });

  test(
    'searchTrails sends the name, difficulty and distance as parameters',
    () async {
      final requested = <Uri>[];
      final api = TrailApi(
        baseUrl: 'http://backend',
        client: MockClient((request) async {
          requested.add(request.url);
          return http.Response(
            jsonEncode([
              {
                'id': 9,
                'name': 'Glenbarrow - Waterfall Loop',
                'difficulty': 'Moderate',
                'lengthKm': 3.2,
                'distanceKm': 1.25,
                'worstCondition': {
                  'id': 3,
                  'conditionType': 'MUD',
                  'severity': 'HIGH',
                  'reportedAt': '2026-10-24T10:00:00Z',
                },
                'moreConditions': 2,
              },
            ]),
            200,
          );
        }),
      );

      final near = await api.searchTrails(
        query: ' glen ',
        difficulties: {Difficulty.easy, Difficulty.challenging},
        near: const LatLng(53.12272, -7.45026),
        radiusKm: 10,
      );
      await api.searchTrails(query: '  ');

      expect(requested[0].path, '/api/trails/search');
      expect(requested[0].queryParameters, {
        'q': 'glen',
        'difficulty': 'Easy,Challenging',
        'lat': '53.123',
        'lon': '-7.450',
        'radiusKm': '10.0',
      });
      expect(requested[1].queryParameters, isEmpty);
      expect(near.single.summary, 'Moderate | 3.2 km | 1.3 km away');
      expect(near.single.worstCondition!.summary, 'Mud, high');
      expect(near.single.moreConditions, 2);
    },
  );

  test(
    'fetchRoute returns one trail\'s lines and downloads the trails once',
    () async {
      var requests = 0;
      final api = TrailApi(
        baseUrl: 'http://route-cache.test',
        client: MockClient((_) async {
          requests++;
          return http.Response(jsonEncode(body), 200);
        }),
      );

      final route = await api.fetchRoute(1);
      final again = await api.fetchRoute(1);
      final missing = await api.fetchRoute(404);

      expect(route!.single.first, const LatLng(53.1, -7.5));
      expect(again, route);
      expect(missing, isNull);
      expect(requests, 1);
    },
  );

  test('downloaded trails can be read back without a signal, also after a '
      'restart', () async {
    final store = InMemoryTrailStore();
    final before = DateTime.now();
    await TrailApi(
      baseUrl: 'http://saved.test',
      store: store,
      client: MockClient((_) async => http.Response(jsonEncode(body), 200)),
    ).fetchTrails();

    // Another address stands for a new launch, with nothing in memory.
    final offline = TrailApi(
      baseUrl: 'http://saved-restarted.test',
      store: store,
      client: MockClient((_) async => throw http.ClientException('No signal')),
    );
    final saved = await offline.savedTrails();

    expect(saved!.trails.single.name, 'Waterfall Loop');
    expect(saved.savedAt.isBefore(before), isFalse);
    expect(await offline.fetchRoute(1), saved.trails.single.lines);
  });

  test('a failed or broken download leaves the saved trails alone', () async {
    final store = InMemoryTrailStore();
    final replies = [
      http.Response(jsonEncode(body), 200),
      http.Response('{}', 503),
      http.Response('{"features": [null]}', 200),
    ];
    final api = TrailApi(
      baseUrl: 'http://kept.test',
      store: store,
      client: MockClient((_) async => replies.removeAt(0)),
    );
    await api.fetchTrails();
    await expectLater(api.fetchTrails(), throwsA(isA<TrailApiException>()));
    await expectLater(api.fetchTrails(), throwsA(isA<TrailApiException>()));

    expect((await api.savedTrails())!.trails, hasLength(1));
  });

  test('saved trails that cannot be read or saved are ignored', () async {
    final store = InMemoryTrailStore()
      ..saved = (features: [<String, dynamic>{}], savedAt: DateTime.now());
    final api = TrailApi(
      baseUrl: 'http://unreadable.test',
      store: store,
      client: MockClient((_) async => http.Response(jsonEncode(body), 200)),
    );
    expect(await api.savedTrails(), isNull);
    store.broken = true;
    expect(await api.savedTrails(), isNull);
    expect(await api.fetchTrails(), hasLength(1));
    expect(await TrailApi().savedTrails(), isNull);
  });

  test('fetchRoute works without a signal once the map has loaded', () async {
    var online = true;
    final api = TrailApi(
      baseUrl: 'http://route-offline.test',
      client: MockClient((_) async {
        if (!online) throw http.ClientException('No signal');
        return http.Response(jsonEncode(body), 200);
      }),
    );
    await api.fetchTrails();
    online = false;

    expect(await api.fetchRoute(1), isNotEmpty);
  });
}
