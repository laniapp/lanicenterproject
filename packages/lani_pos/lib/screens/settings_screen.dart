// ignore_for_file: use_build_context_synchronously
// lib/screens/settings_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lani_kyant_glass/lani_kyant_glass.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lani_pos/helpers/backup_helper.dart';
import 'package:path/path.dart' as p;

import '../helpers/app_localizations.dart';
import '../helpers/kurdish_printing_helper.dart';
import '../helpers/app_paths.dart';
import '../helpers/google_drive_helper.dart';
import '../helpers/backup_package_helper.dart';
import '../helpers/live_sync_drive_conflict.dart';
import '../helpers/picked_file_helper.dart';
import '../helpers/platform_capabilities.dart';
import '../helpers/restore_products_helper.dart';
import '../providers/settings_provider.dart';
import '../providers/user_provider.dart';
import '../providers/product_provider.dart';
import '../providers/inventory_ops_provider.dart';
import '../providers/stock_ledger_provider.dart';
import '../sync/sync_engine.dart';
import '../widgets/exchange_rates_board.dart';

class SettingsScreen extends StatefulWidget {

  static const String routeName = 'settings';
  final bool embedded;
  const SettingsScreen({super.key, this.embedded = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _SettingsSection {
  general,
  display,
  money,
  receipts,
  backup,
  sync,
  drive,
  advanced,
}

class _SettingsScreenState extends State<SettingsScreen> {
  final GoogleDriveHelper _googleDriveHelper = GoogleDriveHelper();
  bool _isLoading = false;
  final _cloudUrlController = TextEditingController();
  final _searchController = TextEditingController();
  String _query = '';
  _SettingsSection? _section;

  @override
  void initState() {
    super.initState();
    _googleDriveHelper.initialize().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = Provider.of<SettingsProvider>(context, listen: false);
      _cloudUrlController.text = s.cloudApiUrl.isEmpty
          ? SettingsProvider.defaultCloudApiUrl
          : s.cloudApiUrl;
    });
  }

  @override
  void dispose() {
    _cloudUrlController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _tr(String key, String fallback) =>
      AppLocalizations.of(context)?.translate(key) ?? fallback;

  Future<void> _enableCloudSync(bool enabled) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final sync = Provider.of<SyncEngine>(context, listen: false);
    if (_cloudUrlController.text.trim().isNotEmpty) {
      settings.setCloudApiUrl(_cloudUrlController.text.trim());
    } else {
      settings.setCloudApiUrl(SettingsProvider.defaultCloudApiUrl);
      _cloudUrlController.text = SettingsProvider.defaultCloudApiUrl;
    }

    // Always confirm when turning live sync ON: sync becomes SoT for sales.
    // Stronger copy when Drive is already signed in.
    if (enabled) {
      final driveConnected = _googleDriveHelper.isSignedIn;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            AppLocalizations.of(context)?.translate('live_sync_drive_conflict_title') ??
                'Live sync + Drive Bridge',
          ),
          content: Text(
            driveConnected
                ? (AppLocalizations.of(context)?.translate('live_sync_drive_conflict_enable') ??
                    'Live cloud sync becomes the source of truth for sales and stock on every till.\n\n'
                        'Drive Bridge stays available for catalog/photo handoff and emergency backup'
                        'do not use Drive merges as a second sales ledger while sync is ON.')
                : (AppLocalizations.of(context)?.translate('live_sync_enable_confirm') ??
                    'Live cloud sync becomes the source of truth for sales and stock on every till.\n\n'
                        'Drive Bridge (below) stays for catalog/photo handoff only. Not a second sales ledger.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                AppLocalizations.of(context)?.translate('enable_cloud_sync') ??
                    'Enable live cloud sync',
              ),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    settings.setCloudSyncEnabled(enabled);
    if (!enabled) return;
    setState(() => _isLoading = true);
    try {
      await sync.loginToCloudAutomatically();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)?.translate('cloud_login_ok') ??
                  'Cloud connected, syncing…',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppLocalizations.of(context)?.translate('cloud_login_failed') ?? 'Cloud login failed'}: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Confirm Drive Bridge actions while live sync owns multi-device sales.
  Future<bool> _confirmDriveWhileLiveSync({required String actionLabel}) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    return LiveSyncDriveConflict.confirmBridgeAction(
      context: context,
      cloudSyncEnabled: settings.cloudSyncEnabled,
      actionLabel: actionLabel,
    );
  }

  Future<void> _testTunnel() async {
    final sync = Provider.of<SyncEngine>(context, listen: false);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    settings.setCloudApiUrl(
      _cloudUrlController.text.trim().isEmpty
          ? SettingsProvider.defaultCloudApiUrl
          : _cloudUrlController.text.trim(),
    );
    setState(() => _isLoading = true);
    final ok = await sync.testTunnelHealth();
    if (mounted) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? (AppLocalizations.of(context)?.translate('tunnel_ok') ?? 'Tunnel /health OK')
              : (AppLocalizations.of(context)?.translate('tunnel_fail') ?? 'Tunnel unreachable')),
        ),
      );
    }
  }
  
  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      final success = await _googleDriveHelper.signIn();
      if (mounted) {
        setState(() => _isLoading = false);
        // Give the ValueNotifier a moment to update
        await Future.delayed(const Duration(milliseconds: 100));
        if (mounted) setState(() {}); // Force UI rebuild
        
        if (success) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context)?.translate('connected_to_google_drive') ?? 'Connected to Google Drive'),
                backgroundColor: LaniOcean.success,
              ),
            );
          }
        } else {
          if (mounted) {
            final detail = _googleDriveHelper.lastSignInError;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  detail?.isNotEmpty == true
                      ? detail!
                      : (AppLocalizations.of(context)?.translate('connection_failed') ?? 'Connection failed'),
                ),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 8),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${AppLocalizations.of(context)?.translate('connection_failed') ?? 'Connection failed'}: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _handleGoogleSignOut() async {
    setState(() => _isLoading = true);
    try {
      await _googleDriveHelper.signOut();
      if (mounted) {
        setState(() => _isLoading = false);
        // Give the ValueNotifier a moment to update
        await Future.delayed(const Duration(milliseconds: 100));
        if (mounted) setState(() {}); // Force UI rebuild
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context)?.translate('signed_out_successfully') ?? 'Signed out successfully'),
                backgroundColor: Theme.of(context).colorScheme.primary,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${AppLocalizations.of(context)?.translate('sign_out_failed') ?? 'Sign out failed'}: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _handleBackupToCloud() async {
    if (!_googleDriveHelper.isSignedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)?.translate('please_connect_google_drive_first') ??
              'Please connect to Google Drive first'),
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
      );
      return;
    }

    final ok = await _confirmDriveWhileLiveSync(
      actionLabel: AppLocalizations.of(context)?.translate('publish_bridge_to_drive') ??
          'Publish this device to Drive',
    );
    if (!ok) return;

    setState(() => _isLoading = true);
    File? package;
    try {
      package = await BackupPackageHelper.createCloudPackage();
      await _googleDriveHelper.upload(package);
      if (mounted) {
        final remote = _googleDriveHelper.lastUploadedRemoteName ??
            GoogleDriveHelper.deviceBridgeFileName;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppLocalizations.of(context)?.translate('bridge_published') ?? 'Published to Drive'}: $remote\n'
              '${AppLocalizations.of(context)?.translate('bridge_peer_hint') ?? 'On the other device, use Import (safe merge).'}',
            ),
            backgroundColor: LaniOcean.success,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${AppLocalizations.of(context)?.translate('cloud_backup_failed') ?? AppLocalizations.of(context)?.backupFailed ?? 'Cloud backup failed'}: ${e.toString()}'), backgroundColor: Colors.red),
        );
      }
    } finally {
      try {
        if (package != null && await package.exists()) await package.delete();
      } catch (_) {}
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
  
  Future<void> _handleImportProductsFromCloud() async {
    if (!_googleDriveHelper.isSignedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)?.translate('please_connect_google_drive_first') ??
              'Please connect to Google Drive first'),
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
      );
      return;
    }

    final ok = await _confirmDriveWhileLiveSync(
      actionLabel: AppLocalizations.of(context)?.translate('import_from_peer_device') ??
          'Import from other device (safe merge)',
    );
    if (!ok) return;

    setState(() => _isLoading = true);
    try {
      final importDbPath = await _googleDriveHelper.downloadForProductImport();
      if (importDbPath == null) {
        throw Exception(
          _googleDriveHelper.lastDownloadError ??
              (AppLocalizations.of(context)?.translate('no_cloud_backup_found') ??
                  'No cloud backup found'),
        );
      }

      final summary = await RestoreProductsHelper.importProductsFromBackup(dbPath: importDbPath);
      try {
        await File(importDbPath).delete();
      } catch (_) {}

      if (!mounted) return;
      await Provider.of<ProductProvider>(context, listen: false).fetchAndSetProducts();
      try {
        await context.read<StockLedgerProvider>().refresh();
        await context.read<InventoryOpsProvider>().refreshAll();
      } catch (_) {}
      await _relinkLogoFromBrandBridge();

      final added = summary['added'] ?? 0;
      final updated = summary['updated'] ?? 0;
      final skipped = summary['skipped'] ?? 0;
      final countsAdded = summary['countsAdded'] ?? 0;
      final countsUpdated = summary['countsUpdated'] ?? 0;
      final countLines = summary['countLines'] ?? 0;
      final remote = _googleDriveHelper.lastDownloadedRemoteName;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${remote != null ? '[$remote] ' : ''}'
            '${AppLocalizations.of(context)?.translate('products_imported_from_cloud') ?? 'Products synced from cloud: +$added new, $updated updated, $skipped skipped. Sales kept.'}'
            '${(countsAdded + countsUpdated) > 0 ? ' · ${AppLocalizations.of(context)?.translate('counts_imported_short') ?? 'Counts'}: +$countsAdded / ~$countsUpdated ($countLines lines)' : ''}',
          ),
          backgroundColor: LaniOcean.success,
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${AppLocalizations.of(context)?.translate('cloud_import_failed') ?? 'Cloud product import failed'}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleImportCountsFromCloud() async {
    if (!_googleDriveHelper.isSignedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)?.translate('please_connect_google_drive_first') ??
              'Please connect to Google Drive first'),
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
      );
      return;
    }

    final ok = await _confirmDriveWhileLiveSync(
      actionLabel: AppLocalizations.of(context)?.translate('import_counts_only') ??
          'Import counting only',
    );
    if (!ok) return;

    setState(() => _isLoading = true);
    try {
      final importDbPath = await _googleDriveHelper.downloadForProductImport();
      if (importDbPath == null) {
        throw Exception(
          _googleDriveHelper.lastDownloadError ??
              (AppLocalizations.of(context)?.translate('no_cloud_backup_found') ??
                  'No cloud backup found'),
        );
      }

      final summary = await RestoreProductsHelper.importCountsFromBackup(dbPath: importDbPath);
      try {
        await File(importDbPath).delete();
      } catch (_) {}

      if (!mounted) return;
      try {
        await context.read<StockLedgerProvider>().refresh();
        await context.read<InventoryOpsProvider>().refreshAll();
      } catch (_) {}

      final added = summary['countsAdded'] ?? 0;
      final updated = summary['countsUpdated'] ?? 0;
      final lines = summary['countLines'] ?? 0;
      final locs = summary['locationsAdded'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppLocalizations.of(context)?.translate('counts_imported_from_cloud') ?? 'Counting synced. Sales kept.'} '
            '(+$added / ~$updated, $lines lines${locs > 0 ? ', +$locs places' : ''})',
          ),
          backgroundColor: LaniOcean.success,
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${AppLocalizations.of(context)?.translate('cloud_import_failed') ?? 'Cloud import failed'}: $e',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Local DB file restore wipes sales — blocked while live sync is SoT.
  Future<void> _handleRestoreLocalBackup() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (settings.cloudSyncEnabled) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            AppLocalizations.of(context)?.translate('restore_backup') ??
                'Restore from File',
          ),
          content: Text(
            AppLocalizations.of(context)
                    ?.translate('disable_live_sync_before_local_restore') ??
                'Disable live cloud sync before restoring a local backup file.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(AppLocalizations.of(context)?.ok ?? 'OK'),
            ),
          ],
        ),
      );
      return;
    }
    await BackupHelper.restoreBackup(context);
  }

  Future<void> _handleRestoreFromCloud() async {
    if (!_googleDriveHelper.isSignedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
  SnackBar(content: Text(AppLocalizations.of(context)?.translate('please_connect_google_drive_first') ?? AppLocalizations.of(context)?.connectGoogleDriveFirst ?? 'Please connect to Google Drive first'), backgroundColor: Theme.of(context).colorScheme.primary),
      );
      return;
    }

    final settings = Provider.of<SettingsProvider>(context, listen: false);
    if (settings.cloudSyncEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)?.translate('disable_live_sync_before_drive_restore') ??
              'Disable live cloud sync before emergency Drive restore.'),
          backgroundColor: Colors.orange[800],
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)?.translate('emergency_full_restore') ?? 'Emergency full restore?'),
        content: Text(AppLocalizations.of(context)?.translate('emergency_full_restore_dialog') ??
            'This WIPES all local data including sales invoices.\n\n'
            'Prefer “Import from other device (safe merge)” instead.\n\n'
            'Only continue if this device is empty or intentionally resetting.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppLocalizations.of(context)?.restore ?? 'Wipe & restore', style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm ?? false) {
      setState(() => _isLoading = true);
      final success = await _googleDriveHelper.download();
      if (mounted) {
        setState(() => _isLoading = false);
        if (success) {
          await _relinkLogoFromBrandBridge();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)?.translate('restore_successful_reopen') ?? AppLocalizations.of(context)?.restoreSuccessful ?? 'Restore successful. Please close and reopen the application.'), backgroundColor: Colors.green),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _googleDriveHelper.lastDownloadError ??
                    (AppLocalizations.of(context)?.translate('restore_failed_no_cloud_backup') ??
                        AppLocalizations.of(context)?.restoreFailed ??
                        'Restore failed. There may be no backup in the cloud.'),
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 6),
            ),
          );
        }
      }
    }
  }
  
  /// After Drive Bridge unpack, point Settings logo at brand/custom_logo* if present.
  Future<void> _relinkLogoFromBrandBridge() async {
    try {
      final brandDir = await AppPaths.brandDir();
      final dir = Directory(brandDir);
      if (!await dir.exists()) return;
      File? logo;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name.startsWith('custom_logo')) {
          logo = entity;
          break;
        }
      }
      if (logo == null || !await logo.exists()) return;
      if (!mounted) return;
      Provider.of<SettingsProvider>(context, listen: false).updateLogo(logo.path);
    } catch (_) {}
  }

  String _getIntervalText(AutoBackupInterval interval) {
    switch (interval) {
      case AutoBackupInterval.onExit: 
        return AppLocalizations.of(context)?.onExit ?? 'On Exit';
      case AutoBackupInterval.onActivity:
        return AppLocalizations.of(context)?.onActivity ?? 'On Activity';
      case AutoBackupInterval.hourly: 
        return AppLocalizations.of(context)?.everyHour ?? 'Every Hour';
      case AutoBackupInterval.daily: 
        return AppLocalizations.of(context)?.everyDay ?? 'Every Day';
      case AutoBackupInterval.none: 
        return AppLocalizations.of(context)?.disabled ?? 'Disabled';
    }
  }


  /// Clear all PDF files from lanicenter_pos/invoices folders
  Future<void> _clearPdfFolders() async {
    try {
      setState(() => _isLoading = true);
      final String invoicesBase = p.join(await AppPaths.appRoot(), 'invoices');
      final List<String> subFolders = [
        'cash sells',
        'debt sells',
        'reports',
        'purchase invoices',
        'delivery invoice',
        'accountant_reports',
      ];
      int totalFilesDeleted = 0;
      for (String subFolder in subFolders) {
        final String subFolderPath = p.join(invoicesBase, subFolder);
        final Directory subDir = Directory(subFolderPath);
        if (await subDir.exists()) {
          final List<FileSystemEntity> files = await subDir.list().toList();
          for (FileSystemEntity file in files) {
            if (file is File && file.path.toLowerCase().endsWith('.pdf')) {
              await file.delete();
              totalFilesDeleted++;
            }
          }
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((AppLocalizations.of(context)?.pdfFilesClearedSuccess ?? 'Successfully cleared %d PDF files from cashier folders').replaceAll('%d', totalFilesDeleted.toString())),
            backgroundColor: LaniOcean.success,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${AppLocalizations.of(context)?.errorOccurred ?? 'Error occurred'}: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Show confirmation dialog before clearing PDF files
  Future<void> _showClearPdfConfirmation() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.warning, color: Colors.orange),
              const SizedBox(width: 8),
              Text(AppLocalizations.of(context)?.translate('clear_pdf_files') ?? AppLocalizations.of(context)?.confirmClearPdfs ?? 'Clear PDF Files'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppLocalizations.of(context)?.clearPdfWarning ?? 
                   'This will permanently delete all PDF invoice files from:'),
              const SizedBox(height: 12),
                  Text('• AppData/Roaming/lanicenter_pos/invoices/cash sells/'),
                  Text('• AppData/Roaming/lanicenter_pos/invoices/debt sells/'),
                  Text('• AppData/Roaming/lanicenter_pos/invoices/reports/'),
                  Text('• AppData/Roaming/lanicenter_pos/invoices/purchase invoices/'),
                  Text('• AppData/Roaming/lanicenter_pos/invoices/delivery invoice/'),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)?.clearPdfCannotUndo ?? 
                'This action cannot be undone. Are you sure?',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: Text(
                AppLocalizations.of(context)?.translate('clear_all') ?? AppLocalizations.of(context)?.clearAll ?? 'Clear All',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _clearPdfFolders();
    }
  }


  List<_SettingsSection> _sectionsFor({required bool isCashier}) {
    if (isCashier) {
      return const [_SettingsSection.display, _SettingsSection.money];
    }
    return const [
      _SettingsSection.general,
      _SettingsSection.display,
      _SettingsSection.money,
      _SettingsSection.receipts,
      _SettingsSection.backup,
      _SettingsSection.sync,
      _SettingsSection.drive,
      _SettingsSection.advanced,
    ];
  }

  String _sectionTitle(_SettingsSection section) {
    switch (section) {
      case _SettingsSection.general:
        return _tr('settings_cat_general', 'General');
      case _SettingsSection.display:
        return _tr('settings_cat_display', 'Display');
      case _SettingsSection.money:
        return _tr('settings_cat_money', 'Money');
      case _SettingsSection.receipts:
        return _tr('settings_cat_receipts', 'Receipts and PDFs');
      case _SettingsSection.backup:
        return _tr('settings_cat_backup', 'Backup');
      case _SettingsSection.sync:
        return _tr('settings_cat_sync', 'Live sync');
      case _SettingsSection.drive:
        return _tr('settings_cat_drive', 'Drive Bridge');
      case _SettingsSection.advanced:
        return _tr('settings_cat_advanced', 'Advanced');
    }
  }

  String _sectionSubtitle(_SettingsSection section) {
    switch (section) {
      case _SettingsSection.general:
        return _tr('settings_cat_general_sub', 'Shop name, phone, and receipt details');
      case _SettingsSection.display:
        return _tr('settings_cat_display_sub', 'Theme, font, and text size');
      case _SettingsSection.money:
        return _tr('settings_cat_money_sub', 'Dinar, dollar, and market rate');
      case _SettingsSection.receipts:
        return _tr('settings_cat_receipts_sub', 'Print font, file location, and cleanup');
      case _SettingsSection.backup:
        return _tr('settings_cat_backup_sub', 'Local copy and restore');
      case _SettingsSection.sync:
        return _tr('settings_cat_sync_sub', 'Sales and stock across tills');
      case _SettingsSection.drive:
        return _tr('settings_cat_drive_sub', 'Move catalog between phone and PC');
      case _SettingsSection.advanced:
        return _tr('settings_cat_advanced_sub', 'Look lab');
    }
  }

  IconData _sectionIcon(_SettingsSection section) {
    switch (section) {
      case _SettingsSection.general:
        return Icons.storefront_outlined;
      case _SettingsSection.display:
        return Icons.tune_outlined;
      case _SettingsSection.money:
        return Icons.payments_outlined;
      case _SettingsSection.receipts:
        return Icons.receipt_long_outlined;
      case _SettingsSection.backup:
        return Icons.save_alt_outlined;
      case _SettingsSection.sync:
        return Icons.cloud_sync_outlined;
      case _SettingsSection.drive:
        return Icons.phonelink_outlined;
      case _SettingsSection.advanced:
        return Icons.science_outlined;
    }
  }

  LaniTone _sectionTone(_SettingsSection section) {
    switch (section) {
      case _SettingsSection.general:
        return LaniTone.primary;
      case _SettingsSection.display:
        return LaniTone.info;
      case _SettingsSection.money:
        return LaniTone.success;
      case _SettingsSection.receipts:
        return LaniTone.warning;
      case _SettingsSection.backup:
        return LaniTone.primary;
      case _SettingsSection.sync:
        return LaniTone.info;
      case _SettingsSection.drive:
        return LaniTone.success;
      case _SettingsSection.advanced:
        return LaniTone.muted;
    }
  }

  bool _sectionMatches(_SettingsSection section) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return _sectionTitle(section).toLowerCase().contains(q) ||
        _sectionSubtitle(section).toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = Provider.of<SettingsProvider>(context);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final isCashier = userProvider.isCashier;

    if (isCashier && settingsProvider.currency != Currency.iqd) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        settingsProvider.updateCurrency(Currency.iqd);
      });
    }

    final sections = _sectionsFor(isCashier: isCashier).where(_sectionMatches).toList();
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final selected = _section ?? (wide ? (sections.isEmpty ? null : sections.first) : null);
    if (wide && _section == null && selected != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _section == null) setState(() => _section = selected);
      });
    }

    final hub = _buildHub(settingsProvider, sections, selected, wide: wide);
    final detail = selected == null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _tr('settings_pick_group', 'Choose a group.'),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          )
        : _buildDetail(settingsProvider, selected, isCashier: isCashier, showBack: !wide);

    final body = ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 320, child: hub),
                VerticalDivider(width: 1, color: Theme.of(context).dividerColor.withValues(alpha: 0.4)),
                Expanded(child: detail),
              ],
            )
          : (selected == null ? hub : detail),
    );

    final faded = LaniFadeRise(child: body);
    if (widget.embedded) return faded;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(
          selected != null && !wide
              ? _sectionTitle(selected)
              : (AppLocalizations.of(context)?.settings ?? 'Settings'),
        ),
        leading: selected != null && !wide
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _section = null),
              )
            : null,
      ),
      body: faded,
    );
  }

  Widget _buildHub(
    SettingsProvider settingsProvider,
    List<_SettingsSection> sections,
    _SettingsSection? selected, {
    required bool wide,
  }) {
    return ListView(
      key: const Key('settings_hub_list'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        LaniPanel(
          child: Row(
            children: [
              _logoThumb(settingsProvider.logoPath),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      settingsProvider.businessName,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _tr('settings_hub_hint', 'Choose a group to change those settings.'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LaniSearchField(
          hint: _tr('settings_search', 'Search settings'),
          controller: _searchController,
          onChanged: (val) => setState(() => _query = val),
        ),
        const SizedBox(height: 12),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_tr('settings_no_match', 'No settings match that search.')),
          )
        else
          LaniPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < sections.length; i++)
                  LaniMenuTile(
                    key: Key('settings_cat_${sections[i].name}'),
                    icon: _sectionIcon(sections[i]),
                    title: _sectionTitle(sections[i]),
                    subtitle: _sectionSubtitle(sections[i]),
                    tone: _sectionTone(sections[i]),
                    trailing: wide && selected == sections[i]
                        ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary, size: 18)
                        : null,
                    onTap: () => setState(() => _section = sections[i]),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _logoThumb(String path) {
    final file = File(path);
    final image = path.startsWith('assets/')
        ? Image.asset(path, width: 48, height: 48, fit: BoxFit.cover)
        : (file.existsSync()
            ? Image.file(file, width: 48, height: 48, fit: BoxFit.cover)
            : const Icon(Icons.storefront_outlined, size: 28));
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(width: 48, height: 48, child: image),
    );
  }

  Widget _buildDetail(
    SettingsProvider settingsProvider,
    _SettingsSection section, {
    required bool isCashier,
    required bool showBack,
  }) {
    final children = <Widget>[
      if (showBack)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _section = null),
            icon: const Icon(Icons.arrow_back),
            label: Text(AppLocalizations.of(context)?.settings ?? 'Settings'),
          ),
        ),
      ..._sectionChildren(settingsProvider, section, isCashier: isCashier),
    ];
    return ListView(
      key: const Key('settings_list_view'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: children,
    );
  }

  List<Widget> _sectionChildren(
    SettingsProvider settingsProvider,
    _SettingsSection section, {
    required bool isCashier,
  }) {
    switch (section) {
      case _SettingsSection.general:
        return [_generalGroup(settingsProvider)];
      case _SettingsSection.display:
        return [_displayGroup(settingsProvider, isCashier: isCashier)];
      case _SettingsSection.money:
        return [isCashier ? _cashierMoneyGroup(settingsProvider) : _moneyGroup(settingsProvider)];
      case _SettingsSection.receipts:
        return [_receiptsGroup(settingsProvider), const SizedBox(height: 12), _pdfGroup(settingsProvider)];
      case _SettingsSection.backup:
        return [_backupGroup(settingsProvider)];
      case _SettingsSection.sync:
        return [_syncGroup()];
      case _SettingsSection.drive:
        return [
          if (_googleDriveHelper.isSignedIn) _driveReadyBanner(),
          if (_googleDriveHelper.isSignedIn) const SizedBox(height: 12),
          _driveGroup(),
        ];
      case _SettingsSection.advanced:
        return [_advancedGroup()];
    }
  }

  Widget _cashierMoneyGroup(SettingsProvider settingsProvider) {
    return _SettingsGroup(
        title: AppLocalizations.of(context)?.translate('currency_information') ?? 'Currency Information',
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: LaniPos.primarySoft,
              border: Border.all(color: LaniPos.primary.withValues(alpha: 0.35), width: 1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary, size: 24),
                    const SizedBox(width: 8),
                    Text(
                      AppLocalizations.of(context)?.translate('cashier_currency_settings') ?? 'Cashier Currency Settings',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildInfoRow(AppLocalizations.of(context)?.translate('display_currency') ?? 'Display Currency', AppLocalizations.of(context)?.translate('iqd_fixed') ?? 'IQD (دینار) - Fixed'),
                const SizedBox(height: 8),
                _buildInfoRow(AppLocalizations.of(context)?.translate('exchange_rate_label') ?? 'Exchange Rate:', '1 USD = ${settingsProvider.getCurrentExchangeRate().toStringAsFixed(2)} IQD'),
                const SizedBox(height: 8),
                _buildInfoRow(AppLocalizations.of(context)?.translate('status_label') ?? 'Status:', settingsProvider.isExchangeRateCurrent() ? (AppLocalizations.of(context)?.translate('status_current') ?? 'Current') : (AppLocalizations.of(context)?.translate('status_updating') ?? 'Updating')),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    AppLocalizations.of(context)?.translate('cashiers_iqd_only_hint') ?? 'Cashiers can only view and use IQD currency. All prices are stored in IQD and converted to USD for display when needed.',
                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
  }

  Widget _advancedGroup() {
    return _SettingsGroup(
                  title: 'Liquid Glass',
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.blur_on,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: const Text('Liquid Glass Lab'),
                      subtitle: const Text(
                        'Kyant catalog. Buttons, tabs, toggle, settings',
                      ),
                      onTap: () async {
                        await LaniGlassLabLauncher.open();
                      },
                    ),
                  ],
                );
  }

  Widget _driveGroup() {
    return _SettingsGroup(
                  title: AppLocalizations.of(context)?.translate('phone_pc_drive_bridge') ??
                      'Phone ↔ PC Drive Bridge',
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Text(
                              '${AppLocalizations.of(context)?.translate('phone_pc_drive_bridge_help') ??
                                      'Safe workflow: Phone publishes products/counts → PC imports (sales never wiped). '
                                      'PC publishes catalog → Phone imports. Separate zip files per device.'}\n'
                              '${GoogleDriveHelper.bridgeWorkflowSummary()}',
                              style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                            ),
                          ),
                          Row(
                            children: [
                              Icon(
                                (_googleDriveHelper.isSignedIn && _googleDriveHelper.userEmailNotifier.value != null)
                                    ? Icons.cloud_done
                                    : Icons.cloud_off,
                                color: (_googleDriveHelper.isSignedIn && _googleDriveHelper.userEmailNotifier.value != null)
                                    ? LaniOcean.success
                                    : Colors.grey,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  (_googleDriveHelper.isSignedIn && _googleDriveHelper.userEmailNotifier.value != null)
                                      ? '${AppLocalizations.of(context)?.translate('google_drive') ?? 'Google Drive'} - Connected'
                                      : (AppLocalizations.of(context)?.translate('google_drive') ?? 'Google Drive'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: (_googleDriveHelper.isSignedIn &&
                                            _googleDriveHelper.userEmailNotifier.value != null)
                                        ? LaniOcean.success
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_isLoading)
                            const Center(child: Padding(padding: EdgeInsets.all(16.0), child: CircularProgressIndicator()))
                          else
                            ValueListenableBuilder<String?>(
                              valueListenable: _googleDriveHelper.userEmailNotifier,
                              builder: (context, email, child) {
                                if (email != null) {
                                  return ListTile(
                                    leading: const Icon(Icons.cloud_done, color: LaniOcean.success, size: 32),
                                    title: Text(
                                      AppLocalizations.of(context)?.translate('connected_to_google_drive') ??
                                          'Connected to Google Drive',
                                      style: const TextStyle(color: LaniOcean.success, fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(email),
                                    trailing: TextButton(
                                      onPressed: _handleGoogleSignOut,
                                      child: Text(
                                        AppLocalizations.of(context)?.translate('sign_out') ?? 'Sign Out',
                                      ),
                                    ),
                                  );
                                }
                                return ListTile(
                                  leading: const Icon(Icons.cloud_off, color: Colors.grey, size: 32),
                                  title: Text(
                                    AppLocalizations.of(context)?.translate('connect_to_google_drive') ??
                                        'Connect to Google Drive',
                                  ),
                                  subtitle: Text(
                                    AppLocalizations.of(context)?.translate('connect_drive_for_phone_pc') ??
                                        'Required for phone ↔ PC catalog & counting bridge',
                                  ),
                                  onTap: _handleGoogleSignIn,
                                );
                              },
                            ),
                          if (!_isLoading && _googleDriveHelper.isSignedIn)
                            Column(
                              children: [
                                const Divider(),
                                ListTile(
                                  key: const Key('settings_publish_bridge_tile'),
                                  leading: Icon(Icons.publish_outlined, color: Theme.of(context).colorScheme.primary),
                                  title: Text(AppLocalizations.of(context)?.translate('publish_bridge_to_drive') ??
                                      'Publish this device to Drive'),
                                  subtitle: Text(
                                    '${AppLocalizations.of(context)?.translate('publish_bridge_to_drive_sub') ?? 'Uploads DB + product photos as'} ${GoogleDriveHelper.deviceBridgeFileName}',
                                  ),
                                  onTap: _handleBackupToCloud,
                                ),
                                ListTile(
                                  key: const Key('settings_import_peer_tile'),
                                  leading: Icon(Icons.sync_outlined, color: Theme.of(context).colorScheme.primary),
                                  title: Text(AppLocalizations.of(context)?.translate('import_from_peer_device') ??
                                      'Import from other device (safe merge)'),
                                  subtitle: Text(AppLocalizations.of(context)?.translate('import_from_peer_device_sub') ??
                                      'Merges products, stock & counts from peer zip. Does NOT replace sales.'),
                                  onTap: _handleImportProductsFromCloud,
                                ),
                                ListTile(
                                  key: const Key('settings_import_counts_tile'),
                                  leading: Icon(Icons.fact_check_outlined, color: Theme.of(context).colorScheme.primary),
                                  title: Text(AppLocalizations.of(context)?.translate('import_counts_only') ??
                                      'Import counting only'),
                                  subtitle: Text(AppLocalizations.of(context)?.translate('import_counts_only_sub') ??
                                      'Merge stocktaking sessions only. Sales stay on this device.'),
                                  onTap: _handleImportCountsFromCloud,
                                ),
                                ListTile(
                                  key: const Key('settings_emergency_restore_tile'),
                                  leading: Icon(Icons.warning_amber_rounded, color: Colors.orange[800]),
                                  title: Text(AppLocalizations.of(context)?.translate('emergency_full_restore') ??
                                      'Emergency full restore'),
                                  subtitle: Text(AppLocalizations.of(context)?.translate('emergency_full_restore_sub') ??
                                      'Wipes ALL local data including sales. Prefer Import merge above.'),
                                  onTap: _handleRestoreFromCloud,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                );
  }

  Widget _syncGroup() {
    return _SettingsGroup(
                  title: AppLocalizations.of(context)?.translate('future_live_online_sync') ??
                      'Live Online Sync',
                  children: [
                    Consumer2<SettingsProvider, SyncEngine>(
                      builder: (ctx, settings, sync, _) {
                        final statusLabel = switch (sync.state) {
                          SyncConnectionState.online =>
                            AppLocalizations.of(context)?.translate('sync_status_online') ?? 'Online',
                          SyncConnectionState.offline =>
                            AppLocalizations.of(context)?.translate('sync_status_offline') ?? 'Offline / waiting',
                          SyncConnectionState.syncing =>
                            AppLocalizations.of(context)?.translate('sync_status_syncing') ?? 'Syncing…',
                          SyncConnectionState.error =>
                            AppLocalizations.of(context)?.translate('sync_status_error') ?? 'Error',
                        };
                        final connectedAs = settings.hasCloudTokens
                            ? (AppLocalizations.of(context)?.translate('cloud_auto_connected_as') ??
                                'Auto-connected as {user}')
                                .replaceAll('{user}', settings.effectiveCloudUsername)
                            : (AppLocalizations.of(context)?.translate('cloud_will_auto_login') ??
                                'Turns on automatic login to the shop API');
                        return Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                              child: Text(
                                AppLocalizations.of(context)?.translate('cloud_full_sync_help') ??
                                    'Full live sync for phone and Windows: products, sales, stock, customers, purchases, returns, banks, inventory, and photos. Keep this ON on every device that sells. Drive Bridge is for catalog/photo handoff and backup. Not a second sales ledger.',
                                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                              ),
                            ),
                            SwitchListTile(
                              key: const Key('settings_live_cloud_sync_switch'),
                              secondary: Icon(Icons.cloud_sync, color: Theme.of(context).colorScheme.primary),
                              title: Text(AppLocalizations.of(context)?.translate('enable_cloud_sync') ??
                                  'Enable live cloud sync'),
                              subtitle: Text(
                                '$connectedAs\n'
                                '${AppLocalizations.of(context)?.translate('status') ?? 'Status'}: $statusLabel'
                                '${sync.pendingCount > 0 ? ' · ${sync.pendingCount} ${AppLocalizations.of(context)?.translate('sync_pending_suffix') ?? 'pending'}' : ''}'
                                '${sync.lastError != null ? '\n${sync.lastError}' : ''}',
                              ),
                              isThreeLine: true,
                              value: settings.cloudSyncEnabled,
                              onChanged: _isLoading ? null : (v) => _enableCloudSync(v),
                            ),
                            if (settings.cloudSyncEnabled) ...[
                              ListTile(
                                leading: Icon(Icons.link, color: Theme.of(context).colorScheme.primary),
                                title: Text(AppLocalizations.of(context)?.translate('cloud_api_url') ??
                                    'Cloud API'),
                                subtitle: Text(
                                  settings.cloudApiUrl.isEmpty
                                      ? SettingsProvider.defaultCloudApiUrl
                                      : settings.cloudApiUrl,
                                ),
                              ),
                              ListTile(
                                leading: const Icon(Icons.health_and_safety_outlined),
                                title: Text(AppLocalizations.of(context)?.translate('test_tunnel_health') ??
                                    'Test tunnel /health'),
                                onTap: _isLoading ? null : _testTunnel,
                              ),
                              ListTile(
                                leading: const Icon(Icons.sync),
                                title: Text(AppLocalizations.of(context)?.translate('sync_now') ?? 'Sync now'),
                                onTap: _isLoading
                                    ? null
                                    : () async {
                                        setState(() => _isLoading = true);
                                        try {
                                          await sync.syncNow();
                                        } finally {
                                          if (mounted) setState(() => _isLoading = false);
                                        }
                                      },
                              ),
                              ListTile(
                                leading: const Icon(Icons.restart_alt, color: Colors.orange),
                                title: Text(AppLocalizations.of(context)?.translate('force_full_resync') ??
                                    'Force full resync'),
                                onTap: _isLoading ? null : () => sync.forceFullResync(),
                              ),
                              ListTile(
                                leading: const Icon(Icons.logout),
                                title: Text(AppLocalizations.of(context)?.translate('clear_cloud_session') ??
                                    'Clear cloud session'),
                                onTap: () async {
                                  await settings.clearCloudSession();
                                  if (settings.cloudSyncEnabled) {
                                    await sync.loginToCloudAutomatically();
                                  }
                                },
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                );
  }

  Widget _backupGroup(SettingsProvider settingsProvider) {
    return _SettingsGroup(
                  title: AppLocalizations.of(context)?.translate('local_backup_section') ??
                      'Local Backup',
                  children: [
                    // Automatic Backup Section
                    Container(

                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.sync_alt, color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 8),
                              Text(
                                AppLocalizations.of(context)?.translate('automatic_local_backup') ?? 'Automatic Local Backup',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            title: Text(AppLocalizations.of(context)?.translate('enable_automatic_backups') ?? 'Enable Automatic Backups'),
                            secondary: const Icon(Icons.timer),
                            value: settingsProvider.autoBackupEnabled,
                            onChanged: (value) {
                              settingsProvider.setAutoBackupEnabled(value);
                              if (value && settingsProvider.autoBackupPath == null) {
                                _pickAutoBackupPath();
                              }
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.folder_open),
                            title: Text(AppLocalizations.of(context)?.translate('backup_location') ?? 'Backup Location'),
                            subtitle: Text(
                              settingsProvider.autoBackupPath ?? (AppLocalizations.of(context)?.notSet ?? 'Not set'),
                              style: TextStyle(
                                color: settingsProvider.autoBackupPath == null ? Colors.red : null,
                              ),
                            ),
                            enabled: settingsProvider.autoBackupEnabled,
                            onTap: _pickAutoBackupPath,
                          ),
                          ListTile(
                            enabled: settingsProvider.autoBackupEnabled,
                            leading: const Icon(Icons.timer_outlined),
                            title: Text(AppLocalizations.of(context)?.translate('backup_frequency') ?? 'Backup Frequency'),
                            trailing: DropdownButton<AutoBackupInterval>(
                              value: settingsProvider.autoBackupInterval,
                              items: AutoBackupInterval.values.map((interval) {
                                return DropdownMenuItem(
                                  value: interval,
                                  child: Text(_getIntervalText(interval)),
                                );
                              }).toList(),
                              onChanged: settingsProvider.autoBackupEnabled
                                  ? (value) {
                                      if (value != null) {
                                        settingsProvider.setAutoBackupInterval(value);
                                      }
                                    }
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    const Divider(thickness: 2),
                    
                    // Manual Backup Section
                    Container(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.save_alt, color: Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 8),
                              Text(
                                AppLocalizations.of(context)?.translate('manual_backup_restore') ?? 'Manual Backup & Restore',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ListTile(
                            leading: const Icon(Icons.save_alt),
                            title: Text(AppLocalizations.of(context)?.translate('create_backup') ?? 'Create Manual Backup'),
                            subtitle: Text(AppLocalizations.of(context)?.translate('save_copy_of_database') ?? 'Save a copy of database to local file'),
                            onTap: () => BackupHelper.createBackup(context),
                          ),
                          ListTile(
                            key: const Key('settings_restore_local_tile'),
                            leading: const Icon(Icons.restore_page),
                            title: Text(AppLocalizations.of(context)?.translate('restore_backup') ?? 'Restore from File'),
                            subtitle: Text(AppLocalizations.of(context)?.translate('restore_database_from_backup_file') ?? 'Restore database from a local backup file'),
                            onTap: _handleRestoreLocalBackup,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
  }

  Widget _pdfGroup(SettingsProvider settingsProvider) {
    return _SettingsGroup(
                  title: AppLocalizations.of(context)?.translate('pdf_management') ?? 'PDF Management',
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.folder_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(AppLocalizations.of(context)?.translate('pdf_storage_location_title') ?? AppLocalizations.of(context)?.pdfStorageLocation ?? 'PDF Storage Location'),
                      subtitle: GestureDetector(
                        onTap: () async {
                          final invoicesBase = p.join(await AppPaths.appRoot(), 'invoices');
                          await AppPaths.openDirectory(invoicesBase);
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              PosPlatform.isWindows
                                  ? 'AppData/Roaming/lanicenter_pos/invoices/'
                                  : 'App Documents/lanicenter_pos/invoices/',
                              style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                            ),
                            Text('  cash sells/', style: TextStyle(fontSize: 12, color: LaniOcean.muted)),
                            Text('  debt sells/', style: TextStyle(fontSize: 12, color: LaniOcean.muted)),
                            Text('  reports/', style: TextStyle(fontSize: 12, color: LaniOcean.muted)),
                            Text('  purchase invoices/', style: TextStyle(fontSize: 12, color: LaniOcean.muted)),
                            Text('  delivery invoice/', style: TextStyle(fontSize: 12, color: LaniOcean.muted)),
                          ],
                        ),
                      ),
                      trailing: Icon(Icons.open_in_new, color: Theme.of(context).colorScheme.primary),
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(
                        Icons.schedule_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(AppLocalizations.of(context)?.autoDeleteInterval ?? 'Auto-Delete Interval'),
                      subtitle: Text(_getAutoDeleteIntervalText(context, settingsProvider.pdfAutoDeleteInterval)),
                      trailing: DropdownButton<PdfAutoDeleteInterval>(
                        value: settingsProvider.pdfAutoDeleteInterval,
                        items: PdfAutoDeleteInterval.values.map((interval) {
                          return DropdownMenuItem<PdfAutoDeleteInterval>(
                            value: interval,
                            child: Text(_getAutoDeleteIntervalText(context, interval)),
                          );
                        }).toList(),
                        onChanged: (PdfAutoDeleteInterval? newInterval) {
                          if (newInterval != null) {
                            settingsProvider.setPdfAutoDeleteInterval(newInterval);
                          }
                        },
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: Icon(
                        Icons.delete_sweep,
                        color: _isLoading ? Colors.grey : Colors.red,
                      ),
                      title: Text(
                        AppLocalizations.of(context)?.translate('clear_pdf_files') ?? AppLocalizations.of(context)?.clearAllPdfFiles ?? 'Clear All PDF Files',
                        style: TextStyle(
                          color: _isLoading ? Colors.grey : Colors.red,
                        ),
                      ),
                      subtitle: Text(
                        AppLocalizations.of(context)?.translate('delete_all_pdfs_subtitle') ?? AppLocalizations.of(context)?.deleteAllSavedInvoices ?? 
                        'Delete all saved invoice PDFs from cash sells, debt sells, reports, and purchase invoices folders',
                        style: TextStyle(
                          color: _isLoading ? Colors.grey : null,
                        ),
                      ),
                      onTap: _isLoading ? null : _showClearPdfConfirmation,
                      trailing: _isLoading 
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.chevron_right, color: Colors.red),
                    ),
                  ],
                );
  }

  Widget _appearanceGroup(SettingsProvider settingsProvider, {required bool isCashier}) {
    return _SettingsGroup(
                  title: AppLocalizations.of(context)?.translate('appearance_and_display') ?? 'Appearance & Display',
                  children: [
                    SwitchListTile(
                      title: Text(AppLocalizations.of(context)?.translate('dark_mode') ?? 'Dark Mode'),
                      secondary: const Icon(Icons.dark_mode_outlined),
                      value: settingsProvider.themeMode == ThemeMode.dark,
                      onChanged: (value) => settingsProvider.updateThemeMode(value ? ThemeMode.dark : ThemeMode.light),
                    ),
                    const Divider(),
                    if (!isCashier)
                    SwitchListTile(
                      key: const Key('settings_phone_data_entry_switch'),
                      title: Text(AppLocalizations.of(context)?.translate('phone_data_entry_mode') ??
                          'Data entry mode (hide Cashier)'),
                      subtitle: Text(AppLocalizations.of(context)?.translate('phone_data_entry_mode_sub') ??
                          'Works on phone and Windows. Hide Cashier to focus on products, stock, and reports. Turn off to sell on this device.'),
                      secondary: const Icon(Icons.edit_note_outlined),
                      value: settingsProvider.phoneDataEntryMode,
                      onChanged: settingsProvider.setPhoneDataEntryMode,
                    ),
                    SwitchListTile(
                      title: Text(AppLocalizations.of(context)?.translate('phone_friendly_mode') ?? 'Large-tap layout'),
                      subtitle: Text(AppLocalizations.of(context)?.translate('phone_friendly_mode_sub') ??
                          'Larger taps and product cards. Useful on phone and touch PCs'),
                      secondary: const Icon(Icons.touch_app_outlined),
                      value: settingsProvider.phoneFriendlyMode,
                      onChanged: settingsProvider.setPhoneFriendlyMode,
                    ),
                    SwitchListTile(
                      title: Text(AppLocalizations.of(context)?.translate('enable_product_images') ?? 'Product photos'),
                      subtitle: Text(AppLocalizations.of(context)?.translate('enable_product_images_sub') ??
                          'Add several photos per item (colors). Orders keep the photo you picked.'),
                      secondary: const Icon(Icons.image_outlined),
                      value: settingsProvider.enableProductImages,
                      onChanged: settingsProvider.setEnableProductImages,
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.text_fields_outlined),
                      title: Text(AppLocalizations.of(context)?.translate('app_font') ?? 'App Font'),
                      subtitle: Text(AppLocalizations.of(context)?.translate('main_font_for_all_locations') ?? 'Main font for all locations'),
                      trailing: DropdownButton<AppFont>(
                        value: settingsProvider.appFont,
                        onChanged: (val) {
                          if (val != null) {
                            settingsProvider.updateFont(val);
                          }
                        },
                        items: AppFontExtension.bundled.map((font) => DropdownMenuItem(value: font, child: Text(font.displayName))).toList(),
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.font_download_outlined),
                      title: Text(AppLocalizations.of(context)?.translate('text_size') ?? 'Text Size'),
                      subtitle: Text('${AppLocalizations.of(context)?.translate('current_text_scale') ?? 'Current'}: ${settingsProvider.textScaleFactor.toStringAsFixed(1)}x'),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Slider(
                        value: settingsProvider.textScaleFactor,
                        min: 0.8,
                        max: 1.5,
                        divisions: 7,
                        label: settingsProvider.textScaleFactor.toStringAsFixed(1),
                        onChanged: (value) => settingsProvider.updateTextScale(value),
                      ),
                    ),
                  ],
                );
  }

  Widget _businessGroup(SettingsProvider settingsProvider) {
    return _SettingsGroup(
                  title: AppLocalizations.of(context)?.translate('business_information') ?? 'Business Information',
                  children: [
                    // Delivery Company Code
                    TextFormField(
                      initialValue: settingsProvider.deliveryCompanyCode,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context)?.translate('delivery_company_code') ?? 'Delivery Company Code',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.qr_code),
                        helperText: AppLocalizations.of(context)?.translate('delivery_company_code_desc') ?? 'This code will appear on delivery reports.',
                      ),
                      onChanged: (val) => settingsProvider.deliveryCompanyCode = val,
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      leading: const Icon(Icons.image_outlined),
                      title: Text(AppLocalizations.of(context)?.translate('company_logo') ?? 'Company Logo'),
                      subtitle: Text(AppLocalizations.of(context)?.translate('change_logo') ?? 'Change your business logo for reports and receipts'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _pickLogo,
                    ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocalizations.of(context)?.translate('business_details') ?? 'Business Details',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppLocalizations.of(context)?.translate('info_on_receipts_reports') ?? 'This information appears on receipts and reports',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            initialValue: settingsProvider.businessName,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)?.translate('business_name') ?? 'Business Name',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.business),
                            ),
                            onChanged: (val) => settingsProvider.businessName = val,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: settingsProvider.businessBio,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)?.translate('business_description') ?? 'Business Description',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.description),
                            ),
                            maxLines: 2,
                            onChanged: (val) => settingsProvider.businessBio = val,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: settingsProvider.phoneNumber,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)?.translate('phone_number') ?? 'Phone Number',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.phone),
                            ),
                            onChanged: (val) => settingsProvider.phoneNumber = val,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: settingsProvider.email ?? '',
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context)?.translate('email') ?? 'Email',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.email),
                            ),
                            keyboardType: TextInputType.emailAddress,
                            onChanged: (val) => settingsProvider.email = val,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
  }


  Widget _moneyGroup(SettingsProvider settingsProvider) {
    return _SettingsGroup(
      title: AppLocalizations.of(context)?.translate('settings_cat_money') ?? 'Money',
      children: [
                    ListTile(
                      leading: const Icon(Icons.attach_money_outlined),
                      title: Text(AppLocalizations.of(context)?.translate('display_currency') ?? 'Display Currency'),
                      subtitle: Text(
                        '${AppLocalizations.of(context)?.translate('current_text_scale') ?? 'Current'}: ${settingsProvider.currency.name.toUpperCase()} | ${AppLocalizations.of(context)?.translate('exchange_rate_label') ?? 'Exchange Rate'}: ${settingsProvider.getCurrentExchangeRate().toStringAsFixed(2)} IQD/USD'
                      ),
                      trailing: DropdownButton<Currency>(
                        value: settingsProvider.currency,
                        onChanged: (val) {
                          if (val != null) {
                            settingsProvider.updateCurrency(val);
                          }
                        },
                        items: Currency.values.map((c) => DropdownMenuItem(
                          value: c, 
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(c.name.toUpperCase()),
                              const SizedBox(width: 8),
                              Text(
                                c == Currency.iqd ? 'دینار' : '\$',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        )).toList(),
                      ),
                    ),
                    const Divider(),
                    // Live NRX exchange rates (Sulaymaniyah / Erbil)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: settingsProvider.isExchangeRateCurrent()
                            ? LaniPos.primarySoft
                            : LaniOcean.warning.withValues(alpha: 0.07),
                        border: Border.all(
                          color: settingsProvider.isExchangeRateCurrent()
                              ? LaniPos.primary
                              : LaniOcean.warning,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                settingsProvider.isExchangeRateCurrent()
                                    ? Icons.check_circle
                                    : Icons.schedule,
                                color: settingsProvider.isExchangeRateCurrent()
                                    ? LaniPos.primary
                                    : LaniOcean.warning,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  AppLocalizations.of(context)?.translate('live_nrx_rates') ??
                                      'Live market rates (NRX)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: settingsProvider.isExchangeRateCurrent()
                                        ? LaniPos.primaryDeep
                                        : LaniOcean.warning,
                                  ),
                                ),
                              ),
                              if (settingsProvider.isFetchingExchangeRate)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else
                                IconButton(
                                  tooltip: AppLocalizations.of(context)?.translate('refresh') ?? 'Refresh',
                                  icon: const Icon(Icons.refresh, size: 20),
                                  onPressed: () async {
                                    final ok = await settingsProvider.fetchLatestUsdToIqdRate();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          ok
                                              ? (AppLocalizations.of(context)?.translate('rate_updated') ??
                                                  'Rate updated')
                                              : (AppLocalizations.of(context)?.translate('update_failed') ??
                                                  'Update failed'),
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            AppLocalizations.of(context)?.translate('choose_rate_city') ??
                                'City for USD → IQD (POS prices)',
                            style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<ExchangeRateCity>(
                            segments: [
                              ButtonSegment(
                                value: ExchangeRateCity.sulaymaniyah,
                                label: Text(ExchangeRateCity.sulaymaniyah.displayNameKu),
                                icon: const Icon(Icons.location_city, size: 16),
                              ),
                              ButtonSegment(
                                value: ExchangeRateCity.erbil,
                                label: Text(ExchangeRateCity.erbil.displayNameKu),
                                icon: const Icon(Icons.apartment, size: 16),
                              ),
                            ],
                            selected: {settingsProvider.exchangeRateCity},
                            onSelectionChanged: (s) {
                              if (s.isNotEmpty) {
                                settingsProvider.setExchangeRateCity(s.first);
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '1 USD = ${settingsProvider.getCurrentExchangeRate().toStringAsFixed(2)} IQD',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: LaniPos.primaryDeep,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            () {
                              final fetched = settingsProvider.usdToIqdUpdatedAt;
                              final market = settingsProvider.rateMarketUpdatedAt;
                              final next = settingsProvider.minutesUntilNextRateRefresh;
                              if (fetched == null) {
                                return AppLocalizations.of(context)?.translate('waiting_first_live_update') ??
                                    'Waiting for first live update…';
                              }
                              final fetchedStr = fetched.toLocal().toString().substring(0, 16);
                              final marketStr = market != null
                                  ? market.toLocal().toString().substring(0, 16)
                                  : '—';
                              final nextStr = settingsProvider.autoRateEnabled
                                  ? (AppLocalizations.of(context)?.translate('next_refresh_in_min') ??
                                          'Next refresh in {m} min')
                                      .replaceAll('{m}', '${next ?? 10}')
                                  : (AppLocalizations.of(context)?.translate('auto_refresh_off') ??
                                      'Auto-refresh off');
                              return '${AppLocalizations.of(context)?.translate('app_refreshed') ?? 'App refreshed'}: $fetchedStr\n'
                                  '${AppLocalizations.of(context)?.translate('market_data') ?? 'Market data'}: $marketStr\n'
                                  '$nextStr · ${AppLocalizations.of(context)?.translate('auto_every_10_min') ?? 'every 10 min'}';
                            }(),
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: LaniPos.primary,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: () => ExchangeRatesBoard.show(context),
                              icon: const Icon(Icons.public),
                              label: Text(
                                AppLocalizations.of(context)?.translate('open_all_currencies') ??
                                    'Open all world currencies',
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Own Material so ink/background aren't masked by the rate panel DecoratedBox.
                          Material(
                            color: Colors.transparent,
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(AppLocalizations.of(context)?.translate('auto_rate_refresh') ??
                                  'Auto-refresh every 10 minutes'),
                              value: settingsProvider.autoRateEnabled,
                              onChanged: settingsProvider.setAutoRateEnabled,
                            ),
                          ),
                          Material(
                            color: Colors.transparent,
                            child: Theme(
                              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                title: Text(
                                  AppLocalizations.of(context)?.translate('manual_rate_override') ??
                                      'Manual override (offline)',
                                  style: const TextStyle(fontSize: 14),
                                ),
                                children: [
                                  TextFormField(
                                    initialValue: settingsProvider.usdToIqdRaw ??
                                        settingsProvider.getCurrentExchangeRate().toStringAsFixed(2),
                                    decoration: InputDecoration(
                                      labelText: AppLocalizations.of(context)?.translate('exchange_rate_input_label') ??
                                          'IQD per 1 USD (e.g. 1510)',
                                      border: const OutlineInputBorder(),
                                      prefixIcon: const Icon(Icons.edit),
                                    ),
                                    keyboardType: TextInputType.text,
                                    onChanged: (val) => settingsProvider.usdToIqdRaw = val,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    AppLocalizations.of(context)?.translate('manual_override_hint') ??
                                        'Only if internet is down. Live NRX overwrites this on next successful refresh.',
                                    style: TextStyle(fontSize: 11, color: Colors.grey[600], fontStyle: FontStyle.italic),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
      ],
    );
  }

  Widget _generalGroup(SettingsProvider settingsProvider) => _businessGroup(settingsProvider);
  Widget _displayGroup(SettingsProvider settingsProvider, {required bool isCashier}) =>
      _appearanceGroup(settingsProvider, isCashier: isCashier);
  Widget _receiptsGroup(SettingsProvider settingsProvider) {
    return _SettingsGroup(
      title: AppLocalizations.of(context)?.translate('report_font') ?? 'Report font',
      children: [
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined),
          title: Text(AppLocalizations.of(context)?.translate('report_font') ?? 'Report font'),
          subtitle: Text(AppLocalizations.of(context)?.translate('report_font_sub') ?? 'Font for printed invoices and reports'),
          trailing: DropdownButton<String>(
            value: KurdishPrintingHelper.reportFonts.containsKey(settingsProvider.reportFont)
                ? settingsProvider.reportFont
                : KurdishPrintingHelper.defaultReportFont,
            onChanged: (val) {
              if (val != null) {
                settingsProvider.updateReportFont(val);
              }
            },
            items: KurdishPrintingHelper.reportFonts.entries
                .map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value)))
                .toList(),
          ),
        ),
        SwitchListTile(
          title: Text(AppLocalizations.of(context)?.translate('watermark_enabled') ?? 'Enable Watermark'),
          subtitle: Text(AppLocalizations.of(context)?.translate('watermark_enabled_sub') ?? 'Show watermark on generated PDF invoices'),
          value: settingsProvider.watermarkEnabled,
          onChanged: (val) => settingsProvider.setWatermarkEnabled(val),
          secondary: const Icon(Icons.water_drop),
        ),
      ],
    );
  }

  Widget _driveReadyBanner() {
    return LaniPanel(
      child: Row(
        children: [
          const Icon(Icons.cloud_done, color: LaniOcean.success, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)?.translate('phone_pc_bridge_active') ??
                      'Phone ↔ PC Drive bridge ready',
                  style: const TextStyle(
                    color: LaniOcean.success,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Text(
                  AppLocalizations.of(context)?.translate('phone_pc_bridge_active_desc') ??
                      'Publish / Import merges catalog & counts. Sales stay on each device until live API.',
                  style: const TextStyle(color: LaniOcean.success, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(color: Colors.black87),
          ),
        ),
      ],
    );
  }


  Future<void> _pickLogo() async {
    final settingsProvider = Provider.of<SettingsProvider>(context, listen: false);
    try {
      final paths = await PickedFileHelper.pickAndMaterialize(type: FileType.image);
      if (paths.isEmpty) return;
      final sourceFile = File(paths.first);
      final brandDir = await AppPaths.brandDir();
      final fileExtension = p.extension(sourceFile.path);
      final newPath = p.join(brandDir, 'custom_logo$fileExtension');
      await for (final entity in Directory(brandDir).list()) {
        if (entity is File && p.basename(entity.path).startsWith('custom_logo')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
      await sourceFile.copy(newPath);
      if (context.mounted) {
        settingsProvider.updateLogo(newPath);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)?.logoUpdated ?? 'Logo updated'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${AppLocalizations.of(context)?.errorOccurred ?? 'An error occurred:'} $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _pickAutoBackupPath() async {
    final settingsProvider = Provider.of<SettingsProvider>(context, listen: false);
    if (PosPlatform.isMobile) {
      final dir = await AppPaths.autoBackupsDir();
      settingsProvider.setAutoBackupPath(dir);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)?.translate('auto_backup_app_folder') ??
                  'Using app folder for automatic backups (works offline on phone).',
            ),
          ),
        );
      }
      return;
    }
    final directoryPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: AppLocalizations.of(context)?.translate('choose_auto_backup_folder') ??
          'Choose a folder for automatic backups',
    );
    if (directoryPath != null) {
      settingsProvider.setAutoBackupPath(directoryPath);
    }
  }

  String _getAutoDeleteIntervalText(BuildContext context, PdfAutoDeleteInterval interval) {
    switch (interval) {
      case PdfAutoDeleteInterval.none:
        return AppLocalizations.of(context)?.autoDeleteNone ?? 'No Auto-Delete';
      case PdfAutoDeleteInterval.oneDay:
        return AppLocalizations.of(context)?.autoDeleteOneDay ?? '1 Day';
      case PdfAutoDeleteInterval.sevenDays:
        return AppLocalizations.of(context)?.autoDeleteSevenDays ?? '7 Days';
      case PdfAutoDeleteInterval.oneMonth:
        return AppLocalizations.of(context)?.autoDeleteOneMonth ?? '1 Month';
      case PdfAutoDeleteInterval.threeMonths:
        return AppLocalizations.of(context)?.autoDeleteThreeMonths ?? '3 Months';
      case PdfAutoDeleteInterval.oneYear:
        return AppLocalizations.of(context)?.autoDeleteOneYear ?? '1 Year';
    }
  }
}

class _SettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SettingsGroup({required this.title, required this.children});
  @override
  Widget build(BuildContext context) {
    return LaniPanel(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            ...children
          ],
        ),
      ),
    );
  }
}