import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Materialize [PlatformFile] to a real filesystem path on phone and PC.
///
/// Android SAF often returns bytes without a stable path; Windows usually has
/// [PlatformFile.path]. Callers should pass `withData: true` to [FilePicker].
class PickedFileHelper {
  PickedFileHelper._();

  /// Returns an absolute path the app can read, or null if neither path nor bytes.
  static Future<String?> materialize(PlatformFile file) async {
    final existing = file.path;
    if (existing != null && existing.isNotEmpty) {
      final f = File(existing);
      if (await f.exists()) return existing;
    }

    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return null;

    return writeTempBytes(bytes, fileName: file.name);
  }

  /// Write [bytes] into a temp file and return its path.
  static Future<String> writeTempBytes(
    Uint8List bytes, {
    String? fileName,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeName = (fileName == null || fileName.trim().isEmpty)
        ? 'picked.bin'
        : p.basename(fileName);
    final path = p.join(
      dir.path,
      'lani_pick_${const Uuid().v4().replaceAll('-', '')}_$safeName',
    );
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  /// Convenience: pick files and materialize each to a readable path.
  static Future<List<String>> pickAndMaterialize({
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool allowMultiple = false,
    String? dialogTitle,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: type,
      allowedExtensions: allowedExtensions,
      allowMultiple: allowMultiple,
      dialogTitle: dialogTitle,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return const [];

    final paths = <String>[];
    for (final file in result.files) {
      final path = await materialize(file);
      if (path != null) paths.add(path);
    }
    return paths;
  }
}
