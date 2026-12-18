import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/trail.dart';
import 'package:trailtrack/models/trail_detail.dart';

void main() {
  group('ConditionReport', () {
    test('parses a report from the API', () {
      final report = ConditionReport.fromJson({
        'id': 3,
        'trailId': 9,
        'conditionType': 'FALLEN_TREE',
        'severity': 'HIGH',
        'note': 'Blocks the path',
        'status': 'OPEN',
        'reportedAt': '2026-10-23T07:40:32Z',
      });

      expect(report.conditionType, ConditionType.fallenTree);
      expect(report.severity, Severity.high);
      expect(report.summary, 'Fallen tree, high');
      expect(report.reportedAt, DateTime.utc(2026, 10, 23, 7, 40, 32));
    });

    test('parses the trail name and location, which are optional', () {
      final located = ConditionReport.fromJson({
        'id': 5,
        'trailId': 10,
        'trailName': ' Glenbarrow - Eco Walk ',
        'conditionType': 'MUD',
        'severity': 'LOW',
        'reportedAt': '2026-10-23T07:40:32Z',
        'location': {'latitude': 53.1227, 'longitude': -7.4502},
      });
      final unlocated = ConditionReport.fromJson({
        'id': 6,
        'conditionType': 'MUD',
        'severity': 'LOW',
        'reportedAt': '2026-10-23T07:40:32Z',
      });

      expect(located.trailId, 10);
      expect(located.trailName, 'Glenbarrow - Eco Walk');
      expect(located.location, const LatLng(53.1227, -7.4502));
      expect(unlocated.location, isNull);
      expect(unlocated.trailName, isNull);
    });

    test('worst first means closures, then the severity, then the newest', () {
      ConditionReport report(int id, ConditionType type, Severity? severity) =>
          ConditionReport(
            id: id,
            conditionType: type,
            severity: severity,
            note: null,
            reportedAt: DateTime.utc(2026, 10, id),
          );
      final reports = [
        report(5, ConditionType.clear, null),
        report(4, ConditionType.mud, Severity.low),
        report(3, ConditionType.flooding, Severity.high),
        report(2, ConditionType.fallenTree, Severity.high),
        report(1, ConditionType.closure, Severity.low),
      ]..sort(ConditionReport.worstFirst);

      expect(reports.map((r) => r.id), [1, 3, 2, 4, 5]);
    });

    test('a clear report has no pin, even with a location', () {
      ConditionReport report(ConditionType type) => ConditionReport(
        id: 7,
        conditionType: type,
        severity: null,
        note: null,
        reportedAt: DateTime.utc(2026, 10, 23),
        location: const LatLng(53.1227, -7.4502),
      );

      expect(report(ConditionType.clear).pin, isNull);
      expect(report(ConditionType.mud).pin, const LatLng(53.1227, -7.4502));
    });

    test('a clear report has no severity', () {
      final report = ConditionReport.fromJson({
        'id': 4,
        'conditionType': 'CLEAR',
        'severity': null,
        'reportedAt': '2026-10-23T07:40:32Z',
      });

      expect(report.severity, isNull);
      expect(report.summary, 'Clear');
    });
  });

  test('timeAgo says how long ago a report was made', () {
    final now = DateTime(2026, 10, 23, 12);

    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now), 'just now');
    expect(
      timeAgo(now.subtract(const Duration(minutes: 5)), now),
      '5 minutes ago',
    );
    expect(timeAgo(now.subtract(const Duration(hours: 1)), now), '1 hour ago');
    expect(timeAgo(now.subtract(const Duration(hours: 30)), now), 'yesterday');
    expect(timeAgo(now.subtract(const Duration(days: 4)), now), '4 days ago');
  });

  test(
    'TrailDetail parses the detail response, treating blank text as missing',
    () {
      final detail = TrailDetail.fromJson({
        'id': 9,
        'name': 'Glenbarrow - Waterfall Loop ',
        'difficulty': 'Moderate',
        'lengthKm': 3.2,
        'timeToComplete': '1 hour',
        'description': 'A loop past the waterfall.',
        'website': '  ',
        'waymarkColour': 'blue',
        'currentConditions': [],
        'recentReports': [
          {
            'id': 3,
            'conditionType': 'MUD',
            'severity': 'MODERATE',
            'reportedAt': '2026-10-23T07:40:32Z',
          },
        ],
      });

      expect(detail.name, 'Glenbarrow - Waterfall Loop');
      expect(detail.difficulty, Difficulty.moderate);
      expect(detail.website, isNull);
      expect(detail.recentReports.single.conditionType, ConditionType.mud);
    },
  );
}
