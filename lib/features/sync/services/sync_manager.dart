import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../leads/database/database.dart';
import '../../../core/network/dio_client.dart';

class SyncManager {
  final AppDatabase _db;
  final Dio _dio;
  bool _isSyncing = false;

  SyncManager(this._db, this._dio);

  Future<void> addToQueue({
    required String endpoint,
    required String method,
    required String payload,
  }) async {
    // Write request locally first (Offline-First approach)
    await _db.into(_db.syncQueue).insert(
          SyncQueueCompanion.insert(
            endpoint: endpoint,
            httpMethod: method,
            payloadJson: payload,
          ),
        );
    
    // Attempt processing immediately if online
    processQueue();
  }

  Future<void> processQueue() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final pendingItems = await (_db.select(_db.syncQueue)
            ..where((tbl) => tbl.retryCount.isLessThanValue(5)))
          .get();

      for (final item in pendingItems) {
        try {
          final response = await _dio.request(
            item.endpoint,
            data: item.payloadJson,
            options: Options(method: item.httpMethod),
          );

          if (response.statusCode != null && response.statusCode! >= 200 && response.statusCode! < 300) {
            // Remove item from local queue on successful API delivery
            await (_db.delete(_db.syncQueue)..where((tbl) => tbl.id.equals(item.id))).go();
          }
        } on DioException catch (_) {
          // Increment retry counter if request fails (e.g., poor network)
          await (_db.update(_db.syncQueue)..where((tbl) => tbl.id.equals(item.id))).write(
            SyncQueueCompanion(retryCount: Value(item.retryCount + 1)),
          );
        }
      }
    } finally {
      _isSyncing = false;
    }
  }
}

final syncManagerProvider = Provider<SyncManager>((ref) {
  final db = ref.watch(databaseProvider);
  final dio = DioClient.instance;
  return SyncManager(db, dio);
});
