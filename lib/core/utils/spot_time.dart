/// Spot-local wall-clock time.
///
/// Forecast hours, tides and moon events are shown in the time zone of the
/// fishing spot, not the phone. We store them in UTC-kind [DateTime]s whose
/// fields equal the spot's wall clock, so arithmetic is free of device DST
/// jumps and `DateFormat` prints the spot's own hours and minutes.
abstract final class SpotTime {
  /// Parses an Open-Meteo local string like `2026-12-05T15:00` or `2026-12-05`.
  static DateTime parse(String value) {
    final p = DateTime.parse(value);
    return DateTime.utc(p.year, p.month, p.day, p.hour, p.minute, p.second);
  }

  static DateTime fromUtc(DateTime utc, int offsetSeconds) =>
      utc.toUtc().add(Duration(seconds: offsetSeconds));

  static DateTime toUtc(DateTime spot, int offsetSeconds) =>
      spot.subtract(Duration(seconds: offsetSeconds));

  static DateTime now(int offsetSeconds) => fromUtc(DateTime.now().toUtc(), offsetSeconds);

  static DateTime dayOf(DateTime spot) => DateTime.utc(spot.year, spot.month, spot.day);

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// Minutes since the spot's midnight of [day].
  static int minuteOfDay(DateTime spot, DateTime day) => spot.difference(dayOf(day)).inMinutes;
}
