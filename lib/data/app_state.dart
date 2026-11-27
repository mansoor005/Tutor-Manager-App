import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../logic/billing.dart';
import '../logic/billing.dart' as billing show totalPending;
import '../logic/reminder.dart';
import '../models/records.dart';
import '../models/student.dart';
import '../utils/dates.dart';
import 'database.dart';

/// Settings keys (spec 4.4).
abstract final class SettingKeys {
  static const String tutorName = 'tutor_name';
  static const String currencySymbol = 'currency_symbol';
  static const String countryCode = 'country_code';
  static const String reminderTemplate = 'reminder_template';
}

const Map<String, String> _settingDefaults = {
  SettingKeys.tutorName: '',
  SettingKeys.currencySymbol: 'Rs',
  SettingKeys.countryCode: '92',
  SettingKeys.reminderTemplate: '',
};

/// All app data, held in memory. Every write goes to SQLite, then the
/// in-memory lists are reloaded and listeners notified.
class AppState extends ChangeNotifier {
  AppState._(this._db);

  final Database _db;

  /// Opens the database, creates due monthly fees and loads everything.
  static Future<AppState> load() async {
    final db = await AppDatabase.open();
    final state = AppState._(db);
    await state._ensureMonthlyFees();
    await state._reload();
    return state;
  }

  // -------------------------------------------------------------------------
  // In-memory data

  List<Student> _students = const [];
  List<Lesson> _lessons = const [];
  List<FeeCharge> _fees = const [];
  List<Payment> _payments = const [];
  Map<String, String> _settings = const {};
  Map<int, Totals> _totals = const {};
  double _totalPending = 0;

  /// All students, sorted by name.
  List<Student> get students => _students;

  /// Lessons, newest first.
  List<Lesson> get lessons => _lessons;

  /// Monthly fee charges, newest first.
  List<FeeCharge> get fees => _fees;

  /// Payments, newest first.
  List<Payment> get payments => _payments;

  List<Student> get activeStudents => _students.where((s) => s.active).toList();

  List<Student> get archivedStudents =>
      _students.where((s) => !s.active).toList();

  double get totalPending => _totalPending;

  Student? studentById(int? id) {
    if (id == null) return null;
    for (final s in _students) {
      if (s.id == id) return s;
    }
    return null;
  }

  Totals totalsFor(int? id) => _totals[id] ?? Totals.zero;

  List<Lesson> lessonsOn(String date) =>
      _lessons.where((l) => l.date == date).toList();

  List<Lesson> lessonsFor(int studentId) =>
      _lessons.where((l) => l.studentId == studentId).toList();

  List<FeeCharge> feesFor(int studentId) =>
      _fees.where((f) => f.studentId == studentId).toList();

  List<Payment> paymentsFor(int studentId) =>
      _payments.where((p) => p.studentId == studentId).toList();

  List<LedgerEntry> ledgerFor(int studentId) => buildLedger(
    studentId: studentId,
    lessons: _lessons,
    fees: _fees,
    payments: _payments,
  );

  MonthReport reportFor(String month, {int? studentId}) => monthReport(
    month: month,
    lessons: _lessons,
    fees: _fees,
    payments: _payments,
    studentId: studentId,
  );

  // -------------------------------------------------------------------------
  // Settings

  String setting(String key) => _settings[key] ?? _settingDefaults[key] ?? '';

  String get tutorName => setting(SettingKeys.tutorName).trim();
  String get currency => setting(SettingKeys.currencySymbol).trim();
  String get countryCode => setting(SettingKeys.countryCode).trim();

  /// The saved template, or the default when empty.
  String get reminderTemplate {
    final t = setting(SettingKeys.reminderTemplate);
    return t.trim().isEmpty ? defaultReminderTemplate : t;
  }

