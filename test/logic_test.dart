import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tutor_manager/data/app_state.dart';
import 'package:tutor_manager/logic/billing.dart';
import 'package:tutor_manager/logic/reminder.dart';
import 'package:tutor_manager/models/records.dart';
import 'package:tutor_manager/models/student.dart';
import 'package:tutor_manager/utils/dates.dart';
import 'package:tutor_manager/utils/format.dart';

Student _student({
  int id = 1,
  FeeType feeType = FeeType.monthly,
  double fee = 5000,
  String startDate = '2026-09-10',
  String billFrom = '2026-09',
  bool active = true,
}) => Student(
  id: id,
  name: 'Ali Khan',
  feeType: feeType,
  feeAmount: fee,
  startDate: startDate,
  billFrom: billFrom,
  active: active,
);

void main() {
  group('dates', () {
    test('monthsInRange crosses the year', () {
      expect(monthsInRange('2025-11', '2026-02'), [
        '2025-11',
        '2025-12',
        '2026-01',
        '2026-02',
      ]);
    });
    test('monthsInRange start after end is empty', () {
      expect(monthsInRange('2026-03', '2026-02'), isEmpty);
    });
    test('monthsInRange single month and invalid input', () {
      expect(monthsInRange('2026-02', '2026-02'), ['2026-02']);
      expect(monthsInRange('junk', '2026-02'), isEmpty);
    });
    test('addMonths', () {
      expect(addMonths('2026-01', -1), '2025-12');
      expect(addMonths('2026-12', 1), '2027-01');
      expect(addMonths('2026-05', -17), '2024-12');
    });
    test('ymd pads', () {
      expect(ymd(DateTime(2026, 3, 7)), '2026-03-07');
      expect(ym(DateTime(2026, 3, 7)), '2026-03');
    });
    test('parseYmd rejects rolled-over dates', () {
      expect(parseYmd('2026-02-30'), isNull);
      expect(parseYmd('2026-02-28'), DateTime(2026, 2, 28));
      expect(parseYmd(''), isNull);
    });
    test('addDays crosses months', () {
      expect(addDays('2026-02-28', 1), '2026-03-01');
      expect(addDays('2026-01-01', -1), '2025-12-31');
    });
  });

  group('billing', () {
    test('lessonCharge', () {
      final perClass = _student(feeType: FeeType.perLesson, fee: 1000);
      expect(lessonCharge(perClass, LessonStatus.attended), 1000);
      expect(lessonCharge(perClass, LessonStatus.absent), 0);
      expect(lessonCharge(perClass, LessonStatus.cancelled), 0);
      expect(lessonCharge(_student(), LessonStatus.attended), 0);
    });

    test('monthsToCharge', () {
      expect(monthsToCharge(_student(billFrom: '2026-09'), '2026-11'), [
        '2026-09',
        '2026-10',
        '2026-11',
      ]);
      expect(
        monthsToCharge(_student(feeType: FeeType.perLesson), '2026-11'),
        isEmpty,
      );
      expect(monthsToCharge(_student(active: false), '2026-11'), isEmpty);
    });

    test('totals', () {
      final totals = computeTotals(
        lessons: const [
          Lesson(
            studentId: 1,
            date: '2026-11-01',
            status: LessonStatus.attended,
            charge: 1000,
          ),
          Lesson(studentId: 1, date: '2026-11-02', status: LessonStatus.absent),
          Lesson(
            studentId: 2,
            date: '2026-11-02',
            status: LessonStatus.attended,
            charge: 700,
          ),
        ],
        fees: const [
          FeeCharge(studentId: 1, month: '2026-10', amount: 5000),
          FeeCharge(studentId: 1, month: '2026-11', amount: 5000, waived: true),
        ],
        payments: const [
          Payment(studentId: 1, amount: 2500, date: '2026-11-03'),
        ],
      );
      final a = totals[1]!;
      expect(a.charged, 6000);
      expect(a.paid, 2500);
      expect(a.balance, 3500);
      expect(a.kind, BalanceKind.due);
      final b = totals[2]!;
      expect(b.charged, 700);
      expect(b.paid, 0);
      expect(totalPending(totals.values), 4200);
    });

    test('balance kinds', () {
      expect(balanceKind(10), BalanceKind.due);
      expect(balanceKind(-10), BalanceKind.advance);
      expect(balanceKind(0.004), BalanceKind.clear);
      expect(totalPending(const [Totals(charged: 0, paid: 500)]), 0);
    });

    test('month report', () {
      final r = monthReport(
        month: '2026-11',
        lessons: const [
          Lesson(
            studentId: 1,
            date: '2026-11-01',
            minutes: 60,
            status: LessonStatus.attended,
            charge: 1000,
          ),
          Lesson(
            studentId: 1,
            date: '2026-11-02',
            minutes: 90,
            status: LessonStatus.attended,
            charge: 1000,
          ),
          Lesson(
            studentId: 1,
            date: '2026-11-03',
            minutes: 60,
            status: LessonStatus.absent,
          ),
          Lesson(
            studentId: 1,
            date: '2026-10-31',
            minutes: 60,
            status: LessonStatus.attended,
            charge: 1000,
          ),
        ],
        fees: const [
          FeeCharge(studentId: 2, month: '2026-11', amount: 5000),
          FeeCharge(studentId: 2, month: '2026-10', amount: 5000),
          FeeCharge(studentId: 3, month: '2026-11', amount: 4000, waived: true),
        ],
        payments: const [
          Payment(studentId: 1, amount: 1500, date: '2026-11-15'),
          Payment(studentId: 2, amount: 800, date: '2026-10-15'),
        ],
      );
      expect(r.classesTaught, 2);
      expect(r.minutesTaught, 150);
      expect(r.hoursTaught, 2.5);
      expect(r.earned, 7000);
      expect(r.collected, 1500);

      final onlyTwo = monthReport(
        month: '2026-11',
        lessons: const [],
        fees: const [FeeCharge(studentId: 2, month: '2026-11', amount: 5000)],
        payments: const [
          Payment(studentId: 1, amount: 1500, date: '2026-11-15'),
        ],
        studentId: 2,
      );
      expect(onlyTwo.earned, 5000);
      expect(onlyTwo.collected, 0);
    });

    test('ledger order: newest first, same-day payment before lesson', () {
      final ledger = buildLedger(
        studentId: 1,
        lessons: const [
          Lesson(
            id: 1,
            studentId: 1,
            date: '2026-11-05',
            status: LessonStatus.attended,
          ),
          Lesson(
            id: 2,
            studentId: 1,
            date: '2026-11-10',
            status: LessonStatus.attended,
          ),
          Lesson(
            id: 3,
            studentId: 2,
            date: '2026-11-20',
            status: LessonStatus.attended,
          ),
        ],
        fees: const [
          FeeCharge(id: 1, studentId: 1, month: '2026-11', amount: 5000),
        ],
        payments: const [
          Payment(id: 1, studentId: 1, amount: 100, date: '2026-11-10'),
        ],
      );
      expect(ledger.map((e) => e.kind).toList(), [
        LedgerKind.payment,
        LedgerKind.lesson,
        LedgerKind.lesson,
        LedgerKind.fee,
      ]);
      expect(ledger.map((e) => e.date).toList(), [
        '2026-11-10',
        '2026-11-10',
        '2026-11-05',
        '2026-11-01',
      ]);
    });

    test('billFromAfterEdit', () {
      final perClass = _student(
        feeType: FeeType.perLesson,
        startDate: '2026-03-01',
        billFrom: '2026-03',
      );
      // Rule 1: perLesson -> monthly is not back-charged.
      expect(
        billFromAfterEdit(
          perClass,
          perClass.copyWith(feeType: FeeType.monthly),
          '2026-11',
        ),
        '2026-11',
      );
      // Rule 1 with a future start date.
      expect(
        billFromAfterEdit(
          perClass,
          perClass.copyWith(feeType: FeeType.monthly, startDate: '2027-01-05'),
          '2026-11',
        ),
        '2027-01',
      );
      // Rule 2: start date changed.
      final monthly = _student();
      expect(
        billFromAfterEdit(
          monthly,
          monthly.copyWith(startDate: '2026-06-15'),
          '2026-11',
        ),
        '2026-06',
      );
      // Nothing relevant changed.
      expect(
        billFromAfterEdit(
          monthly,
          monthly.copyWith(feeAmount: 6000),
          '2026-11',
        ),
        '2026-09',
      );
    });

    test('billFromOnRestore skips the gap', () {
      expect(
        billFromOnRestore(_student(billFrom: '2026-01'), '2026-11'),
        '2026-11',
      );
      expect(
        billFromOnRestore(
          _student(feeType: FeeType.perLesson, billFrom: '2026-01'),
          '2026-11',
        ),
        '2026-01',
      );
    });
  });

  group('models', () {
    test('Student round trip and tolerant fromMap', () {
      final s = _student().copyWith(
        scheduleDays: [5, 1, 3],
        scheduleTime: '17:00',
        phone: '0300',
      );
      final back = Student.fromMap({...s.toMap(), 'id': 1});
      expect(back.scheduleDays, [1, 3, 5]);
      expect(back.scheduleTime, '17:00');
      expect(back.hasClassOn(3), isTrue);
      expect(back.hasClassOn(2), isFalse);
      expect(s.toMap().containsKey('id'), isTrue);
      expect(
        const Student(
          name: 'x',
          startDate: '2026-01-01',
          billFrom: '2026-01',
        ).toMap().containsKey('id'),
        isFalse,
      );

      final old = Student.fromMap(const {
        'name': 'Old',
        'start_date': '2025-05-04',
      });
      expect(old.feeType, FeeType.monthly);
      expect(old.billFrom, '2025-05');
      expect(old.lessonMinutes, 60);
      expect(old.active, isTrue);
      expect(old.scheduleTime, isNull);
    });

    test('copyWith can clear schedule time', () {
      final s = _student().copyWith(scheduleTime: '09:30');
      expect(s.copyWith(clearScheduleTime: true).scheduleTime, isNull);
      expect(s.copyWith(name: 'B').scheduleTime, '09:30');
    });

    test('records fromMap defaults', () {
      final l = Lesson.fromMap(const {'student_id': 2, 'date': '2026-11-01'});
      expect(l.status, LessonStatus.attended);
      expect(l.minutes, 60);
      final f = FeeCharge.fromMap(const {
        'student_id': 2,
        'month': '2026-11',
        'amount': 10,
        'waived': 1,
      });
      expect(f.effectiveAmount, 0);
      final p = Payment.fromMap(const {
        'student_id': 2,
        'amount': '250',
        'date': '2026-11-01',
      });
      expect(p.amount, 250);
      expect(p.method, 'cash');
      expect(p.methodLabel, 'Cash');
      expect(paymentMethodLabel('bank'), 'Bank transfer');
    });
  });

  group('reminder', () {
    test('normalizePhone', () {
      expect(normalizePhone('0300-1234567', '92'), '923001234567');
      expect(normalizePhone('+44 7911 123456', '92'), '447911123456');
      expect(normalizePhone('00971501234567', '92'), '971501234567');
      expect(normalizePhone('(212) 555-1234', '1'), '12125551234');
      expect(normalizePhone('923001234567', '92'), '923001234567');
      expect(normalizePhone('  ', '92'), isNull);
      expect(normalizePhone('abc', '92'), isNull);
      expect(normalizePhone('03001234567', ''), '03001234567');
    });

    test('template fill with empty tutor', () {
      final msg = buildReminderMessage(
        template: defaultReminderTemplate,
        studentName: 'Ali',
        amount: 5000,
        currencySymbol: 'Rs',
        tutorName: '',
      );
      expect(
        msg,
        'Hi Ali, this is a friendly reminder that tuition fees of Rs 5,000 '
        'are pending. Thank you! - Your tutor',
      );
      expect(
        buildReminderMessage(
          template: '  ',
          studentName: 'A',
          amount: 1,
          currencySymbol: '\$',
          tutorName: 'Ahmed',
        ),
        endsWith('- Ahmed'),
      );
    });

    test('links encode the message', () {
      expect(
        whatsappUri('923001234567', 'a b&c').toString(),
        'https://wa.me/923001234567?text=a%20b%26c',
      );
      expect(
        smsUri('923001234567', 'a b&c').toString(),
        'sms:+923001234567?body=a%20b%26c',
      );
      expect(callUri('923001234567').toString(), 'tel:+923001234567');
    });
  });

  group('format', () {
    test('money', () {
      expect(money(12500, 'Rs'), 'Rs 12,500');
      expect(money(40.5, '\$'), '\$ 40.5');
      expect(money(-300, '£'), '-£ 300');
      expect(money(0.001, 'Rs'), 'Rs 0');
      expect(money(1234.567, ''), '1,234.57');
    });
    test('parseAmount', () {
      expect(parseAmount(' 12,500 '), 12500);
      expect(parseAmount('abc'), isNull);
      expect(parseAmount(''), isNull);
    });
    test('compactAmount', () {
      expect(compactAmount(950), '950');
      expect(compactAmount(12000), '12k');
      expect(compactAmount(1500), '1.5k');
      expect(compactAmount(1200000), '1.2M');
    });
    test('dates and times', () {
      expect(formatDate('2026-11-20'), '20 Nov 2026');
      expect(formatDateWithDay('2026-11-20'), 'Fri, 20 Nov 2026');
      expect(formatMonth('2026-11'), 'November 2026');
      expect(formatMonthShort('2026-11'), 'Nov');
      expect(formatTime('17:00'), '5:00 PM');
      expect(formatTime('00:05'), '12:05 AM');
      expect(formatTime(null), '');
      expect(formatScheduleDays([5, 1, 3]), 'Mon, Wed, Fri');
    });
  });

  group('backup', () {
    Map<String, Object?> valid() => {
      'format': 'tutor_manager_backup',
      'version': 1,
      'settings': {'tutor_name': 'Ahmed', 'currency_symbol': 'Rs'},
      'students': [
        {
          'id': 7,
          'name': 'Ali',
          'fee_type': 'monthly',
          'fee_amount': 5000,
          'start_date': '2026-09-01',
          'bill_from': '2026-09',
        },
      ],
      'lessons': [
        {'id': 1, 'student_id': 7, 'date': '2026-11-01', 'status': 'absent'},
      ],
      'fees': [
        {'id': 1, 'student_id': 7, 'month': '2026-09', 'amount': 5000},
      ],
      'payments': [
        {'id': 1, 'student_id': 7, 'amount': 2500, 'date': '2026-11-03'},
      ],
    };

    test('valid backup parses and keeps ids', () {
      final b = parseBackup(jsonEncode(valid()));
      expect(b.students.single.id, 7);
      expect(b.students.single.toMap()['id'], 7);
      expect(b.lessons.single.status, LessonStatus.absent);
      expect(b.fees.single.month, '2026-09');
      expect(b.payments.single.amount, 2500);
      expect(b.settings['tutor_name'], 'Ahmed');
    });

    test('older backup with missing columns still parses', () {
      final data = valid();
      data['students'] = [
        {'id': 1, 'name': 'Old', 'start_date': '2025-05-04'},
      ];
      data['lessons'] = [];
      data['fees'] = [];
      data['payments'] = [];
      data.remove('settings');
      final b = parseBackup(jsonEncode(data));
      expect(b.students.single.billFrom, '2025-05');
      expect(b.settings, isEmpty);
    });

    void expectError(String text, String message) {
      expect(
        () => parseBackup(text),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', message),
        ),
      );
    }

    test('rejects files that are not backups', () {
      const notBackup = 'This file is not a Tutor Manager backup.';
      expectError('hello', notBackup);
      expectError('[1,2]', notBackup);
      expectError(jsonEncode({'format': 'other'}), notBackup);
      expect(
        () => parseBackupBytes([0xff, 0xfe, 0x00]),
        throwsA(isA<BackupException>()),
      );
    });

    test('rejects damaged backups', () {
      const damaged = 'The backup file is damaged.';
      final orphan = valid()
        ..['payments'] = [
          {'student_id': 99, 'amount': 1, 'date': '2026-11-01'},
        ];
      expectError(jsonEncode(orphan), damaged);
      final noId = valid()
        ..['students'] = [
          {'name': 'X', 'start_date': '2026-01-01'},
        ];
      expectError(jsonEncode(noId), damaged);
      final badList = valid()..['lessons'] = 'oops';
      expectError(jsonEncode(badList), damaged);
      final dupFee = valid()
        ..['fees'] = [
          {'student_id': 7, 'month': '2026-09', 'amount': 1},
          {'student_id': 7, 'month': '2026-09', 'amount': 2},
        ];
      expectError(jsonEncode(dupFee), damaged);
    });

    test('rejects backups from a newer version', () {
      final newer = valid()..['version'] = 2;
      expect(
        () => parseBackup(jsonEncode(newer)),
        throwsA(isA<BackupException>()),
      );
    });
  });
}
