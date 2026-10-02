import 'package:dio/dio.dart';
import 'package:lanicenter/core/io_compat.dart';

/// Web stub — APK install is Android-only; keeps ForceUpdateGate compiling.
class ApkUpdateInstaller {
  ApkUpdateInstaller([Dio? dio]);

  Future<File?> findCached(String url, {String? version}) async => null;

  Future<File> download(
    String url, {
    String? version,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) {
    throw UnsupportedError('APK download is Android-only');
  }

  Future<void> install(File file) async {}

  Future<bool> canSelfInstallApk() async => false;

  Future<void> purgeCachedInstallers() async {}

  Future<File> downloadAndInstall(
    String url, {
    String? version,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) {
    throw UnsupportedError('APK install is Android-only');
  }
}
