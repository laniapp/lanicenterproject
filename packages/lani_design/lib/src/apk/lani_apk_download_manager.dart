import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Parallel + resumable installer downloader (APK / Setup.exe / .deb).
/// Cached installers are wiped after install (and on [purgeCachedInstallers]).
class LaniApkDownloadManager {
  LaniApkDownloadManager({
    Dio? dio,
    this.fileName = 'lani-update.apk',
    this.parallelChunks = 6,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                receiveTimeout: const Duration(minutes: 30),
                sendTimeout: const Duration(seconds: 30),
                followRedirects: true,
                maxRedirects: 5,
                responseType: ResponseType.bytes,
                headers: {
                  'Accept': 'application/vnd.android.package-archive,*/*',
                  'Accept-Encoding': 'identity',
                },
              ),
            );

  final Dio _dio;
  final String fileName;
  final int parallelChunks;

  static const _metaSuffix = '.meta.json';
  static const _minParallelBytes = 512 * 1024;

  /// True when this process can download + store an installer locally.
  static bool get supportsLocalDownload =>
      !kIsWeb &&
      (Platform.isAndroid || Platform.isWindows || Platform.isLinux);

  static String fileNameForUrl(String url, {required String fallback}) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    if (path.endsWith('.exe')) {
      return fallback.replaceAll(RegExp(r'\.[^.]+$'), '.exe');
    }
    if (path.endsWith('.deb')) {
      return fallback.replaceAll(RegExp(r'\.[^.]+$'), '.deb');
    }
    if (path.endsWith('.apk') || path.contains('/download/apk') || path.contains('/download/android')) {
      return fallback.replaceAll(RegExp(r'\.[^.]+$'), '.apk');
    }
    if (path.contains('/download/windows')) {
      return fallback.replaceAll(RegExp(r'\.[^.]+$'), '.exe');
    }
    if (path.contains('/download/linux')) {
      return fallback.replaceAll(RegExp(r'\.[^.]+$'), '.deb');
    }
    return fallback;
  }

  Future<Directory> _cacheDir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/apk_updates');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> cacheFile([String? name]) async {
    final dir = await _cacheDir();
    return File('${dir.path}/${name ?? fileName}');
  }

  Future<File> _metaFile([String? name]) async {
    final dir = await _cacheDir();
    return File('${dir.path}/${name ?? fileName}$_metaSuffix');
  }

  /// Returns a complete local installer for [url] if previously downloaded.
  /// When [version] is set, cache must match that published version so a new
  /// release never skips download behind a stale "Install APK" button.
  Future<File?> findCached({
    required String url,
    String? version,
    Map<String, String>? headers,
  }) async {
    if (!supportsLocalDownload) return null;
    final name = fileNameForUrl(url, fallback: fileName);
    final file = await cacheFile(name);
    if (!await file.exists()) return null;
    final meta = await _readMeta(name);
    if (meta == null) return null;
    if (meta['url'] != url) return null;
    final want = (version ?? '').trim();
    if (want.isNotEmpty) {
      final have = '${meta['version'] ?? ''}'.trim();
      if (have != want) return null;
    }
    final expected = meta['length'];
    if (expected is int && expected > 0) {
      if (await file.length() != expected) return null;
    }
    return file;
  }

  Future<Map<String, dynamic>?> _readMeta([String? name]) async {
    try {
      final f = await _metaFile(name);
      if (!await f.exists()) return null;
      final raw = jsonDecode(await f.readAsString());
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
    } catch (_) {}
    return null;
  }

  Future<void> _writeMeta({
    required String name,
    required String url,
    required int length,
    String? version,
    String? etag,
  }) async {
    final f = await _metaFile(name);
    await f.writeAsString(
      jsonEncode({
        'url': url,
        'length': length,
        if (version != null && version.trim().isNotEmpty) 'version': version.trim(),
        if (etag != null && etag.isNotEmpty) 'etag': etag,
        'savedAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );
  }

  Future<_Probe> _probe(
    String url, {
    Map<String, String>? headers,
    CancelToken? cancelToken,
  }) async {
    final opts = Options(
      headers: {
        ...?headers,
        'Accept-Encoding': 'identity',
      },
      validateStatus: (s) => s != null && s >= 200 && s < 500,
      followRedirects: true,
    );

    try {
      final head = await _dio.head(url, options: opts, cancelToken: cancelToken);
      if (head.statusCode != null &&
          head.statusCode! >= 200 &&
          head.statusCode! < 400) {
        return _probeFromHeaders(head.headers);
      }
    } catch (_) {
      /* fall through to range probe */
    }

    try {
      final probe = await _dio.get<List<int>>(
        url,
        options: opts.copyWith(
          headers: {
            ...?headers,
            'Range': 'bytes=0-0',
            'Accept-Encoding': 'identity',
          },
          responseType: ResponseType.bytes,
        ),
        cancelToken: cancelToken,
      );
      return _probeFromHeaders(probe.headers, status: probe.statusCode);
    } catch (_) {
      return const _Probe(length: 0, acceptRanges: false);
    }
  }

  _Probe _probeFromHeaders(Headers headers, {int? status}) {
    final etag = headers.value('etag');
    final accept =
        (headers.value('accept-ranges') ?? '').toLowerCase().contains('bytes');
    var length = int.tryParse(headers.value('content-length') ?? '') ?? 0;
    final cr = headers.value('content-range');
    if (cr != null) {
      final slash = cr.split('/');
      if (slash.length == 2) {
        length = int.tryParse(slash.last.trim()) ?? length;
      }
    }
    final rangesOk = accept || status == 206 || (cr != null && cr.isNotEmpty);
    final grant = headers.value('x-lani-install-grant');
    if (grant != null && grant.isNotEmpty) {
      unawaited(_saveInstallGrant(grant));
    }
    return _Probe(length: length, acceptRanges: rangesOk, etag: etag);
  }

  Future<void> _saveInstallGrant(String grant) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/lani-install-grant.txt');
      await file.writeAsString(grant, flush: true);
    } catch (_) {}
  }

  /// Downloads [url] into app support storage (parallel chunks when possible).
  /// Reuses an existing complete file for the same URL (+ [version] when set).
  Future<File> download(
    String url, {
    String? version,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!supportsLocalDownload) {
      throw StateError('Installer download is not supported on this platform');
    }

    final name = fileNameForUrl(url, fallback: fileName);
    final cached = await findCached(
      url: url,
      version: version,
      headers: headers,
    );
    if (cached != null) {
      onProgress?.call(1);
      return cached;
    }

    final probe = await _probe(url, headers: headers, cancelToken: cancelToken);
    final out = await cacheFile(name);
    final part = File('${out.path}.part');

    if (probe.acceptRanges &&
        probe.length >= _minParallelBytes &&
        parallelChunks > 1) {
      await _downloadParallel(
        url: url,
        out: out,
        part: part,
        total: probe.length,
        headers: headers,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } else {
      await _downloadSingle(
        url: url,
        out: out,
        part: part,
        knownLength: probe.length,
        headers: headers,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    }

    final finalLen = await out.length();
    if (finalLen <= 0) {
      throw StateError('Downloaded installer is empty');
    }
    if (probe.length > 0 && finalLen != probe.length) {
      // Some proxies omit accurate length; keep file if non-empty.
      if (finalLen < probe.length * 0.95) {
        throw StateError(
          'Downloaded installer incomplete ($finalLen / ${probe.length})',
        );
      }
    }
    await _writeMeta(
      name: name,
      url: url,
      length: finalLen,
      version: version,
      etag: probe.etag,
    );
    onProgress?.call(1);
    return out;
  }

  Future<void> _downloadSingle({
    required String url,
    required File out,
    required File part,
    required int knownLength,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    var start = 0;
    if (await part.exists()) {
      start = await part.length();
      if (knownLength > 0 && start >= knownLength) {
        if (await out.exists()) {
          try {
            await out.delete();
          } catch (_) {}
        }
        await part.rename(out.path);
        return;
      }
    } else if (await out.exists()) {
      try {
        await out.delete();
      } catch (_) {}
    }

    final resumeChunk = File('${part.path}.resume');
    final writePath = start > 0 ? resumeChunk.path : part.path;
    if (start > 0 && await resumeChunk.exists()) {
      try {
        await resumeChunk.delete();
      } catch (_) {}
    }

    await _dio.download(
      url,
      writePath,
      cancelToken: cancelToken,
      deleteOnError: false,
      options: Options(
        responseType: ResponseType.bytes,
        followRedirects: true,
        validateStatus: (s) =>
            s != null && (s == 200 || s == 206 || (s >= 200 && s < 400)),
        headers: {
          ...?headers,
          'Accept-Encoding': 'identity',
          if (start > 0) 'Range': 'bytes=$start-',
        },
      ),
      onReceiveProgress: (received, total) {
        final abs = start + received;
        final denom = knownLength > 0
            ? knownLength
            : (total > 0 ? start + total : 0);
        if (denom <= 0) return;
        onProgress?.call((abs / denom).clamp(0.0, 1.0));
      },
    );

    if (start > 0) {
      final raf = await part.open(mode: FileMode.append);
      try {
        await for (final chunk in resumeChunk.openRead()) {
          await raf.writeFrom(chunk);
        }
      } finally {
        await raf.close();
      }
      try {
        await resumeChunk.delete();
      } catch (_) {}
    }

    if (await out.exists()) {
      try {
        await out.delete();
      } catch (_) {}
    }
    await part.rename(out.path);
  }

  Future<void> _downloadParallel({
    required String url,
    required File out,
    required File part,
    required int total,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final chunks = math.min(parallelChunks, 8);
    final size = (total / chunks).ceil();
    final received = List<int>.filled(chunks, 0);
    final temps = <File>[];

    void emit() {
      final sum = received.fold<int>(0, (a, b) => a + b);
      onProgress?.call((sum / total).clamp(0.0, 1.0));
    }

    Future<void> one(int i) async {
      final from = i * size;
      if (from >= total) return;
      final to = math.min(total - 1, from + size - 1);
      final tmp = File('${part.path}.$i');
      temps.add(tmp);
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }

      await _dio.download(
        url,
        tmp.path,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (s) => s == 206 || s == 200,
          headers: {
            ...?headers,
            'Accept-Encoding': 'identity',
            'Range': 'bytes=$from-$to',
          },
        ),
        onReceiveProgress: (r, t) {
          received[i] = r;
          emit();
        },
      );
      received[i] = to - from + 1;
      emit();
    }

    try {
      await Future.wait(List.generate(chunks, one));
    } catch (e) {
      // Fall back to single-stream if any chunk fails (proxy without ranges).
      for (final t in temps) {
        try {
          if (await t.exists()) await t.delete();
        } catch (_) {}
      }
      await _downloadSingle(
        url: url,
        out: out,
        part: part,
        knownLength: total,
        headers: headers,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      return;
    }

    final sink = part.openWrite();
    try {
      for (var i = 0; i < chunks; i++) {
        final from = i * size;
        if (from >= total) break;
        final tmp = File('${part.path}.$i');
        await sink.addStream(tmp.openRead());
        try {
          await tmp.delete();
        } catch (_) {}
      }
    } finally {
      await sink.close();
    }

    if (await out.exists()) {
      try {
        await out.delete();
      } catch (_) {}
    }
    await part.rename(out.path);
  }

  /// Opens the system package installer. Caller should ensure
  /// REQUEST_INSTALL_PACKAGES / unknown-sources is granted on Android 8+.
  Future<void> install(File file) async {
    if (kIsWeb || !Platform.isAndroid) {
      throw StateError('APK install is only supported on Android');
    }
    if (!await file.exists()) {
      throw StateError('APK file missing');
    }
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type == ResultType.error ||
        result.type == ResultType.fileNotFound ||
        result.type == ResultType.permissionDenied) {
      throw StateError(result.message);
    }
    // PackageInstaller may still be reading the file — delay longer so OEM
    // installers (Honor/Huawei/Samsung) finish before we wipe the cache.
    unawaited(_deleteInstallerSoon(file, delay: const Duration(minutes: 3)));
  }

  Future<void> _deleteInstallerSoon(
    File file, {
    Duration delay = const Duration(seconds: 45),
  }) async {
    try {
      await Future<void>.delayed(delay);
    } catch (_) {}
    await deleteCachedInstaller(file);
  }

  /// Deletes one installer file plus its meta / part siblings.
  Future<void> deleteCachedInstaller(File file) async {
    final path = file.path;
    for (final p in <String>[
      path,
      '$path$_metaSuffix',
      '$path.part',
      '$path.part.resume',
    ]) {
      try {
        final f = File(p);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    // Parallel chunk temps: foo.apk.part.0 … 
    try {
      final dir = file.parent;
      final base = file.uri.pathSegments.isEmpty
          ? fileName
          : file.uri.pathSegments.last;
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is! File) continue;
          final n = entity.uri.pathSegments.isEmpty
              ? entity.path
              : entity.uri.pathSegments.last;
          if (n.startsWith('$base.part')) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  /// Wipe every cached update installer under app support (`apk_updates/`).
  /// Call on cold start and after a successful update so APKs never linger.
  Future<void> purgeCachedInstallers() async {
    if (!supportsLocalDownload) return;
    try {
      final dir = await _cacheDir();
      if (!await dir.exists()) return;
      await for (final entity in dir.list(recursive: false)) {
        if (entity is! File) continue;
        final n = entity.path.toLowerCase();
        if (n.endsWith('.apk') ||
            n.endsWith('.exe') ||
            n.endsWith('.deb') ||
            n.endsWith(_metaSuffix) ||
            n.contains('.part')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Download (or reuse cache) then open the installer once.
  Future<File> downloadAndInstall(
    String url, {
    String? version,
    Map<String, String>? headers,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final file = await download(
      url,
      version: version,
      headers: headers,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    await install(file);
    return file;
  }
}

/// Grant written when an SSO `/dl` download returns `X-Lani-Install-Grant`.
Future<String?> readLaniInstallGrant() async {
  try {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/lani-install-grant.txt');
    if (!await file.exists()) return null;
    final text = (await file.readAsString()).trim();
    if (text.isEmpty) return null;
    return text;
  } catch (_) {
    return null;
  }
}

class _Probe {
  const _Probe({
    required this.length,
    required this.acceptRanges,
    this.etag,
  });

  final int length;
  final bool acceptRanges;
  final String? etag;
}
