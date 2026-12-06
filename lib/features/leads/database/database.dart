import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../sync/schema/sync_queue_schema.dart';
import 'schema.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Leads, SyncQueue])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(syncQueue);
          if (from < 3) {
            await m.addColumn(leads, leads.designation);
            await m.addColumn(leads, leads.website);
            await m.addColumn(leads, leads.packageInterests);
            await m.addColumn(leads, leads.mrr);
            await m.addColumn(leads, leads.notes);
            await m.addColumn(leads, leads.synced);
            await m.addColumn(leads, leads.updatedAt);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Stream<List<Lead>> watchAllLeads() => select(leads).watch();

  Future<List<Lead>> getAllLeads() =>
      (select(leads)..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])).get();

  Future<Lead?> getLead(int id) =>
      (select(leads)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<Lead>> searchLeads(String query) {
    final q = '%$query%';
    return (select(leads)
          ..where((t) =>
              t.businessName.like(q) | t.contactPersonName.like(q) |
              t.phoneNumber.like(q) | t.address.like(q))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  Future<int> insertLead(LeadsCompanion entry) => into(leads).insert(entry);

  Future<bool> updateLead(Lead entry) => update(leads).replace(entry);

  Future<int> deleteLead(int id) =>
      (delete(leads)..where((t) => t.id.equals(id))).go();
}

final databaseProvider = Provider<AppDatabase>((ref) => AppDatabase());

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final folder = await getApplicationDocumentsDirectory();
    final file = File(p.join(folder.path, 'visitpeople.sqlite'));
    return NativeDatabase(file);
  });
}
