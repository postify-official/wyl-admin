import '../config/app_config.dart';

/// Norwegian wall-clock time (CET/CEST) for [instant]. The returned value is
/// flagged UTC but its fields hold the Oslo wall time, so a DateFormat prints
/// it as is. Same rule as FareCalculator.osloTime in the passenger app.
DateTime osloTime(DateTime instant) {
  final u = instant.toUtc();
  DateTime lastSunday(int month) {
    var d = DateTime.utc(u.year, month + 1, 0, 1);
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  final dst = !u.isBefore(lastSunday(3)) && u.isBefore(lastSunday(10));
  return u.add(Duration(hours: dst ? 2 : 1));
}

/// The wall time used for display and day boundaries.
DateTime wallTime(DateTime instant) =>
    AppConfig.useOsloTime ? osloTime(instant) : instant.toLocal();

/// The real instant (UTC) at which the business day of [wallDay] starts
/// (00:00 in Oslo, or in the device zone when [AppConfig.useOsloTime] is off).
DateTime startOfBusinessDay(DateTime wallDay) {
  if (!AppConfig.useOsloTime) {
    return DateTime(wallDay.year, wallDay.month, wallDay.day).toUtc();
  }
  final midnight = DateTime.utc(wallDay.year, wallDay.month, wallDay.day);
  for (final hours in const [2, 1]) {
    final candidate = midnight.subtract(Duration(hours: hours));
    if (osloTime(candidate) == midnight) return candidate;
  }
  return midnight.subtract(const Duration(hours: 1));
}

/// Start of the business day that contains [instant].
DateTime startOfDayContaining(DateTime instant) =>
    startOfBusinessDay(wallTime(instant));

/// Start of the business day [daysAgo] days before the one containing [now].
DateTime startOfDaysAgo(DateTime now, int daysAgo) {
  final w = wallTime(now);
  return startOfBusinessDay(DateTime.utc(w.year, w.month, w.day - daysAgo));
}
