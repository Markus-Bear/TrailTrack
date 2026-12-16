import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/services/walk_api.dart';

void main() {
  late List<http.Request> sent;
  late WalkApi api;

  setUp(() {
    sent = [];
    api = WalkApi(
      baseUrl: 'http://backend',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response('[]', 200);
      }),
    );
  });

  test('upcoming walks are asked for without a login', () async {
    expect(await api.fetchUpcoming(), isEmpty);
    expect(sent.single.url.toString(), 'http://backend/api/walks');
    expect(sent.single.headers, isNot(contains('Authorization')));
  });

  test('the filters are sent as parameters', () async {
    await api.fetchUpcoming(thisWeek: true);
    expect(sent.last.url.queryParameters, {'thisWeek': 'true'});

    await api.fetchUpcoming(near: const LatLng(53.1, -7.4), radiusKm: 25);
    expect(sent.last.url.queryParameters, {
      'lat': '53.1',
      'lon': '-7.4',
      'radiusKm': '25.0',
    });
  });

  test("the user's own walks are asked for with the login token", () async {
    await api.fetchMine('signed-token');
    expect(sent.single.url.path, '/api/walks/mine');
    expect(sent.single.headers['Authorization'], 'Bearer signed-token');
  });
}
