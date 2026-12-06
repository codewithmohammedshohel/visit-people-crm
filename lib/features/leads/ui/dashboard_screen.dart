import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text("Field Sales CRM")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _buildMetricsGrid(),
            const SizedBox(height: 20),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                children: [
                  _buildActionCard(context, Icons.camera_alt, "Scan Card", () {}),
                  _buildActionCard(context, Icons.map, "Nearby Shops", () {}),
                  _buildActionCard(context, Icons.list, "View Leads", () {}),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricsGrid() {
    return Row(
      children: [
        _metricItem("Total", "120"),
        _metricItem("Today", "5"),
        _metricItem("Won", "2"),
      ],
    );
  }

  Widget _metricItem(String label, String val) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [Text(label), Text(val, style: const TextStyle(fontWeight: FontWeight.bold))],
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard(BuildContext ctx, IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Card(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [Icon(icon, size: 48), Text(label)],
        ),
      ),
    );
  }
}
