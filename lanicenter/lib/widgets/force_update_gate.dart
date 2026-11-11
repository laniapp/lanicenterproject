// File: lib/widgets/force_update_gate.dart
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/io_compat.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/apk_update_installer.dart';
import 'package:lanicenter/services/app_rating.dart';
import 'package:lanicenter/services/force_update_service.dart';
import 'package:lanicenter/services/store_update.dart';
import 'package:url_launcher/url_launcher.dart';

class ForceUpdateGate {
  ForceUpdateGate._();

  static bool _showing = false;
  static DateTime? _lastCheckAt;

  static String _installLabel(AsyncValue<AppStrings> s) {
    if (!kIsWeb && Platform.isAndroid) return s.tr('update_install_apk');
    if (!kIsWeb && Platform.isWindows) return s.tr('update_install_windows');
    if (!kIsWeb && Platform.isLinux) return s.tr('update_install_linux');
    if (!kIsWeb && Platform.isMacOS) return s.tr('update_install_macos');
    return s.tr('update_install');
  }

  static String _downloadLabel(AsyncValue<AppStrings> s) {
    if (StoreUpdate.isAndroid) return s.tr('update_open_play');
    if (StoreUpdate.isIos) return s.tr('update_open_app_store');
    return s.tr('update_now');
  }

  static String _readyBody(AsyncValue<AppStrings> s) {
    if (!kIsWeb && Platform.isAndroid) return s.tr('update_ready_install_apk');
    return s.tr('update_ready_install');
  }

