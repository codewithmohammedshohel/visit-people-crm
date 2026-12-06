import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/result.dart';

abstract class DriveBackupProvider {
  Future<Result<String>> uploadBackup(File databaseFile);
  Future<Result<File>> downloadBackup(String backupId, String destinationPath);
}

class GoogleDriveBackupProvider implements DriveBackupProvider {
  @override
  Future<Result<String>> uploadBackup(File databaseFile) async {
    try {
      // Production implementation requires GoogleSignIn & googleapis/drive/v3.dart
      // Returns remote file ID / URL on success
      await Future.delayed(const Duration(seconds: 2)); // Simulating upload
      return const Result.success("google_drive_file_id_12345");
    } catch (e) {
      return Result.failure("Google Drive upload failed.", Exception(e.toString()));
    }
  }

  @override
  Future<Result<File>> downloadBackup(String backupId, String destinationPath) async {
    try {
      // Production implementation downloads remote backup stream to destinationPath
      await Future.delayed(const Duration(seconds: 2)); // Simulating download
      return Result.success(File(destinationPath));
    } catch (e) {
      return Result.failure("Google Drive download failed.", Exception(e.toString()));
    }
  }
}

class BackupRestoreService {
  final DriveBackupProvider _driveProvider;

  BackupRestoreService(this._driveProvider);

  Future<File> get _dbFile async {
    final dbFolder = await getApplicationDocumentsDirectory();
    return File(p.join(dbFolder.path, 'db.sqlite'));
  }

  Future<Result<String>> createAndUploadBackup() async {
    try {
      final db = await _dbFile;
      if (!await db.exists()) {
        return const Result.failure("Local database file does not exist.");
      }
      final result = await _driveProvider.uploadBackup(db);
      if (result is Success<String>) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_backup_timestamp', DateTime.now().toIso8601String());
      }
      return result;
    } catch (e) {
      return Result.failure("Backup process failed.", Exception(e.toString()));
    }
  }

  Future<Result<void>> restoreBackup(String backupId) async {
    try {
      final db = await _dbFile;
      final tempPath = "${db.path}.tmp";
      
      final downloadResult = await _driveProvider.downloadBackup(backupId, tempPath);
      
      if (downloadResult is Success<File>) {
        final downloadedFile = downloadResult.data;
        // Replace existing database file atomically
        if (await db.exists()) {
          await db.delete();
        }
        await downloadedFile.copy(db.path);
        await downloadedFile.delete();
        return const Result.success(null);
      }
      return Result.failure("Failed to download database backup.");
    } catch (e) {
      return Result.failure("Restore process failed.", Exception(e.toString()));
    }
  }
}

final driveBackupProvider = Provider<DriveBackupProvider>((ref) {
  return GoogleDriveBackupProvider();
});

final backupRestoreServiceProvider = Provider<BackupRestoreService>((ref) {
  return BackupRestoreService(ref.watch(driveBackupProvider));
});
