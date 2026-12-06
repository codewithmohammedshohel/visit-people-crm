import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// Pitch templates shown in the WhatsApp template picker.
class PitchTemplate {
  const PitchTemplate({required this.label, required this.message});
  final String label;
  final String message;
}

const List<PitchTemplate> kPitchTemplates = [
  PitchTemplate(
    label: 'Restaurant ERP',
    message: 'Assalamu Alaikum! I am from VisitPeople. We provide a complete Restaurant ERP '
        'with POS, inventory, kitchen display and online ordering. Would you like a 10-minute demo?',
  ),
  PitchTemplate(
    label: 'Grocery POS',
    message: 'Assalamu Alaikum! I am from VisitPeople. Our Grocery POS gives you fast billing, '
        'barcode scanning, stock alerts and daily sales reports. Can I show you a quick demo?',
  ),
  PitchTemplate(
    label: 'Pharmacy POS',
    message: 'Assalamu Alaikum! I am from VisitPeople. Our Pharmacy POS includes batch/expiry '
        'tracking, prescription support and easy medicine search. May I schedule a short demo?',
  ),
  PitchTemplate(
    label: 'General introduction',
    message: 'Assalamu Alaikum! I am from VisitPeople. We help growing businesses manage sales '
        'and inventory more efficiently. Would you be open to a quick introduction?',
  ),
];

class PhoneUtils {
  /// Converts common Bangladeshi local formats to international format.
  static String normalizeBangladeshiNumber(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+')) digits = digits.substring(1);
    if (digits.startsWith('880')) return digits;
    if (digits.startsWith('017') && digits.length == 11) return '88$digits';
    if (digits.startsWith('01') && digits.length == 11) return '88$digits';
    if (digits.startsWith('0') && digits.length > 9) {
      return '88${digits.substring(1)}';
    }
    return digits;
  }

  static Future<bool> dial(BuildContext context, String phone) async {
    final uri = Uri.parse('tel:${phone.trim()}');
    try {
      if (await canLaunchUrl(uri)) return launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      _toast(context, 'Unable to open dialer');
    }
    return false;
  }

  static Future<bool> whatsApp(BuildContext context, String phone, String message) async {
    final number = normalizeBangladeshiNumber(phone);
    if (number.isEmpty) {
      _toast(context, 'No phone number saved');
      return false;
    }
    final uri = Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(message)}');
    try {
      if (await canLaunchUrl(uri)) return launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      _toast(context, 'Unable to open WhatsApp');
    }
    return false;
  }

  static Future<bool> openUrl(BuildContext context, String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      _toast(context, 'No link available');
      return false;
    }
    final uri = Uri.tryParse(trimmed.startsWith('http') ? trimmed : 'https://$trimmed');
    if (uri == null) return false;
    try {
      if (await canLaunchUrl(uri)) return launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      _toast(context, 'Unable to open link');
    }
    return false;
  }

  static Future<bool> facebook(BuildContext context, String businessName, {String? savedUrl}) async {
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      return openUrl(context, savedUrl);
    }
    final query = Uri.encodeComponent(businessName.trim());
    return openUrl(context, 'https://www.facebook.com/search/top/?q=$query');
  }

  static Future<bool> navigate(BuildContext context, double? lat, double? lng) async {
    if (lat == null || lng == null) {
      _toast(context, 'Location not saved for this lead');
      return false;
    }
    return openUrl(context, 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
  }

  static Future<void> showWhatsAppTemplatePicker({
    required BuildContext context,
    required String phone,
    required String businessName,
  }) async {
    final chosen = await showModalBottomSheet<PitchTemplate>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 48,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 16),
              Text('Choose a pitch for $businessName',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('The message opens pre-filled in WhatsApp.',
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 12),
              ...kPitchTemplates.map(
                (template) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, template),
                      icon: const Icon(Icons.send),
                      label: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(template.label,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && context.mounted) {
      await whatsApp(context, phone, chosen.message);
    }
  }

  static void _toast(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
