import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../leads/database/database.dart';

/// Exports every lead to a CSV file for reporting, sharing, or backup.
class LeadCsvExporter {
  static const _header = [
    'id','contact_person_name','designation','business_name','phone_number',
    'email','website','address','category','latitude','longitude',
    'pipeline_stage','package_interests','mrr','notes','next_follow_up',
    'created_at','updated_at','synced',
  ];

  static Future<File> exportLeads(AppDatabase db) async {
    final leads = await db.getAllLeads();
    final buffer = StringBuffer()..writeln(_header.map(_csv).join(','));
    for (final lead in leads) {
      buffer.writeln([
        '${lead.id}',
        lead.contactPersonName,
        lead.designation,
        lead.businessName,
        lead.phoneNumber,
        lead.email,
        lead.website,
        lead.address,
        lead.category,
        lead.lat?.toString() ?? '',
        lead.lng?.toString() ?? '',
        lead.pipelineStage,
        lead.packageInterests,
        lead.mrr.toString(),
        lead.notes,
        lead.nextFollowUp?.toIso8601String() ?? '',
        lead.createdAt.toIso8601String(),
        lead.updatedAt.toIso8601String(),
        lead.synced ? '1' : '0',
      ].map(_csv).join(','));
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'visitpeople_leads.csv'));
    await file.writeAsString(buffer.toString());
    return file;
  }

  static String _csv(Object value) {
    final text = '$value'.replaceAll('"', '""');
    return '"$text"';
  }
}
