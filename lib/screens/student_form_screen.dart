import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/student.dart';
import '../utils/dates.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Add a new student ([student] null) or edit an existing one.
class StudentFormScreen extends StatefulWidget {
  const StudentFormScreen({super.key, this.student});

  final Student? student;

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _subject;
  late final TextEditingController _fee;
  late final TextEditingController _minutes;
  late final TextEditingController _notes;

  late FeeType _feeType;
  late Set<int> _days;
  String? _time;
  late String _startDate;
  bool _saving = false;

  bool get _isEdit => widget.student != null;

  @override
  void initState() {
    super.initState();
    final s = widget.student;
    _name = TextEditingController(text: s?.name ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _subject = TextEditingController(text: s?.subject ?? '');
    _fee = TextEditingController(
      text: s == null ? '' : _plainNumber(s.feeAmount),
    );
    _minutes = TextEditingController(text: '${s?.lessonMinutes ?? 60}');
    _notes = TextEditingController(text: s?.notes ?? '');
    _feeType = s?.feeType ?? FeeType.monthly;
    _days = {...?s?.scheduleDays};
    _time = s?.scheduleTime;
    _startDate = s?.startDate ?? todayYmd();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _subject.dispose();
    _fee.dispose();
    _minutes.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// 5000.0 -> "5000", 12.5 -> "12.5".
  static String _plainNumber(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _pickTime() async {
    final current = parseTime(_time);
    final picked = await showTimePicker(
      context: context,
      initialTime: current == null
          ? const TimeOfDay(hour: 16, minute: 0)
          : TimeOfDay(hour: current.$1, minute: current.$2),
    );
    if (picked == null || !mounted) return;
    setState(() => _time = hhmm(picked.hour, picked.minute));
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseYmd(_startDate) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Start date',
    );
    if (picked == null || !mounted) return;
    setState(() => _startDate = ymd(picked));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    final app = context.read<AppState>();
    final old = widget.student;
    final days = _days.toList()..sort();
    final base =
        old ??
        Student(name: '', startDate: _startDate, billFrom: monthOf(_startDate));
    final edited = base.copyWith(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      subject: _subject.text.trim(),
      feeType: _feeType,
      feeAmount: parseAmount(_fee.text) ?? 0,
      scheduleDays: days,
      scheduleTime: _time,
      clearScheduleTime: _time == null,
      lessonMinutes: int.tryParse(_minutes.text.trim()) ?? 60,
      startDate: _startDate,
      notes: _notes.text.trim(),
    );

    try {
      if (old == null) {
        await app.addStudent(edited);
      } else {
        await app.updateStudent(old, edited);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      showSnack(context, old == null ? 'Student added' : 'Changes saved');
    } catch (e) {
      debugPrint('Save student failed: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, 'Could not save. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final helperStyle = text.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit student' : 'Add student')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Student name *',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Phone (student or parent)',
                helperText: 'Used for WhatsApp / SMS fee reminders',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _subject,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Subject / class',
                hintText: 'e.g. Maths, O Levels Physics, Piano',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Text('Fee type', style: text.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<FeeType>(
                segments: const [
                  ButtonSegment(
                    value: FeeType.monthly,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Monthly', maxLines: 1),
                    ),
                    icon: Icon(Icons.calendar_month_outlined),
                  ),
                  ButtonSegment(
                    value: FeeType.perLesson,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Per class', maxLines: 1),
                    ),
                    icon: Icon(Icons.event_available_outlined),
                  ),
                ],
                selected: {_feeType},
                onSelectionChanged: (s) => setState(() => _feeType = s.first),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _feeType == FeeType.monthly
                  ? 'A fixed fee is added at the start of every month.'
                  : 'The fee is added for each class marked attended.',
              style: helperStyle,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: _feeType == FeeType.monthly
                    ? 'Fee per month *'
                    : 'Fee per class *',
                prefixText: app.currency.isEmpty ? null : '${app.currency} ',
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                final amount = parseAmount(v);
                if (amount == null) return 'Enter the fee amount';
                if (amount < 0) return 'Fee cannot be negative';
                return null;
              },
            ),
            const SizedBox(height: 24),
            Text('Weekly schedule', style: text.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(weekdayShort[d - 1]),
                    selected: _days.contains(d),
                    onSelected: (on) => setState(() {
                      on ? _days.add(d) : _days.remove(d);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Class time',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                      suffixIcon: _time == null
                          ? null
                          : IconButton(
                              tooltip: 'Clear time',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() => _time = null),
                            ),
                    ),
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        _time == null ? 'Not set' : formatTime(_time),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 120,
                  child: TextFormField(
                    controller: _minutes,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Minutes',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final m = int.tryParse((v ?? '').trim());
                      if (m == null || m < 1 || m > 600) return '1 to 600';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Start date',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 4),
              ),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: EdgeInsets.zero,
                ),
                onPressed: _pickStartDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(formatDate(_startDate)),
              ),
            ),
            if (_feeType == FeeType.monthly) ...[
              const SizedBox(height: 6),
              Text(
                'Monthly fees are counted from '
                '${formatMonth(monthOf(_startDate))}. For an old student, '
                'pick this month so past months are not added.',
                style: helperStyle,
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Notes',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(_isEdit ? 'Save changes' : 'Add student'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
