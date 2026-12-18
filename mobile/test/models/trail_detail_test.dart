import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/models/trail_detail.dart';

void main() {
  test('times from the register are shortened, any other form stays as it is '
      'and a missing time is a dash', () {
    const expected = {
      '1 hour': '1 h',
      '2 hours': '2 h',
      '2 hours  ': '2 h',
      '30 mins': '30 min',
      '15 mins': '15 min',
      '1 hour 30 minutes': '1 h 30 min',
      '3 hours 30 minutes': '3 h 30 min',
      '1.5 hours': '1 h 30 min',
      '3.75 days': '3.75 days',
      '4 days': '4 days',
      '1 hour or more': '1 hour or more',
      '2.25 hours': '2.25 hours',
      ' ': '-',
    };
    expected.forEach(
      (text, short) => expect(shortDuration(text), short, reason: text),
    );
    expect(shortDuration(null), '-');
  });
}
