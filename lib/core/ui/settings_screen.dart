import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../services/config_service.dart';
import '../theme.dart';
import '../utils/phone_utils.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _gemini = TextEditingController();
  final _maps = TextEditingController();
  final _drive = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    final config = ref.read(configProvider);
    _gemini.text = config.geminiKey;
    _maps.text = config.mapsKey;
    _drive.text = config.driveClientId;
  }

  @override
  void dispose() {
    _gemini.dispose();
    _maps.dispose();
    _drive.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final notifier = ref.read(configProvider.notifier);
    await notifier.saveGeminiKey(_gemini.text);
    await notifier.saveMapsKey(_maps.text);
    await notifier.saveDriveClientId(_drive.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('API keys saved on this device'),
        backgroundColor: AppTheme.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(configProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings & API keys')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.brand.withOpacity(0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'The CRM works fully offline without keys. Add keys only to enable '
              'AI card scanning, Google Places nearby search, and Google Drive '
              'backup. Keys are stored privately on this device.',
              style: TextStyle(fontSize: 14, height: 1.45),
            ),
          ),
          const SizedBox(height: 22),
          _KeyField(
            label: 'Gemini API key',
            hint: 'AIza... (Google AI Studio)',
            controller: _gemini,
            obscure: _obscure,
            configured: config.geminiKey.isNotEmpty,
            onToggle: () => setState(() => _obscure = !_obscure),
          ),
          const SizedBox(height: 16),
          _KeyField(
            label: 'Google Maps API key',
            hint: 'AIza... (Places API enabled)',
            controller: _maps,
            obscure: false,
            configured: config.mapsKey.isNotEmpty,
          ),
          const SizedBox(height: 16),
          _KeyField(
            label: 'Google OAuth Web Client ID',
            hint: 'Optional — needed for Google Drive sign-in',
            controller: _drive,
            obscure: false,
            configured: config.driveClientId.isNotEmpty,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save keys'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => PhoneUtils.openUrl(
              context,
              'https://aistudio.google.com/app/apikey',
            ),
            icon: const Icon(Icons.key),
            label: const Text('Get a Gemini API key'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => PhoneUtils.openUrl(
              context,
              'https://console.cloud.google.com/google/maps-apis',
            ),
            icon: const Icon(Icons.map),
            label: const Text('Enable Google Places API'),
          ),
          const SizedBox(height: 24),
          Center(
            child: TextButton.icon(
              onPressed: () => context.go('/dashboard'),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to dashboard'),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyField extends StatelessWidget {
  const _KeyField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.obscure,
    required this.configured,
    this.onToggle,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final bool configured;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: const Icon(Icons.vpn_key_outlined),
        suffixIcon: configured
            ? const Icon(Icons.check_circle, color: AppTheme.success)
            : (onToggle != null
                ? IconButton(
                    icon: Icon(
                        obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: onToggle,
                  )
                : null),
      ),
    );
  }
}
