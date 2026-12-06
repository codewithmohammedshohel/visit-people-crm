import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/lead_provider.dart';
import '../models/pipeline_stage.dart';
import '../../../core/network/result.dart';
import '../../../core/utils/phone_utils.dart';

class LeadListScreen extends ConsumerWidget {
  const LeadListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(leadListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Leads Pipeline"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(leadListProvider.notifier).loadLeads(),
          )
        ],
      ),
      body: switch (state) {
        Loading() => const Center(child: CircularProgressIndicator()),
        Failure(message: final msg) => Center(child: Text("Error: $msg")),
        Success(data: final leads) => leads.isEmpty
            ? const Center(child: Text("No leads found."))
            : ListView.builder(
                itemCount: leads.length,
                itemBuilder: (context, index) {
                  final lead = leads[index];
                  final stage = PipelineStage.fromString(lead.pipelineStage);
                  
                  return Dismissible(
                    key: Key(lead.id.toString()),
                    background: Container(
                      color: Colors.green, 
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.only(left: 20),
                      child: const Icon(Icons.phone, color: Colors.white),
                    ),
                    onDismissed: (_) => PhoneUtils.dialNumber(lead.phoneNumber),
                    child: ListTile(
                      title: Text(lead.businessName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text("${lead.contactPersonName} • ${stage.label}"),
                      trailing: Chip(label: Text(stage.label)),
                      onTap: () {
                        // Navigate to detail
                      },
                    ),
                  );
                },
              ),
      },
    );
  }
}
