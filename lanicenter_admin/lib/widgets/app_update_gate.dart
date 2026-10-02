import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/apk_update_installer.dart';
import 'package:lanicenter_admin/services/app_update_service.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdateGate {
  AppUpdateGate._();

  static bool _showing = false;
  static DateTime? _lastCheckAt;

  static String _installLabel(AsyncValue<AppStrings> s) {
    if (Platform.isAndroid) return s.tr('update_install_apk');
    if (Platform.isWindows) return s.tr('update_install_windows');
    if (Platform.isLinux) return s.tr('update_install_linux');
    if (Platform.isMacOS) return s.tr('update_install_macos');
    return s.tr('update_install');
  }

  static String _downloadLabel(AsyncValue<AppStrings> s) {
    if (Platform.isAndroid) return s.tr('update_download_apk');
    return s.tr('update_now');
  }

  static String _readyBody(AsyncValue<AppStrings> s) {
    if (Platform.isAndroid) return s.tr('update_ready_install_apk');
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
    await ApkUpdateInstaller().purgeCachedInstallers();
    if (!context.mounted) return;
    if (throttle && _lastCheckAt != null) {
      final age = DateTime.now().difference(_lastCheckAt!);
      if (age < const Duration(minutes: 30)) return;
    }

    final result = await AppUpdateService(ref.read(apiClientProvider)).check(
      ignoreSoftDismiss: ignoreSoftDismiss,
    );
    _lastCheckAt = DateTime.now();
    if (!context.mounted) return;

    if (result.severity == AdminUpdateSeverity.none) {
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

    _showing = true;
    final s = ref.read(stringsProvider);
    final force = result.severity == AdminUpdateSeverity.force;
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
        framed: false,
        builder: (ctx) => PopScope(
          canPop: !force,
          child: _AdminUpdateDialog(
            title: s.tr(force ? 'force_update_title' : 'soft_update_title'),
            body:
                '${s.tr(force ? 'force_update_body' : 'soft_update_body')}$versionLine',
            force: force,
            downloadUrl: result.apkUrl,
            liveVersion: live,
            laterLabel: s.tr('update_later'),
            updateLabel: _downloadLabel(s),
            installLabel: _installLabel(s),
            readyBody: _readyBody(s),
            downloadingLabel: s.tr('update_downloading'),
            failedLabel: s.tr('update_download_failed'),
            resolveSsoUrl: () => AppUpdateService(ref.read(apiClientProvider))
                .mintSelfUpdateUrl(fallback: result.apkUrl),
            onLater: force
                ? null
                : () => AppUpdateService(ref.read(apiClientProvider))
                    .dismissSoft(result.minVersion),
          ),
        ),
      );
    } finally {
      _showing = false;
    }
  }
}

class _AdminUpdateDialog extends StatefulWidget {
  const _AdminUpdateDialog({
    required this.title,
    required this.body,
    required this.force,
    required this.downloadUrl,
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

  final String title;
  final String body;
  final bool force;
  final String? downloadUrl;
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
  State<_AdminUpdateDialog> createState() => _AdminUpdateDialogState();
}

class _AdminUpdateDialogState extends State<_AdminUpdateDialog> {
  bool _busy = false;
  bool _ready = false;
  double _progress = 0;
  String? _error;
  CancelToken? _cancel;
  File? _package;
  final _installer = ApkUpdateInstaller();

  bool get _androidOnlyApkFlow => Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _restoreCache();
  }

  Future<void> _restoreCache() async {
    final url = widget.downloadUrl?.trim() ?? '';
    if (url.isEmpty) return;
    final cached = await _installer.findCached(
      url,
      version: widget.liveVersion,
    );
    if (!mounted || cached == null) return;
    setState(() {
      _package = cached;
      _ready = true;
      _progress = 1;
    });
  }

  @override
  void dispose() {
    _cancel?.cancel('disposed');
    super.dispose();
  }

  Future<void> _startUpdate() async {
    HapticFeedback.mediumImpact();
    if (_ready && _package != null) {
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
          widget.downloadUrl?.trim() ??
          '';
      if (url.isEmpty) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = widget.failedLabel;
        });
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
        _package = file;
        _ready = true;
        _busy = false;
        _progress = 1;
      });
      // Stop at Install so Download → Install is visible.
    } catch (e) {
      if (!mounted) return;
      if (e is DioException && CancelToken.isCancel(e)) return;
      setState(() {
        _busy = false;
        _error = widget.failedLabel;
      });
      final open = url.isNotEmpty ? url : (widget.downloadUrl?.trim() ?? '');
      // Never open gated /download/* in the browser — that shows "Sign in via…".
      final lower = open.toLowerCase();
      final isSso = lower.contains('/dl/') || lower.contains('/go/');
      if (isSso) {
        final uri = Uri.tryParse(open);
        if (uri != null && await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    }
  }

  Future<void> _openInstaller() async {
    final file = _package;
    if (file == null) return;
    try {
      if (_androidOnlyApkFlow) {
        await _installer.install(file);
        if (!mounted) return;
        setState(() {
          _package = null;
          _ready = false;
          _progress = 0;
        });
        return;
      }
      if (Platform.isLinux) {
        await Process.start(
          'xdg-open',
          [file.path],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(
          file.path,
          const <String>[],
          mode: ProcessStartMode.detached,
        );
      }
      if (!mounted) return;
      setState(() {
        _package = null;
        _ready = false;
        _progress = 0;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = widget.failedLabel);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryLabel = _ready ? widget.installLabel : widget.updateLabel;
    return LaniSheetFrame(
      title: widget.title,
      onClose: widget.force
          ? null
          : () {
              LaniMotion.lightHaptic();
              Navigator.pop(context);
            },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_ready ? widget.readyBody : widget.body),
            if (_busy) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: _progress > 0 ? _progress : null,
                color: LaniStaff.primary,
              ),
              const SizedBox(height: 8),
              Text(
                '${widget.downloadingLabel} ${(_progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 12,
                  color: LaniOcean.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: LaniOcean.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 20),
            if (!widget.force && !_busy)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LaniSpringTap(
                  onTap: () async {
                    await widget.onLater?.call();
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      widget.laterLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: LaniStaff.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            LaniPrimaryButton(
              label: primaryLabel,
              onPress: _busy ? null : _startUpdate,
            ),
          ],
        ),
      ),
    );
  }
}
