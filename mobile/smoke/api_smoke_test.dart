import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/config.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/new_walk.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/walk.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/trail_api.dart';
import 'package:trailtrack/services/walk_api.dart';

/// Whether the server may be written to.
const _write = bool.fromEnvironment('SMOKE_WRITE');

Future<AuthSession> _newUser(String name) => AuthApi().register(
  displayName: name,
  email: 'app-smoke-${newClientRef()}@example.com',
  password: 'smoke test password',
);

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

    final rated = await trailApi.searchTrails(
      difficulties: {Difficulty.easy, Difficulty.challenging},
    );
    expect(rated.map((t) => t.difficulty).toSet(), {
      Difficulty.easy,
      Difficulty.challenging,
    });
  });

  test('upcoming walks can be read', () async {
    final walks = await WalkApi().fetchUpcoming(
      near: const LatLng(53.1227, -7.4503),
      radiusKm: 25,
    );
    // A failed request throws, so an empty list here still means it worked.
    expect(walks, isA<List<WalkSummary>>());
    expect(walks.every((w) => w.distanceKm != null), isTrue);
  });

  test('a new user can report a condition and see it', () async {
    final session = await _newUser('App Smoke');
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

  test('a walk can be created, found, joined, left and cancelled', () async {
    final api = WalkApi();
    final organiser = (await _newUser('App Organiser')).accessToken;
    final walker = (await _newUser('App Walker')).accessToken;
    expect(await api.fetchMine(walker), isEmpty);
    final trail = (await trailApi.fetchTrails()).firstWhere(
      (t) => t.trailhead != null,
    );
    final planned = NewWalk(
      trailId: trail.id,
      title: 'App smoke walk',
      description: 'An easy loop',
      scheduledAt: DateTime.utc(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day + 3,
        10,
      ),
      meetingPoint: 'The car park',
      maxAttendees: 2,
    );

    final clientRef = newClientRef();
    final walk = await api.create(planned, clientRef, organiser);
    expect(planned.matches(walk), isTrue);
    expect((await api.create(planned, clientRef, organiser)).id, walk.id);

    final nearby = await api.fetchUpcoming(
      thisWeek: true,
      near: trail.trailhead,
      radiusKm: 1,
    );
    expect(nearby.singleWhere((w) => w.id == walk.id).distanceKm, 0);
    expect((await api.fetchWalk(walk.id)).meetingPoint, isNull);

    final joined = await api.respond(walk.id, RsvpStatus.going, walker);
    expect(joined.isFull, isTrue);
    expect(
      [for (final p in await api.fetchAttendees(walk.id, walker)) p.name],
      ['App Organiser', 'App Walker'],
    );
    expect((await api.leave(walk.id, walker)).myRsvp, isNull);
    await api.respond(walk.id, RsvpStatus.interested, walker);

    await api.cancel(walk.id, organiser);
    final mine = (await api.fetchMine(walker)).single;
    expect(mine.status, WalkStatus.cancelled);
    expect(mine.myRsvp, RsvpStatus.interested);
  }, skip: _write ? false : 'Only reads from this server');
}
