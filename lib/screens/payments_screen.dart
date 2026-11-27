import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/records.dart';
import '../utils/dates.dart';
import '../utils/format.dart';
import '../widgets/actions.dart';
import '../widgets/common.dart';
import 'home_shell.dart';

/// All payments, newest first, grouped by month.
class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    // Group payments (already newest first) by month.
    final groups = <String, List<Payment>>{};
    for (final p in app.payments) {
      groups.putIfAbsent(monthOf(p.date), () => []).add(p);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payments'),
        actions: const [SettingsAction()],
      ),
      floatingActionButton: app.students.isEmpty
          ? null
          : FloatingActionButton.extended(
              heroTag: 'record_payment',
              onPressed: () => showPaymentSheet(context),
              icon: const Icon(Icons.add_card),
              label: const Text('Record payment'),
            ),
      body: groups.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.payments_outlined,
                  title: 'No payments yet',
                  message: app.students.isEmpty
                      ? 'Add a student first. Then record each fee payment '
                            'here to keep their dues up to date.'
                      : 'When a student pays, tap "Record payment" to '
                            'save it. Their dues go down automatically.',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, listBottomPadding),
              children: [
                for (final entry in groups.entries) ...[
                  SectionHeader(
                    formatMonth(entry.key),
                    trailing: Text(
                      money(
                        entry.value.fold(0.0, (sum, p) => sum + p.amount),
                        app.currency,
                      ),
                      style: TextStyle(
                        color: successColor(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.value.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 72),
                          _PaymentTile(payment: entry.value[i]),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final p = payment;
    final name = app.studentById(p.studentId)?.name ?? 'Unknown student';
    final sub = [
      formatDate(p.date),
      p.methodLabel,
      if (p.note.isNotEmpty) p.note,
    ].join(' • ');
    return ListTile(
      leading: StudentAvatar(name: name),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Text(
        money(p.amount, app.currency),
        style: TextStyle(
          color: successColor(context),
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: () => paymentActions(context, p),
    );
  }
}
