import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';

Map<String, dynamic> feature({
  Map<String, dynamic>? geometry,
  String? difficulty = 'Moderate',
  num? lengthKm = 4.4,
  String name = 'Collins Bog Loop',
  String? waymarkColour = 'green',
  String? worstType,
  int? moreConditions,
  bool? closed,
}) => {
  'type': 'Feature',
  'id': 19,
  'properties': {
    'name': name,
    'difficulty': difficulty,
    'lengthKm': lengthKm,
    'waymarkColour': waymarkColour,
    if (worstType != null)
      'worstCondition': {
        'id': 5,
        'conditionType': worstType,
        'severity': worstType == 'CLEAR' ? null : 'HIGH',
        'reportedAt': '2026-12-18T09:00:00Z',
      },
    'moreConditions': ?moreConditions,
    'closed': ?closed,
  },
  'geometry':
      geometry ??
      {
        'type': 'MultiLineString',
        'coordinates': [
          [
            [-7.35, 52.91],
            [-7.36, 52.92],
          ],
          [
            [-7.40, 52.95],
            [-7.41, 52.96],
          ],
        ],
      },
};

void main() {
  group('Trail.fromFeature', () {
    test('parses attributes, trimming stray spaces from the name', () {
      final trail = Trail.fromFeature(
        feature(name: 'Derryounce Bog Lake Walk '),
      );
      expect(trail.id, 19);
      expect(trail.name, 'Derryounce Bog Lake Walk');
      expect(trail.difficulty, Difficulty.moderate);
      expect(trail.lengthKm, 4.4);
      expect(trail.waymarkColour, WaymarkColour.green);
    });

    test('parses the worst condition and whether the route is closed, and a '
        'clear report is no problem', () {
      final closed = Trail.fromFeature(
        feature(worstType: 'CLOSURE', moreConditions: 2, closed: true),
      );
      expect(closed.worstProblem?.conditionType, ConditionType.closure);
      expect(closed.moreConditions, 2);
      expect(closed.closed, isTrue);

      final reported = Trail.fromFeature(feature(worstType: 'CLOSURE'));
      expect(reported.worstProblem?.conditionType, ConditionType.closure);
      expect(reported.closed, isFalse);

      final clear = Trail.fromFeature(feature(worstType: 'CLEAR'));
      expect(clear.worstCondition?.conditionType, ConditionType.clear);
      expect(clear.worstProblem, isNull);
      expect(clear.closed, isFalse);

      final none = Trail.fromFeature(feature());
      expect(none.worstCondition, isNull);
      expect(none.moreConditions, 0);
    });

    test('a missing waymark colour is unknown and a missing length is '
        'allowed', () {
      final trail = Trail.fromFeature(
        feature(waymarkColour: null, lengthKm: null),
      );
      expect(trail.waymarkColour, WaymarkColour.unknown);
      expect(trail.lengthKm, isNull);
    });

    test('parses a MultiLineString into separate lines and a LineString '
        'into one, swapping GeoJSON [lon, lat] into LatLng(lat, lon)', () {
      final multi = Trail.fromFeature(feature());
      expect(multi.lines, hasLength(2));
      expect(multi.lines[1], hasLength(2));
      expect(multi.lines.first.first, const LatLng(52.91, -7.35));

      final single = Trail.fromFeature(
        feature(
          geometry: {
            'type': 'LineString',
            'coordinates': [
              [-7.35, 52.91],
              [-7.36, 52.92],
            ],
          },
        ),
      );
      expect(single.lines, hasLength(1));
      expect(single.lines.single.first, const LatLng(52.91, -7.35));
    });

    test('rejects non-line geometry', () {
      expect(
        () => Trail.fromFeature(
          feature(
            geometry: {
              'type': 'Point',
              'coordinates': [-7.35, 52.91],
            },
          ),
        ),
        throwsFormatException,
      );
    });
  });

  test('Difficulty.parse matches the register values case-insensitively and '
      'falls back to unknown', () {
    expect(Difficulty.parse('Easy'), Difficulty.easy);
    expect(Difficulty.parse('challenging'), Difficulty.challenging);
    expect(Difficulty.parse('Strenuous'), Difficulty.unknown);
    expect(Difficulty.parse(null), Difficulty.unknown);
  });

  test('listFromFeatureCollection parses every feature', () {
    final trails = Trail.listFromFeatureCollection({
      'type': 'FeatureCollection',
      'features': [feature(), feature()],
    });
    expect(trails, hasLength(2));
  });
}
