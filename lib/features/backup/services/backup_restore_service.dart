import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/result.dart';
import '../../../core/services/config_service.dart';

class DriveFile {
  const DriveFile({required this.id, required this.name, this.createdTime});
  final String id;
  final String name;
  final String? createdTime;
}

abstract class DriveBackupProvider {
  Future<Result<bool>> signIn();
  Future<bool> isSignedIn();
  Future<void> signOut();
  Future<Result<String>> uploadBackup(File databaseFile);
  Future<Result<File>> downloadBackup(String fileId, String destinationPath);
  Future<Result<List<DriveFile>>> listBackups();
}

class GoogleDriveBackupProvider implements DriveBackupProvider {
  GoogleDriveBackupProvider({required String serverClientId})
      : _signIn = GoogleSignIn(
          scopes: const [drive.DriveApi.driveFileScope],
          // `clientId` is used on iOS/macOS; `serverClientId` is the Google
          // OAuth *Web* client ID used by Android. Both point at the same
          // client ID configured in Google Cloud / app Settings.
          clientId: serverClientId.trim().isEmpty ? null : serverClientId.trim(),
          serverClientId: serverClientId.trim().isEmpty ? null : serverClientId.trim(),
        );

  final GoogleSignIn _signIn;

  @override
  Future<Result<bool>> signIn() async {
    try {
      final account =
          _signIn.currentUser ?? await _signIn.signInSilently() ?? await _signIn.signIn();
      if (account == null) return const Result.failure('Google sign-in was cancelled.');
      return const Result.success(true);
    } on PlatformException catch (e) {
      return Result.failure(_signInErrorMessage(e));
    } on Exception catch (e) {
      return Result.failure('Google sign-in failed: $e');
    }
  }

  /// Maps Google Sign-In `PlatformException`s (notably `sign_in_failed`,
  /// code `10` / DEVELOPER_ERROR) to an actionable message.
  String _signInErrorMessage(PlatformException e) {
    final combined = '${e.code} ${e.message ?? ''} ${e.details ?? ''}';
    final isDeveloperError = combined.contains('sign_in_failed') ||
        RegExp(r'\b10\b').hasMatch(combined);
    final buffer = StringBuffer('Google sign-in failed: ${e.code} ${e.message ?? ''}'.trim());
    if (isDeveloperError) {
      buffer.write(
        ' (DEVELOPER_ERROR 10: OAuth misconfiguration). '
        'Verify: (1) `clientId`/`serverClientId` equals your Google OAuth Web Client ID; '
        '(2) Android package name `com.visitpeople.visit_people_crm` matches Google Cloud; '
        '(3) release/debug SHA-1 fingerprints are registered; '
        '(4) `android/app/google-services.json` is present, up to date, and has matching package name/OAuth clients.',
      );
    }
    return buffer.toString();
  }

  @override
  Future<bool> isSignedIn() async {
    return (_signIn.currentUser ?? await _signIn.signInSilently()) != null;
  }

  @override
  Future<void> signOut() async {
    try {
      await _signIn.signOut();
    } on Exception {
      // Sign-out failures are non-fatal.
    }
  }

  /// Resolve an authenticated header set, automatically triggering the
  /// interactive sign-in flow when no silently-authenticated user exists.
  Future<Map<String, String>?> _authHeaders() async {
    var account = _signIn.currentUser ?? await _signIn.signInSilently();
    if (account == null) {
      try {
        account = await _signIn.signIn(); // automatic interactive sign-in fallback
      } on PlatformException catch (e) {
        throw _GoogleSignInException(_signInErrorMessage(e));
      }
    }
    if (account == null) return null;
    try {
      return await account.authHeaders;
    } on Exception {
      return null;
    }
  }

