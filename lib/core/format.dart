import 'package:intl/intl.dart';

import 'config.dart';

/// Offset of Oslo from UTC at [utc] (CET +1, CEST +2).
Duration osloOffset(DateTime utc) {
  final u = utc.toUtc();
  DateTime lastSunday(int month) {
    var d = DateTime.utc(u.year, month + 1, 0, 1);
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  final dst = !u.isBefore(lastSunday(3)) && u.isBefore(lastSunday(10));
  return Duration(hours: dst ? 2 : 1);
}

/// Converts an instant to the "wall clock" used by the panel.
DateTime toBiz(DateTime d) {
  if (!kUseOsloTime) return d.toLocal();
  final u = d.toUtc();
  return u.add(osloOffset(u));
}

/// Start (as a real instant) of the business day [daysAgo] days before now.
DateTime startOfDay({int daysAgo = 0, DateTime? now}) {
  final base = now ?? DateTime.now();
  if (!kUseOsloTime) {
    final l = base.toLocal();
    return DateTime(l.year, l.month, l.day - daysAgo);
  }
  final b = toBiz(base);
  final midnight = DateTime.utc(b.year, b.month, b.day - daysAgo);
  return midnight.subtract(osloOffset(midnight));
}

/// yyyy-MM-dd of a business day (used to bucket rides into days).
String dayKey(DateTime d) => DateFormat('yyyy-MM-dd').format(toBiz(d));

String fmtDateTime(DateTime? d) =>
    d == null ? '-' : DateFormat('d MMM yyyy, HH:mm').format(toBiz(d));
String fmtDate(DateTime? d) =>
    d == null ? '-' : DateFormat('d MMM yyyy').format(toBiz(d));
String fmtTime(DateTime? d) =>
    d == null ? '-' : DateFormat('HH:mm').format(toBiz(d));

String fmtMoney(num amount, [String currency = 'NOK']) {
  final n = NumberFormat.decimalPattern().format(amount.round());
  return currency == 'NOK' ? 'kr $n' : '$n $currency';
}

String fmtKm(num km) => '${km.toStringAsFixed(1)} km';

String timeAgo(DateTime? d) {
  if (d == null) return '-';
  final diff = DateTime.now().difference(d);
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) return '${diff.inDays} d ago';
  return fmtDate(d);
}

String shortId(String id) => id.length <= 6 ? id : id.substring(0, 6).toUpperCase();

String capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// "inProgress" -> "In progress".
String humanize(String s) {
  final spaced = s
      .replaceAll('_', ' ')
      .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');
  return capitalize(spaced.toLowerCase());
}
