import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_state.dart';
import '../logic/reminder.dart';
import '../services/ads.dart';
import '../utils/dates.dart';
import '../widgets/actions.dart';
import '../widgets/common.dart';

/// Set before release (spec 13). The Privacy policy row is hidden while empty.
const String privacyPolicyUrl = '';

const String appVersion = '1.0.0';

const List<String> _currencies = [
  'Rs',
  '\$',
  '£',
  '€',
  '₹',
  'AED',
  'SAR',
  'C\$',
  'A\$',
  'Tk',
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _adPrivacyRequired = false;

  @override
  void initState() {
    super.initState();
    AdsService.instance.privacyOptionsRequired().then((required) {
      if (mounted && required) setState(() => _adPrivacyRequired = true);
    });
  }

  Future<void> _save(String key, String value) async {
    try {
      await context.read<AppState>().setSetting(key, value);
    } catch (e) {
      debugPrint('Save setting failed: $e');
      if (mounted) showSnack(context, 'Could not save. Please try again.');
    }
  }

  Future<void> _editName(AppState app) async {
    final v = await showTextEditDialog(
      context,
      title: 'Your name',
      initial: app.tutorName,
      hint: 'e.g. Ahmed Raza',
      helper: 'Shown on the Today screen and at the end of fee reminders.',
      capitalization: TextCapitalization.words,
    );
    if (v != null) await _save(SettingKeys.tutorName, v.trim());
  }

  Future<void> _editCurrency(AppState app) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Currency', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _currencies)
                    ChoiceChip(
                      label: Text(c),
                      selected: app.currency == c,
                      onSelected: (_) => Navigator.of(context).pop(c),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(
                      _currencies.contains(app.currency) || app.currency.isEmpty
                          ? 'Other'
                          : 'Other (${app.currency})',
                    ),
                    onPressed: () => Navigator.of(context).pop(''),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice.isNotEmpty) {
      await _save(SettingKeys.currencySymbol, choice);
      return;
    }
    final custom = await showTextEditDialog(
      context,
      title: 'Currency symbol',
      initial: _currencies.contains(app.currency) ? '' : app.currency,
      hint: 'e.g. KES, NGN, RM',
      maxLength: 6,
    );
    if (custom != null && custom.trim().isNotEmpty) {
      await _save(SettingKeys.currencySymbol, custom.trim());
    }
  }

  Future<void> _editCountryCode(AppState app) async {
    final v = await showTextEditDialog(
      context,
      title: 'Country calling code',
      initial: app.countryCode,
      hint: 'e.g. 92',
      helper:
          'Pakistan 92, USA/Canada 1, UK 44, India 91, UAE 971.\n'
          'Used to turn local numbers like 0300... into WhatsApp numbers.',
      keyboardType: TextInputType.number,
      maxLength: 4,
    );
    if (v != null) {
      await _save(SettingKeys.countryCode, v.replaceAll(RegExp(r'\D'), ''));
    }
  }

  Future<void> _editTemplate(AppState app) async {
    final v = await showTextEditDialog(
      context,
      title: 'Reminder message',
      initial: app.reminderTemplate,
      helper:
          'Placeholders: {student} name, {amount} fees due, '
          '{tutor} your name.',
      multiline: true,
      capitalization: TextCapitalization.sentences,
    );
    if (v == null) return;
    // Saving the default text stores '' so future default changes apply.
    final t = v.trim() == defaultReminderTemplate ? '' : v.trim();
    await _save(SettingKeys.reminderTemplate, t);
  }

  Future<void> _resetTemplate() async {
    final ok = await confirmDialog(
      context,
      title: 'Reset message?',
      message: 'The reminder message will go back to the default text.',
      confirmLabel: 'Reset',
    );
    if (!ok) return;
    await _save(SettingKeys.reminderTemplate, '');
    if (mounted) showSnack(context, 'Reminder message reset');
  }

  Future<void> _exportBackup(AppState app) async {
    setState(() => _busy = true);
    try {
      final json = await app.exportBackupJson();
      final dir = await getTemporaryDirectory();
      final file = File(
        p.join(dir.path, 'tutor_manager_backup_${todayYmd()}.json'),
      );
      await file.writeAsString(json, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Tutor Manager backup',
        ),
      );
    } catch (e) {
      debugPrint('Export failed: $e');
      if (mounted) showSnack(context, 'Could not create the backup.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup(AppState app) async {
    final ok = await confirmDialog(
      context,
      title: 'Restore backup?',
      message:
          'All data currently in the app will be REPLACED by the backup '
          'file. This cannot be undone.',
      confirmLabel: 'Choose file',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final backup = parseBackupBytes(bytes);
      await app.importBackup(backup);
      if (mounted) showSnack(context, 'Backup restored');
    } on BackupException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (e) {
      debugPrint('Restore failed: $e');
      if (mounted) {
        showSnack(context, 'The backup file is damaged. Nothing was changed.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const _Header('Profile'),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Your name'),
            subtitle: Text(app.tutorName.isEmpty ? 'Not set' : app.tutorName),
            onTap: () => _editName(app),
          ),
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: const Text('Currency'),
            subtitle: Text(app.currency.isEmpty ? 'None' : app.currency),
            onTap: () => _editCurrency(app),
          ),
          ListTile(
            leading: const Icon(Icons.dialpad),
            title: const Text('Country calling code'),
            subtitle: Text(
              app.countryCode.isEmpty ? 'Not set' : '+${app.countryCode}',
            ),
            onTap: () => _editCountryCode(app),
          ),
          const _Header('Fee reminders'),
          ListTile(
            leading: const Icon(Icons.message_outlined),
            title: const Text('Reminder message'),
            subtitle: Text(
              app.reminderTemplate,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _editTemplate(app),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('Reset message to default'),
            enabled: app.setting(SettingKeys.reminderTemplate).isNotEmpty,
            onTap: _resetTemplate,
          ),
          const _Header('Backup'),
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('Export backup'),
            subtitle: const Text(
              'Save a file with all your data to Drive, email or WhatsApp',
            ),
            enabled: !_busy,
            onTap: () => _exportBackup(app),
          ),
          ListTile(
            leading: const Icon(Icons.settings_backup_restore),
            title: const Text('Restore backup'),
            subtitle: const Text('Replace all data with a backup file'),
            enabled: !_busy,
            onTap: () => _restoreBackup(app),
          ),
          const _Header('About'),
          if (_adPrivacyRequired)
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Ad privacy choices'),
              subtitle: const Text('Change your ad consent'),
              onTap: AdsService.instance.showPrivacyOptions,
            ),
          if (privacyPolicyUrl.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy policy'),
              onTap: () => openExternal(
                context,
                Uri.parse(privacyPolicyUrl),
                'Could not open the privacy policy.',
              ),
            ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Tutor Manager'),
            subtitle: Text('Version $appVersion • Made by Codedway'),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

/// Text edit dialog. Returns the new text, or null if cancelled.
Future<String?> showTextEditDialog(
  BuildContext context, {
  required String title,
  required String initial,
  String? hint,
  String? helper,
  bool multiline = false,
  int? maxLength,
  TextInputType? keyboardType,
  TextCapitalization capitalization = TextCapitalization.none,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextEditDialog(
      title: title,
      initial: initial,
      hint: hint,
      helper: helper,
      multiline: multiline,
      maxLength: maxLength,
      keyboardType: keyboardType,
      capitalization: capitalization,
    ),
  );
}

/// Owns its controller and disposes it in [State.dispose], so it is never
/// used after dispose during the closing animation.
class _TextEditDialog extends StatefulWidget {
  const _TextEditDialog({
    required this.title,
    required this.initial,
    this.hint,
    this.helper,
    this.multiline = false,
    this.maxLength,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
  });

  final String title;
  final String initial;
  final String? hint;
  final String? helper;
  final bool multiline;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;

  @override
  State<_TextEditDialog> createState() => _TextEditDialogState();
}

class _TextEditDialogState extends State<_TextEditDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        keyboardType: widget.multiline
            ? TextInputType.multiline
            : widget.keyboardType,
        textCapitalization: widget.capitalization,
        minLines: widget.multiline ? 4 : 1,
        maxLines: widget.multiline ? 8 : 1,
        decoration: InputDecoration(
          hintText: widget.hint,
          helperText: widget.helper,
          helperMaxLines: 4,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: widget.multiline ? null : (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
