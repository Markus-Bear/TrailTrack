import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/irish_time.dart';

void main() {
  test('Irish clocks are on UTC in winter and an hour ahead in summer', () {
    expect(irishClock(DateTime.utc(2027, 1, 3, 10)).hour, 10);
    expect(irishClock(DateTime.utc(2027, 7, 3, 10)).hour, 11);
  });

  test('the clocks change at 01:00 UTC on the last Sundays', () {
    expect(irishClock(DateTime.utc(2027, 3, 28, 0, 59)).hour, 0);
    expect(irishClock(DateTime.utc(2027, 3, 28, 1)).hour, 2);
    expect(irishClock(DateTime.utc(2027, 10, 31, 0, 59)).hour, 1);
    expect(irishClock(DateTime.utc(2027, 10, 31, 1)).hour, 1);
    // A month whose last day is not its last Sunday.
    expect(irishClock(DateTime.utc(2026, 3, 29, 1)).hour, 2);
    expect(irishClock(DateTime.utc(2026, 10, 25, 1)).hour, 1);
  });

  test('a time on an Irish clock is turned into the right moment', () {
    expect(
      fromIrishClock(DateTime(2027, 1, 3, 10, 30)),
      DateTime.utc(2027, 1, 3, 10, 30),
    );
    expect(
      fromIrishClock(DateTime(2027, 7, 3, 10, 30)),
      DateTime.utc(2027, 7, 3, 9, 30),
    );
    for (final clock in [
      DateTime.utc(2027, 3, 28, 0, 30),
      DateTime.utc(2027, 3, 28, 3),
      DateTime.utc(2027, 10, 31, 0, 30),
      DateTime.utc(2027, 10, 31, 2),
    ]) {
      expect(irishClock(fromIrishClock(clock)), clock);
    }
  });
}
