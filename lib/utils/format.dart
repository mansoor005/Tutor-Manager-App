// Display formatting and user-input parsing. Always en_US.
// Pure Dart (intl only): no Flutter imports.

import 'package:intl/intl.dart';

import 'dates.dart';

const String _locale = 'en_US';

final NumberFormat _moneyNumber = NumberFormat('#,##0.##', _locale);

/// "Rs 12,500", "$ 40.5", "-£ 300". Up to 2 decimals.
/// An empty symbol gives just the number.
String money(double amount, String symbol) {
  if (amount.isNaN || amount.isInfinite) amount = 0;
  final rounded = (amount * 100).roundToDouble() / 100;
  final negative = rounded < 0;
  final number = _moneyNumber.format(rounded.abs());
  final sym = symbol.trim();
  final body = sym.isEmpty ? number : '$sym $number';
  return negative ? '-$body' : body;
}

/// Compact number for chart labels: 950, 12k, 1.5k, 1.2M.
String compactAmount(double value) {
  if (value.isNaN || value.isInfinite) return '0';
  final v = value.abs();
  final sign = value < 0 ? '-' : '';
  String trim(double x) {
    final s = x.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  if (v < 1000) return '$sign${v.round()}';
  if (v < 1000000) {
    final k = v / 1000;
    return '$sign${k >= 100 ? k.round() : trim(k)}k';
  }
  final m = v / 1000000;
  return '$sign${m >= 100 ? m.round() : trim(m)}M';
}

/// Parses a user-typed amount like " 12,500 ". Null if not a finite number.
double? parseAmount(String? text) {
  if (text == null) return null;
  final v = double.tryParse(text.replaceAll(',', '').trim());
  if (v == null || v.isNaN || v.isInfinite) return null;
  return v;
}

/// "20 Nov 2026" from "yyyy-MM-dd". Falls back to the raw text.
String formatDate(String ymdText) {
  final d = parseYmd(ymdText);
  return d == null ? ymdText : DateFormat('d MMM yyyy', _locale).format(d);
}

/// "Fri, 20 Nov 2026".
String formatDateWithDay(String ymdText) {
  final d = parseYmd(ymdText);
  return d == null ? ymdText : DateFormat('EEE, d MMM yyyy', _locale).format(d);
}

/// "20 Nov".
String formatDayMonth(String ymdText) {
  final d = parseYmd(ymdText);
  return d == null ? ymdText : DateFormat('d MMM', _locale).format(d);
}

/// "November 2026" from "yyyy-MM".
String formatMonth(String month) {
  final d = parseYmd(monthStart(month));
  return d == null ? month : DateFormat('MMMM yyyy', _locale).format(d);
}

/// "Nov" from "yyyy-MM".
String formatMonthShort(String month) {
  final d = parseYmd(monthStart(month));
  return d == null ? month : DateFormat('MMM', _locale).format(d);
}

/// "5:00 PM" from "HH:mm". Empty string for null/invalid.
String formatTime(String? hhmm) {
  final t = parseTime(hhmm);
  if (t == null) return '';
  final h12 = t.$1 % 12 == 0 ? 12 : t.$1 % 12;
  final ampm = t.$1 < 12 ? 'AM' : 'PM';
  return '$h12:${t.$2.toString().padLeft(2, '0')} $ampm';
}

/// Parses "HH:mm" into (hour, minute), or null if invalid.
(int, int)? parseTime(String? hhmm) {
  if (hhmm == null) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return (h, min);
}

/// "HH:mm" from hour and minute.
String hhmm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// "Mon, Wed, Fri" from weekday numbers (1 = Mon .. 7 = Sun).
String formatScheduleDays(List<int> days) {
  final sorted = days.where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
  return sorted.map((d) => weekdayShort[d - 1]).join(', ');
}

/// "1 class" / "3 classes" style pluralisation.
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';
