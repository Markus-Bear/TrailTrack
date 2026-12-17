import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/widgets/condition_style.dart';

ConditionReport _report(ConditionType type, Severity? severity) =>
    ConditionReport(
      id: 1,
      conditionType: type,
      severity: severity,
      note: null,
      reportedAt: DateTime(2026, 12, 17, 10),
    );

void main() {
  test('a report has the colours of its severity', () {
    expect(
      [
        for (final severity in Severity.values)
          ConditionColours.of(_report(ConditionType.mud, severity)),
      ],
      [ConditionColours.low, ConditionColours.moderate, ConditionColours.high],
    );
  });

  test('without a severity only a clear trail looks clear', () {
    for (final type in ConditionType.values) {
      expect(
        ConditionColours.of(_report(type, null)),
        type == ConditionType.clear
            ? ConditionColours.clear
            : ConditionColours.unknown,
      );
    }
  });

  testWidgets('a tile shows its words apart but is read out as one label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final wide in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: ConditionTile(
            _report(ConditionType.fallenTree, Severity.high),
            now: DateTime(2026, 12, 17, 12),
            wide: wide,
          ),
        ),
      );
      expect(find.text('Fallen tree'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Fallen tree, high, 2 hours ago'),
        findsOneWidget,
      );
    }
    semantics.dispose();
  });

  testWidgets('a tile and a pill of a clear trail have no severity', (
    tester,
  ) async {
    final report = _report(ConditionType.clear, null);
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            ConditionTile(report, now: DateTime(2026, 12, 17, 12)),
            ConditionPill(report),
          ],
        ),
      ),
    );

    expect(find.text('Clear'), findsNWidgets(2));
    expect(find.text('2 hours ago'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
  });
}
