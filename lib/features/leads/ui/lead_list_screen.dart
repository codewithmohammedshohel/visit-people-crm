import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/network/result.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/theme.dart';
import '../../../core/utils/phone_utils.dart';
import '../database/database.dart';
import '../models/business_category.dart';
import '../models/pipeline_stage.dart';
import '../providers/lead_provider.dart';
import 'widgets/common_widgets.dart';

class LeadListScreen extends ConsumerStatefulWidget {
  const LeadListScreen({super.key});

  @override
  ConsumerState<LeadListScreen> createState() => _LeadListScreenState();
}

class _LeadListScreenState extends ConsumerState<LeadListScreen> {
  final _search = TextEditingController();
  PipelineStage? _stageFilter;
  BusinessCategory? _categoryFilter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Lead> _filtered(List<Lead> leads) {
    return leads.where((lead) {
      final stageOk = _stageFilter == null || lead.pipelineStage == _stageFilter!.label;
      final categoryOk = _categoryFilter == null ||
          lead.category.toLowerCase() == _categoryFilter!.label.toLowerCase();
      return stageOk && categoryOk;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(leadListProvider);
    final online = ref.watch(isOnlineProvider).value ?? false;
    final allLeads = state is Success<List<Lead>> ? state.data : <Lead>[];
    final leads = _filtered(allLeads);
    final money = NumberFormat.currency(locale: 'en_US', symbol: '৳', decimalDigits: 0);

    return Scaffold(
      body: Column(
        children: [
          OfflineBanner(visible: !online),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (value) => ref.read(leadListProvider.notifier).search(value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search name, phone or area',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          ref.read(leadListProvider.notifier).load();
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                FilterChip(
                  label: const Text('All stages'),
                  selected: _stageFilter == null,
                  onSelected: (_) => setState(() => _stageFilter = null),
                ),
                const SizedBox(width: 8),
                ...PipelineStage.values.map(
                  (stage) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(stage.label),
                      selected: _stageFilter == stage,
                      selectedColor: stage.color.withOpacity(0.18),
                      onSelected: (_) => setState(() {
                        _stageFilter = _stageFilter == stage ? null : stage;
                      }),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 48,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                FilterChip(
                  avatar: const Icon(Icons.category, size: 18),
                  label: const Text('All categories'),
                  selected: _categoryFilter == null,
                  onSelected: (_) => setState(() => _categoryFilter = null),
                ),
                const SizedBox(width: 8),
                ...BusinessCategory.values.map(
                  (cat) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      avatar: Icon(cat.icon, size: 18, color: cat.color),
                      label: Text(cat.label),
                      selected: _categoryFilter == cat,
                      onSelected: (_) => setState(() {
                        _categoryFilter = _categoryFilter == cat ? null : cat;
                      }),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${leads.length} lead${leads.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.muted)),
                if (_stageFilter != null || _categoryFilter != null)
                  TextButton(
                    onPressed: () => setState(() {
                      _stageFilter = null;
                      _categoryFilter = null;
                    }),
                    child: const Text('Clear filters'),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildBody(state, leads, money)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/leads/new'),
        tooltip: 'Add lead',
        child: const Icon(Icons.add, size: 30),
      ),
    );
  }

  Widget _buildBody(Result<List<Lead>> state, List<Lead> leads, NumberFormat money) {
    if (state is Loading) return const Center(child: CircularProgressIndicator());
    if (state is Failure<List<Lead>>) {
      return EmptyState(
        icon: Icons.error_outline,
        title: 'Could not load leads',
        message: state.message,
        actionLabel: 'Retry',
        onAction: () => ref.read(leadListProvider.notifier).load(),
      );
    }
    if (leads.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off,
        title: 'No matching leads',
        message: 'Try a different search or add a new lead.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(leadListProvider.notifier).load(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
      itemCount: leads.length,
      separatorBuilder: (_, __) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final lead = leads[index];
        return Dismissible(
          key: ValueKey<int>(lead.id),
          confirmDismiss: (direction) async {
            if (direction == DismissDirection.startToEnd) {
              await PhoneUtils.dial(context, lead.phoneNumber);
              return false;
            }
            return _confirmDelete(context, lead);
          },
          background: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 24),
            color: AppTheme.success,
            child: const Icon(Icons.call, color: Colors.white, size: 30),
          ),
          secondaryBackground: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            color: AppTheme.danger,
            child: const Icon(Icons.delete, color: Colors.white, size: 30),
          ),
          child: Card(
            child: ListTile(
              minVerticalPadding: 14,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: CategoryAvatar(category: lead.category),
              title: Text(lead.businessName,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lead.contactPersonName.isNotEmpty
                        ? lead.contactPersonName
                        : lead.phoneNumber),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        StageChip(stage: lead.pipelineStage),
                        const SizedBox(width: 8),
                        if (lead.mrr > 0)
                          Text(money.format(lead.mrr),
                              style: const TextStyle(
                                  color: AppTheme.success, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ],
                ),
              ),
              isThreeLine: true,
              trailing: SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  icon: const Icon(Icons.call, color: AppTheme.success, size: 28),
                  tooltip: 'Call',
                  onPressed: () => PhoneUtils.dial(context, lead.phoneNumber),
                ),
              ),
              onTap: () => context.go('/leads/${lead.id}'),
            ),
          ),
        );
      },
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, Lead lead) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete lead?'),
        content: Text('Remove ${lead.businessName} from your CRM?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(leadListProvider.notifier).delete(lead.id);
    }
    return false;
  }
}
