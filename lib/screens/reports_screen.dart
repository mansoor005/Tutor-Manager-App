import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/billing.dart';
import '../models/student.dart';
import '../utils/dates.dart';
import '../utils/format.dart';
import '../widgets/actions.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'student_detail_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  /// Selected month, or null to follow the current month.
  String? _picked;

  String get _month => _picked ?? currentMonth();

  void _shift(int n) {
    final now = currentMonth();
    final next = addMonths(_month, n);
    if (next.compareTo(now) > 0) return;
    setState(() => _picked = next == now ? null : next);
  }

  void _openStudent(Student s) {
    final id = s.id;
    if (id == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudentDetailScreen(studentId: id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final month = _month;
    final isCurrent = month == currentMonth();
    final report = app.reportFor(month);

    final chartMonths = [for (var i = 5; i >= 0; i--) addMonths(month, -i)];
    final chartValues = [
      for (final m in chartMonths) app.reportFor(m).collected,
    ];

    final withDues =
        app.students.where((s) => app.totalsFor(s.id).hasDue).toList()..sort(
          (a, b) => app
              .totalsFor(b.id)
              .balance
              .compareTo(app.totalsFor(a.id).balance),
        );

    final byStudent =
        <(Student, MonthReport)>[
            for (final s in app.students)
              if (s.id != null) (s, app.reportFor(month, studentId: s.id)),
          ].where((e) => e.$2.hasActivity).toList()
          ..sort((a, b) => b.$2.earned.compareTo(a.$2.earned));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: const [SettingsAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, listBottomPadding),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _shift(-1),
                  ),
                  Expanded(
                    child: Text(
                      formatMonth(month),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: isCurrent ? null : () => _shift(1),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          StatRow(
            left: StatCard(
              label: 'Collected',
              value: money(report.collected, app.currency),
              icon: Icons.savings_outlined,
              valueColor: successColor(context),
            ),
            right: StatCard(
              label: 'Fees earned',
              value: money(report.earned, app.currency),
              icon: Icons.receipt_long_outlined,
            ),
          ),
          const SizedBox(height: 12),
          StatRow(
            left: StatCard(
              label: 'Classes taught',
              value: '${report.classesTaught}',
              icon: Icons.school_outlined,
            ),
            right: StatCard(
              label: 'Hours taught',
              value: report.hoursTaught.toStringAsFixed(1),
              icon: Icons.schedule_outlined,
            ),
          ),
          const SectionHeader('Collected, last 6 months'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              child: _BarChart(
                labels: [for (final m in chartMonths) formatMonthShort(m)],
                values: chartValues,
                highlightLast: true,
              ),
            ),
          ),
          SectionHeader(
            'Pending fees',
            trailing: Text(
              money(app.totalPending, app.currency),
              style: TextStyle(
                color: app.totalPending > 0.005 ? scheme.error : null,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (withDues.isEmpty)
            const EmptyState(
              icon: Icons.verified_outlined,
              title: 'No pending fees',
              message: 'Everyone is paid up.',
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < withDues.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 72),
                    ListTile(
                      leading: StudentAvatar(name: withDues[i].name),
                      title: Text(
                        withDues[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        money(
                          app.totalsFor(withDues[i].id).balance,
                          app.currency,
                        ),
                        style: TextStyle(
                          color: scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Send reminder',
                        icon: const Icon(Icons.send_outlined),
                        onPressed: () => remindFlow(context, withDues[i]),
                      ),
                      onTap: () => _openStudent(withDues[i]),
                    ),
                  ],
                ],
              ),
            ),
          SectionHeader('By student, ${formatMonth(month)}'),
          if (byStudent.isEmpty)
            const EmptyState(
              icon: Icons.insights_outlined,
              title: 'No activity this month',
              message:
                  'Classes, fees and payments of this month will be '
                  'summed up here per student.',
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < byStudent.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 72),
                    ListTile(
                      leading: StudentAvatar(name: byStudent[i].$1.name),
                      title: Text(
                        byStudent[i].$1.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${plural(byStudent[i].$2.classesTaught, 'class', 'classes')}'
                        ' • Earned ${money(byStudent[i].$2.earned, app.currency)}'
                        ' • Paid ${money(byStudent[i].$2.collected, app.currency)}',
                      ),
                      onTap: () => _openStudent(byStudent[i].$1),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Simple bar chart built from Containers (no chart library).
class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.labels,
    required this.values,
    this.highlightLast = false,
  });

  final List<String> labels;
  final List<double> values;
  final bool highlightLast;

  static const double _maxBarHeight = 120;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    var max = 0.0;
    for (final v in values) {
      if (v > max) max = v;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      compactAmount(values[i]),
                      style: text.labelSmall,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: max <= 0
                        ? 2
                        : (values[i] / max * _maxBarHeight)
                              .clamp(2, _maxBarHeight)
                              .toDouble(),
                    decoration: BoxDecoration(
                      color: highlightLast && i == values.length - 1
                          ? scheme.primary
                          : scheme.primary.withValues(alpha: 0.45),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(labels[i], style: text.labelSmall),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
