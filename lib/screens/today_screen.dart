import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/records.dart';
import '../models/student.dart';
import '../utils/dates.dart';
import '../utils/format.dart';
import '../widgets/actions.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'student_detail_screen.dart';
import 'student_form_screen.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  /// The day the user moved to, or null to follow the real "today"
  /// (so the screen moves to the new day after midnight).
  String? _picked;

  String get _date => _picked ?? todayYmd();

  void _setDate(String date) =>
      setState(() => _picked = date == todayYmd() ? null : date);

  void _shift(int days) => _setDate(addDays(_date, days));

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseYmd(_date) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    _setDate(ymd(picked));
  }

  void _addStudent() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const StudentFormScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final today = todayYmd();
    final isToday = _date == today;
    final weekday = parseYmd(_date)?.weekday ?? DateTime.now().weekday;

    // Classes logged on this date, grouped by student.
    final logged = <int, List<Lesson>>{};
    for (final l in app.lessonsOn(_date).reversed) {
      logged.putIfAbsent(l.studentId, () => []).add(l);
    }

    final scheduled =
        app.activeStudents.where((s) => s.hasClassOn(weekday)).toList()
          ..sort(_byTime);
    final scheduledIds = {for (final s in scheduled) s.id};
    final extra = [
      for (final id in logged.keys)
        if (!scheduledIds.contains(id)) app.studentById(id),
    ].whereType<Student>().toList()..sort(_byTime);

    final month = currentMonth();
    final collected = app.reportFor(month).collected;
    final firstName = app.tutorName.split(RegExp(r'\s+')).first;

    return Scaffold(
      appBar: AppBar(
        title: Text(firstName.isEmpty ? 'Tutor Manager' : 'Hi, $firstName'),
        actions: const [SettingsAction()],
      ),
      floatingActionButton: app.activeStudents.isEmpty
          ? null
          : FloatingActionButton.extended(
              heroTag: 'log_class_today',
              onPressed: () => logClassFlow(context, date: _date),
              icon: const Icon(Icons.add_task),
              label: const Text('Log class'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, listBottomPadding),
        children: [
          StatRow(
            left: StatCard(
              label: 'Collected in ${formatMonthShort(month)}',
              value: money(collected, app.currency),
              icon: Icons.savings_outlined,
            ),
            right: StatCard(
              label: 'Pending fees',
              value: money(app.totalPending, app.currency),
              icon: Icons.pending_actions_outlined,
              valueColor: app.totalPending > 0.005
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          _DayBar(
            label: isToday
                ? 'Today, ${formatDayMonth(_date)}'
                : formatDateWithDay(_date),
            showTodayButton: !isToday,
            onPrev: () => _shift(-1),
            onNext: () => _shift(1),
            onPick: _pickDate,
            onToday: () => _setDate(today),
          ),
          if (app.students.isEmpty)
            _WelcomeCard(onAdd: _addStudent)
          else ...[
            SectionHeader('Scheduled (${scheduled.length})'),
            if (scheduled.isEmpty)
              const EmptyState(
                icon: Icons.event_available_outlined,
                title: 'No classes scheduled',
                message:
                    'Set weekly days on a student to see them here, or '
                    'use "Log class" for an extra class.',
              )
            else
              _ClassList(students: scheduled, logged: logged, date: _date),
            if (extra.isNotEmpty) ...[
              const SectionHeader('Extra classes'),
              _ClassList(students: extra, logged: logged, date: _date),
            ],
          ],
        ],
      ),
    );
  }

  static int _byTime(Student a, Student b) {
    final ta = a.scheduleTime;
    final tb = b.scheduleTime;
    if (ta == null && tb == null) {
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    }
    if (ta == null) return 1;
    if (tb == null) return -1;
    final c = ta.compareTo(tb);
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.label,
    required this.showTodayButton,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
    required this.onToday,
  });

  final String label;
  final bool showTodayButton;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onPick;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Previous day',
              icon: const Icon(Icons.chevron_left),
              onPressed: onPrev,
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (showTodayButton)
              TextButton(onPressed: onToday, child: const Text('Today')),
            IconButton(
              tooltip: 'Next day',
              icon: const Icon(Icons.chevron_right),
              onPressed: onNext,
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.school_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text('Welcome to Tutor Manager', style: text.titleLarge),
              const SizedBox(height: 8),
              const Text(
                'Add your students with their fee and weekly schedule. '
                'Each day, their classes appear here: one tap marks a class '
                'attended. Record payments and see who still owes fees.\n\n'
                'Everything stays on your phone. No sign-up needed.',
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add first student'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClassList extends StatelessWidget {
  const _ClassList({
    required this.students,
    required this.logged,
    required this.date,
  });

  final List<Student> students;
  final Map<int, List<Lesson>> logged;
  final String date;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < students.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 72),
            _ClassTile(
              student: students[i],
              lessons: logged[students[i].id] ?? const [],
              date: date,
            ),
          ],
        ],
      ),
    );
  }
}

class _ClassTile extends StatelessWidget {
  const _ClassTile({
    required this.student,
    required this.lessons,
    required this.date,
  });

  final Student student;
  final List<Lesson> lessons;
  final String date;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final sub = [
      if (s.subject.isNotEmpty) s.subject,
      if (s.scheduleTime != null) formatTime(s.scheduleTime),
      '${s.lessonMinutes} min',
    ].join(' • ');

    return InkWell(
      onTap: () {
        final id = s.id;
        if (id == null) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StudentDetailScreen(studentId: id),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            StudentAvatar(name: s.name),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.name,
                    style: Theme.of(context).textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    sub,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (lessons.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final l in lessons) _StatusChip(lesson: l),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (lessons.isEmpty) ...[
              IconButton.filledTonal(
                tooltip: 'Mark attended',
                icon: const Icon(Icons.check),
                onPressed: () => quickAttend(context, s, date),
              ),
              IconButton(
                tooltip: 'More',
                icon: const Icon(Icons.more_vert),
                onPressed: () => logClassFlow(context, student: s, date: date),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.lesson});

  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final color = lessonStatusColor(context, lesson.status);
    return ActionChip(
      avatar: Icon(lessonStatusIcon(lesson.status), color: color, size: 18),
      label: Text(lesson.status.label),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
      side: BorderSide(color: color.withValues(alpha: 0.5)),
      visualDensity: VisualDensity.compact,
      onPressed: () => lessonActions(context, lesson),
    );
  }
}
