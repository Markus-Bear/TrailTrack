import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/trail_detail.dart';

void main() {
  test('times from the register are shortened', () {
    const shorter = {
      '1 hour': '1 h',
      '2 hours': '2 h',
      '2 hours  ': '2 h',
      '30 mins': '30 min',
      '15 mins': '15 min',
      '1 hour 30 minutes': '1 h 30 min',
      '3 hours 30 minutes': '3 h 30 min',
      '1.5 hours': '1 h 30 min',
    };
    shorter.forEach((text, short) => expect(shortDuration(text), short));
  });

  test('a time in any other form stays as it is', () {
    for (final text in [
      '3.75 days',
      '4 days',
      '1 hour or more',
      '2.25 hours',
    ]) {
      expect(shortDuration(text), text);
    }
  });

  test('a missing time is a dash', () {
    expect(shortDuration(null), '-');
    expect(shortDuration(' '), '-');
  });
}
