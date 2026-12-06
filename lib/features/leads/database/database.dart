import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'dart:io';
import 'schema.dart';
import '../../sync/schema/sync_queue_schema.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Leads, SyncQueue])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(syncQueue);
          }
        },
      );

  // DAO methods
  Future<List<Lead>> getAllLeads() => select(leads).get();
  
  Future<int> insertLead(LeadsCompanion entry) => into(leads).insert(entry);
  
  Future<bool> updateLead(Lead entry) => update(leads).replace(entry);
  
  Future<int> deleteLead(int id) => (delete(leads)..where((tbl) => tbl.id.equals(id))).go();
}

/// Single shared database instance used by repositories and the sync engine.
final databaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'db.sqlite'));
    return NativeDatabase(file);
  });
}
