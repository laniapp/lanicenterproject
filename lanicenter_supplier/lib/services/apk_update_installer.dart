import 'dart:io';

import 'package:dio/dio.dart';
import 'package:lani_design/lani_design.dart';

class ApkUpdateInstaller {
  ApkUpdateInstaller([Dio? dio])
      : _manager = LaniApkDownloadManager(
          dio: dio,
          fileName: 'lani-supplier-update.apk',
          parallelChunks: 6,
        );

  final LaniApkDownloadManager _manager;

  Future<File?> findCached(
    String url, {
    String? version,
    Map<String, String>? headers,
  }) =>
      _manager.findCached(url: url, version: version, headers: headers);

  Future<File> download(
    String url, {
    String? version,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) {
    return _manager.download(
      url,
      version: version,
      headers: {
        'X-Client': 'lanicenter-supplier-flutter',
        ...?headers,
      },
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  Future<void> install(File file) => _manager.install(file);

  Future<void> purgeCachedInstallers() => _manager.purgeCachedInstallers();

  Future<File> downloadAndInstall(
    String url, {
    String? version,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) {
    return _manager.downloadAndInstall(
      url,
      version: version,
      headers: {
        'X-Client': 'lanicenter-supplier-flutter',
        ...?headers,
      },
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }
}
