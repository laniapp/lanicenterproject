import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/io_compat.dart';
import 'package:lani_design/lani_design.dart';

/// Buyer APK updates — fast parallel download + durable cache for re-install.
class ApkUpdateInstaller {
  ApkUpdateInstaller([Dio? dio])
      : _manager = LaniApkDownloadManager(
          dio: dio,
          fileName: 'lani-buyer-update.apk',
          parallelChunks: 6,
        );

  final LaniApkDownloadManager _manager;
  static const _installChannel = MethodChannel('lanicenter/apk_install');

  Future<File?> findCached(String url, {String? version}) =>
      _manager.findCached(url: url, version: version);

  /// False when this install cannot sideload APKs (missing manifest permission).
  Future<bool> canSelfInstallApk() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final allowed =
          await _installChannel.invokeMethod<bool>('canRequestPackageInstalls');
      // null / missing channel → assume true and let OpenFilex try.
      if (allowed == null) return true;
      return allowed;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  Future<File> download(
    String url, {
    String? version,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) {
    return _manager.download(
      url,
      version: version,
      cancelToken: cancelToken,
      onProgress: onProgress,
      headers: const {
        'X-Client': 'lanicenter-flutter',
      },
    );
  }

  /// Ensures "Install unknown apps" is allowed, then opens the system installer.
  Future<void> install(File file) async {
    if (!kIsWeb && Platform.isAndroid) {
      await _ensureCanInstallPackages();
    }
    await _manager.install(file);
  }

  Future<void> _ensureCanInstallPackages() async {
    try {
      final allowed =
          await _installChannel.invokeMethod<bool>('canRequestPackageInstalls');
      if (allowed == true) return;
      await _installChannel.invokeMethod<void>('openUnknownSourcesSettings');
      // Give the user a moment on the system screen, then re-check once.
      await Future<void>.delayed(const Duration(seconds: 1));
      final again =
          await _installChannel.invokeMethod<bool>('canRequestPackageInstalls');
      if (again == true) return;
      throw StateError('Install unknown apps permission required');
    } on MissingPluginException {
      // Older builds without the channel — OpenFilex may still work if
      // REQUEST_INSTALL_PACKAGES is present and already granted.
    } on PlatformException {
      // Fall through to OpenFilex; it will surface permissionDenied.
    }
  }

  Future<void> purgeCachedInstallers() => _manager.purgeCachedInstallers();

  Future<File> downloadAndInstall(
    String url, {
    String? version,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final file = await download(
      url,
      version: version,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    await install(file);
    return file;
  }
}
