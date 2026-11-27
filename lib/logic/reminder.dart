// Fee reminder message, phone normalisation and links (spec section 6).
// PURE DART: no Flutter imports.

import '../utils/format.dart';

const String defaultReminderTemplate =
    'Hi {student}, this is a friendly reminder that tuition fees of {amount} '
    'are pending. Thank you! - {tutor}';

/// Fills the reminder template. An empty template uses the default; an empty
/// tutor name becomes "Your tutor". Result is trimmed.
String buildReminderMessage({
  required String template,
  required String studentName,
  required double amount,
  required String currencySymbol,
  required String tutorName,
}) {
  final t = template.trim().isEmpty ? defaultReminderTemplate : template;
  final tutor = tutorName.trim().isEmpty ? 'Your tutor' : tutorName.trim();
  return t
      .replaceAll('{student}', studentName.trim())
      .replaceAll('{amount}', money(amount, currencySymbol))
      .replaceAll('{tutor}', tutor)
      .trim();
}

/// International digits without "+", or null if there is no number (6.2).
String? normalizePhone(String? raw, String countryCode) {
  if (raw == null || raw.trim().isEmpty) return null;
  final digitsOnly = RegExp(r'\D');
  var digits = raw.replaceAll(digitsOnly, '');
  if (digits.isEmpty) return null;
  final code = countryCode.replaceAll(digitsOnly, '');

  if (raw.trim().startsWith('+')) return digits;
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
    return digits.isEmpty ? null : digits;
  }
  if (digits.startsWith('0') && code.isNotEmpty) {
    return code + digits.substring(1);
  }
  if (code.isNotEmpty && digits.startsWith(code) && digits.length > 10) {
    return digits;
  }
  return code.isNotEmpty ? code + digits : digits;
}

/// `https://wa.me/<digits>?text=<message>`
Uri whatsappUri(String digits, String message) =>
    Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(message)}');

/// `sms:+<digits>?body=<message>`. Built by hand so spaces become %20, not +.
Uri smsUri(String digits, String message) =>
    Uri.parse('sms:+$digits?body=${Uri.encodeComponent(message)}');

/// `tel:+<digits>`
Uri callUri(String digits) => Uri.parse('tel:+$digits');
