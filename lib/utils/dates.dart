// Date helpers. Dates are stored as "yyyy-MM-dd", months as "yyyy-MM".
// Plain text, no timezones; text comparison sorts correctly.
// Pure Dart: no Flutter imports.

/// Short weekday names indexed by DateTime.weekday - 1 (Mon = 1).
const List<String> weekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

String _two(int n) => n.toString().padLeft(2, '0');
String _four(int n) => n.toString().padLeft(4, '0');

/// "yyyy-MM-dd" for [d].
String ymd(DateTime d) => '${_four(d.year)}-${_two(d.month)}-${_two(d.day)}';

/// "yyyy-MM" for [d].
String ym(DateTime d) => '${_four(d.year)}-${_two(d.month)}';

String todayYmd() => ymd(DateTime.now());

String currentMonth() => ym(DateTime.now());

/// Month part ("yyyy-MM") of a "yyyy-MM-dd" string. Returns the input
/// unchanged if it is too short to contain a month.
String monthOf(String ymdText) =>
    ymdText.length >= 7 ? ymdText.substring(0, 7) : ymdText;

/// First day of a month as "yyyy-MM-dd".
String monthStart(String month) => '$month-01';

final RegExp _ymdRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final RegExp _ymRe = RegExp(r'^(\d{4})-(\d{2})$');

/// Parses "yyyy-MM-dd" into a local DateTime, or null if invalid.
DateTime? parseYmd(String? text) {
  if (text == null) return null;
  final m = _ymdRe.firstMatch(text.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final date = DateTime(y, mo, d);
  // Reject dates that rolled over, e.g. 2026-02-30.
  if (date.month != mo || date.day != d) return null;
  return date;
}

/// Parses "yyyy-MM" into (year, month), or null if invalid.
(int, int)? _parseYm(String text) {
  final m = _ymRe.firstMatch(text.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  if (mo < 1 || mo > 12) return null;
  return (y, mo);
}

/// True if [text] is a valid "yyyy-MM".
bool isValidMonth(String text) => _parseYm(text) != null;

/// Adds [n] months (may be negative) to a "yyyy-MM". Invalid input is
/// returned unchanged.
String addMonths(String month, int n) {
  final p = _parseYm(month);
  if (p == null) return month;
  final total = p.$1 * 12 + (p.$2 - 1) + n;
  final y = total ~/ 12;
  final mo = total % 12 + 1;
  return '${_four(y)}-${_two(mo)}';
}

/// All months from [from] to [to] inclusive, oldest first.
/// Empty if [from] is after [to] or either is invalid.
List<String> monthsInRange(String from, String to) {
  final a = _parseYm(from);
  final b = _parseYm(to);
  if (a == null || b == null) return const [];
  final start = a.$1 * 12 + (a.$2 - 1);
  final end = b.$1 * 12 + (b.$2 - 1);
  if (start > end) return const [];
  return [
    for (var t = start; t <= end; t++) '${_four(t ~/ 12)}-${_two(t % 12 + 1)}',
  ];
}

/// The later of two "yyyy-MM" strings.
String maxMonth(String a, String b) => a.compareTo(b) >= 0 ? a : b;

/// Adds [days] to a "yyyy-MM-dd". Invalid input is returned unchanged.
String addDays(String ymdText, int days) {
  final d = parseYmd(ymdText);
  if (d == null) return ymdText;
  // Use calendar arithmetic (not Duration) so DST changes do not shift days.
  return ymd(DateTime(d.year, d.month, d.day + days));
}
