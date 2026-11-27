// Billing rules (spec section 5). PURE DART: no Flutter imports.

import '../models/records.dart';
import '../models/student.dart';
import '../utils/dates.dart';

/// Balances smaller than this are treated as zero.
const double balanceEpsilon = 0.01;

/// Amount a class adds to dues (5.2).
double lessonCharge(Student student, LessonStatus status) {
  if (status != LessonStatus.attended) return 0;
  if (student.feeType != FeeType.perLesson) return 0;
  return student.feeAmount;
}

/// Months that should have a monthly fee row for [student] up to
/// [currentMonth] (5.3). Empty for archived and per-class students.
List<String> monthsToCharge(Student student, String currentMonth) {
  if (!student.active || student.feeType != FeeType.monthly) return const [];
  return monthsInRange(student.billFrom, currentMonth);
}

/// New `bill_from` after editing a student (5.5 rules 1 and 2).
/// [old] is the saved student, [edited] the form result.
String billFromAfterEdit(Student old, Student edited, String currentMonth) {
  final startMonth = monthOf(edited.startDate);
  // Rule 1: perLesson -> monthly. Do not back-charge old months.
  if (old.feeType == FeeType.perLesson && edited.feeType == FeeType.monthly) {
    return maxMonth(startMonth, currentMonth);
  }
  // Rule 2: start date changed.
  if (old.startDate != edited.startDate) return startMonth;
  return old.billFrom;
}

/// New `bill_from` when restoring an archived student (5.6).
String billFromOnRestore(Student student, String currentMonth) {
  if (student.feeType == FeeType.monthly &&
      student.billFrom.compareTo(currentMonth) < 0) {
    return currentMonth;
  }
  return student.billFrom;
}

// ---------------------------------------------------------------------------
// Totals (5.4)

enum BalanceKind { due, advance, clear }

class Totals {
  const Totals({this.charged = 0, this.paid = 0});

  final double charged;
  final double paid;

  double get balance => charged - paid;

  BalanceKind get kind => balanceKind(balance);
  bool get hasDue => kind == BalanceKind.due;

  static const zero = Totals();
}

BalanceKind balanceKind(double balance) {
  if (balance.abs() < balanceEpsilon) return BalanceKind.clear;
  return balance > 0 ? BalanceKind.due : BalanceKind.advance;
}

/// Totals per student id, computed in one pass.
Map<int, Totals> computeTotals({
  required Iterable<Lesson> lessons,
  required Iterable<FeeCharge> fees,
  required Iterable<Payment> payments,
}) {
  final charged = <int, double>{};
  final paid = <int, double>{};
  for (final l in lessons) {
    charged[l.studentId] = (charged[l.studentId] ?? 0) + l.charge;
  }
  for (final f in fees) {
    charged[f.studentId] = (charged[f.studentId] ?? 0) + f.effectiveAmount;
  }
  for (final p in payments) {
    paid[p.studentId] = (paid[p.studentId] ?? 0) + p.amount;
  }
  return {
    for (final id in {...charged.keys, ...paid.keys})
      id: Totals(charged: charged[id] ?? 0, paid: paid[id] ?? 0),
  };
}

/// Sum of positive balances.
double totalPending(Iterable<Totals> totals) {
  var sum = 0.0;
  for (final t in totals) {
    if (t.hasDue) sum += t.balance;
  }
  return sum;
}

// ---------------------------------------------------------------------------
// Ledger (5.8)

enum LedgerKind { payment, lesson, fee }

class LedgerEntry {
  const LedgerEntry.lesson(Lesson this.lesson)
    : kind = LedgerKind.lesson,
      fee = null,
      payment = null;

  const LedgerEntry.fee(FeeCharge this.fee)
    : kind = LedgerKind.fee,
      lesson = null,
      payment = null;

  const LedgerEntry.payment(Payment this.payment)
    : kind = LedgerKind.payment,
      lesson = null,
      fee = null;

  final LedgerKind kind;
  final Lesson? lesson;
  final FeeCharge? fee;
  final Payment? payment;

  /// "yyyy-MM-dd". Fees use the first day of their month.
  String get date => switch (kind) {
    LedgerKind.lesson => lesson!.date,
    LedgerKind.fee => fee!.date,
    LedgerKind.payment => payment!.date,
  };

  int get _id => switch (kind) {
    LedgerKind.lesson => lesson!.id ?? 0,
    LedgerKind.fee => fee!.id ?? 0,
    LedgerKind.payment => payment!.id ?? 0,
  };
}

/// History for one student, newest first. Same date: payments above charges.
List<LedgerEntry> buildLedger({
  required int studentId,
  required Iterable<Lesson> lessons,
  required Iterable<FeeCharge> fees,
  required Iterable<Payment> payments,
}) {
  final entries = <LedgerEntry>[
    for (final l in lessons)
      if (l.studentId == studentId) LedgerEntry.lesson(l),
    for (final f in fees)
      if (f.studentId == studentId) LedgerEntry.fee(f),
    for (final p in payments)
      if (p.studentId == studentId) LedgerEntry.payment(p),
  ];
  entries.sort((a, b) {
    final byDate = b.date.compareTo(a.date);
    if (byDate != 0) return byDate;
    final aPay = a.kind == LedgerKind.payment ? 0 : 1;
    final bPay = b.kind == LedgerKind.payment ? 0 : 1;
    if (aPay != bPay) return aPay - bPay;
    return b._id.compareTo(a._id);
  });
  return entries;
}

// ---------------------------------------------------------------------------
// Month report (5.9)

class MonthReport {
  const MonthReport({
    this.collected = 0,
    this.earned = 0,
    this.classesTaught = 0,
    this.minutesTaught = 0,
  });

  /// Payments dated in the month.
  final double collected;

  /// Lesson charges + effective fees of the month.
  final double earned;

  /// Attended classes.
  final int classesTaught;

  /// Attended minutes.
  final int minutesTaught;

  double get hoursTaught => minutesTaught / 60;

  bool get hasActivity => collected != 0 || earned != 0 || classesTaught != 0;
}

/// Report for [month] ("yyyy-MM"), optionally for one student.
MonthReport monthReport({
  required String month,
  required Iterable<Lesson> lessons,
  required Iterable<FeeCharge> fees,
  required Iterable<Payment> payments,
  int? studentId,
}) {
  bool forStudent(int id) => studentId == null || id == studentId;

  var collected = 0.0;
  var earned = 0.0;
  var classes = 0;
  var minutes = 0;

  for (final l in lessons) {
    if (!forStudent(l.studentId) || monthOf(l.date) != month) continue;
    earned += l.charge;
    if (l.status == LessonStatus.attended) {
      classes++;
      minutes += l.minutes;
    }
  }
  for (final f in fees) {
    if (forStudent(f.studentId) && f.month == month) {
      earned += f.effectiveAmount;
    }
  }
  for (final p in payments) {
    if (forStudent(p.studentId) && monthOf(p.date) == month) {
      collected += p.amount;
    }
  }
  return MonthReport(
    collected: collected,
    earned: earned,
    classesTaught: classes,
    minutesTaught: minutes,
  );
}
