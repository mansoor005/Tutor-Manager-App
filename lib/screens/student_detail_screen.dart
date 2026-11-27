import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/billing.dart';
import '../models/records.dart';
import '../models/student.dart';
import '../utils/dates.dart';
import '../utils/format.dart';
import '../widgets/actions.dart';
import '../widgets/common.dart';
import 'student_form_screen.dart';

enum _MenuAction { archive, restore, delete }

class StudentDetailScreen extends StatelessWidget {
  const StudentDetailScreen({super.key, required this.studentId});

  final int studentId;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final student = app.studentById(studentId);

    if (student == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: EmptyState(
            icon: Icons.person_search_outlined,
            title: 'Student not found',
            message: 'This student may have been deleted.',
          ),
        ),
      );
    }

    final ledger = app.ledgerFor(studentId);
    final month = currentMonth();
    final report = app.reportFor(month, studentId: studentId);

    return Scaffold(
      appBar: AppBar(
        title: Text(student.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StudentFormScreen(student: student),
              ),
            ),
          ),
          PopupMenuButton<_MenuAction>(
            onSelected: (a) => _onMenu(context, student, a),
            itemBuilder: (_) => [
              if (student.active)
                const PopupMenuItem(
                  value: _MenuAction.archive,
                  child: ListTile(
                    leading: Icon(Icons.archive_outlined),
                    title: Text('Archive'),
                    contentPadding: EdgeInsets.zero,
                  ),
                )
              else
                const PopupMenuItem(
                  value: _MenuAction.restore,
                  child: ListTile(
                    leading: Icon(Icons.unarchive_outlined),
                    title: Text('Restore'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              const PopupMenuItem(
                value: _MenuAction.delete,
                child: ListTile(
                  leading: Icon(Icons.delete_outline),
                  title: Text('Delete'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: student.active
          ? FloatingActionButton.extended(
              heroTag: 'log_class_detail',
              onPressed: () =>
                  logClassFlow(context, student: student, date: todayYmd()),
              icon: const Icon(Icons.add_task),
              label: const Text('Log class'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, listBottomPadding),
        children: [
          if (!student.active) ...[
            _ArchivedBanner(student: student),
            const SizedBox(height: 12),
          ],
          _InfoCard(student: student, currency: app.currency),
          const SizedBox(height: 12),
          _BalanceCard(
            student: student,
            totals: app.totalsFor(studentId),
            currency: app.currency,
          ),
          const SizedBox(height: 12),
          StatRow(
            left: StatCard(
              label: 'Classes this month',
              value: '${report.classesTaught}',
              icon: Icons.school_outlined,
            ),
            right: StatCard(
              label: 'Paid this month',
              value: money(report.collected, app.currency),
              icon: Icons.payments_outlined,
            ),
          ),
          SectionHeader('History (${ledger.length})'),
          if (ledger.isEmpty)
            const EmptyState(
              icon: Icons.history,
              title: 'No history yet',
              message: 'Classes, monthly fees and payments will appear here.',
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < ledger.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 56),
                    _LedgerTile(entry: ledger[i], currency: app.currency),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _onMenu(
    BuildContext context,
    Student student,
    _MenuAction action,
  ) async {
    final app = context.read<AppState>();
    try {
      switch (action) {
        case _MenuAction.archive:
          final ok = await confirmDialog(
            context,
            title: 'Archive ${student.name}?',
            message:
                'They will be hidden from Today and no new monthly fees '
                'will be added. Their history is kept, and you can restore '
                'them any time from Students > Archived.',
            confirmLabel: 'Archive',
          );
          if (!ok) return;
          await app.archiveStudent(student);
          if (context.mounted) showSnack(context, '${student.name} archived');
        case _MenuAction.restore:
          await app.restoreStudent(student);
          if (context.mounted) showSnack(context, '${student.name} restored');
        case _MenuAction.delete:
          final ok = await confirmDialog(
            context,
            title: 'Delete ${student.name}?',
            message:
                'All classes, fees and payments of this student will be '
                'deleted permanently. This cannot be undone.\n\n'
                'To keep the history, archive the student instead.',
            confirmLabel: 'Delete',
            destructive: true,
          );
          if (!ok) return;
          await app.deleteStudent(student);
          if (!context.mounted) return;
          Navigator.of(context).pop();
          showSnack(context, '${student.name} deleted');
      }
    } catch (e) {
      debugPrint('Student action failed: $e');
      if (context.mounted) {
        showSnack(context, 'Something went wrong. Please try again.');
      }
    }
  }
}

class _ArchivedBanner extends StatelessWidget {
  const _ArchivedBanner({required this.student});

  final Student student;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.archive_outlined, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Archived. Hidden from Today and no new monthly fees.',
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await context.read<AppState>().restoreStudent(student);
                  if (context.mounted) {
                    showSnack(context, '${student.name} restored');
                  }
                } catch (e) {
                  debugPrint('Restore failed: $e');
                }
              },
              child: const Text('Restore'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.student, required this.currency});

  final Student student;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final schedule = [
      if (s.scheduleDays.isNotEmpty)
        formatScheduleDays(s.scheduleDays)
      else
        'No fixed days',
      if (s.scheduleTime != null) formatTime(s.scheduleTime),
      '${s.lessonMinutes} min',
    ].join(' • ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            ListTile(
              leading: StudentAvatar(name: s.name),
              title: Text(s.name),
              subtitle: s.subject.isEmpty ? null : Text(s.subject),
            ),
            _InfoRow(icon: Icons.sell_outlined, text: feeLong(s, currency)),
            _InfoRow(icon: Icons.event_repeat_outlined, text: schedule),
            if (s.phone.isNotEmpty)
              _InfoRow(icon: Icons.phone_outlined, text: s.phone),
            _InfoRow(
              icon: Icons.calendar_today_outlined,
              text: 'Since ${formatDate(s.startDate)}',
            ),
            if (s.notes.isNotEmpty)
              _InfoRow(icon: Icons.notes_outlined, text: s.notes),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 16),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.student,
    required this.totals,
    required this.currency,
  });

  final Student student;
  final Totals totals;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final kind = totals.kind;
    final color = balanceColor(context, kind);
    final title = switch (kind) {
      BalanceKind.due => 'Fees due',
      BalanceKind.advance => 'Paid in advance',
      BalanceKind.clear => 'All fees paid',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(totals.balance.abs(), currency),
                style: text.headlineMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Total fees ${money(totals.charged, currency)} • '
              'Total paid ${money(totals.paid, currency)}',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => showPaymentSheet(context, student: student),
                  icon: const Icon(Icons.add_card),
                  label: const Text('Record payment'),
                ),
                if (kind == BalanceKind.due)
                  OutlinedButton.icon(
                    onPressed: () => remindFlow(context, student),
                    icon: const Icon(Icons.send_outlined),
                    label: const Text('Remind'),
                  ),
                if (student.phone.trim().isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => callStudent(context, student),
                    icon: const Icon(Icons.call_outlined),
                    label: const Text('Call'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerTile extends StatelessWidget {
  const _LedgerTile({required this.entry, required this.currency});

  final LedgerEntry entry;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return switch (entry.kind) {
      LedgerKind.lesson => _lessonTile(context, entry.lesson!),
      LedgerKind.fee => _feeTile(context, entry.fee!),
      LedgerKind.payment => _paymentTile(context, entry.payment!),
    };
  }

  Widget _lessonTile(BuildContext context, Lesson l) {
    final color = lessonStatusColor(context, l.status);
    final sub = [
      '${formatDate(l.date)} • ${l.minutes} min',
      if (l.note.isNotEmpty) l.note,
    ].join('\n');
    return ListTile(
      leading: Icon(lessonStatusIcon(l.status), color: color),
      title: Text('Class ${l.status.label.toLowerCase()}'),
      subtitle: Text(sub),
      trailing: l.charge > 0 ? Text('+ ${money(l.charge, currency)}') : null,
      onTap: () => lessonActions(context, l),
    );
  }

  Widget _feeTile(BuildContext context, FeeCharge f) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(Icons.receipt_long_outlined, color: scheme.primary),
      title: Text('Monthly fee: ${formatMonth(f.month)}'),
      subtitle: Text(f.waived ? 'Waived (not charged)' : 'Tap to waive'),
      trailing: Text(
        '+ ${money(f.amount, currency)}',
        style: f.waived
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: scheme.outline,
              )
            : null,
      ),
      onTap: () => _toggleWaive(context, f),
    );
  }

  Future<void> _toggleWaive(BuildContext context, FeeCharge f) async {
    final month = formatMonth(f.month);
    final ok = await confirmDialog(
      context,
      title: f.waived ? 'Charge this month again?' : 'Waive this month?',
      message: f.waived
          ? 'The fee for $month (${money(f.amount, currency)}) will be '
                'counted again.'
          : 'The fee for $month (${money(f.amount, currency)}) will stay in '
                'history but will not be counted in dues.',
      confirmLabel: f.waived ? 'Charge' : 'Waive',
    );
    if (!ok || !context.mounted) return;
    try {
      await context.read<AppState>().toggleFeeWaived(f);
    } catch (e) {
      debugPrint('Waive failed: $e');
      if (context.mounted) {
        showSnack(context, 'Something went wrong. Please try again.');
      }
    }
  }

  Widget _paymentTile(BuildContext context, Payment p) {
    final green = successColor(context);
    final sub = [formatDate(p.date), if (p.note.isNotEmpty) p.note].join(' • ');
    return ListTile(
      leading: Icon(Icons.payments, color: green),
      title: Text('Payment (${p.methodLabel})'),
      subtitle: Text(sub),
      trailing: Text(
        '- ${money(p.amount, currency)}',
        style: TextStyle(color: green, fontWeight: FontWeight.w600),
      ),
      onTap: () => paymentActions(context, p),
    );
  }
}
