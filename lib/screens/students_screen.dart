import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/student.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'student_detail_screen.dart';
import 'student_form_screen.dart';

enum _Filter { active, dues, archived }

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final TextEditingController _search = TextEditingController();
  _Filter _filter = _Filter.active;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Student s) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return s.name.toLowerCase().contains(q) ||
        s.subject.toLowerCase().contains(q) ||
        s.phone.toLowerCase().contains(q) ||
        s.phone.replaceAll(RegExp(r'\D'), '').contains(q);
  }

  List<Student> _visible(AppState app) {
    final list = switch (_filter) {
      _Filter.active => app.activeStudents,
      _Filter.archived => app.archivedStudents,
      _Filter.dues =>
        app.students.where((s) => app.totalsFor(s.id).hasDue).toList()..sort(
          (a, b) => app
              .totalsFor(b.id)
              .balance
              .compareTo(app.totalsFor(a.id).balance),
        ),
    };
    return list.where(_matches).toList();
  }

  void _openForm() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const StudentFormScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final students = _visible(app);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Students'),
        actions: const [SettingsAction()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_student',
        onPressed: _openForm,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add student'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search name, subject or phone',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                ),
                isDense: true,
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_Filter>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: _Filter.active,
                    label: _FitLabel('Active'),
                  ),
                  ButtonSegment(
                    value: _Filter.dues,
                    label: _FitLabel('With dues'),
                  ),
                  ButtonSegment(
                    value: _Filter.archived,
                    label: _FitLabel('Archived'),
                  ),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: students.isEmpty
                ? SingleChildScrollView(child: _empty(app))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: listBottomPadding),
                    itemCount: students.length,
                    itemBuilder: (context, i) =>
                        _StudentTile(student: students[i]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _empty(AppState app) {
    if (_query.isNotEmpty) {
      return EmptyState(
        icon: Icons.search_off,
        title: 'No students match "$_query"',
      );
    }
    return switch (_filter) {
      _Filter.active => EmptyState(
        icon: Icons.people_outline,
        title: app.students.isEmpty ? 'No students yet' : 'No active students',
        message:
            'Add your students to track their classes, fees and '
            'payments.',
        action: FilledButton.icon(
          onPressed: _openForm,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Add student'),
        ),
      ),
      _Filter.dues => const EmptyState(
        icon: Icons.verified_outlined,
        title: 'No pending fees',
        message: 'Students who owe fees will appear here.',
      ),
      _Filter.archived => const EmptyState(
        icon: Icons.archive_outlined,
        title: 'No archived students',
        message:
            'Archive a student who has stopped classes. Their history '
            'is kept and you can restore them any time.',
      ),
    };
  }
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({required this.student});

  final Student student;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final s = student;
    final parts = [
      if (s.subject.isNotEmpty) s.subject,
      feeShort(s, app.currency),
      if (s.scheduleDays.isNotEmpty) formatScheduleDays(s.scheduleDays),
    ];
    return ListTile(
      leading: StudentAvatar(name: s.name),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        parts.join(' • '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: BalanceChip(
        balance: app.totalsFor(s.id).balance,
        currency: app.currency,
      ),
      onTap: () {
        final id = s.id;
        if (id == null) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => StudentDetailScreen(studentId: id),
          ),
        );
      },
    );
  }
}

/// Segment label that shrinks instead of overflowing with large fonts.
class _FitLabel extends StatelessWidget {
  const _FitLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}
