import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_state.dart';
import '../logic/reminder.dart';
import '../models/records.dart';
import '../models/student.dart';
import '../utils/dates.dart';
import '../utils/format.dart';
import 'common.dart';

const String _errorMessage = 'Something went wrong. Please try again.';

/// Runs [action], showing a snackbar instead of crashing if it fails.
Future<bool> _guard(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } catch (e) {
    debugPrint('Action failed: $e');
    if (context.mounted) showSnack(context, _errorMessage);
    return false;
  }
}

// ---------------------------------------------------------------------------
// Classes

/// Bottom sheet with Attended / Absent / Cancelled. Null if dismissed.
Future<LessonStatus?> pickLessonStatus(
  BuildContext context, {
  required String title,
  String? subtitle,
}) {
  return showModalBottomSheet<LessonStatus>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(title, style: Theme.of(context).textTheme.titleLarge),
            subtitle: subtitle == null ? null : Text(subtitle),
          ),
          for (final s in LessonStatus.values)
            ListTile(
              leading: Icon(
                lessonStatusIcon(s),
                color: lessonStatusColor(context, s),
              ),
              title: Text(s.label),
              onTap: () => Navigator.of(context).pop(s),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

String _statusDone(LessonStatus s) => switch (s) {
  LessonStatus.attended => 'attended',
  LessonStatus.absent => 'absent',
  LessonStatus.cancelled => 'cancelled',
};

/// One tap: logs [student]'s class on [date] as attended.
Future<void> quickAttend(
  BuildContext context,
  Student student,
  String date,
) async {
  final app = context.read<AppState>();
  final ok = await _guard(
    context,
    () => app.logLesson(student, date: date, status: LessonStatus.attended),
  );
  if (ok && context.mounted) {
    showSnack(context, '${student.name}: class marked attended');
  }
}

/// Log a class for [date]. Asks for the student first when [student] is
/// null, then for the status.
Future<void> logClassFlow(
  BuildContext context, {
  Student? student,
  required String date,
}) async {
  final app = context.read<AppState>();
  var s = student;
  if (s == null) {
    s = await pickStudent(
      context,
      app.activeStudents,
      title: 'Log class for ${formatDayMonth(date)}',
    );
    if (s == null || !context.mounted) return;
  }
  final chosen = s;
  final status = await pickLessonStatus(
    context,
    title: 'Log class',
    subtitle: '${chosen.name} • ${formatDateWithDay(date)}',
  );
  if (status == null || !context.mounted) return;
  final ok = await _guard(
    context,
    () => app.logLesson(chosen, date: date, status: status),
  );
  if (ok && context.mounted) {
    showSnack(context, '${chosen.name}: class marked ${_statusDone(status)}');
  }
}

enum _LessonAction { attended, absent, cancelled, delete }

/// Sheet to change a logged class's status or delete it.
Future<void> lessonActions(BuildContext context, Lesson lesson) async {
  final app = context.read<AppState>();
  final name = app.studentById(lesson.studentId)?.name ?? 'Class';
  final action = await showModalBottomSheet<_LessonAction>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(name, style: Theme.of(context).textTheme.titleLarge),
            subtitle: Text(
              '${formatDateWithDay(lesson.date)} • ${lesson.status.label}',
            ),
          ),
          for (final s in LessonStatus.values)
            if (s != lesson.status)
              ListTile(
                leading: Icon(
                  lessonStatusIcon(s),
                  color: lessonStatusColor(context, s),
                ),
                title: Text('Mark as ${s.label.toLowerCase()}'),
                onTap: () =>
                    Navigator.of(context).pop(_LessonAction.values[s.index]),
              ),
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Delete this class'),
            onTap: () => Navigator.of(context).pop(_LessonAction.delete),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;

  if (action == _LessonAction.delete) {
    final ok = await confirmDialog(
      context,
      title: 'Delete this class?',
      message:
          '$name, ${formatDate(lesson.date)}. '
          'Any fee it added will be removed from dues.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final done = await _guard(context, () => app.deleteLesson(lesson));
    if (done && context.mounted) showSnack(context, 'Class deleted');
    return;
  }

  final status = LessonStatus.values[action.index];
  final done = await _guard(context, () => app.setLessonStatus(lesson, status));
  if (done && context.mounted) {
    showSnack(context, 'Class marked ${_statusDone(status)}');
  }
}

// ---------------------------------------------------------------------------
// Payments

/// Record a new payment ([payment] null) or edit one. Asks for the student
/// first when neither [student] nor [payment] is given.
Future<void> showPaymentSheet(
  BuildContext context, {
  Student? student,
  Payment? payment,
}) async {
  final app = context.read<AppState>();
  var s = student ?? app.studentById(payment?.studentId);
  if (s == null) {
    // Active students, plus archived ones who still owe fees.
    final choices = [
      ...app.activeStudents,
      ...app.archivedStudents.where((x) => app.totalsFor(x.id).hasDue),
    ];
    s = await pickStudent(context, choices, title: 'Record payment for');
    if (s == null || !context.mounted) return;
  }
  final saved = await showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PaymentSheet(student: s!, payment: payment),
  );
  if (saved != null && context.mounted) {
    showSnack(context, 'Payment of ${money(saved, app.currency)} saved');
  }
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.student, this.payment});

  final Student student;
  final Payment? payment;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _date;
  late String _method;
  bool _saving = false;

  bool get _isEdit => widget.payment != null;

  @override
  void initState() {
    super.initState();
    final p = widget.payment;
    final app = context.read<AppState>();
    final due = app.totalsFor(widget.student.id).balance;
    final initial = p?.amount ?? (due > 0.005 ? due : null);
    _amount = TextEditingController(
      text: initial == null ? '' : _plain(initial),
    );
    _note = TextEditingController(text: p?.note ?? '');
    _date = p?.date ?? todayYmd();
    _method = p?.method ?? 'cash';
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  static String _plain(double v) {
    final r = (v * 100).roundToDouble() / 100;
    return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseYmd(_date) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Payment date',
    );
    if (picked == null || !mounted) return;
    setState(() => _date = ymd(picked));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = parseAmount(_amount.text);
    final id = widget.student.id;
    if (amount == null || id == null) return;
    setState(() => _saving = true);
    final payment = Payment(
      id: widget.payment?.id,
      studentId: id,
      amount: amount,
      date: _date,
      method: _method,
      note: _note.text.trim(),
    );
    try {
      await context.read<AppState>().savePayment(payment);
      if (mounted) Navigator.of(context).pop(amount);
    } catch (e) {
      debugPrint('Save payment failed: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, 'Could not save. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final text = Theme.of(context).textTheme;
    final balance = app.totalsFor(widget.student.id).balance;
    final dueText = balance > 0.005
        ? 'Due ${money(balance, app.currency)}'
        : 'No dues';

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isEdit ? 'Edit payment' : 'Record payment',
                  style: text.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.student.name} • $dueText',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _amount,
                  autofocus: !_isEdit,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    prefixText: app.currency.isEmpty
                        ? null
                        : '${app.currency} ',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final a = parseAmount(v);
                    if (a == null || a <= 0) return 'Enter an amount above 0';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(formatDateWithDay(_date)),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final m in paymentMethods)
                      ChoiceChip(
                        label: Text(paymentMethodLabel(m)),
                        selected: _method == m,
                        onSelected: (_) => setState(() => _method = m),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: Text(_isEdit ? 'Save changes' : 'Save payment'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _PaymentAction { edit, delete }

/// Sheet to edit or delete a payment.
Future<void> paymentActions(BuildContext context, Payment payment) async {
  final app = context.read<AppState>();
  final name = app.studentById(payment.studentId)?.name ?? 'Payment';
  final amount = money(payment.amount, app.currency);
  final action = await showModalBottomSheet<_PaymentAction>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(name, style: Theme.of(context).textTheme.titleLarge),
            subtitle: Text(
              '$amount • ${formatDate(payment.date)} • '
              '${payment.methodLabel}',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit payment'),
            onTap: () => Navigator.of(context).pop(_PaymentAction.edit),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Delete payment'),
            onTap: () => Navigator.of(context).pop(_PaymentAction.delete),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;

  switch (action) {
    case _PaymentAction.edit:
      await showPaymentSheet(context, payment: payment);
    case _PaymentAction.delete:
      final ok = await confirmDialog(
        context,
        title: 'Delete this payment?',
        message:
            '$name, $amount on ${formatDate(payment.date)}. '
            'Their dues will go up by this amount.',
        confirmLabel: 'Delete',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
      final done = await _guard(context, () => app.deletePayment(payment));
      if (done && context.mounted) showSnack(context, 'Payment deleted');
  }
}

// ---------------------------------------------------------------------------
// Reminders, calls and links

/// Opens [uri] in another app. Shows [failMessage] if nothing can open it.
Future<void> openExternal(
  BuildContext context,
  Uri uri,
  String failMessage,
) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('launchUrl failed for $uri: $e');
  }
  if (!ok && context.mounted) showSnack(context, failMessage);
}

/// International digits for [student]'s phone, or null after telling the
/// user to add one.
String? _phoneOrWarn(BuildContext context, Student student) {
  final app = context.read<AppState>();
  final digits = normalizePhone(student.phone, app.countryCode);
  if (digits == null) {
    showSnack(context, 'Add a phone number for ${student.name} first.');
  }
  return digits;
}

Future<void> callStudent(BuildContext context, Student student) async {
  final digits = _phoneOrWarn(context, student);
  if (digits == null) return;
  await openExternal(context, callUri(digits), 'Could not open the dialer.');
}

enum _ReminderChannel { whatsapp, sms }

/// Fee reminder: preview the message, then send on WhatsApp or as SMS (7.10).
Future<void> remindFlow(BuildContext context, Student student) async {
  final app = context.read<AppState>();
  final digits = _phoneOrWarn(context, student);
  if (digits == null) return;
  final balance = app.totalsFor(student.id).balance;
  final message = buildReminderMessage(
    template: app.reminderTemplate,
    studentName: student.name,
    amount: balance > 0 ? balance : 0,
    currencySymbol: app.currency,
    tutorName: app.tutorName,
  );

  final channel = await showModalBottomSheet<_ReminderChannel>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'Fee reminder',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                child: Text('${student.name} • +$digits'),
              ),
              Card(
                color: scheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(message),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Icon(
                  Icons.chat_outlined,
                  color: successColor(context),
                ),
                title: const Text('Send on WhatsApp'),
                onTap: () =>
                    Navigator.of(context).pop(_ReminderChannel.whatsapp),
              ),
              ListTile(
                leading: Icon(Icons.sms_outlined, color: scheme.primary),
                title: const Text('Send as SMS'),
                onTap: () => Navigator.of(context).pop(_ReminderChannel.sms),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'You can change this message in Settings.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (channel == null || !context.mounted) return;
  switch (channel) {
    case _ReminderChannel.whatsapp:
      await openExternal(
        context,
        whatsappUri(digits, message),
        'Could not open WhatsApp.',
      );
    case _ReminderChannel.sms:
      await openExternal(
        context,
        smsUri(digits, message),
        'Could not open the SMS app.',
      );
  }
}
