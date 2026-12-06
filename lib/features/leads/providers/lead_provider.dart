import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/result.dart';
import '../../sync/services/sync_manager.dart';
import '../database/database.dart';
import '../models/pipeline_stage.dart';
import '../repositories/lead_repository.dart';

final leadRepositoryProvider = Provider<LeadRepository>((ref) {
  return LeadRepositoryImpl(
    ref.watch(databaseProvider),
    ref.watch(syncManagerProvider),
  );
});

class LeadListNotifier extends StateNotifier<Result<List<Lead>>> {
  LeadListNotifier(this._repository) : super(const Result.loading()) {
    load();
  }

  final LeadRepository _repository;

  Future<void> load() async {
    state = const Result.loading();
    state = await _repository.getLeads();
  }

  Future<void> search(String query) async {
    if (query.trim().isEmpty) {
      await load();
      return;
    }
    state = await _repository.search(query);
  }

  Future<int?> add(LeadsCompanion companion) async {
    final result = await _repository.addLead(companion);
    await load();
    if (result is Success<int>) return result.data;
    return null;
  }

  Future<bool> update(Lead lead) async {
    final result = await _repository.updateLead(lead);
    await load();
    return result is Success<void>;
  }

  Future<bool> delete(int id) async {
    final result = await _repository.deleteLead(id);
    await load();
    return result is Success<void>;
  }

  Future<bool> updateStage(int id, PipelineStage stage) async {
    final result = await _repository.updateStage(id, stage);
    await load();
    return result is Success<void>;
  }
}

final leadListProvider =
    StateNotifierProvider<LeadListNotifier, Result<List<Lead>>>((ref) {
  return LeadListNotifier(ref.watch(leadRepositoryProvider));
});

final leadDetailProvider = FutureProvider.family<Result<Lead>, int>((ref, id) {
  return ref.watch(leadRepositoryProvider).getLeadById(id);
});

class DashboardStats {
  const DashboardStats({
    required this.total,
    required this.visitsToday,
    required this.won,
    required this.pipeline,
    required this.mrr,
    required this.followUps,
  });

  final int total;
  final int visitsToday;
  final int won;
  final int pipeline;
  final double mrr;
  final int followUps;
}

final dashboardStatsProvider = Provider<DashboardStats>((ref) {
  final state = ref.watch(leadListProvider);
  if (state is! Success<List<Lead>>) {
    return const DashboardStats(
      total: 0,
      visitsToday: 0,
      won: 0,
      pipeline: 0,
      mrr: 0,
      followUps: 0,
    );
  }
  final leads = state.data;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return DashboardStats(
    total: leads.length,
    visitsToday: leads.where((l) => l.createdAt.isAfter(today)).length,
    won: leads.where((l) => l.pipelineStage == PipelineStage.won.label).length,
    pipeline: leads
        .where((l) => ![
              PipelineStage.won.label,
              PipelineStage.notInterested.label,
            ].contains(l.pipelineStage))
        .length,
    mrr: leads
        .where((l) => l.pipelineStage == PipelineStage.won.label)
        .fold<double>(0, (sum, l) => sum + l.mrr),
    followUps: leads.where((l) {
      final next = l.nextFollowUp;
      return next != null && next.isAfter(now);
    }).length,
  );
});
