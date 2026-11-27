import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Opens the local SQLite database and owns the schema.
///
/// Future schema changes: bump [version] and add a step to [_onUpgrade].
/// Never drop user data.
class AppDatabase {
  AppDatabase._();

  static const String fileName = 'tutor_manager.db';
  static const int version = 1;

  // Table names.
  static const String students = 'students';
  static const String lessons = 'lessons';
  static const String fees = 'fees';
  static const String payments = 'payments';
  static const String settings = 'settings';

  static Future<Database> open() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, fileName),
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    for (final sql in _schemaV1) {
      batch.execute(sql);
    }
    await batch.commit(noResult: true);
  }

  static Future<void> _onUpgrade(Database db, int from, int to) async {
    // No migrations yet. Example for v2:
    // if (from < 2) await db.execute('ALTER TABLE students ADD COLUMN ...');
  }

  static const List<String> _schemaV1 = [
    '''
CREATE TABLE students(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT NOT NULL DEFAULT '',
  subject TEXT NOT NULL DEFAULT '',
  fee_type TEXT NOT NULL,
  fee_amount REAL NOT NULL DEFAULT 0,
  schedule_days TEXT NOT NULL DEFAULT '',
  schedule_time TEXT,
  lesson_minutes INTEGER NOT NULL DEFAULT 60,
  start_date TEXT NOT NULL,
  bill_from TEXT NOT NULL,
  active INTEGER NOT NULL DEFAULT 1,
  notes TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL DEFAULT ''
)''',
    '''
CREATE TABLE lessons(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  date TEXT NOT NULL,
  minutes INTEGER NOT NULL DEFAULT 60,
  status TEXT NOT NULL,
  charge REAL NOT NULL DEFAULT 0,
  note TEXT NOT NULL DEFAULT ''
)''',
    '''
CREATE TABLE fees(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  month TEXT NOT NULL,
  amount REAL NOT NULL,
  waived INTEGER NOT NULL DEFAULT 0,
  UNIQUE(student_id, month)
)''',
    '''
CREATE TABLE payments(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  amount REAL NOT NULL,
  date TEXT NOT NULL,
  method TEXT NOT NULL DEFAULT 'cash',
  note TEXT NOT NULL DEFAULT ''
)''',
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    'CREATE INDEX idx_lessons_student ON lessons(student_id)',
    'CREATE INDEX idx_lessons_date ON lessons(date)',
    'CREATE INDEX idx_payments_student ON payments(student_id)',
  ];
}
