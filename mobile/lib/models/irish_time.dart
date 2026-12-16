/// The date and time on a clock in Ireland at [instant], whatever the
/// phone's own time zone is.
DateTime irishClock(DateTime instant) {
  final utc = instant.toUtc();
  return utc.add(Duration(hours: _isSummerTime(utc) ? 1 : 0));
}

/// The moment when a clock in Ireland shows the given date and time, in UTC.
/// In the hour that happens twice in October, the first one.
///
/// @param clock the date and time, whose own time zone is ignored
DateTime fromIrishClock(DateTime clock) {
  final asUtc = DateTime.utc(
    clock.year,
    clock.month,
    clock.day,
    clock.hour,
    clock.minute,
  );
  final inSummer = asUtc.subtract(const Duration(hours: 1));
  return _isSummerTime(inSummer) ? inSummer : asUtc;
}

/// Summer time runs from 01:00 UTC on the last Sunday in March to 01:00 UTC on
/// the last Sunday in October.
bool _isSummerTime(DateTime utc) =>
    !utc.isBefore(_lastSunday(utc.year, 3)) &&
    utc.isBefore(_lastSunday(utc.year, 10));

/// 01:00 UTC on the last Sunday of a month with 31 days.
DateTime _lastSunday(int year, int month) {
  final last = DateTime.utc(year, month, 31, 1);
  return last.subtract(Duration(days: last.weekday % 7));
}