  static Future<void> checkAndPrompt(
    BuildContext context,
    WidgetRef ref, {
    bool ignoreSoftDismiss = false,
    bool notifyIfCurrent = false,
    bool throttle = false,
  }) async {
    if (_showing || !context.mounted) return;
    // Never leave prior update APKs on the device.
    await ApkUpdateInstaller().purgeCachedInstallers();
    if (!context.mounted) return;
    if (throttle && _lastCheckAt != null) {
      final age = DateTime.now().difference(_lastCheckAt!);
      if (age < const Duration(minutes: 30)) return;
    }

    final result = await ForceUpdateService(ref.read(apiClientProvider)).check(
      ignoreSoftDismiss: ignoreSoftDismiss,
    );
    _lastCheckAt = DateTime.now();
    if (!context.mounted) return;

    if (result.severity == UpdateSeverity.none) {
      if (notifyIfCurrent) {
        final s = ref.read(stringsProvider);
        final live = result.liveVersion ?? result.currentVersion ?? '';
        showLaniToast(
          context,
          title: live.isEmpty
              ? s.tr('update_up_to_date')
              : s.tr('update_up_to_date_version', {'version': live}),
        );
      }
      return;
    }

    final s = ref.read(stringsProvider);
    final force = result.severity == UpdateSeverity.force;
    final storeMobile = StoreUpdate.isAndroid || StoreUpdate.isIos;
    if (storeMobile && !force) {
      final opened = StoreUpdate.isAndroid
          ? await StoreUpdate.showPlay(packageId: AppRating.packageId)
          : await StoreUpdate.showAppStore(bundleId: 'com.lanicenter.app');
      if (!context.mounted) return;
      if (opened) return;
    }

    _showing = true;
    final current = result.currentVersion ?? '';
    final live = result.liveVersion ?? result.minVersion ?? '';
    final versionLine = (current.isNotEmpty && live.isNotEmpty)
        ? '\n\n${s.tr('update_version_line', {
            'current': current,
            'live': live,
          })}'
        : '';
    try {
      await showLaniSheet<void>(
        context: context,
        barrierDismissible: !force,
        framed: true,
        expandBody: false,
        title: s.tr(force ? 'force_update_title' : 'soft_update_title'),
        builder: (ctx) => PopScope(
          canPop: !force,
          child: _UpdateDialog(
            body: StoreUpdate.isDesktop
                ? s.tr('update_phone_only')
                : '${s.tr(force ? 'force_update_body' : 'soft_update_body')}$versionLine',
            force: force && !StoreUpdate.isDesktop,
            phoneOnly: StoreUpdate.isDesktop,
            openStore: storeMobile
                ? () => StoreUpdate.isAndroid
                    ? StoreUpdate.showPlay(packageId: AppRating.packageId)
                    : StoreUpdate.showAppStore(bundleId: 'com.lanicenter.app')
                : null,
            apkUrl: result.storeUrl,
            liveVersion: live,
            laterLabel: s.tr('update_later'),
            updateLabel: _downloadLabel(s),
            installLabel: _installLabel(s),
            readyBody: _readyBody(s),
            downloadingLabel: s.tr('update_downloading'),
            failedLabel: s.tr('update_download_failed'),
            resolveSsoUrl: () => ForceUpdateService(ref.read(apiClientProvider))
                .mintSelfUpdateUrl(fallback: result.storeUrl),
            onLater: force
                ? null
                : () => ForceUpdateService(ref.read(apiClientProvider))
                    .dismissSoft(result.minVersion),
          ),
        ),
      );
    } finally {
      _showing = false;
    }
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({
    required this.body,
    required this.force,
    this.phoneOnly = false,
    this.openStore,
    required this.apkUrl,
    required this.liveVersion,
    required this.laterLabel,
    required this.updateLabel,
    required this.installLabel,
    required this.readyBody,
    required this.downloadingLabel,
    required this.failedLabel,
    required this.resolveSsoUrl,
    required this.onLater,
  });

  final String body;
  final bool force;
  final bool phoneOnly;
  final Future<bool> Function()? openStore;
  final String? apkUrl;
  final String liveVersion;
  final String laterLabel;
  final String updateLabel;
  final String installLabel;
  final String readyBody;
  final String downloadingLabel;
  final String failedLabel;
  final Future<String?> Function() resolveSsoUrl;
  final Future<void> Function()? onLater;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _busy = false;
  bool _ready = false;
  double _progress = 0;
  String? _error;
  CancelToken? _cancel;
  File? _apk;
  final _installer = ApkUpdateInstaller();

  @override
  void initState() {
    super.initState();
    if (widget.openStore == null && !widget.phoneOnly) _restoreCache();
    if (widget.openStore != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startUpdate();
      });
    }
  }

  Future<void> _restoreCache() async {
    final url = widget.apkUrl?.trim() ?? '';
    if (url.isEmpty) return;
    final cached = await _installer.findCached(
      url,
      version: widget.liveVersion,
    );
    if (!mounted || cached == null) return;
    setState(() {
      _apk = cached;
      _ready = true;
      _progress = 1;
    });
  }

  @override
  void dispose() {
    _cancel?.cancel('disposed');
    super.dispose();
  }

  bool _isDirectInstallerUrl(String url) {
    if (url.isEmpty) return false;
    final lower = url.toLowerCase();
    return lower.contains('.apk') ||
        lower.contains('.exe') ||
        lower.contains('.deb') ||
        lower.contains('/download/apk') ||
        lower.contains('/download/android') ||
        lower.contains('/download/windows') ||
        lower.contains('/download/linux') ||
        lower.contains('/dl/') ||
        lower.contains('/releases/');
  }

  Future<void> _startUpdate() async {
    HapticFeedback.mediumImpact();
    final openStore = widget.openStore;
    if (openStore != null) {
      setState(() {
        _busy = true;
        _error = null;
      });
      final ok = await openStore();
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (!ok) _error = widget.failedLabel;
      });
      if (ok && !widget.force) Navigator.pop(context);
      return;
    }
    if (widget.phoneOnly) return;
    if (_ready && _apk != null) {
      await _openInstaller();
      return;
    }

    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    _cancel = CancelToken();
    String url = '';
    try {
      url = (await widget.resolveSsoUrl())?.trim() ??
          widget.apkUrl?.trim() ??
          '';
      if (url.isEmpty) {
        await AppRating.openStore();
        if (mounted) setState(() => _busy = false);
        return;
      }

      // Old website builds lack REQUEST_INSTALL_PACKAGES — browser install works.
      if (!kIsWeb && Platform.isAndroid) {
        final canSelf = await _installer.canSelfInstallApk();
        if (!canSelf) {
          if (mounted) setState(() => _busy = false);
          await _openExternal(url);
          return;
        }
      }

      if (!_isDirectInstallerUrl(url)) {
        if (mounted) setState(() => _busy = false);
        await _openExternal(url);
        return;
      }

      final file = await _installer.download(
        url,
        version: widget.liveVersion,
        cancelToken: _cancel,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        _apk = file;
        _ready = true;
        _busy = false;
        _progress = 1;
      });
      // Stop at Install — do not auto-open so Download → Install is visible.
    } catch (e) {
      if (!mounted) return;
      if (e is DioException && CancelToken.isCancel(e)) return;
      setState(() {
        _busy = false;
        _error = widget.failedLabel;
      });
      final open = url.isNotEmpty ? url : (widget.apkUrl?.trim() ?? '');
      await _openExternal(open);
    }
  }

  Future<void> _openInstaller() async {
    final file = _apk;
    if (file == null) return;
    try {
      if (Platform.isAndroid) {
        await _installer.install(file);
        if (!mounted) return;
        // Installer opened — keep local file until PackageInstaller finishes;
        // cold start / next check still purges via purgeCachedInstallers.
        setState(() {
          _progress = 1;
          _ready = true;
        });
        return;
      }
      if (Platform.isLinux) {
        await Process.start(
          'xdg-open',
          [file.path],
          mode: ProcessStartMode.detached,
        );
      } else if (Platform.isWindows || Platform.isMacOS) {
        await Process.start(
          file.path,
          const <String>[],
          mode: ProcessStartMode.detached,
        );
      } else {
        await _installer.install(file);
      }
      if (!mounted) return;
      setState(() {
        _apk = null;
        _ready = false;
        _progress = 0;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().toLowerCase();
      final needsPermission = msg.contains('permission') ||
          msg.contains('unknown apps') ||
          msg.contains('install');
      setState(() {
        _error = needsPermission
            ? 'Allow “Install unknown apps” for Lani Center, then tap Install again.'
            : widget.failedLabel;
      });
      // Last-resort: browser download (Chrome/Files can install without our perm).
      final open = widget.apkUrl?.trim() ?? '';
      if (open.isNotEmpty) {
        await _openExternal(open);
      }
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    await AppRating.openStore();
  }

  @override
  Widget build(BuildContext context) {
    final primaryLabel = _ready ? widget.installLabel : widget.updateLabel;
    final bottom = laniSheetBottomInset(context, breath: 8);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _ready ? widget.readyBody : widget.body,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: 16),
            LaniSoftProgress(
              value: _progress > 0 ? _progress : null,
              height: 6,
              color: Theme.of(context).colorScheme.primary,
              trackColor: Theme.of(context).colorScheme.surfaceContainerLowest,
            ),
            const SizedBox(height: 8),
            Text(
              '${widget.downloadingLabel} ${(_progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          if (!widget.force && !_busy)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LaniSecondaryButton(
                label: widget.laterLabel,
                onPress: () async {
                  await widget.onLater?.call();
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ),
          if (!widget.phoneOnly)
            LaniPrimaryButton(
              icon: widget.openStore == null
                  ? FLucideIcons.download
                  : FLucideIcons.arrowUpRight,
              label: primaryLabel,
              onPress: _busy ? null : _startUpdate,
            ),
        ],
      ),
    );
  }
}
