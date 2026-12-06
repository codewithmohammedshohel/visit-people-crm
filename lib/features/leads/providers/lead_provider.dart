import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';
import '../repositories/lead_repository.dart';
import '../../../core/network/result.dart';
import '../../sync/services/sync_manager.dart';
import '../models/pipeline_stage.dart';

// Repository Provider
final leadRepositoryProvider = Provider<LeadRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final syncManager = ref.watch(syncManagerProvider);
  return LeadRepositoryImpl(db, syncManager);
});

// StateNotifier for Managing Lead List State with Result Wrapper
class LeadListNotifier extends StateNotifier<Result<List<Lead>>> {
  final LeadRepository _repository;

  LeadListNotifier(this._repository) : super(const Result.loading()) {
    loadLeads();
  }

  Future<void> loadLeads() async {
    state = const Result.loading();
    final result = await _repository.getLeads();
    state = result;
  }

  Future<void> updateLeadStage(int leadId, PipelineStage stage) async {
    await _repository.updateStage(leadId, stage);
    await loadLeads(); // Refresh list after update
  }
}

final leadListProvider = StateNotifierProvider<LeadListNotifier, Result<List<Lead>>>((ref) {
  return LeadListNotifier(ref.watch(leadRepositoryProvider));
});
