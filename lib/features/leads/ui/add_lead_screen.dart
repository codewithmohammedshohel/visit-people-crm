import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/services/config_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/theme.dart';
import '../../../core/utils/phone_utils.dart';
import '../database/database.dart';
import '../models/business_category.dart';
import '../models/pipeline_stage.dart';
import '../providers/lead_provider.dart';
import '../repositories/ocr_service.dart';
import '../repositories/places_service.dart';
import 'widgets/common_widgets.dart';

class AddLeadScreen extends ConsumerStatefulWidget {
  const AddLeadScreen({super.key, this.prefill, this.nearbyPrefill, this.lead});

  final CardScanResult? prefill;
  final Map<String, dynamic>? nearbyPrefill;
  final Lead? lead;

  @override
  ConsumerState<AddLeadScreen> createState() => _AddLeadScreenState();
}

class _AddLeadScreenState extends ConsumerState<AddLeadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _designation = TextEditingController();
  final _business = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _website = TextEditingController();
  final _address = TextEditingController();
  final _mrr = TextEditingController(text: '0');
  final _place = TextEditingController();
  final _notes = TextEditingController();

  BusinessCategory _category = BusinessCategory.retail;
  PipelineStage _stage = PipelineStage.newVisit;
  final Set<String> _packages = {};
  DateTime? _followUp;
  double? _lat;
  double? _lng;

  List<PlacePrediction> _predictions = [];
  Timer? _debounce;
  bool _busy = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.lead;
    if (existing != null) {
      _name.text = existing.contactPersonName;
      _designation.text = existing.designation;
      _business.text = existing.businessName;
      _phone.text = existing.phoneNumber;
      _email.text = existing.email;
      _website.text = existing.website;
      _address.text = existing.address;
      _mrr.text = existing.mrr.toStringAsFixed(0);
      _notes.text = existing.notes;
      _category = BusinessCategory.fromString(existing.category);
      _stage = PipelineStage.fromString(existing.pipelineStage);
      _packages.addAll(_decodePackages(existing.packageInterests));
      _followUp = existing.nextFollowUp;
      _lat = existing.lat;
      _lng = existing.lng;
    }
    final prefill = widget.prefill;
    if (prefill != null) _applyScan(prefill);
    final nearby = widget.nearbyPrefill;
    if (nearby != null) {
      setState(() {
        _business.text = '${nearby['name'] ?? ''}';
        _address.text = '${nearby['address'] ?? ''}';
        _phone.text = '${nearby['phone'] ?? ''}';
        _category = BusinessCategory.fromString('${nearby['category'] ?? 'Other'}');
        _lat = (nearby['lat'] as num?)?.toDouble();
        _lng = (nearby['lng'] as num?)?.toDouble();
      });
    }
  }

  List<String> _decodePackages(String raw) {
    if (raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.map((e) => '$e').toList();
    } on Object {
      // Use the raw comma-separated value as a fallback.
    }
    return raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  void _applyScan(CardScanResult result) {
    setState(() {
      _name.text = result.contactPersonName;
      _designation.text = result.designation;
      _business.text = result.businessName;
      if (result.phoneNumbers.isNotEmpty) _phone.text = result.primaryPhone;
      _email.text = result.email;
      _website.text = result.website;
      _address.text = result.fullAddress;
      _category = BusinessCategory.fromString(result.businessCategory);
      if (_category == BusinessCategory.restaurant) {
        _packages.add('Restaurant ERP');
      } else if (_category == BusinessCategory.grocery) {
        _packages.add('Grocery POS');
      } else if (_category == BusinessCategory.pharmacy) {
        _packages.add('Pharmacy POS');
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [
      _name, _designation, _business, _phone, _email,
      _website, _address, _mrr, _place, _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanCard() async {
    setState(() => _busy = true);
    try {
      final picker = ImagePicker();
      final XFile? image = await showModalBottomSheet<XFile>(
        context: context,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Choose card image',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.photo_camera, size: 30, color: AppTheme.brand),
                  title: const Text('Take photo'),
                  onTap: () async {
                    final file = await picker.pickImage(
                        source: ImageSource.camera, imageQuality: 90);
                    if (context.mounted) Navigator.pop(context, file);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library, size: 30, color: AppTheme.success),
                  title: const Text('Choose from gallery'),
                  onTap: () async {
                    final file = await picker.pickImage(
                        source: ImageSource.gallery, imageQuality: 90);
                    if (context.mounted) Navigator.pop(context, file);
                  },
                ),
              ],
            ),
          ),
        ),
      );
      final picked = image;
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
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
      _applyScan(result);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Card details extracted — please review')),
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scan failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onPlaceChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 3) {
      setState(() => _predictions = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      setState(() => _searching = true);
      final results = await ref.read(placesServiceProvider).autocomplete(value);
      if (!mounted) return;
      setState(() {
        _predictions = results;
        _searching = false;
      });
    });
  }

  Future<void> _selectPrediction(PlacePrediction prediction) async {
    setState(() {
      _place.text = prediction.description;
      _predictions = [];
      _searching = true;
    });
    final details = await ref.read(placesServiceProvider).details(prediction.placeId);
    if (!mounted) return;
    if (details != null) {
      setState(() {
        _business.text = details.name.isNotEmpty ? details.name : _business.text;
        _address.text = details.address.isNotEmpty ? details.address : _address.text;
        _phone.text = details.phone.isNotEmpty ? details.phone : _phone.text;
        _website.text = details.website.isNotEmpty ? details.website : _website.text;
        _lat = details.lat != 0 ? details.lat : null;
        _lng = details.lng != 0 ? details.lng : null;
        _category = BusinessCategory.fromString(details.category);
        _searching = false;
      });
    } else {
      setState(() => _searching = false);
    }
  }

  Future<void> _pickFollowUp() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _followUp ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: 10, minute: 0),
    );
    if (time == null || !mounted) return;
    setState(() {
      _followUp = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final existing = widget.lead;
    final int? id;
    if (existing != null) {
      final ok = await ref.read(leadListProvider.notifier).update(existing.copyWith(
            contactPersonName: _name.text.trim(),
            designation: _designation.text.trim(),
            businessName: _business.text.trim(),
            phoneNumber: _phone.text.trim(),
            email: _email.text.trim(),
            website: _website.text.trim(),
            address: _address.text.trim(),
            category: _category.label,
            lat: Value(_lat),
            lng: Value(_lng),
            pipelineStage: _stage.label,
            packageInterests: jsonEncode(_packages.toList()),
            mrr: double.tryParse(_mrr.text) ?? 0,
            notes: _notes.text.trim(),
            nextFollowUp: Value(_followUp),
            updatedAt: DateTime.now(),
          ));
      id = ok ? existing.id : null;
    } else {
      id = await ref.read(leadListProvider.notifier).add(
            LeadsCompanion(
              contactPersonName: Value(_name.text.trim()),
              designation: Value(_designation.text.trim()),
              businessName: Value(_business.text.trim()),
              phoneNumber: Value(_phone.text.trim()),
              email: Value(_email.text.trim()),
              website: Value(_website.text.trim()),
              address: Value(_address.text.trim()),
              category: Value(_category.label),
              lat: Value(_lat),
              lng: Value(_lng),
              pipelineStage: Value(_stage.label),
              packageInterests: Value(jsonEncode(_packages.toList())),
              mrr: Value(double.tryParse(_mrr.text) ?? 0),
              notes: Value(_notes.text.trim()),
              nextFollowUp: Value(_followUp),
              synced: const Value(false),
              updatedAt: Value(DateTime.now()),
            ),
          );
    }
    if (id != null && _followUp != null) {
      await NotificationService.instance.scheduleFollowUp(
        id: id,
        title: 'Follow-up: ${_business.text.trim()}',
        body: 'Scheduled follow-up with ${_name.text.trim()}.',
        scheduledAt: _followUp!,
      );
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(id != null ? 'Lead saved' : 'Could not save lead'),
        backgroundColor: id != null ? AppTheme.success : AppTheme.danger,
      ),
    );
    if (id != null) context.go('/leads/$id');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New Lead'),
        actions: [
          IconButton(
            tooltip: 'Scan visiting card',
            onPressed: _busy ? null : _scanCard,
            icon: const Icon(Icons.document_scanner),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.document_scanner, color: AppTheme.brand),
                        SizedBox(width: 10),
                        Text('AI card scan',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Take a clear photo of a visiting card to fill the form instantly.',
                      style: TextStyle(color: AppTheme.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _scanCard,
                        icon: const Icon(Icons.camera_alt),
                        label: Text(_busy ? 'Reading card…' : 'Scan visiting card'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const SectionHeader(title: 'Business details'),
            const SizedBox(height: 10),
            _field('Business name', _business, icon: Icons.storefront, isRequired: true),
            const SizedBox(height: 14),
            _field('Google Places search', _place,
                icon: Icons.search, onChanged: _onPlaceChanged,
                hint: 'Start typing a shop or area name'),
            if (_searching)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_predictions.isNotEmpty)
              Card(
                child: Column(
                  children: _predictions.take(5).map(
                        (p) => ListTile(
                          leading: const Icon(Icons.place, color: AppTheme.brand),
                          title: Text(p.mainText,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(p.description, maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          onTap: () => _selectPrediction(p),
                        ),
                      ).toList(),
                ),
              ),
            const SizedBox(height: 14),
            DropdownButtonFormField<BusinessCategory>(
              value: _category,
              decoration: const InputDecoration(
                labelText: 'Business category',
                prefixIcon: Icon(Icons.category),
              ),
              items: BusinessCategory.values
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                  .toList(),
              onChanged: (value) => setState(() => _category = value ?? _category),
            ),
            const SizedBox(height: 14),
            _field('Full address', _address, icon: Icons.location_on, maxLines: 2),
            const SizedBox(height: 16),
            const SectionHeader(title: 'Contact person'),
            const SizedBox(height: 10),
            _field('Contact name', _name, icon: Icons.person_outline),
            const SizedBox(height: 14),
            _field('Designation', _designation, icon: Icons.badge_outlined),
            const SizedBox(height: 14),
            _field('Phone number', _phone,
                icon: Icons.phone, keyboard: TextInputType.phone, isRequired: true),
            const SizedBox(height: 14),
            _field('Email', _email,
                icon: Icons.email_outlined, keyboard: TextInputType.emailAddress),
            const SizedBox(height: 14),
            _field('Website', _website, icon: Icons.language),
            const SizedBox(height: 16),
            const SectionHeader(title: 'Deal information'),
            const SizedBox(height: 10),
            DropdownButtonFormField<PipelineStage>(
              value: _stage,
              decoration: const InputDecoration(
                labelText: 'Pipeline stage',
                prefixIcon: Icon(Icons.timeline),
              ),
              items: PipelineStage.values
                  .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                  .toList(),
              onChanged: (value) => setState(() => _stage = value ?? _stage),
            ),
            const SizedBox(height: 14),
            _field('Estimated monthly revenue (MRR)', _mrr,
                icon: Icons.currency_exchange, keyboard: TextInputType.number),
            const SizedBox(height: 14),
            const Text('Interested packages',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: kPackageOptions.map((pkg) {
                final selected = _packages.contains(pkg);
                return FilterChip(
                  label: Text(pkg),
                  selected: selected,
                  selectedColor: AppTheme.brand.withOpacity(0.18),
                  onSelected: (_) => setState(() {
                    selected ? _packages.remove(pkg) : _packages.add(pkg);
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.alarm, color: AppTheme.accent),
              title: Text(
                _followUp == null
                    ? 'Set follow-up reminder'
                    : DateFormat.yMMMd().add_jm().format(_followUp!),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: _followUp == null
                  ? const Icon(Icons.chevron_right)
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _followUp = null),
                    ),
              onTap: _pickFollowUp,
            ),
            const SizedBox(height: 10),
            _field('Notes', _notes, icon: Icons.notes, maxLines: 3),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  )
                : const Icon(Icons.save),
            label: Text(_busy ? 'Saving…' : 'Save lead'),
          ),
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    required IconData icon,
    TextInputType? keyboard,
    int maxLines = 1,
    bool isRequired = false,
    String? hint,
    void Function(String)? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      maxLines: maxLines,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: isRequired ? '$label *' : label,
        hintText: hint,
        prefixIcon: Icon(icon),
      ),
      validator: isRequired
          ? (value) => (value == null || value.trim().isEmpty) ? '$label is required' : null
          : null,
    );
  }
}