  @override
  Future<Result<String>> uploadBackup(File databaseFile) async {
    try {
      final headers = await _authHeaders();
      if (headers == null) return const Result.failure('Google sign-in was cancelled. Please sign in to Google Drive.');
      if (!await databaseFile.exists()) {
        return const Result.failure('Local database is missing.');
      }

      final name = 'visitpeople_backup_${DateTime.now().millisecondsSinceEpoch}.sqlite';
      final metadata = jsonEncode({'name': name, 'mimeType': 'application/octet-stream'});
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart'),
      );
      request.headers.addAll(headers);
      request.fields['metadata'] = metadata;
      request.files.add(
        await http.MultipartFile.fromPath('media', databaseFile.path),
      );
      final response = await request.send().timeout(const Duration(seconds: 60));
      final body = await response.stream.bytesToString();
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        return Result.success('${decoded['id'] ?? ''}');
      }
      return Result.failure('Upload failed (${response.statusCode}): $body');
    } on Exception catch (e) {
      return Result.failure('Backup failed: $e');
    }
  }

  @override
  Future<Result<File>> downloadBackup(String fileId, String destinationPath) async {
    try {
      final headers = await _authHeaders();
      if (headers == null) return const Result.failure('Google sign-in was cancelled. Please sign in to Google Drive.');
      final response = await http.get(
        Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId?alt=media'),
        headers: headers,
      ).timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        return Result.failure('Download failed (${response.statusCode}).');
      }
      final file = File(destinationPath);
      await file.writeAsBytes(response.bodyBytes);
      return Result.success(file);
    } on Exception catch (e) {
      return Result.failure('Download failed: $e');
    }
  }

  @override
  Future<Result<List<DriveFile>>> listBackups() async {
    try {
      final headers = await _authHeaders();
      if (headers == null) return const Result.failure('Google sign-in was cancelled. Please sign in to Google Drive.');
      final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': "name contains 'visitpeople_backup' and trashed = false",
        'fields': 'files(id,name,createdTime)',
        'orderBy': 'createdTime desc',
        'pageSize': '20',
      });
      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        return Result.failure('Could not list backups (${response.statusCode}).');
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final files = (decoded['files'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((f) => DriveFile(
                id: '${f['id'] ?? ''}',
                name: '${f['name'] ?? ''}',
                createdTime: f['createdTime'] as String?,
              ))
          .where((f) => f.id.isNotEmpty)
          .toList();
      return Result.success(files);
    } on Exception catch (e) {
      return Result.failure('Could not list backups: $e');
    }
  }
}

class _GoogleSignInException implements Exception {
  _GoogleSignInException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BackupRestoreService {
  final DriveBackupProvider _drive;

  BackupRestoreService(this._drive);

  static const _autoKey = 'auto_backup_enabled';
  static const _lastKey = 'last_backup_at';
  static const _dbName = 'visitpeople.sqlite';

  Future<File> get databaseFile async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, _dbName));
  }

  Future<bool> get autoBackupEnabled async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoKey) ?? false;
  }

  Future<void> setAutoBackup(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, enabled);
  }

  Future<DateTime?> get lastBackupAt async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastKey);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<bool> get isSignedIn => _drive.isSignedIn();

  Future<Result<bool>> signIn() => _drive.signIn();

  Future<void> signOut() => _drive.signOut();

  Future<Result<String>> createAndUploadBackup() async {
    final signedIn = await _drive.signIn();
    if (signedIn is! Success<bool>) {
      return Result.failure(
          signedIn is Failure<bool> ? signedIn.message : 'Sign-in failed.');
    }
    final db = await databaseFile;
    final result = await _drive.uploadBackup(db);
    if (result is Success<String>) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastKey, DateTime.now().toIso8601String());
    }
    return result;
  }

  /// No-credential local backup: copies the SQLite DB to a private file.
  Future<Result<String>> createLocalBackup() async {
    try {
      final db = await databaseFile;
      if (!await db.exists()) return const Result.failure('Local database is missing.');
      final dir = await getApplicationDocumentsDirectory();
      final backup = File(p.join(dir.path, 'visitpeople_local_backup.sqlite'));
      if (await backup.exists()) await backup.delete();
      await db.copy(backup.path);
      return Result.success(backup.path);
    } on Exception catch (e) {
      return Result.failure('Local backup failed: $e');
    }
  }

  /// No-credential local restore from the private backup file.
  Future<Result<void>> restoreLocalBackup() async {
    try {
      final db = await databaseFile;
      final dir = await getApplicationDocumentsDirectory();
      final backup = File(p.join(dir.path, 'visitpeople_local_backup.sqlite'));
      if (!await backup.exists()) return const Result.failure('No local backup found.');
      if (await db.exists()) await db.delete();
      await backup.copy(db.path);
      return const Result.success(null);
    } on Exception catch (e) {
      return Result.failure('Local restore failed: $e');
    }
  }

  Future<Result<void>> restoreBackup(String fileId) async {
    final db = await databaseFile;
    final temp = File('${db.path}.restore');
    final downloaded = await _drive.downloadBackup(fileId, temp.path);
    if (downloaded is! Success<File>) {
      return Result.failure(
        downloaded is Failure<File> ? downloaded.message : 'Download failed.',
      );
    }
    try {
      if (await db.exists()) await db.delete();
      await temp.copy(db.path);
      if (await temp.exists()) await temp.delete();
      return const Result.success(null);
    } on Exception catch (e) {
      return Result.failure('Restore failed: $e');
    }
  }

  Future<Result<List<DriveFile>>> listBackups() => _drive.listBackups();
}

final driveBackupProvider = Provider<DriveBackupProvider>((ref) {
  return GoogleDriveBackupProvider(
    serverClientId: ref.watch(configProvider).driveClientId,
  );
});

final backupRestoreServiceProvider = Provider<BackupRestoreService>((ref) {
  return BackupRestoreService(ref.watch(driveBackupProvider));
});
