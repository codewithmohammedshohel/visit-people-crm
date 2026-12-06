import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/backup_restore_service.dart';
import '../../../core/network/result.dart';

class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() => _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  bool _isProcessing = false;
  String? _statusMessage;

  Future<void> _handleBackup() async {
    setState(() {
      _isProcessing = true;
      _statusMessage = "Uploading SQLite database to Cloud Drive...";
    });

    final service = ref.read(backupRestoreServiceProvider);
    final result = await service.createAndUploadBackup();

    setState(() {
      _isProcessing = false;
      _statusMessage = switch (result) {
        Success() => "Backup completed successfully!",
        Failure(message: final msg) => "Backup failed: $msg",
        Loading() => null,
      };
    });
  }

  Future<void> _handleRestore() async {
    setState(() {
      _isProcessing = true;
      _statusMessage = "Restoring database from Cloud Drive...";
    });

    final service = ref.read(backupRestoreServiceProvider);
    final result = await service.restoreBackup("latest_backup_id");

    setState(() {
      _isProcessing = false;
      _statusMessage = switch (result) {
        Success() => "Database restored! Please restart the app.",
        Failure(message: final msg) => "Restore failed: $msg",
        Loading() => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Cloud Backup & Restore")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_upload, color: Colors.blue),
                title: const Text("Google Drive Auto-Sync"),
                subtitle: const Text("Keep local CRM data safely synced to the cloud"),
                trailing: Switch(value: true, onChanged: (_) {}),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isProcessing ? null : _handleBackup,
              icon: const Icon(Icons.backup),
              label: const Text("Backup Database Now"),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isProcessing ? null : _handleRestore,
              icon: const Icon(Icons.restore),
              label: const Text("Restore Database"),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 20),
              Center(
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: _statusMessage!.contains("failed") ? Colors.red : Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
            if (_isProcessing) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ]
          ],
        ),
      ),
    );
  }
}
