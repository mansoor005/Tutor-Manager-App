import '../utils/dates.dart';
import 'student.dart' show mapBool, mapDouble, mapInt, mapIntOrNull, mapString;

enum LessonStatus {
  attended('attended', 'Attended'),
  absent('absent', 'Absent'),
  cancelled('cancelled', 'Cancelled');

  const LessonStatus(this.value, this.label);

  /// Value stored in the database.
  final String value;
  final String label;

  static LessonStatus fromValue(Object? v) => switch (v) {
    'absent' => LessonStatus.absent,
    'cancelled' => LessonStatus.cancelled,
    _ => LessonStatus.attended,
  };
}

class Lesson {
  const Lesson({
    this.id,
    required this.studentId,
    required this.date,
    this.minutes = 60,
    required this.status,
    this.charge = 0,
    this.note = '',
  });

  final int? id;
  final int studentId;

  /// "yyyy-MM-dd".
  final String date;
  final int minutes;
  final LessonStatus status;

  /// Amount this class adds to dues, frozen when logged.
  final double charge;
  final String note;

  Lesson copyWith({
    int? id,
    int? studentId,
    String? date,
    int? minutes,
    LessonStatus? status,
    double? charge,
    String? note,
  }) {
    return Lesson(
      id: id ?? this.id,
      studentId: studentId ?? this.studentId,
      date: date ?? this.date,
      minutes: minutes ?? this.minutes,
      status: status ?? this.status,
      charge: charge ?? this.charge,
      note: note ?? this.note,
    );
  }

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'student_id': studentId,
    'date': date,
    'minutes': minutes,
    'status': status.value,
    'charge': charge,
    'note': note,
  };

  factory Lesson.fromMap(Map<String, Object?> m) => Lesson(
    id: mapIntOrNull(m['id']),
    studentId: mapInt(m['student_id']),
    date: mapString(m['date'], todayYmd()),
    minutes: mapInt(m['minutes'], 60),
    status: LessonStatus.fromValue(m['status']),
    charge: mapDouble(m['charge']),
    note: mapString(m['note']),
  );
}

/// A monthly fee charge.
class FeeCharge {
  const FeeCharge({
    this.id,
    required this.studentId,
    required this.month,
    required this.amount,
    this.waived = false,
  });

  final int? id;
  final int studentId;

  /// "yyyy-MM".
  final String month;
  final double amount;

  /// Shown in history but not counted.
  final bool waived;

  double get effectiveAmount => waived ? 0 : amount;

  /// Ledger date: first day of the month.
  String get date => monthStart(month);

  FeeCharge copyWith({
    int? id,
    int? studentId,
    String? month,
    double? amount,
    bool? waived,
  }) {
    return FeeCharge(
      id: id ?? this.id,
      studentId: studentId ?? this.studentId,
      month: month ?? this.month,
      amount: amount ?? this.amount,
      waived: waived ?? this.waived,
    );
  }

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'student_id': studentId,
    'month': month,
    'amount': amount,
    'waived': waived ? 1 : 0,
  };

  factory FeeCharge.fromMap(Map<String, Object?> m) => FeeCharge(
    id: mapIntOrNull(m['id']),
    studentId: mapInt(m['student_id']),
    month: mapString(m['month'], currentMonth()),
    amount: mapDouble(m['amount']),
    waived: mapBool(m['waived']),
  );
}

/// Payment method values stored in the database.
const List<String> paymentMethods = ['cash', 'bank', 'online', 'other'];

const Map<String, String> _paymentMethodLabels = {
  'cash': 'Cash',
  'bank': 'Bank transfer',
  'online': 'Online / wallet',
  'other': 'Other',
};

String paymentMethodLabel(String method) =>
    _paymentMethodLabels[method] ?? 'Other';

class Payment {
  const Payment({
    this.id,
    required this.studentId,
    required this.amount,
    required this.date,
    this.method = 'cash',
    this.note = '',
  });

  final int? id;
  final int studentId;
  final double amount;

  /// "yyyy-MM-dd".
  final String date;

  /// One of [paymentMethods].
  final String method;
  final String note;

  String get methodLabel => paymentMethodLabel(method);

  Payment copyWith({
    int? id,
    int? studentId,
    double? amount,
    String? date,
    String? method,
    String? note,
  }) {
    return Payment(
      id: id ?? this.id,
      studentId: studentId ?? this.studentId,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      method: method ?? this.method,
      note: note ?? this.note,
    );
  }

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'student_id': studentId,
    'amount': amount,
    'date': date,
    'method': method,
    'note': note,
  };

  factory Payment.fromMap(Map<String, Object?> m) {
    final method = mapString(m['method'], 'cash');
    return Payment(
      id: mapIntOrNull(m['id']),
      studentId: mapInt(m['student_id']),
      amount: mapDouble(m['amount']),
      date: mapString(m['date'], todayYmd()),
      method: paymentMethods.contains(method) ? method : 'other',
      note: mapString(m['note']),
    );
  }
}
