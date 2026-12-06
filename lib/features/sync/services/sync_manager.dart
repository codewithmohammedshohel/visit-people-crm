import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../leads/database/database.dart';

/// Offline-first background queue. Local writes are never blocked by sync.
class SyncManager {
  SyncManager(this._db, this._dio);

  final AppDatabase _db;
  final Dio _dio;
  bool _isSyncing = false;

  Future<void> addToQueue({
    required String endpoint,
    required String method,
    required String payload,
  }) async {
    await _db.into(_db.syncQueue).insert(
          SyncQueueCompanion.insert(
            endpoint: endpoint,
            httpMethod: method,
            payloadJson: payload,
          ),
        );
    unawaited(processQueue());
  }

  Future<void> processQueue() async {
    if (_isSyncing) return;
    _isSyncing = true;
    try {
      final pending = await (_db.select(_db.syncQueue)
            ..where((t) => t.retryCount.isSmallerThanValue(5))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();

      for (final item in pending) {
        try {
          final response = await _dio.request(
            item.endpoint,
            data: item.payloadJson,
            options: Options(method: item.httpMethod),
          );
          final code = response.statusCode ?? 0;
          if (code >= 200 && code < 300) {
            await (_db.delete(_db.syncQueue)..where((t) => t.id.equals(item.id))).go();
          }
        } on DioException {
          await (_db.update(_db.syncQueue)..where((t) => t.id.equals(item.id))).write(
                SyncQueueCompanion(retryCount: Value(item.retryCount + 1)),
              );
        }
      }
    } on Object {
      // Sync is best-effort; local data is already durable.
    } finally {
      _isSyncing = false;
    }
  }

  Future<int> pendingCount() async {
    final rows = await _db.select(_db.syncQueue).get();
    return rows.length;
  }
}

final syncManagerProvider = Provider<SyncManager>((ref) {
  return SyncManager(ref.watch(databaseProvider), DioClient.instance);
});
