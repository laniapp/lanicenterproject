import 'package:flutter/material.dart';

import 'app_localizations.dart';

/// Bridge actions that must warn when live sync already owns the sales ledger.
enum BridgeDriveAction {
  publish,
  importProducts,
  importCounts,
}

/// Live sync ↔ Drive Bridge conflict UX (Phase E row E8).
///
/// Prefer live cloud sync for multi-device sales. Drive Bridge is catalog /
/// photo / counts handoff only — never a second sales ledger.
class LiveSyncDriveConflict {
  LiveSyncDriveConflict._();

  /// True when Bridge publish/import/counts must show the live-sync warning.
  ///
  /// Requires Drive to appear signed-in (UI only exposes Bridge actions then)
  /// and [cloudSyncEnabled].
  static bool shouldConfirmBridgeWhileLiveSync({
    required bool cloudSyncEnabled,
    required bool driveSignedIn,
  }) {
    return cloudSyncEnabled && driveSignedIn;
  }

  /// Locale key for the action label shown inside the conflict dialog.
  static String actionLabelKey(BridgeDriveAction action) {
    return switch (action) {
      BridgeDriveAction.publish => 'publish_bridge_to_drive',
      BridgeDriveAction.importProducts => 'import_from_peer_device',
      BridgeDriveAction.importCounts => 'import_counts_only',
    };
  }

  /// English fallback labels (tests + missing locale).
  static String actionLabelFallback(BridgeDriveAction action) {
    return switch (action) {
      BridgeDriveAction.publish => 'Publish this device to Drive',
      BridgeDriveAction.importProducts =>
        'Import from other device (safe merge)',
      BridgeDriveAction.importCounts => 'Import counting only',
    };
  }

  /// Show the E8 confirmation dialog when live sync is ON.
  ///
  /// Returns `true` immediately when [cloudSyncEnabled] is false.
  static Future<bool> confirmBridgeAction({
    required BuildContext context,
    required bool cloudSyncEnabled,
    required String actionLabel,
  }) async {
    if (!cloudSyncEnabled) return true;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppLocalizations.of(context)
                  ?.translate('live_sync_drive_conflict_title') ??
              'Live sync is ON',
        ),
        content: Text(
          (AppLocalizations.of(context)
                      ?.translate('live_sync_drive_conflict_bridge') ??
                  'Live sync already shares sales and stock across devices.\n\n'
                  '"{action}" via Drive Bridge is only for catalog/photo/count handoff. '
                  'It will not replace the live sales ledger.')
              .replaceAll('{action}', actionLabel),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              AppLocalizations.of(context)?.translate('continue_anyway') ??
                  'Continue',
            ),
          ),
        ],
      ),
    );
    return proceed == true;
  }
}
