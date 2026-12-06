import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/services/config_service.dart';
import '../../../core/theme.dart';
import '../repositories/ocr_service.dart';
import 'widgets/common_widgets.dart';

/// Smart visiting-card scanner. Supports scanning BOTH sides (front + back)
/// and merges every field, with a free on-device OCR fallback when no Gemini
/// key is set or there's no internet.
class ScanCardScreen extends ConsumerStatefulWidget {
  const ScanCardScreen({super.key});

  @override
  ConsumerState<ScanCardScreen> createState() => _ScanCardScreenState();
}

class _ScanCardScreenState extends ConsumerState<ScanCardScreen> {
  File? _front;
  File? _back;
  CardScanResult? _result;
  bool _processing = false;
  String? _error;

  Future<void> _pick(ImageSource source, {required bool isBack}) async {
    final file = await ImagePicker().pickImage(source: source, imageQuality: 90);
    if (file == null) return;
    setState(() {
      if (isBack) { _back = File(file.path); } else { _front = File(file.path); }
      _result = null;
      _error = null;
    });
  }

  Future<List<int>> _compressed(File image) async {
    final bytes = await image.readAsBytes();
    final compressed = await FlutterImageCompress.compressWithList(
      bytes, quality: 78, minWidth: 1400, minHeight: 1400,
    );
    return compressed ?? bytes;
  }

  Future<void> _process() async {
    if (_front == null && _back == null) {
      setState(() => _error = 'Capture at least one side first.');
      return;
    }
    setState(() => _processing = true);
    try {
      final images = <List<int>>[];
      if (_front != null) images.add(await _compressed(_front!));
      if (_back != null) images.add(await _compressed(_back!));
      final result = await ref.read(ocrServiceProvider).extractCardMulti(
            images,
            apiKey: ref.read(configProvider).geminiKey,
          );
      if (!mounted) return;
      setState(() => _result = result);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Smart card scanner')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
        children: [
          const Text(
            'Capture BOTH SIDES. Front + back are analysed together. Works online '
            '(Gemini) or fully offline (on-device OCR, no key needed).',
            style: TextStyle(fontSize: 14, color: AppTheme.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _side('Front', _front, () {}, () => _pick(ImageSource.camera, isBack: false), () => _pick(ImageSource.gallery, isBack: false))),
              const SizedBox(width: 12),
              Expanded(child: _side('Back', _back, () {}, () => _pick(ImageSource.camera, isBack: true), () => _pick(ImageSource.gallery, isBack: true))),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 56,
            child: FilledButton.icon(
              onPressed: _processing ? null : _process,
              icon: _processing
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Icon(Icons.auto_awesome),
              label: Text(_processing ? 'Reading both sides…' : 'Scan front + back'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppTheme.danger.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
              child: Text(_error!, style: const TextStyle(color: AppTheme.danger)),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: _process, child: const Text('Try again')),
          ],
          if (_result != null) ...[
            const SizedBox(height: 24),
            const SectionHeader(title: 'Extracted from both sides'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row('Name', _result!.contactPersonName),
                    _row('Designation', _result!.designation),
                    _row('Business', _result!.businessName),
                    _row('Phone', _result!.phoneNumbers.join(', ')),
                    _row('Email', _result!.email),
                    _row('Website', _result!.website),
                    _row('Address', _result!.fullAddress),
                    _row('Category', _result!.businessCategory),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _result == null ? null : _useResult,
            icon: const Icon(Icons.check),
            label: const Text('Use details in lead form'),
          ),
        ),
      ),
    );
  }

  void _useResult() {
    final result = _result;
    if (result == null) return;
    final router = GoRouter.of(context);
    // If we were pushed from the lead form, pop with the extracted result.
    // If opened from the bottom nav, replace this route with a prefilled lead.
    if (router.canPop()) {
      router.pop(result);
    } else {
      router.pushReplacement('/leads/new', extra: result);
    }
  }

  Widget _side(String label, File? image, VoidCallback onClear, VoidCallback onCamera, VoidCallback onGallery) {
    return Container(
      height: 170,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Padding(padding: const EdgeInsets.all(8), child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800))),
            Expanded(
              child: image == null
                  ? Icon(Icons.credit_card, size: 48, color: Colors.grey.shade400)
                  : Image.file(image, fit: BoxFit.cover, width: double.infinity),
            ),
            Row(
              children: [
                Expanded(child: IconButton(icon: const Icon(Icons.photo_camera, size: 22), onPressed: onCamera)),
                Expanded(child: IconButton(icon: const Icon(Icons.photo_library, size: 22), onPressed: onGallery)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 96, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.muted))),
          Expanded(child: Text(value.isEmpty ? '—' : value)),
        ],
      ),
    );
  }
}
