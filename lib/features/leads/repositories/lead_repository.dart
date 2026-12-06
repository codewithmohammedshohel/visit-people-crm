import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/network/result.dart';
import '../../sync/services/sync_manager.dart';
import '../database/database.dart';
import '../models/pipeline_stage.dart';

abstract class LeadRepository {
  Future<Result<List<Lead>>> getLeads();
  Future<Result<List<Lead>>> search(String query);
  Future<Result<Lead>> getLeadById(int id);
  Future<Result<int>> addLead(LeadsCompanion lead);
  Future<Result<void>> updateLead(Lead lead);
  Future<Result<void>> deleteLead(int id);
  Future<Result<void>> updateStage(int leadId, PipelineStage stage);
}

class LeadRepositoryImpl implements LeadRepository {
  final AppDatabase _db;
  final SyncManager _syncManager;

  LeadRepositoryImpl(this._db, this._syncManager);

  @override
  Future<Result<List<Lead>>> getLeads() async {
    try {
      return Result.success(await _db.getAllLeads());
    } catch (e) {
      return Result.failure('Could not load leads: $e');
    }
  }

  @override
  Future<Result<List<Lead>>> search(String query) async {
    try {
      return Result.success(await _db.searchLeads(query));
    } catch (e) {
      return Result.failure('Search failed: $e');
    }
  }

  @override
  Future<Result<Lead>> getLeadById(int id) async {
    try {
      final lead = await _db.getLead(id);
      if (lead == null) return Result.failure('Lead not found');
      return Result.success(lead);
    } catch (e) {
      return Result.failure('Could not open lead: $e');
    }
  }

  @override
  Future<Result<int>> addLead(LeadsCompanion lead) async {
    try {
      final id = await _db.insertLead(lead);
      await _queue('/leads', 'POST', {
        'id': id,
        'contact_person_name': _text(lead.contactPersonName),
        'business_name': _text(lead.businessName),
        'phone_number': _text(lead.phoneNumber),
        'pipeline_stage': _text(lead.pipelineStage).isEmpty ? 'New Visit' : _text(lead.pipelineStage),
      });
      return Result.success(id);
    } catch (e) {
      return Result.failure('Could not save lead: $e');
    }
  }

  @override
  Future<Result<void>> updateLead(Lead lead) async {
    try {
      final updated = lead.copyWith(updatedAt: DateTime.now(), synced: false);
      await _db.updateLead(updated);
      await _queue('/leads/${lead.id}', 'PUT', _leadToJson(updated));
      return const Result.success(null);
    } catch (e) {
      return Result.failure('Could not update lead: $e');
    }
  }

  @override
  Future<Result<void>> deleteLead(int id) async {
    try {
      await _db.deleteLead(id);
      await _queue('/leads/$id', 'DELETE', {'id': id});
      return const Result.success(null);
    } catch (e) {
      return Result.failure('Could not delete lead: $e');
    }
  }

  @override
  Future<Result<void>> updateStage(int leadId, PipelineStage stage) async {
    final result = await getLeadById(leadId);
    if (result is! Success<Lead>) return Result.failure('Lead not found');
    return updateLead(result.data.copyWith(pipelineStage: stage.label));
  }

  Future<void> _queue(String endpoint, String method, Map<String, dynamic> payload) async {
    try {
      await _syncManager.addToQueue(
        endpoint: endpoint,
        method: method,
        payload: jsonEncode(payload),
      );
    } on Object {
      // Queueing must never block a local write.
    }
  }

  String _text(Value<String> value) => value.present ? value.value : '';

  Map<String, dynamic> _leadToJson(Lead lead) => {
        'id': lead.id,
        'contact_person_name': lead.contactPersonName,
        'designation': lead.designation,
        'business_name': lead.businessName,
        'phone_number': lead.phoneNumber,
        'email': lead.email,
        'website': lead.website,
        'address': lead.address,
        'category': lead.category,
        'latitude': lead.lat,
        'longitude': lead.lng,
        'pipeline_stage': lead.pipelineStage,
        'package_interests': lead.packageInterests,
        'mrr': lead.mrr,
        'notes': lead.notes,
        'next_follow_up': lead.nextFollowUp?.toIso8601String(),
      };
}
