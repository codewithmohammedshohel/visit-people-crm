import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/services/config_service.dart';
import '../../../core/theme.dart';
import '../repositories/ocr_service.dart';
import 'widgets/common_widgets.dart';

class ScanCardScreen extends ConsumerStatefulWidget {
  const ScanCardScreen({super.key});

  @override
  ConsumerState<ScanCardScreen> createState() => _ScanCardScreenState();
}

class _ScanCardScreenState extends ConsumerState<ScanCardScreen> {
  File? _image;
  CardScanResult? _result;
  bool _processing = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, imageQuality: 90);
    if (file == null) return;
    setState(() {
      _image = File(file.path);
      _result = null;
      _error = null;
    });
    await _process();
  }

  Future<void> _process() async {
    final image = _image;
    if (image == null) return;
    setState(() => _processing = true);
    try {
      final bytes = await image.readAsBytes();
      final compressed = await FlutterImageCompress.compressWithList(
        bytes,
        quality: 78,
        minWidth: 1400,
        minHeight: 1400,
      );
      final result = await ref.read(ocrServiceProvider).extractCard(
            compressed ?? bytes,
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
            'Capture a visiting card. The image is compressed on your phone and '
            'analysed with Gemini to pre-fill the lead form.',
            style: TextStyle(fontSize: 14, color: AppTheme.muted, height: 1.4),
          ),
          const SizedBox(height: 18),
          Container(
            height: 220,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade300, width: 1.5),
            ),
            child: _image == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.credit_card, size: 72, color: Colors.grey),
                      SizedBox(height: 10),
                      Text('No card captured yet',
                          style: TextStyle(color: AppTheme.muted)),
                    ],
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.file(_image!, fit: BoxFit.contain),
                  ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: OutlinedButton.icon(
                    onPressed: _processing ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('Camera'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: OutlinedButton.icon(
                    onPressed: _processing ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                  ),
                ),
              ),
            ],
          ),
          if (_processing) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            const Center(child: Text('Reading card details…')),
          ],
          if (_error != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.danger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('Could not scan: $_error',
                  style: const TextStyle(color: AppTheme.danger)),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _process, child: const Text('Try again')),
          ],
          if (_result != null) ...[
            const SizedBox(height: 24),
            const SectionHeader(title: 'Extracted details'),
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
            onPressed: _result == null
                ? null
                : () => Navigator.of(context).pop(_result),
            icon: const Icon(Icons.check),
            label: const Text('Use details in lead form'),
          ),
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
          SizedBox(
            width: 96,
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.muted)),
          ),
          Expanded(child: Text(value.isEmpty ? '—' : value)),
        ],
      ),
    );
  }
}
