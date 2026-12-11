import 'package:intl/intl.dart';

import '../config/app_config.dart';
import 'time.dart';

/// All display formatting in one place.
abstract final class Fmt {
  static final _int = NumberFormat('#,##0');
  static final _dec1 = NumberFormat('#,##0.0');
  static final _dec2 = NumberFormat('#,##0.00');
  static final _dateTime = DateFormat('d MMM yyyy, HH:mm');
  static final _date = DateFormat('d MMM yyyy');
  static final _time = DateFormat('HH:mm');
  static final _timeSec = DateFormat('HH:mm:ss');
  static final _short = DateFormat('d MMM');
  static final _weekday = DateFormat('EEE');

  static const dash = '—';

  /// "kr 1,248"
  static String money(num? v) =>
      v == null ? dash : '${AppConfig.currency} ${_int.format(v.round())}';

  static String number(num? v) => v == null ? dash : _int.format(v);
  static String decimal(num? v, [int digits = 1]) =>
      v == null ? dash : (digits == 2 ? _dec2 : _dec1).format(v);

  static String percent(double fraction, [int digits = 0]) =>
      '${(fraction * 100).toStringAsFixed(digits)}%';

  static String km(num? v) => v == null ? dash : '${_dec1.format(v)} km';

  static String minutes(int? m) {
    if (m == null) return dash;
    if (m < 60) return '$m min';
    final h = m ~/ 60;
    final r = m % 60;
    return r == 0 ? '$h h' : '$h h $r min';
  }

  static String dateTime(DateTime? d) =>
      d == null ? dash : _dateTime.format(wallTime(d));
  static String date(DateTime? d) =>
      d == null ? dash : _date.format(wallTime(d));
  static String time(DateTime? d) =>
      d == null ? dash : _time.format(wallTime(d));
  static String timeSeconds(DateTime? d) =>
      d == null ? dash : _timeSec.format(wallTime(d));
  static String shortDate(DateTime? d) =>
      d == null ? dash : _short.format(wallTime(d));
  static String weekday(DateTime? d) =>
      d == null ? dash : _weekday.format(wallTime(d));

  /// "just now", "5 min ago", "3 h ago", or the date for older values.
  static String ago(DateTime? d, {DateTime? now}) {
    if (d == null) return dash;
    final diff = (now ?? DateTime.now()).difference(d);
    if (diff.inSeconds < 45) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    if (diff.inDays < 7) return '${diff.inDays} d ago';
    return date(d);
  }

  /// "inProgress" -> "In progress", "pending_review" -> "Pending review".
  static String humanize(String s) {
    if (s.isEmpty) return s;
    final spaced = s
        .replaceAll('_', ' ')
        .replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (m) => ' ');
    final lower = spaced.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  /// Short form of a Firestore id for tables ("a1b2c3d4").
  static String shortId(String id) => id.length <= 8 ? id : id.substring(0, 8);
}
