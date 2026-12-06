import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/network/result.dart';
import '../../../core/theme.dart';
import '../../leads/database/database.dart';
import '../../leads/ui/widgets/common_widgets.dart';
import '../services/backup_restore_service.dart';
import '../services/lead_csv_exporter.dart';

class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() => _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  bool _busy = false;
  String? _status;
  bool _auto = false;
  bool _signedIn = false;
  DateTime? _lastBackup;
  List<DriveFile> _backups = [];

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final service = ref.read(backupRestoreServiceProvider);
    final auto = await service.autoBackupEnabled;
    final last = await service.lastBackupAt;
    final signedIn = await service.isSignedIn;
    if (!mounted) return;
    setState(() {
      _auto = auto;
      _lastBackup = last;
      _signedIn = signedIn;
    });
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _status = 'Signing in to Google Drive…';
    });
    final service = ref.read(backupRestoreServiceProvider);
    try {
      final result = await service.signIn();
      if (!mounted) return;
      if (result is Success<bool>) {
        setState(() {
          _signedIn = true;
          _status = 'Signed in to Google Drive.';
        });
        await _listBackups();
        await _loadPreferences();
      } else {
        final msg = result is Failure<bool> ? result.message : 'unknown error';
        setState(() {
          _busy = false;
          _signedIn = false;
          _status = 'Sign-in failed: $msg';
        });
        _showSignInHelp(msg);
      }
    } on Object catch (e) {
      if (!mounted) return;
      final msg = '$e';
      setState(() {
        _busy = false;
        _signedIn = false;
        _status = 'Sign-in failed: $msg';
      });
      _showSignInHelp(msg);
    }
  }

  void _showSignInHelp(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(message),
        action: SnackBarAction(
          label: 'Help',
          onPressed: () {
            showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Google Drive sign-in'),
                content: const Text(
                  'DEVELOPER_ERROR 10 usually means OAuth misconfiguration:\n\n'
                  '• Google OAuth Web Client ID in Settings must match Google Cloud.\n'
                  '• Android package `com.visitpeople.visit_people_crm` must match.\n'
                  '• Register debug AND release SHA-1 fingerprints.\n'
                  '• Add up-to-date `android/app/google-services.json`.\n'
                  '• Enable Google Drive API.\n\n'
                  'Network failure? Check internet; local backup still works.',
                ),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('OK'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    await ref.read(backupRestoreServiceProvider).signOut();
    if (!mounted) return;
    setState(() {
      _signedIn = false;
      _backups = [];
      _status = 'Signed out of Google Drive.';
    });
  }

  Future<void> _localBackup() async {
    setState(() => _busy = true);
    final result = await ref.read(backupRestoreServiceProvider).createLocalBackup();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = switch (result) {
        Success() => 'Local backup saved (no credentials needed).',
        Failure(message: final msg) => 'Local backup failed: $msg',
        Loading() => null,
      };
    });
  }

  Future<void> _exportCsv() async {
    setState(() => _busy = true);
    try {
      final db = ref.read(databaseProvider);
      final file = await LeadCsvExporter.exportLeads(db);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'CSV exported: ${file.path}';
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = 'CSV export failed: $e';
      });
    }
  }

  Future<void> _localRestore() async {
    setState(() => _busy = true);
    final result = await ref.read(backupRestoreServiceProvider).restoreLocalBackup();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = switch (result) {
        Success() => 'Local restore complete. Restart the app to reload data.',
        Failure(message: final msg) => 'Local restore failed: $msg',
        Loading() => null,
      };
    });
  }

  Future<void> _backup() async {
    setState(() {
      _busy = true;
      _status = 'Signing in and uploading database…';
    });
    final service = ref.read(backupRestoreServiceProvider);
    final result = await service.createAndUploadBackup();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _signedIn = true;
      _status = switch (result) {
        Success() => 'Backup uploaded to Google Drive.',
        Failure(message: final msg) => 'Backup failed: $msg',
        Loading() => null,
      };
    });
    await _loadPreferences();
    await _listBackups();
  }

  Future<void> _listBackups() async {
    setState(() => _busy = true);
    final service = ref.read(backupRestoreServiceProvider);
    final result = await service.listBackups();
    final signedIn = await service.isSignedIn;
    if (!mounted) return;
    setState(() {
      _busy = false;
      _signedIn = signedIn;
      if (result is Success<List<DriveFile>>) _backups = result.data;
      if (result is Failure<List<DriveFile>>) {
        _status = 'Could not list backups: ${result.message}';
      }
    });
  }

  Future<void> _restore(DriveFile file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore backup?'),
        content: Text(
          'This replaces the current local database with ${file.name}. '
          'Any leads added after this backup will be lost.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _busy = true;
      _status = 'Downloading and restoring…';
    });
    final result = await ref.read(backupRestoreServiceProvider).restoreBackup(file.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = switch (result) {
        Success() => 'Restore complete. Restart the app to reload your data.',
        Failure(message: final msg) => 'Restore failed: $msg',
        Loading() => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final isFailure = _status?.toLowerCase().contains('fail') ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup & restore'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: () => context.go('/settings'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.cloud_done, color: AppTheme.brand, size: 30),
                      SizedBox(width: 10),
                      Text('Google Drive sync',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your SQLite database is uploaded as a private file. '
                    'Leads stay available offline at all times.',
                    style: TextStyle(color: AppTheme.muted, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (_signedIn)
                        const Chip(
                          avatar: Icon(Icons.check_circle, color: AppTheme.success, size: 18),
                          label: Text('Signed in'),
                        )
                      else
                        const Chip(
                          avatar: Icon(Icons.account_circle_outlined, size: 18),
                          label: Text('Not signed in'),
                        ),
                      const Spacer(),
                      if (_signedIn)
                        TextButton.icon(
                          onPressed: _busy ? null : _signOut,
                          icon: const Icon(Icons.logout),
                          label: const Text('Sign out'),
                        ),
                    ],
                  ),
                  if (!_signedIn) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _signIn,
                        icon: const Icon(Icons.login),
                        label: const Text('Sign in with Google'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto backup',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(_lastBackup == null
                        ? 'Never backed up'
                        : 'Last: ${DateFormat.yMMMd().add_jm().format(_lastBackup!)}'),
                    value: _auto,
                    onChanged: (value) async {
                      setState(() => _auto = value);
                      await ref.read(backupRestoreServiceProvider).setAutoBackup(value);
                    },
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 56,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _backup,
                      icon: const Icon(Icons.backup),
                      label: Text(_busy ? 'Working…' : 'Back up now'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _listBackups,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('List saved backups'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _exportCsv,
                      icon: const Icon(Icons.table_chart),
                      label: const Text('Export leads CSV'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const SectionHeader(title: 'No-credential local backup'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _localBackup,
                            icon: const Icon(Icons.save_alt),
                            label: const Text('Local backup'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _localRestore,
                            icon: const Icon(Icons.restore_page),
                            label: const Text('Local restore'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_status != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (isFailure ? AppTheme.danger : AppTheme.success).withOpacity(0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _status!,
                style: TextStyle(
                  color: isFailure ? AppTheme.danger : AppTheme.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: 20),
            const Center(child: CircularProgressIndicator()),
          ],
          const SizedBox(height: 26),
          const SectionHeader(title: 'Saved backups'),
          const SizedBox(height: 8),
          if (_backups.isEmpty)
            const EmptyState(
              icon: Icons.folder_off_outlined,
              title: 'No backups found',
              message: 'Tap “Back up now” to create your first cloud backup.',
            )
          else
            ..._backups.map(
              (file) => Card(
                child: ListTile(
                  leading: const Icon(Icons.insert_drive_file, color: AppTheme.brand),
                  title: Text(file.name,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: Text(file.createdTime ?? 'Unknown date'),
                  trailing: SizedBox(
                    width: 84,
                    child: TextButton(
                      onPressed: _busy ? null : () => _restore(file),
                      child: const Text('Restore'),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
