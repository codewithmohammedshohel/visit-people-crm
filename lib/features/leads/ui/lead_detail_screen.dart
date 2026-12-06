import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/network/result.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/theme.dart';
import '../../../core/utils/phone_utils.dart';
import '../database/database.dart';
import '../models/business_category.dart';
import '../models/pipeline_stage.dart';
import '../providers/lead_provider.dart';
import 'widgets/common_widgets.dart';

class LeadDetailScreen extends ConsumerWidget {
  const LeadDetailScreen({super.key, required this.leadId});

  final int leadId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(leadDetailProvider(leadId));
    final money = NumberFormat.currency(locale: 'en_US', symbol: '৳', decimalDigits: 0);

    return async.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Lead')),
        body: EmptyState(
          icon: Icons.error_outline,
          title: 'Could not open lead',
          message: '$error',
          actionLabel: 'Go back',
          onAction: () => context.go('/leads'),
        ),
      ),
      data: (result) {
        if (result is! Success<Lead>) {
          return Scaffold(
            appBar: AppBar(title: const Text('Lead')),
            body: EmptyState(
              icon: Icons.search_off,
              title: 'Lead not found',
              message: result is Failure<Lead> ? result.message : 'Unknown error',
              actionLabel: 'Back to leads',
              onAction: () => context.go('/leads'),
            ),
          );
        }
        return _LeadDetailView(lead: result.data, money: money);
      },
    );
  }
}

class _LeadDetailView extends ConsumerStatefulWidget {
  const _LeadDetailView({required this.lead, required this.money});
  final Lead lead;
  final NumberFormat money;

  @override
  ConsumerState<_LeadDetailView> createState() => _LeadDetailViewState();
}

