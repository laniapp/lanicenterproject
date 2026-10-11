import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'app_paths.dart';
import 'database_helper.dart';
import 'platform_capabilities.dart';

/// Packs / unpacks DB + product images so phone ↔ PC cloud backup keeps photos.
class BackupPackageHelper {
  BackupPackageHelper._();

  /// Zip entry name for packages.
  static const dbEntryName = 'lanicenter_pos.db';
  static const imagesFolderInZip = 'product_images';
  static const brandFolderInZip = 'brand';

  /// Build a zip: database + product_images + brand (logo) for phone ↔ PC.
  static Future<File> createCloudPackage() async {
    final dbPath = await DatabaseHelper.getDbPath();
    final dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      throw Exception('Database file not found!');
    }

    // Flush WAL so the copied DB is complete.
    try {
      final db = await DatabaseHelper().database;
      await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    } catch (_) {}
    try {
      await DatabaseHelper().closeDatabase();
    } catch (_) {}

    final tempDir = await getTemporaryDirectory();
    final zipPath = p.join(
      tempDir.path,
      'lani_pos_cloud_${DateTime.now().millisecondsSinceEpoch}.zip',
    );
    return createPackageFromPaths(
      dbPath: dbPath,
      imagesDir: await AppPaths.productImagesDir(),
      brandDir: await AppPaths.brandDir(),
      outputZipPath: zipPath,
    );
  }

  /// Build a Drive Bridge zip from explicit paths (tests / offline publish).
  ///
  /// Layout matches [createCloudPackage]: `lanicenter_pos.db`,
  /// `product_images/*`, `brand/*`.
  static Future<File> createPackageFromPaths({
    required String dbPath,
    String? imagesDir,
    String? brandDir,
    String? outputZipPath,
  }) async {
    final dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      throw Exception('Database file not found: $dbPath');
    }

    final zipPath = outputZipPath ??
        p.join(
          Directory.systemTemp.path,
          'lani_pos_bridge_${DateTime.now().millisecondsSinceEpoch}.zip',
        );
    await File(zipPath).parent.create(recursive: true);

    final encoder = ZipFileEncoder();
    encoder.create(zipPath);
    // archive 4.x: addFile/close are async — must await or brand/images can be dropped.
    await encoder.addFile(dbFile, dbEntryName);

    if (imagesDir != null) {
      final images = Directory(imagesDir);
      if (await images.exists()) {
        await for (final entity in images.list(followLinks: false)) {
          if (entity is File) {
            final name = p.basename(entity.path);
            await encoder.addFile(entity, '$imagesFolderInZip/$name');
          }
        }
      }
    }

    if (brandDir != null) {
      final brand = Directory(brandDir);
      if (await brand.exists()) {
        await for (final entity in brand.list(followLinks: false)) {
          if (entity is File) {
            final name = p.basename(entity.path);
            await encoder.addFile(entity, '$brandFolderInZip/$name');
          }
        }
      }
    }
    await encoder.close();
    debugPrint('BackupPackage: created $zipPath');
    return File(zipPath);
  }

  /// Unpack cloud file (.zip or legacy .db) into [dbDestPath] + local images.
  /// Remaps image columns to portable basenames under product_images/.
  /// Set [closeLiveDatabase] false when unpacking to a temp import DB (keeps POS open).
  /// Optional [productImagesDestDir] / [brandDestDir] override AppPaths (tests).
  static Future<bool> applyCloudPackage({
    required String downloadedPath,
    required String dbDestPath,
    bool closeLiveDatabase = true,
    String? productImagesDestDir,
    String? brandDestDir,
  }) async {
    final source = File(downloadedPath);
    if (!await source.exists()) return false;

    final lower = downloadedPath.toLowerCase();
    if (lower.endsWith('.zip')) {
      return _applyZip(
        source,
        dbDestPath,
        closeLiveDatabase: closeLiveDatabase,
        productImagesDestDir: productImagesDestDir,
        brandDestDir: brandDestDir,
      );
    }
    // Legacy: plain database only.
    if (closeLiveDatabase) {
      await DatabaseHelper().closeDatabase();
    }
    await source.copy(dbDestPath);
    await remapImagePathsInDatabase(dbDestPath);
    return true;
  }

  static Future<bool> _applyZip(
    File zipFile,
    String dbDestPath, {
    bool closeLiveDatabase = true,
    String? productImagesDestDir,
    String? brandDestDir,
  }) async {
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    // Prefer system temp so offline/E7 tests need not mock path_provider.
    Directory tempDir;
    try {
      tempDir = await getTemporaryDirectory();
    } catch (_) {
      tempDir = Directory.systemTemp;
    }
    final extractRoot = Directory(
      p.join(tempDir.path, 'lani_pos_restore_${DateTime.now().millisecondsSinceEpoch}'),
    );
    await extractRoot.create(recursive: true);

    File? extractedDb;
    final imagesDest = productImagesDestDir ?? await AppPaths.productImagesDir();
    final brandDest = brandDestDir ?? await AppPaths.brandDir();

    for (final file in archive) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      final data = file.content as List<int>;
      final baseName = p.basename(name);

      final isDbEntry = name == dbEntryName ||
          name.endsWith('/$dbEntryName') ||
          baseName.endsWith('.db');
      if (isDbEntry) {
        extractedDb = File(p.join(extractRoot.path, dbEntryName));
        await extractedDb.writeAsBytes(data);
        continue;
      }

      if (name.contains(imagesFolderInZip)) {
        final base = p.basename(name);
        if (base.isEmpty || base == imagesFolderInZip) continue;
        final out = File(p.join(imagesDest, base));
        await out.parent.create(recursive: true);
        await out.writeAsBytes(data);
        continue;
      }

      if (name.contains(brandFolderInZip)) {
        final base = p.basename(name);
        if (base.isEmpty || base == brandFolderInZip) continue;
        final out = File(p.join(brandDest, base));
        await out.parent.create(recursive: true);
        await out.writeAsBytes(data);
      }
    }

    if (extractedDb == null || !await extractedDb.exists()) {
      debugPrint('BackupPackage: zip missing database');
      return false;
    }

    if (closeLiveDatabase) {
      await DatabaseHelper().closeDatabase();
    }
    await extractedDb.copy(dbDestPath);
    await remapImagePathsInDatabase(dbDestPath);

    try {
      await extractRoot.delete(recursive: true);
    } catch (_) {}
    return true;
  }

  /// Rewrite absolute phone/PC paths → basenames so photos resolve locally.
  static Future<void> remapImagePathsInDatabase(String dbPath) async {
    late final sqflite.Database db;
    if (PosPlatform.isDesktop) {
      sqfliteFfiInit();
      db = await databaseFactoryFfi.openDatabase(dbPath);
    } else {
      db = await sqflite.openDatabase(dbPath);
    }

    try {
      final products = await db.query('products');
      for (final row in products) {
        final id = row['id'];
        final imagePath = _toBasename(row['imagePath']?.toString());
        final imagesJson = _remapPipeList(row['imagesJson']?.toString());
        final values = <String, Object?>{
          if (imagePath != null) 'imagePath': imagePath,
          if (imagesJson != null) 'imagesJson': imagesJson,
        };
        if (values.isEmpty) continue;
        await db.update(
          'products',
          values,
          where: 'id = ?',
          whereArgs: [id],
        );
      }

      try {
        final items = await db.query('sale_invoice_items');
        for (final row in items) {
          final selected = row['selectedImagePath']?.toString();
          final base = _toBasename(selected);
          if (base == null || base == selected) continue;
          await db.update(
            'sale_invoice_items',
            {'selectedImagePath': base},
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
      } catch (_) {}
    } finally {
      await db.close();
    }
  }

  /// Copy image files referenced by a backup DB into local product_images,
  /// and return product rows with remapped basenames (for import-products).
  static Future<List<Map<String, Object?>>> prepareProductRowsFromBackupDb(
    String backupDbPath, {
    String? imagesSourceDir,
  }) async {
    late final sqflite.Database backupDb;
    if (PosPlatform.isDesktop) {
      sqfliteFfiInit();
      backupDb = await databaseFactoryFfi.openDatabase(
        backupDbPath,
        options: OpenDatabaseOptions(readOnly: true),
      );
    } else {
      backupDb = await sqflite.openDatabase(backupDbPath, readOnly: true);
    }

    List<Map<String, Object?>> rows;
    try {
      rows = await backupDb.query('products');
    } finally {
      await backupDb.close();
    }

    final localImages = await AppPaths.productImagesDir();
    final out = <Map<String, Object?>>[];

    for (final row in rows) {
      final data = Map<String, Object?>.from(row);
      final refs = <String>[];
      final json = data['imagesJson']?.toString();
      if (json != null && json.trim().isNotEmpty) {
        refs.addAll(json.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty));
      } else {
        final single = data['imagePath']?.toString();
        if (single != null && single.trim().isNotEmpty) refs.add(single.trim());
      }

      final stored = <String>[];
      for (final ref in refs) {
        final base = p.basename(ref);
        final candidates = <String>[
          if (imagesSourceDir != null) p.join(imagesSourceDir, base),
          if (p.isAbsolute(ref)) ref,
          p.join(localImages, base),
        ];
        for (final c in candidates) {
          final f = File(c);
          if (await f.exists()) {
            final dest = File(p.join(localImages, base));
            if (p.normalize(f.path) != p.normalize(dest.path)) {
              await dest.parent.create(recursive: true);
              await f.copy(dest.path);
            }
            stored.add(base);
            break;
          }
        }
      }

      data['imagePath'] = stored.isEmpty ? null : stored.first;
      data['imagesJson'] = stored.isEmpty ? null : stored.join('|');
      out.add(data);
    }
    return out;
  }

  static String? _toBasename(String? value) {
    if (value == null) return null;
    final t = value.trim();
    if (t.isEmpty) return null;
    return p.basename(t);
  }

  static String? _remapPipeList(String? value) {
    if (value == null) return null;
    final parts = value
        .split('|')
        .map((e) => _toBasename(e))
        .whereType<String>()
        .toList();
    if (parts.isEmpty) return null;
    return parts.join('|');
  }
}
