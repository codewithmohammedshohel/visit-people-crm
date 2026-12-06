import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/leads/database/database.dart';
import '../features/leads/repositories/ocr_service.dart';
import '../features/leads/ui/dashboard_screen.dart';
import '../features/leads/ui/lead_list_screen.dart';
import '../features/leads/ui/lead_detail_screen.dart';
import '../features/leads/ui/add_lead_screen.dart';
import '../features/leads/ui/scan_card_screen.dart';
import '../features/leads/ui/nearby_shops_screen.dart';
import '../features/backup/ui/backup_settings_screen.dart';
import 'theme.dart';
import 'ui/settings_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/dashboard',
    debugLogDiagnostics: false,
    routes: [
      ShellRoute(
        builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, __) => const DashboardScreen()),
          GoRoute(path: '/leads', builder: (_, __) => const LeadListScreen()),
          GoRoute(
            path: '/leads/new',
            builder: (context, state) {
              final extra = state.extra;
              if (extra is CardScanResult) {
                return AddLeadScreen(prefill: extra);
              }
              if (extra is Map<String, dynamic>) {
                return AddLeadScreen(nearbyPrefill: extra);
              }
              if (extra is Lead) {
                return AddLeadScreen(lead: extra);
              }
              return const AddLeadScreen();
            },
          ),
          GoRoute(
            path: '/leads/:id',
            builder: (context, state) => LeadDetailScreen(
              leadId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
            ),
          ),
          GoRoute(path: '/scan', builder: (_, __) => const ScanCardScreen()),
          GoRoute(path: '/nearby', builder: (_, __) => const NearbyShopsScreen()),
          GoRoute(path: '/backup', builder: (_, __) => const BackupSettingsScreen()),
          GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page not found')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.explore_off, size: 64, color: AppTheme.muted),
            const SizedBox(height: 16),
            Text('No route for ${state.uri.path}'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/dashboard'),
              child: const Text('Back to dashboard'),
            ),
          ],
        ),
      ),
    ),
  );
});

class AppShell extends StatelessWidget {
  final String location;
  final Widget child;

  const AppShell({super.key, required this.location, required this.child});

  int get _index {
    if (location.startsWith('/leads')) return 1;
    if (location.startsWith('/scan')) return 2;
    if (location.startsWith('/nearby')) return 3;
    if (location.startsWith('/backup')) return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) {
          const paths = ['/dashboard', '/leads', '/scan', '/nearby', '/backup'];
          context.go(paths[index]);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Leads'),
          NavigationDestination(icon: Icon(Icons.document_scanner_outlined), selectedIcon: Icon(Icons.document_scanner), label: 'Scan'),
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Nearby'),
          NavigationDestination(icon: Icon(Icons.cloud_outlined), selectedIcon: Icon(Icons.cloud), label: 'Backup'),
        ],
      ),
    );
  }
}
