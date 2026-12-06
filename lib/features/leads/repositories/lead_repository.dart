import 'dart:convert';
import 'package:drift/drift.dart';
import '../database/database.dart';
import '../models/pipeline_stage.dart';
import '../../../core/network/result.dart';
import '../../sync/services/sync_manager.dart';

abstract class LeadRepository {
  Future<Result<List<Lead>>> getLeads();
  Future<Result<Lead>> getLeadById(int id);
  Future<Result<void>> addLead(LeadsCompanion lead);
  Future<Result<void>> updateStage(int leadId, PipelineStage stage);
}

class LeadRepositoryImpl implements LeadRepository {
  final AppDatabase _db;
  final SyncManager _syncManager;

  LeadRepositoryImpl(this._db, this._syncManager);

  @override
  Future<Result<List<Lead>>> getLeads() async {
    try {
      final leads = await _db.getAllLeads();
      return Result.success(leads);
    } catch (e) {
      return Result.failure("Failed to fetch leads from local storage.", Exception(e.toString()));
    }
  }

  @override
  Future<Result<Lead>> getLeadById(int id) async {
    try {
      final leads = await _db.getAllLeads();
      final lead = leads.firstWhere((element) => element.id == id);
      return Result.success(lead);
    } catch (e) {
      return Result.failure("Lead not found.", Exception(e.toString()));
    }
  }

  @override
  Future<Result<void>> addLead(LeadsCompanion lead) async {
    try {
      // 1. Write to local database (Drift)
      final leadId = await _db.insertLead(lead);

      // 2. Queue for Remote Background Sync
      final payload = jsonEncode({
        'id': leadId,
        'contact_person_name': lead.contactPersonName.value,
        'business_name': lead.businessName.value,
        'phone_number': lead.phoneNumber.value,
        'email': lead.email.value,
        'address': lead.address.value,
        'category': lead.category.value,
      });

      await _syncManager.addToQueue(
        endpoint: '/leads',
        method: 'POST',
        payload: payload,
      );

      return const Result.success(null);
    } catch (e) {
      return Result.failure("Failed to insert lead.", Exception(e.toString()));
    }
  }

  @override
  Future<Result<void>> updateStage(int leadId, PipelineStage stage) async {
    try {
      final leadRes = await getLeadById(leadId);
      if (leadRes is Success<Lead>) {
        final updatedLead = leadRes.data.copyWith(pipelineStage: stage.label);
        
        // 1. Update Local Storage
        await _db.updateLead(updatedLead);

        // 2. Queue Synchronization update payload
        final payload = jsonEncode({
          'pipeline_stage': stage.label,
        });

        await _syncManager.addToQueue(
          endpoint: '/leads/$leadId/stage',
          method: 'PUT',
          payload: payload,
        );

        return const Result.success(null);
      }
      return Result.failure("Lead not found for stage update.");
    } catch (e) {
      return Result.failure("Failed to update lead stage.", Exception(e.toString()));
    }
  }
}
