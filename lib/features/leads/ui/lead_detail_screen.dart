import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import 'widgets/omnichannel_action_bar.dart';

class LeadDetailScreen extends ConsumerWidget {
  final Lead lead;

  const LeadDetailScreen({super.key, required this.lead});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(lead.businessName)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSection("Contact Person", lead.contactPersonName),
                _buildSection("Address", lead.address),
                _buildSection("Category", lead.category),
                const SizedBox(height: 20),
                const Text("Pipeline Progress", style: TextStyle(fontWeight: FontWeight.bold)),
                Stepper(
                  currentStep: _getStageIndex(lead.pipelineStage),
                  steps: const [
                    Step(title: Text("New"), content: SizedBox()),
                    Step(title: Text("Demo"), content: SizedBox()),
                    Step(title: Text("Won"), content: SizedBox()),
                  ],
                ),
              ],
            ),
          ),
          OmnichannelActionBar(
            phone: lead.phoneNumber,
            businessName: lead.businessName,
            lat: lead.lat ?? 0.0,
            lng: lead.lng ?? 0.0,
          ),
        ],
      ),
    );
  }

  int _getStageIndex(String stage) {
    if (stage == 'Demo Shown') return 1;
    if (stage == 'Subscribed (Won)') return 2;
    return 0;
  }

  Widget _buildSection(String title, String value) {
    return ListTile(title: Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)), subtitle: Text(value, style: const TextStyle(fontSize: 16)));
  }
}
