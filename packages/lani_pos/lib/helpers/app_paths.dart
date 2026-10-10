import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

/// Cross-platform app storage paths (Windows APPDATA vs mobile documents).
class AppPaths {
  AppPaths._();

  /// Current on-disk app folder name for new installs.
  static const currentAppFolder = 'lanicenter_pos';

  /// Pre-Lani folder name — still read so existing shop data is not lost.
  static const preLaniAppFolder = 'sana_center';

  /// Root data folder. Prefer an existing pre-Lani data dir if present,
  /// else write/use [currentAppFolder].
  static Future<String> appRoot() async {
    final legacy = await _legacyAppRoot();
    if (legacy != null && await Directory(legacy).exists()) {
      return legacy;
    }
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return p.join(appData, currentAppFolder);
      }
    }
    final docs = await getApplicationDocumentsDirectory();
    return p.join(docs.path, currentAppFolder);
  }

  static Future<String?> _legacyAppRoot() async {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return p.join(appData, preLaniAppFolder);
      }
    }
    final docs = await getApplicationDocumentsDirectory();
    return p.join(docs.path, preLaniAppFolder);
  }

  /// Ensures and returns `…/<appRoot>/invoices/<subfolder>`.
  static Future<String> invoicesSubfolder(String subfolder) async {
    final folder = p.join(await appRoot(), 'invoices', subfolder);
    final dir = Directory(folder);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return folder;
  }

  /// Shared product photo folder on phone and PC.
  static Future<String> productImagesDir() async {
    final folder = p.join(await appRoot(), 'product_images');
    final dir = Directory(folder);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return folder;
  }

  /// Turn a DB-stored path (basename or absolute) into a local file path.
  static Future<String?> resolveImage(String? stored) async {
    return resolveImageSync(
      stored,
      imagesDir: await productImagesDir(),
      legacyImagesDir: await _legacyProductImagesDir(),
    );
  }

  static Future<String?> _legacyProductImagesDir() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      return p.join(docs.path, preLaniAppFolder, 'product_images');
    } catch (_) {
      return null;
    }
  }

  /// Sync resolve for widgets. Pass [imagesDir] when already known.
  static String? resolveImageSync(
    String? stored, {
    String? imagesDir,
    String? legacyImagesDir,
  }) {
    if (stored == null) return null;
    final value = stored.trim();
    if (value.isEmpty) return null;

    final asFile = File(value);
    if (p.isAbsolute(value) && asFile.existsSync()) return value;

    final base = p.basename(value);
    for (final dir in [imagesDir, legacyImagesDir]) {
      if (dir == null || dir.isEmpty) continue;
      final joined = p.join(dir, base);
      if (File(joined).existsSync()) return joined;
    }
    return null;
  }

  /// Value stored in DB / cart keys: portable basename only.
  static String toStoredImageRef(String pathOrName) => p.basename(pathOrName);

  static Future<void> openFile(String filePath) async {
    if (Platform.isAndroid || Platform.isIOS) {
      await OpenFilex.open(filePath);
      return;
    }
    if (Platform.isWindows) {
      try {
        await Process.run('cmd', ['/c', 'start', '""', filePath], runInShell: true);
      } catch (_) {
        try {
          await Process.run('explorer', [filePath], runInShell: false);
        } catch (_) {}
      }
      return;
    }
    if (Platform.isMacOS) {
      await Process.run('open', [filePath]);
      return;
    }
    if (Platform.isLinux) {
      await Process.run('xdg-open', [filePath]);
    }
  }
}
