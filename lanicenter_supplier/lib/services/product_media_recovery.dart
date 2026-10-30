import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Survives Android process death while the system camera is open.
///
/// When low-memory devices kill the Flutter activity mid-`pickImage`, the user
/// lands on splash/dashboard with no photo. We mark a pending pick + draft, then
/// on next launch call [retrieveLostData] and reopen the product editor.
class ProductMediaRecovery {
  ProductMediaRecovery._();

  static const _pendingKey = 'product_media_pending_v1';
  static const _draftKey = 'product_editor_draft_v1';
  static const _recoveredPathsKey = 'product_media_recovered_paths_v1';

  static final _picker = ImagePicker();

  static Future<void> markPending(Map<String, dynamic> draft) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_pendingKey, true);
    await prefs.setString(_draftKey, jsonEncode(draft));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingKey);
    await prefs.remove(_draftKey);
    await prefs.remove(_recoveredPathsKey);
  }

  static Future<bool> hasPending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_pendingKey) == true;
  }

  static Future<Map<String, dynamic>?> loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Copy picker temp file into app docs so it survives cleanup.
  static Future<File?> persistPickedFile(XFile file) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/product_picks');
      if (!await folder.exists()) await folder.create(recursive: true);
      final ext = () {
        final n = file.name.toLowerCase();
        if (n.endsWith('.png')) return 'png';
        if (n.endsWith('.webp')) return 'webp';
        if (n.endsWith('.mp4')) return 'mp4';
        if (n.endsWith('.mov')) return 'mov';
        if (n.endsWith('.webm')) return 'webm';
        if (n.endsWith('.m4v')) return 'm4v';
        return 'jpg';
      }();
      final dest = File(
        '${folder.path}/pick_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await dest.writeAsBytes(await file.readAsBytes(), flush: true);
      return dest;
    } catch (_) {
      return null;
    }
  }

  static Future<XFile?> pickImage({
    required ImageSource source,
    required Map<String, dynamic> draft,
  }) async {
    await markPending(draft);
    try {
      final file = await _picker.pickImage(
        source: source,
        // Lower res reduces OOM kills when the camera Activity opens.
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (file == null) {
        await clear();
        return null;
      }
      final persisted = await persistPickedFile(file);
      await clear();
      return persisted != null ? XFile(persisted.path) : file;
    } catch (_) {
      // Leave pending flag so cold start can call [consumeRecoveredImages].
      rethrow;
    }
  }

  /// Gallery multi-select. Caps at [limit] (remaining product slots).
  static Future<List<XFile>> pickImages({
    required Map<String, dynamic> draft,
    required int limit,
  }) async {
    if (limit <= 0) return const [];
    await markPending({...draft, 'mediaKind': 'images'});
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        limit: limit,
      );
      if (files.isEmpty) {
        await clear();
        return const [];
      }
      final out = <XFile>[];
      for (final file in files.take(limit)) {
        final persisted = await persistPickedFile(file);
        out.add(persisted != null ? XFile(persisted.path) : file);
      }
      await clear();
      return out;
    } catch (_) {
      rethrow;
    }
  }

  static Future<XFile?> pickVideo({
    required ImageSource source,
    required Map<String, dynamic> draft,
  }) async {
    await markPending({...draft, 'mediaKind': 'video'});
    try {
      final file = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 10),
      );
      if (file == null) {
        await clear();
        return null;
      }
      final persisted = await persistPickedFile(file);
      await clear();
      return persisted != null ? XFile(persisted.path) : file;
    } catch (_) {
      rethrow;
    }
  }

  /// After a cold start: pull any image Android kept for us + our draft marker.
  /// Does **not** clear pending — call [clear] after the editor successfully opens.
  static Future<ProductMediaRecoveryResult?> consumeRecoveredImages() async {
    if (kIsWeb) return null;
    if (!Platform.isAndroid && !Platform.isIOS) return null;

    final pending = await hasPending();
    final draft = await loadDraft();

    final recovered = <XFile>[];
    try {
      final lost = await _picker.retrieveLostData();
      if (!lost.isEmpty) {
        if (lost.file != null) {
          final persisted = await persistPickedFile(lost.file!);
          recovered.add(persisted != null ? XFile(persisted.path) : lost.file!);
        }
        if (lost.files != null) {
          for (final f in lost.files!) {
            final persisted = await persistPickedFile(f);
            recovered.add(persisted != null ? XFile(persisted.path) : f);
          }
        }
      }
    } catch (_) {
      /* plugin may throw if nothing lost */
    }

    if (!pending && recovered.isEmpty) return null;

    return ProductMediaRecoveryResult(
      draft: draft ?? const {},
      files: recovered,
      isVideo: (draft?['mediaKind']?.toString() == 'video'),
    );
  }
}

class ProductMediaRecoveryResult {
  const ProductMediaRecoveryResult({
    required this.draft,
    required this.files,
    this.isVideo = false,
  });

  final Map<String, dynamic> draft;
  final List<XFile> files;
  final bool isVideo;
}