class _LeadDetailViewState extends ConsumerState<_LeadDetailView> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _changeStage(PipelineStage stage) async {
    final ok = await ref.read(leadListProvider.notifier).updateStage(widget.lead.id, stage);
    ref.invalidate(leadDetailProvider(widget.lead.id));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Stage updated to ${stage.label}' : 'Could not update stage'),
        backgroundColor: ok ? AppTheme.success : AppTheme.danger,
      ),
    );
  }

  Future<void> _addNote() async {
    final text = _note.text.trim();
    if (text.isEmpty) return;
    final stamp = DateFormat.yMMMd().add_jm().format(DateTime.now());
    final existing = widget.lead.notes.isEmpty ? '' : '${widget.lead.notes}\n';
    final updated = widget.lead.copyWith(
      notes: '$existing[$stamp] $text',
      updatedAt: DateTime.now(),
    );
    final ok = await ref.read(leadListProvider.notifier).update(updated);
    ref.invalidate(leadDetailProvider(widget.lead.id));
    if (!mounted) return;
    if (ok) _note.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Note added' : 'Could not save note'),
        backgroundColor: ok ? AppTheme.success : AppTheme.danger,
      ),
    );
  }

  Future<void> _copySummary(Lead lead) async {
    final summary = [
      lead.businessName,
      if (lead.contactPersonName.isNotEmpty) lead.contactPersonName,
      if (lead.phoneNumber.isNotEmpty) 'Phone: ${lead.phoneNumber}',
      if (lead.email.isNotEmpty) 'Email: ${lead.email}',
      if (lead.address.isNotEmpty) 'Address: ${lead.address}',
      'Stage: ${lead.pipelineStage}',
      'MRR: ${lead.mrr}',
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: summary));
    _toast('Lead summary copied.');
  }

  Future<void> _tagLocation(Lead lead) async {
    final location = LocationService();
    try {
      if (!await location.isLocationServiceEnabled()) {
        _toast('Location services are disabled.');
        return;
      }
      if (!await location.requestLocationPermission()) {
        _toast('Location permission denied.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
      final updated = lead.copyWith(
        lat: Value(position.latitude),
        lng: Value(position.longitude),
        updatedAt: DateTime.now(),
      );
      await ref.read(leadListProvider.notifier).update(updated);
      ref.invalidate(leadDetailProvider(lead.id));
      _toast('GPS tagged for this lead.');
    } on Object catch (e) {
      _toast('Could not tag GPS: $e');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _scheduleFollowUp() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: widget.lead.nextFollowUp ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (time == null || !mounted) return;
    final scheduled = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    final updated = widget.lead.copyWith(
      nextFollowUp: Value(scheduled),
      updatedAt: DateTime.now(),
    );
    await ref.read(leadListProvider.notifier).update(updated);
    await NotificationService.instance.scheduleFollowUp(
      id: widget.lead.id,
      title: 'Follow-up: ${widget.lead.businessName}',
      body: 'Follow up with ${widget.lead.contactPersonName}.',
      scheduledAt: scheduled,
    );
    ref.invalidate(leadDetailProvider(widget.lead.id));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Reminder set for ${DateFormat.yMMMd().add_jm().format(scheduled)}'),
        backgroundColor: AppTheme.success,
      ),
    );
  }

  Future<void> _cancelFollowUp() async {
    await NotificationService.instance.cancel(widget.lead.id);
    final updated = widget.lead.copyWith(
      nextFollowUp: const Value(null),
      updatedAt: DateTime.now(),
    );
    await ref.read(leadListProvider.notifier).update(updated);
    ref.invalidate(leadDetailProvider(widget.lead.id));
  }

  @override
  Widget build(BuildContext context) {
    final lead = widget.lead;
    final category = BusinessCategory.fromString(lead.category);
    final current = PipelineStage.fromString(lead.pipelineStage);
    final packages = _parsePackages(lead.packageInterests);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 176,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(lead.businessName,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [category.color, category.color.withOpacity(0.62)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Icon(category.icon, size: 90, color: Colors.white24),
                  ),
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Copy summary',
                icon: const Icon(Icons.copy),
                onPressed: () => _copySummary(lead),
              ),
              IconButton(
                tooltip: 'Edit lead',
                icon: const Icon(Icons.edit),
                onPressed: () => context.push('/leads/new', extra: lead),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 120),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _InfoCard(lead: lead, money: widget.money, category: category),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionHeader(title: 'Pipeline progress'),
                        const SizedBox(height: 14),
                        Stepper(
                          currentStep: _stepIndex(current),
                          onStepTapped: (index) {
                            final stages = PipelineStage.activeFlow;
                            if (index < stages.length) _changeStage(stages[index]);
                          },
                          onStepContinue: current.indexInFlow < PipelineStage.activeFlow.length - 1
                              ? () => _changeStage(
                                  PipelineStage.activeFlow[current.indexInFlow + 1])
                              : null,
                          onStepCancel: current != PipelineStage.newVisit
                              ? () => _changeStage(PipelineStage.newVisit)
                              : null,
                          controlsBuilder: (context, details) => Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Row(
                              children: [
                                if (details.onStepContinue != null)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: FilledButton(
                                      onPressed: details.onStepContinue,
                                      child: const Text('Advance stage'),
                                    ),
                                  ),
                                if (details.onStepCancel != null)
                                  OutlinedButton(
                                    onPressed: details.onStepCancel,
                                    child: const Text('Reset'),
                                  ),
                              ],
                            ),
                          ),
                          steps: PipelineStage.activeFlow.map((stage) {
                            final done = stage.indexInFlow <= current.indexInFlow &&
                                current != PipelineStage.notInterested;
                            return Step(
                              title: Text(stage.label,
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                              subtitle: Text(
                                done ? 'Reached' : 'Pending',
                                style: const TextStyle(fontSize: 12),
                              ),
                              content: const SizedBox.shrink(),
                              isActive: stage.indexInFlow >= current.indexInFlow,
                              state: done
                                  ? StepState.complete
                                  : (stage == current
                                      ? StepState.editing
                                      : StepState.indexed),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
                if (packages.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(title: 'Interested packages'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: packages
                                .map((p) => Chip(
                                    label: Text(p),
                                    avatar: const Icon(Icons.inventory_2_outlined, size: 18)))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionHeader(title: 'Follow-up reminder'),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(Icons.alarm, color: AppTheme.accent, size: 26),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                lead.nextFollowUp == null
                                    ? 'No reminder scheduled'
                                    : DateFormat.yMMMd().add_jm().format(lead.nextFollowUp!),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonal(
                                onPressed: _scheduleFollowUp,
                                child: const Text('Schedule / change'),
                              ),
                            ),
                            if (lead.nextFollowUp != null) ...[
                              const SizedBox(width: 10),
                              OutlinedButton(
                                onPressed: _cancelFollowUp,
                                child: const Text('Cancel'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionHeader(title: 'Visit notes'),
                        const SizedBox(height: 10),
                        if (lead.notes.trim().isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('No notes yet. Add your first observation below.',
                                style: TextStyle(color: AppTheme.muted)),
                          )
                        else
                          Text(lead.notes, style: const TextStyle(height: 1.5)),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _note,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Add a note',
                            hintText: 'Discuss requirements, objections, next steps…',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: _addNote,
                            icon: const Icon(Icons.add_comment),
                            label: const Text('Add note'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: _ActionBar(
          lead: lead,
          onTagLocation: () => _tagLocation(lead),
        ),
      ),
    );
  }

  int _stepIndex(PipelineStage stage) {
    if (stage == PipelineStage.notInterested) return 0;
    final index = stage.indexInFlow;
    return index < 0 ? 0 : index;
  }

  List<String> _parsePackages(String raw) {
    if (raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.map((e) => '$e').toList();
    } on Object {
      // Fall back to a simple comma-separated list.
    }
    return raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.lead, required this.money, required this.category});
  final Lead lead;
  final NumberFormat money;
  final BusinessCategory category;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryAvatar(category: lead.category, radius: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lead.contactPersonName.isEmpty
                          ? 'Unknown contact'
                          : lead.contactPersonName,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(lead.designation.isEmpty ? category.label : lead.designation,
                          style: const TextStyle(color: AppTheme.muted)),
                    ],
                  ),
                ),
                StageChip(stage: lead.pipelineStage),
              ],
            ),
            const Divider(height: 24),
            _infoRow(Icons.phone, 'Phone', lead.phoneNumber),
            if (lead.email.isNotEmpty) _infoRow(Icons.email_outlined, 'Email', lead.email),
            if (lead.website.isNotEmpty) _infoRow(Icons.language, 'Website', lead.website),
            _infoRow(Icons.location_on_outlined, 'Address',
                lead.address.isEmpty ? 'Not recorded' : lead.address),
            _infoRow(Icons.currency_exchange, 'Estimated MRR', money.format(lead.mrr)),
            _infoRow(Icons.event_available, 'Added',
                DateFormat.yMMMd().format(lead.createdAt)),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppTheme.brand),
          const SizedBox(width: 12),
          SizedBox(width: 92, child: Text(label,
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.muted))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.lead, required this.onTagLocation});
  final Lead lead;
  final VoidCallback onTagLocation;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 12, offset: const Offset(0, -3)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _action(Icons.call, 'Call', AppTheme.success,
              () => PhoneUtils.dial(context, lead.phoneNumber)),
          _action(Icons.chat, 'WhatsApp', const Color(0xFF25D366), () {
            PhoneUtils.showWhatsAppTemplatePicker(
              context: context,
              phone: lead.phoneNumber,
              businessName: lead.businessName,
            );
          }),
          _action(Icons.facebook, 'Facebook', AppTheme.brand, () {
            PhoneUtils.facebook(context, lead.businessName, savedUrl: null);
          }),
          _action(
            Icons.navigation,
            'Navigate',
            AppTheme.accent,
            (lead.lat == null || lead.lng == null)
                ? onTagLocation
                : () => PhoneUtils.navigate(context, lead.lat, lead.lng),
          ),
          _action(Icons.language, 'Web', const Color(0xFF0891B2), () {
            PhoneUtils.openUrl(context, lead.website);
          }),
        ],
      ),
    );
  }

  Widget _action(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
