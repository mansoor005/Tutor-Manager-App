import '../utils/dates.dart';

/// How a student is billed.
enum FeeType {
  perLesson('perLesson', 'Per class'),
  monthly('monthly', 'Monthly');

  const FeeType(this.value, this.label);

  /// Value stored in the database.
  final String value;
  final String label;

  static FeeType fromValue(Object? v) =>
      v == 'perLesson' ? FeeType.perLesson : FeeType.monthly;
}

class Student {
  const Student({
    this.id,
    required this.name,
    this.phone = '',
    this.subject = '',
    this.feeType = FeeType.monthly,
    this.feeAmount = 0,
    this.scheduleDays = const [],
    this.scheduleTime,
    this.lessonMinutes = 60,
    required this.startDate,
    required this.billFrom,
    this.active = true,
    this.notes = '',
    this.createdAt = '',
  });

  final int? id;
  final String name;

  /// As typed by the tutor (student or parent).
  final String phone;
  final String subject;
  final FeeType feeType;

  /// Per month or per class, depending on [feeType].
  final double feeAmount;

  /// DateTime.weekday values, 1 = Mon .. 7 = Sun, sorted.
  final List<int> scheduleDays;

  /// "HH:mm" or null.
  final String? scheduleTime;
  final int lessonMinutes;

  /// "yyyy-MM-dd".
  final String startDate;

  /// "yyyy-MM": first month monthly fees are charged.
  final String billFrom;

  /// false = archived.
  final bool active;
  final String notes;
  final String createdAt;

  bool get isMonthly => feeType == FeeType.monthly;
  bool get isArchived => !active;

  bool hasClassOn(int weekday) => scheduleDays.contains(weekday);

  Student copyWith({
    int? id,
    String? name,
    String? phone,
    String? subject,
    FeeType? feeType,
    double? feeAmount,
    List<int>? scheduleDays,
    String? scheduleTime,
    bool clearScheduleTime = false,
    int? lessonMinutes,
    String? startDate,
    String? billFrom,
    bool? active,
    String? notes,
    String? createdAt,
  }) {
    return Student(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      subject: subject ?? this.subject,
      feeType: feeType ?? this.feeType,
      feeAmount: feeAmount ?? this.feeAmount,
      scheduleDays: scheduleDays ?? this.scheduleDays,
      scheduleTime: clearScheduleTime
          ? null
          : (scheduleTime ?? this.scheduleTime),
      lessonMinutes: lessonMinutes ?? this.lessonMinutes,
      startDate: startDate ?? this.startDate,
      billFrom: billFrom ?? this.billFrom,
      active: active ?? this.active,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'name': name,
    'phone': phone,
    'subject': subject,
    'fee_type': feeType.value,
    'fee_amount': feeAmount,
    'schedule_days': encodeScheduleDays(scheduleDays),
    'schedule_time': scheduleTime,
    'lesson_minutes': lessonMinutes,
    'start_date': startDate,
    'bill_from': billFrom,
    'active': active ? 1 : 0,
    'notes': notes,
    'created_at': createdAt,
  };

  factory Student.fromMap(Map<String, Object?> m) {
    final start = parseYmd(mapString(m['start_date'])) != null
        ? mapString(m['start_date'])
        : todayYmd();
    final billFromRaw = mapString(m['bill_from']);
    final time = mapString(m['schedule_time']);
    return Student(
      id: mapIntOrNull(m['id']),
      name: mapString(m['name']),
      phone: mapString(m['phone']),
      subject: mapString(m['subject']),
      feeType: FeeType.fromValue(m['fee_type']),
      feeAmount: mapDouble(m['fee_amount']),
      scheduleDays: decodeScheduleDays(mapString(m['schedule_days'])),
      scheduleTime: time.isEmpty ? null : time,
      lessonMinutes: mapInt(m['lesson_minutes'], 60),
      startDate: start,
      billFrom: isValidMonth(billFromRaw) ? billFromRaw : monthOf(start),
      active: mapBool(m['active'], true),
      notes: mapString(m['notes']),
      createdAt: mapString(m['created_at']),
    );
  }
}

/// "1,3,5" from [1, 3, 5].
String encodeScheduleDays(List<int> days) {
  final clean = days.where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
  return clean.join(',');
}

/// [1, 3, 5] from "1,3,5". Ignores junk.
List<int> decodeScheduleDays(String text) {
  final out = <int>{};
  for (final part in text.split(',')) {
    final d = int.tryParse(part.trim());
    if (d != null && d >= 1 && d <= 7) out.add(d);
  }
  return out.toList()..sort();
}

// ---------------------------------------------------------------------------
// Tolerant readers for database rows and backup JSON. Never throw.

String mapString(Object? v, [String fallback = '']) {
  if (v == null) return fallback;
  return v is String ? v : v.toString();
}

int? mapIntOrNull(Object? v) {
  if (v is int) return v;
  if (v is num && v.isFinite) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

int mapInt(Object? v, [int fallback = 0]) => mapIntOrNull(v) ?? fallback;

double mapDouble(Object? v, [double fallback = 0]) {
  double? d;
  if (v is num) d = v.toDouble();
  if (v is String) d = double.tryParse(v.trim());
  if (d == null || d.isNaN || d.isInfinite) return fallback;
  return d;
}

bool mapBool(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    if (s == '1' || s == 'true') return true;
    if (s == '0' || s == 'false') return false;
  }
  return fallback;
}
