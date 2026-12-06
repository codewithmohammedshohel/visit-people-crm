import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/network/result.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/theme.dart';
import '../database/database.dart';
import '../models/pipeline_stage.dart';
import '../providers/lead_provider.dart';
import 'widgets/common_widgets.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(isOnlineProvider).value ?? false;
    final state = ref.watch(leadListProvider);
    final stats = ref.watch(dashboardStatsProvider);
    final leads = state is Success<List<Lead>> ? state.data : <Lead>[];
    final recent = leads.take(3).toList();
    final money = NumberFormat.currency(locale: 'en_US', symbol: '৳', decimalDigits: 0);

    return Scaffold(
      body: Column(
        children: [
          OfflineBanner(visible: !online),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverAppBar(
                  expandedHeight: 132,
                  floating: false,
                  pinned: true,
                  flexibleSpace: FlexibleSpaceBar(
                    title: const Text('Field Dashboard'),
                    background: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppTheme.brand, AppTheme.brandLight],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Icon(Icons.insights, size: 76, color: Colors.white24),
                        ),
                      ),
                    ),
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Settings',
                      onPressed: () => context.go('/settings'),
                      icon: const Icon(Icons.settings),
                    ),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: () => ref.read(leadListProvider.notifier).load(),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Text(
                        'Good ${_greeting()} 👋',
                        style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      const Text('Here is your field performance today.',
                          style: TextStyle(color: AppTheme.muted, fontSize: 14)),
                      const SizedBox(height: 18),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        children: [
                          StatCard(
                            icon: Icons.groups,
                            label: 'Total Leads',
                            value: '${stats.total}',
                            color: AppTheme.brand,
                            onTap: () => context.go('/leads'),
                          ),
                          StatCard(
                            icon: Icons.person_add_alt_1,
                            label: 'Visits Today',
                            value: '${stats.visitsToday}',
                            color: AppTheme.brandLight,
                            onTap: () => context.go('/leads/new'),
                          ),
                          StatCard(
                            icon: Icons.emoji_events,
                            label: 'Won Deals',
                            value: '${stats.won}',
                            color: AppTheme.success,
                            subtitle: money.format(stats.mrr),
                          ),
                          StatCard(
                            icon: Icons.timeline,
                            label: 'In Pipeline',
                            value: '${stats.pipeline}',
                            color: AppTheme.accent,
                            subtitle: '${stats.followUps} follow-ups due',
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      const SectionHeader(title: 'Quick actions'),
                      const SizedBox(height: 10),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        children: [
                          ActionTile(
                            icon: Icons.document_scanner,
                            label: 'Scan card',
                            color: AppTheme.brand,
                            onTap: () => context.go('/scan'),
                          ),
                          ActionTile(
                            icon: Icons.near_me,
                            label: 'Nearby shops',
                            color: AppTheme.success,
                            onTap: () => context.go('/nearby'),
                          ),
                          ActionTile(
                            icon: Icons.add_business,
                            label: 'Add lead',
                            color: AppTheme.accent,
                            onTap: () => context.go('/leads/new'),
                          ),
                          ActionTile(
                            icon: Icons.filter_alt,
                            label: 'Pipeline',
                            color: const Color(0xFF7C3AED),
                            onTap: () => context.go('/leads'),
                          ),
                          ActionTile(
                            icon: Icons.cloud_done,
                            label: 'Backup',
                            color: const Color(0xFF0891B2),
                            onTap: () => context.go('/backup'),
                          ),
                          ActionTile(
                            icon: Icons.refresh,
                            label: 'Sync now',
                            color: AppTheme.muted,
                            onTap: () => ref.read(leadListProvider.notifier).load(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      SectionHeader(
                        title: 'Recent leads',
                        action: TextButton(
                          onPressed: () => context.go('/leads'),
                          child: const Text('View all'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (state is Loading)
                        const Center(child: CircularProgressIndicator())
                      else if (state is Failure<List<Lead>>)
                        EmptyState(
                          icon: Icons.error_outline,
                          title: 'Could not load leads',
                          message: state.message,
                          actionLabel: 'Retry',
                          onAction: () => ref.read(leadListProvider.notifier).load(),
                        )
                      else if (recent.isEmpty)
                        const EmptyState(
                          icon: Icons.contact_support_outlined,
                          title: 'No leads yet',
                          message: 'Scan a visiting card or add your first lead to get started.',
                        )
                      else
                        ...recent.map((lead) => Card(
                              child: ListTile(
                                minLeadingWidth: 48,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                leading: CategoryAvatar(category: lead.category),
                                title: Text(lead.businessName,
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                                subtitle: Text(
                                  '${lead.contactPersonName} • ${DateFormat.MMMd().format(lead.createdAt)}',
                                ),
                                trailing: StageChip(stage: lead.pipelineStage),
                                onTap: () => context.go('/leads/${lead.id}'),
                              ),
                            )),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/scan'),
        icon: const Icon(Icons.document_scanner),
        label: const Text('Scan card'),
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'morning';
    if (hour < 17) return 'afternoon';
    return 'evening';
  }
}