  Future<void> setSetting(String key, String value) async {
    await _db.insert(AppDatabase.settings, {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _reload();
  }

  // -------------------------------------------------------------------------
  // Loading

  Future<void> _reload() async {
    final results = await Future.wait([
      _db.query(AppDatabase.students, orderBy: 'name COLLATE NOCASE, id'),
      _db.query(AppDatabase.lessons, orderBy: 'date DESC, id DESC'),
      _db.query(AppDatabase.fees, orderBy: 'month DESC, id DESC'),
      _db.query(AppDatabase.payments, orderBy: 'date DESC, id DESC'),
      _db.query(AppDatabase.settings),
    ]);
    _students = results[0].map(Student.fromMap).toList();
    _lessons = results[1].map(Lesson.fromMap).toList();
    _fees = results[2].map(FeeCharge.fromMap).toList();
    _payments = results[3].map(Payment.fromMap).toList();
    _settings = {
      for (final row in results[4])
        mapString(row['key']): mapString(row['value']),
    };
    _totals = computeTotals(
      lessons: _lessons,
      fees: _fees,
      payments: _payments,
    );
    _totalPending = billing.totalPending(_totals.values);
    notifyListeners();
  }

  /// Creates any missing monthly fee rows up to the current month (5.3).
  Future<void> _ensureMonthlyFees() async {
    final rows = await _db.query(
      AppDatabase.students,
      where: 'active = 1 AND fee_type = ?',
      whereArgs: [FeeType.monthly.value],
    );
    final month = currentMonth();
    final batch = _db.batch();
    var any = false;
    for (final s in rows.map(Student.fromMap)) {
      if (s.id == null) continue;
      for (final m in monthsToCharge(s, month)) {
        batch.insert(
          AppDatabase.fees,
          FeeCharge(studentId: s.id!, month: m, amount: s.feeAmount).toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        any = true;
      }
    }
    if (any) await batch.commit(noResult: true);
  }

  /// Call when the app resumes: a new day or month may have started.
  Future<void> refreshForNewDay() async {
    await _ensureMonthlyFees();
    await _reload();
  }

  // -------------------------------------------------------------------------
  // Students

  /// Inserts a new student. `bill_from` is the month of the start date.
  /// Returns the new id.
  Future<int> addStudent(Student student) async {
    final s = student.copyWith(
      billFrom: monthOf(student.startDate),
      createdAt: DateTime.now().toIso8601String(),
    );
    final map = s.toMap()..remove('id');
    final id = await _db.insert(AppDatabase.students, map);
    await refreshForNewDay();
    return id;
  }

  /// Saves an edited student and applies the fee rules (5.5).
  Future<void> updateStudent(Student old, Student edited) async {
    final id = old.id;
    if (id == null) return;
    final month = currentMonth();
    final billFrom = billFromAfterEdit(old, edited, month);
    final saved = edited.copyWith(
      id: id,
      billFrom: billFrom,
      active: old.active,
      createdAt: old.createdAt,
    );
    final becameMonthly =
        old.feeType == FeeType.perLesson && edited.feeType == FeeType.monthly;
    final startChanged = old.startDate != edited.startDate;

    await _db.transaction((txn) async {
      await txn.update(
        AppDatabase.students,
        saved.toMap(),
        where: 'id = ?',
        whereArgs: [id],
      );
      // Rule 2: start date changed. Drop monthly fees before the new start.
      // Only for monthly students, so a per-class student keeps the history
      // of months they were billed monthly.
      if (!becameMonthly && startChanged && saved.isMonthly) {
        await txn.delete(
          AppDatabase.fees,
          where: 'student_id = ? AND month < ?',
          whereArgs: [id, billFrom],
        );
      }
      // Rule 3: monthly fee changed. Current and future months only.
      if (old.isMonthly &&
          saved.isMonthly &&
          old.feeAmount != saved.feeAmount) {
        await txn.update(
          AppDatabase.fees,
          {'amount': saved.feeAmount},
          where: 'student_id = ? AND month >= ?',
          whereArgs: [id, month],
        );
      }
      // Rule 4 (monthly -> per class): existing fee rows are kept.
    });
    await refreshForNewDay();
  }

  /// Archive: hidden from Today, no new monthly fees, history kept.
  Future<void> archiveStudent(Student student) async {
    if (student.id == null) return;
    await _db.update(
      AppDatabase.students,
      {'active': 0},
      where: 'id = ?',
      whereArgs: [student.id],
    );
    await refreshForNewDay();
  }

  /// Restore: months spent archived are not charged (5.6).
  Future<void> restoreStudent(Student student) async {
    if (student.id == null) return;
    await _db.update(
      AppDatabase.students,
      {'active': 1, 'bill_from': billFromOnRestore(student, currentMonth())},
      where: 'id = ?',
      whereArgs: [student.id],
    );
    await refreshForNewDay();
  }

  /// Deletes the student and, via ON DELETE CASCADE, all their records.
  Future<void> deleteStudent(Student student) async {
    if (student.id == null) return;
    await _db.delete(
      AppDatabase.students,
      where: 'id = ?',
      whereArgs: [student.id],
    );
    await _reload();
  }

  // -------------------------------------------------------------------------
  // Lessons

  /// Logs a class. The charge is frozen on the row (5.2).
  Future<void> logLesson(
    Student student, {
    required String date,
    required LessonStatus status,
    int? minutes,
    String note = '',
  }) async {
    if (student.id == null) return;
    final lesson = Lesson(
      studentId: student.id!,
      date: date,
      minutes: minutes ?? student.lessonMinutes,
      status: status,
      charge: lessonCharge(student, status),
      note: note,
    );
    await _db.insert(AppDatabase.lessons, lesson.toMap());
    await _reload();
  }

  /// Changes a class's status; the charge is recalculated with the
  /// student's current fee.
  Future<void> setLessonStatus(Lesson lesson, LessonStatus status) async {
    if (lesson.id == null) return;
    final student = studentById(lesson.studentId);
    final charge = student == null ? 0.0 : lessonCharge(student, status);
    await _db.update(
      AppDatabase.lessons,
      {'status': status.value, 'charge': charge},
      where: 'id = ?',
      whereArgs: [lesson.id],
    );
    await _reload();
  }

  Future<void> deleteLesson(Lesson lesson) async {
    if (lesson.id == null) return;
    await _db.delete(
      AppDatabase.lessons,
      where: 'id = ?',
      whereArgs: [lesson.id],
    );
    await _reload();
  }

  // -------------------------------------------------------------------------
  // Monthly fees

  /// Waives or un-waives a month (5.7). Rows are never deleted.
  Future<void> toggleFeeWaived(FeeCharge fee) async {
    if (fee.id == null) return;
    await _db.update(
      AppDatabase.fees,
      {'waived': fee.waived ? 0 : 1},
      where: 'id = ?',
      whereArgs: [fee.id],
    );
    await _reload();
  }

  // -------------------------------------------------------------------------
  // Payments

  /// Inserts a new payment (id null) or updates an existing one.
  Future<void> savePayment(Payment payment) async {
    if (payment.id == null) {
      await _db.insert(AppDatabase.payments, payment.toMap());
    } else {
      await _db.update(
        AppDatabase.payments,
        payment.toMap(),
        where: 'id = ?',
        whereArgs: [payment.id],
      );
    }
    await _reload();
  }

  Future<void> deletePayment(Payment payment) async {
    if (payment.id == null) return;
    await _db.delete(
      AppDatabase.payments,
      where: 'id = ?',
      whereArgs: [payment.id],
    );
    await _reload();
  }

  // -------------------------------------------------------------------------
  // Backup (spec 8)

  /// Pretty JSON of everything in the database.
  Future<String> exportBackupJson() async {
    final results = await Future.wait([
      _db.query(AppDatabase.students, orderBy: 'id'),
      _db.query(AppDatabase.lessons, orderBy: 'id'),
      _db.query(AppDatabase.fees, orderBy: 'id'),
      _db.query(AppDatabase.payments, orderBy: 'id'),
      _db.query(AppDatabase.settings),
    ]);
    final data = <String, Object?>{
      'format': backupFormat,
      'version': backupVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'settings': {
        for (final row in results[4])
          mapString(row['key']): mapString(row['value']),
      },
      'students': results[0],
      'lessons': results[1],
      'fees': results[2],
      'payments': results[3],
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Replaces ALL data with [backup] in one transaction. If anything fails,
  /// the transaction rolls back and nothing changes.
  Future<void> importBackup(BackupData backup) async {
    await _db.transaction((txn) async {
      await txn.delete(AppDatabase.lessons);
      await txn.delete(AppDatabase.fees);
      await txn.delete(AppDatabase.payments);
      await txn.delete(AppDatabase.students);
      await txn.delete(AppDatabase.settings);
      final batch = txn.batch();
      backup.settings.forEach((key, value) {
        batch.insert(AppDatabase.settings, {'key': key, 'value': value});
      });
      for (final s in backup.students) {
        batch.insert(AppDatabase.students, s.toMap());
      }
      for (final l in backup.lessons) {
        batch.insert(AppDatabase.lessons, l.toMap());
      }
      for (final f in backup.fees) {
        batch.insert(AppDatabase.fees, f.toMap());
      }
      for (final p in backup.payments) {
        batch.insert(AppDatabase.payments, p.toMap());
      }
      await batch.commit(noResult: true);
    });
    await refreshForNewDay();
  }
}

// ---------------------------------------------------------------------------
// Backup parsing. Pure: no database access, so it is unit-tested.

const String backupFormat = 'tutor_manager_backup';
const int backupVersion = 1;

/// A friendly message for the user. Nothing has been changed.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  static const notBackup = BackupException(
    'This file is not a Tutor Manager backup.',
  );
  static const damaged = BackupException('The backup file is damaged.');

  @override
  String toString() => message;
}

/// A validated backup, ready to import.
class BackupData {
  const BackupData({
    required this.settings,
    required this.students,
    required this.lessons,
    required this.fees,
    required this.payments,
  });

  final Map<String, String> settings;
  final List<Student> students;
  final List<Lesson> lessons;
  final List<FeeCharge> fees;
  final List<Payment> payments;
}

/// Decodes and validates backup [bytes]. Throws [BackupException].
BackupData parseBackupBytes(List<int> bytes) {
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw BackupException.notBackup;
  }
  return parseBackup(text);
}

/// Validates backup JSON [text]. Throws [BackupException].
BackupData parseBackup(String text) {
  Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw BackupException.notBackup;
  }
  if (root is! Map || root['format'] != backupFormat) {
    throw BackupException.notBackup;
  }
  final version = mapInt(root['version'], 1);
  if (version > backupVersion) {
    throw const BackupException(
      'This backup was made by a newer version of Tutor Manager. '
      'Please update the app first.',
    );
  }

  List<Map<String, Object?>> rows(String key) {
    final v = root as Map;
    final list = v[key];
    if (list == null) return const [];
    if (list is! List) throw BackupException.damaged;
    return [
      for (final row in list)
        if (row is Map)
          {for (final e in row.entries) e.key.toString(): e.value as Object?}
        else
          throw BackupException.damaged,
    ];
  }

  final settingsRaw = root['settings'];
  if (settingsRaw != null && settingsRaw is! Map) {
    throw BackupException.damaged;
  }
  final settings = <String, String>{
    if (settingsRaw is Map)
      for (final e in settingsRaw.entries)
        if (e.value != null) e.key.toString(): e.value.toString(),
  };

  try {
    final students = rows('students').map(Student.fromMap).toList();
    final ids = <int>{};
    for (final s in students) {
      // Ids are kept so classes and payments stay linked.
      if (s.id == null || !ids.add(s.id!)) throw BackupException.damaged;
    }
    final lessons = rows('lessons').map(Lesson.fromMap).toList();
    final fees = rows('fees').map(FeeCharge.fromMap).toList();
    final payments = rows('payments').map(Payment.fromMap).toList();

    final feeKeys = <String>{};
    for (final f in fees) {
      if (!ids.contains(f.studentId)) throw BackupException.damaged;
      if (!feeKeys.add('${f.studentId}|${f.month}')) {
        throw BackupException.damaged;
      }
    }
    for (final l in lessons) {
      if (!ids.contains(l.studentId)) throw BackupException.damaged;
    }
    for (final p in payments) {
      if (!ids.contains(p.studentId)) throw BackupException.damaged;
    }
    return BackupData(
      settings: settings,
      students: students,
      lessons: lessons,
      fees: fees,
      payments: payments,
    );
  } on BackupException {
    rethrow;
  } catch (_) {
    throw BackupException.damaged;
  }
}
