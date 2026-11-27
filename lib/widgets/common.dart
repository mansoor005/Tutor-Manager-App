import 'package:material_ui/material_ui.dart';

import '../logic/billing.dart';
import '../models/records.dart';
import '../models/student.dart';
import '../utils/format.dart';

/// Space at the end of lists so the FAB never covers the last item.
const double listBottomPadding = 96;

// ---------------------------------------------------------------------------
// Colours and icons

/// Green used for attended classes and payments.
Color successColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.green.shade300
    : Colors.green.shade700;

Color lessonStatusColor(BuildContext context, LessonStatus status) =>
    switch (status) {
      LessonStatus.attended => successColor(context),
      LessonStatus.absent => Theme.of(context).colorScheme.error,
      LessonStatus.cancelled => Theme.of(context).colorScheme.outline,
    };

IconData lessonStatusIcon(LessonStatus status) => switch (status) {
  LessonStatus.attended => Icons.check_circle,
  LessonStatus.absent => Icons.person_off,
  LessonStatus.cancelled => Icons.event_busy,
};

Color balanceColor(BuildContext context, BalanceKind kind) => switch (kind) {
  BalanceKind.due => Theme.of(context).colorScheme.error,
  BalanceKind.advance => Theme.of(context).colorScheme.tertiary,
  BalanceKind.clear => successColor(context),
};

/// "Due Rs 5,000", "Advance Rs 300" or "Clear".
String balanceLabel(double balance, String currency) =>
    switch (balanceKind(balance)) {
      BalanceKind.due => 'Due ${money(balance, currency)}',
      BalanceKind.advance => 'Advance ${money(-balance, currency)}',
      BalanceKind.clear => 'Clear',
    };

/// "Rs 5,000/month" or "Rs 1,000/class".
String feeShort(Student s, String currency) =>
    '${money(s.feeAmount, currency)}/${s.isMonthly ? 'month' : 'class'}';

/// "Rs 5,000 per month" or "Rs 1,000 per class".
String feeLong(Student s, String currency) =>
    '${money(s.feeAmount, currency)} per ${s.isMonthly ? 'month' : 'class'}';

// ---------------------------------------------------------------------------
// Dialogs and messages

/// Shows a confirm dialog. Returns true only if the user confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Bottom sheet to choose one of [students]. Null if dismissed.
Future<Student?> pickStudent(
  BuildContext context,
  List<Student> students, {
  String title = 'Choose student',
}) {
  return showModalBottomSheet<Student>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (students.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No active students. Add a student first.'),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: students.length,
                    itemBuilder: (context, i) {
                      final s = students[i];
                      return ListTile(
                        leading: StudentAvatar(name: s.name),
                        title: Text(s.name),
                        subtitle: s.subject.isEmpty ? null : Text(s.subject),
                        onTap: () => Navigator.of(context).pop(s),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Small widgets

/// Circle with the student's initials.
class StudentAvatar extends StatelessWidget {
  const StudentAvatar({super.key, required this.name, this.radius = 20});

  final String name;
  final double radius;

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final second = parts.length > 1 ? parts[1].characters.first : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      child: Text(
        initials(name),
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: radius * 0.75),
      ),
    );
  }
}

/// Small pill showing a student's balance.
class BalanceChip extends StatelessWidget {
  const BalanceChip({super.key, required this.balance, required this.currency});

  final double balance;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final kind = balanceKind(balance);
    final color = balanceColor(context, kind);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        balanceLabel(balance, currency),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Card with a small label and a big value.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: text.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: text.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: valueColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two stat cards side by side.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      ),
    );
  }
}

/// Centered icon, title, message and optional action for empty lists.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: scheme.outline),
          const SizedBox(height: 16),
          Text(title, style: text.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message!,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// Section title inside a list, with optional trailing widget.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
