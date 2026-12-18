import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/main.dart';

void main() {
  testWidgets('the date picker writes the day before the month and starts '
      'weeks on Monday', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: TrailTrackApp.locale,
        supportedLocales: const [TrailTrackApp.locale],
        localizationsDelegates: TrailTrackApp.localizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDatePicker(
              context: context,
              initialDate: DateTime(2026, 12, 17),
              firstDate: DateTime(2026),
              lastDate: DateTime(2027),
            ),
            child: const Text('Pick'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();

    expect(find.text('Thu 17 Dec'), findsOneWidget);
    // The first column of the month is Monday: 30 November.
    final firstOfDecember = tester.getTopLeft(find.text('1'));
    final mondays = find.text('M');
    expect(tester.getTopLeft(mondays).dx, lessThan(firstOfDecember.dx));
  });
}
