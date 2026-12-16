import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/config.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/services/walk_api.dart';

/// Whether the server may be written to.
const _write = bool.fromEnvironment('SMOKE_WRITE');

void main() {
  final trailApi = TrailApi();

  test('the map, search and trail page can be read from $apiBaseUrl', () async {
    final trails = await trailApi.fetchTrails();
    final trail = trails.firstWhere((t) => t.name.contains('Waterfall Loop'));
    expect(trail.lines, isNotEmpty);

    final detail = await trailApi.fetchTrailDetail(trail.id);
    expect(detail.name, trail.name);
    expect(detail.sharedPaths, isNotEmpty);

    final near = await trailApi.searchTrails(
      near: trail.trailhead,
      radiusKm: 5,
    );
    expect(near.map((t) => t.id), contains(trail.id));
  });

  test('upcoming walks can be read', () async {
    final walks = await WalkApi().fetchUpcoming(
      near: const LatLng(53.1227, -7.4503),
      radiusKm: 25,
    );
    expect(walks.every((w) => w.distanceKm != null), isTrue);
  });

  test('a new user can report a condition and see it', () async {
    final session = await AuthApi().register(
      displayName: 'App Smoke',
      email: 'app-smoke-${newClientRef()}@example.com',
      password: 'smoke test password',
    );
    expect(await WalkApi().fetchMine(session.accessToken), isEmpty);
    final trail = (await trailApi.fetchTrails()).first;

    final sent = await ReportApi().submit(
      trailId: trail.id,
      token: session.accessToken,
      conditionType: ConditionType.mud,
      severity: Severity.low,
      note: 'Smoke test',
      clientRef: newClientRef(),
      location: trail.trailhead,
    );

    final detail = await trailApi.fetchTrailDetail(trail.id);
    final shown = detail.recentReports.firstWhere((r) => r.id == sent.id);
    expect(shown.note, 'Smoke test');
    expect(shown.location, isNotNull);
  }, skip: _write ? false : 'Only reads from this server');
}
