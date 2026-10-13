import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/backup_package_helper.dart';
import 'package:lani_pos/helpers/google_drive_helper.dart';
import 'package:lani_pos/helpers/platform_capabilities.dart';
import 'package:lani_pos/helpers/restore_products_helper.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// E7 offline proof: Drive Bridge zip publish → peer safe-merge import.
///
/// Does **not** require Google OAuth. Builds real
/// `Lani_POS_Bridge_phone.zip` / `_pc.zip` via [BackupPackageHelper],
/// unpacks the peer zip with [BackupPackageHelper.applyCloudPackage],
/// and merges through [RestoreProductsHelper.importProductsFromBackup].
///
/// Physical Drive OAuth + two-device UI remain for Definition of Done.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory workRoot;
  late Directory phoneRoot;
  late Directory pcRoot;
  late Directory importerImages;
  late Directory importerBrand;
  late String artifactDir;

  setUp(() async {
    workRoot = await Directory.systemTemp.createTemp('e7_bridge_');
    phoneRoot = Directory(p.join(workRoot.path, 'phone'))..createSync(recursive: true);
    pcRoot = Directory(p.join(workRoot.path, 'pc'))..createSync(recursive: true);
    importerImages =
        Directory(p.join(workRoot.path, 'importer', 'product_images'))
          ..createSync(recursive: true);
    importerBrand =
        Directory(p.join(workRoot.path, 'importer', 'brand'))
          ..createSync(recursive: true);
    artifactDir = Platform.environment['E7_ARTIFACT_DIR'] ??
        '/opt/cursor/artifacts';
    Directory(artifactDir).createSync(recursive: true);
  });

  tearDown(() async {
    try {
      if (workRoot.existsSync()) {
        await workRoot.delete(recursive: true);
      }
    } catch (_) {}
  });

  test('E7 preferPeerBridge orders peer zip first (no OAuth)', () {
    final preferPeer = GoogleDriveHelper.bridgeDownloadNamePriority(
      preferPeerBridge: true,
    );
    expect(preferPeer.first, GoogleDriveHelper.peerBridgeFileName);
    expect(preferPeer.contains(GoogleDriveHelper.deviceBridgeFileName), isTrue);
    expect(
      preferPeer.indexOf(GoogleDriveHelper.peerBridgeFileName),
      lessThan(preferPeer.indexOf(GoogleDriveHelper.deviceBridgeFileName)),
    );

    final preferDevice = GoogleDriveHelper.bridgeDownloadNamePriority(
      preferPeerBridge: false,
    );
    expect(preferDevice.first, GoogleDriveHelper.deviceBridgeFileName);
    expect(
      preferDevice.indexOf(GoogleDriveHelper.deviceBridgeFileName),
      lessThan(preferDevice.indexOf(GoogleDriveHelper.peerBridgeFileName)),
    );

    // On Linux/desktop agent, peer zip is the phone bridge.
    if (!PosPlatform.isMobile) {
      expect(GoogleDriveHelper.peerBridgeFileName, 'Lani_POS_Bridge_phone.zip');
      expect(GoogleDriveHelper.deviceBridgeFileName, 'Lani_POS_Bridge_pc.zip');
    }
  });

  test(
    'E7 safe-merge: phone bridge zip → PC import keeps sales, merges catalog/photos/brand',
    () async {
      // --- Seed phone (publisher): new SKU + updated shared SKU + photo + brand ---
      final phoneImages = Directory(p.join(phoneRoot.path, 'product_images'))
        ..createSync(recursive: true);
      final phoneBrand = Directory(p.join(phoneRoot.path, 'brand'))
        ..createSync(recursive: true);
      final phonePhoto = File(p.join(phoneImages.path, 'phone_sku_photo.png'));
      await phonePhoto.writeAsBytes(_tinyPng());
      final phoneLogo = File(p.join(phoneBrand.path, 'custom_logo.png'));
      await phoneLogo.writeAsBytes(_tinyPng());

      final phoneDbPath = p.join(phoneRoot.path, 'lanicenter_pos.db');
      await _seedPhoneDb(phoneDbPath);

      // Phone also has its own sale that must NOT wipe PC sales on import.
      // (Import never touches sale_* tables — assert after merge.)

      final phoneZipPath =
          p.join(artifactDir, GoogleDriveHelper.phoneBridgeFileName);
      final phoneZip = await BackupPackageHelper.createPackageFromPaths(
        dbPath: phoneDbPath,
        imagesDir: phoneImages.path,
        brandDir: phoneBrand.path,
        outputZipPath: phoneZipPath,
      );
      expect(await phoneZip.exists(), isTrue);

      // --- Seed PC (importer): existing sale + older shared SKU + local-only SKU ---
      final pcDbPath = p.join(pcRoot.path, 'lanicenter_pos.db');
      const pcSaleId = 'sale-pc-keep-e7';
      await _seedPcDb(pcDbPath, saleId: pcSaleId);

      final pcImages = Directory(p.join(pcRoot.path, 'product_images'))
        ..createSync(recursive: true);
      final pcBrand = Directory(p.join(pcRoot.path, 'brand'))
        ..createSync(recursive: true);
      await File(p.join(pcImages.path, 'pc_old_photo.png'))
          .writeAsBytes(_tinyPng());
      await File(p.join(pcBrand.path, 'custom_logo.png'))
          .writeAsBytes(Uint8List.fromList([1, 2, 3, 4])); // distinct bytes

      final pcZipPath = p.join(artifactDir, GoogleDriveHelper.pcBridgeFileName);
      final pcZip = await BackupPackageHelper.createPackageFromPaths(
        dbPath: pcDbPath,
        imagesDir: pcImages.path,
        brandDir: pcBrand.path,
        outputZipPath: pcZipPath,
      );
      expect(await pcZip.exists(), isTrue);

      // Zip layout contract (publish side).
      _expectBridgeZipLayout(phoneZip);
      _expectBridgeZipLayout(pcZip);

      // --- Peer import path (desktop looks for phone zip first) ---
      expect(
        GoogleDriveHelper.bridgeDownloadNamePriority(preferPeerBridge: true)
            .first,
        GoogleDriveHelper.phoneBridgeFileName,
      );

      final importDbPath = p.join(workRoot.path, 'peer_import.db');
      final unpacked = await BackupPackageHelper.applyCloudPackage(
        downloadedPath: phoneZip.path,
        dbDestPath: importDbPath,
        closeLiveDatabase: false,
        productImagesDestDir: importerImages.path,
        brandDestDir: importerBrand.path,
      );
      expect(unpacked, isTrue);
      expect(File(importDbPath).existsSync(), isTrue);

      // Photos + brand from peer zip land on importer.
      expect(
        File(p.join(importerImages.path, 'phone_sku_photo.png')).existsSync(),
        isTrue,
      );
      final importedLogo =
          File(p.join(importerBrand.path, 'custom_logo.png'));
      expect(importedLogo.existsSync(), isTrue);
      expect(await importedLogo.readAsBytes(), _tinyPng());

      // Open PC live DB and run the real safe-merge entry point.
      final pcDb = await databaseFactoryFfi.openDatabase(
        pcDbPath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      addTearDown(() async {
        if (pcDb.isOpen) await pcDb.close();
      });

      final salesBefore = await pcDb.query(
        'sale_invoices',
        where: 'id = ?',
        whereArgs: [pcSaleId],
      );
      expect(salesBefore, hasLength(1));
      final saleTotalBefore = salesBefore.first['totalAmount'];

      final summary = await RestoreProductsHelper.importProductsFromBackup(
        dbPath: importDbPath,
        intoDatabase: pcDb,
      );

      expect(summary['added'], greaterThanOrEqualTo(1));
      expect(summary['updated'], greaterThanOrEqualTo(1));

      // Sales kept — never replaced by phone ledger.
      final salesAfter = await pcDb.query(
        'sale_invoices',
        where: 'id = ?',
        whereArgs: [pcSaleId],
      );
      expect(salesAfter, hasLength(1));
      expect(salesAfter.first['totalAmount'], saleTotalBefore);

      final phoneOnlySales = await pcDb.query(
        'sale_invoices',
        where: 'id = ?',
        whereArgs: ['sale-phone-only-e7'],
      );
      expect(phoneOnlySales, isEmpty, reason: 'safe merge must not import sales');

      // New phone SKU added.
      final added = await pcDb.query(
        'products',
        where: 'barcode = ?',
        whereArgs: ['E7-PHONE-NEW'],
      );
      expect(added, hasLength(1));
      expect(added.first['name'], 'Phone New Widget');
      expect(added.first['imagePath'], 'phone_sku_photo.png');

      // Shared SKU catalog fields updated from peer; local id preserved.
      final shared = await pcDb.query(
        'products',
        where: 'barcode = ?',
        whereArgs: ['E7-SHARED'],
      );
      expect(shared, hasLength(1));
      expect(shared.first['id'], 'prod-pc-shared');
      expect(shared.first['name'], 'Shared Widget (phone edit)');
      expect(shared.first['price'], 42.5);
      expect(shared.first['imagePath'], 'phone_sku_photo.png');

      // PC-only SKU still present.
      final localOnly = await pcDb.query(
        'products',
        where: 'barcode = ?',
        whereArgs: ['E7-PC-ONLY'],
      );
      expect(localOnly, hasLength(1));

      final evidence = <String, Object?>{
        'scenario': 'E7 Drive Bridge peer import (offline, no OAuth)',
        'phoneZip': phoneZip.path,
        'pcZip': pcZip.path,
        'preferPeerFirst': GoogleDriveHelper.bridgeDownloadNamePriority(
          preferPeerBridge: true,
        ).first,
        'summary': summary,
        'pcSaleKept': pcSaleId,
        'saleTotal': saleTotalBefore,
        'photoInstalled':
            File(p.join(importerImages.path, 'phone_sku_photo.png'))
                .existsSync(),
        'brandInstalled': importedLogo.existsSync(),
        'addedBarcode': 'E7-PHONE-NEW',
        'updatedBarcode': 'E7-SHARED',
        'proofLevel':
            'LOCAL MERGE PATH PROVEN — physical Drive OAuth + two-device UI NOT RUN',
      };
      final evidenceFile = File(
        p.join(artifactDir, 'pos_e7_bridge_merge.json'),
      );
      await evidenceFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(evidence),
      );
      // ignore: avoid_print
      print('E7 merge PASS → ${evidenceFile.path}');
    },
  );
}

void _expectBridgeZipLayout(File zip) {
  final archive = ZipDecoder().decodeBytes(zip.readAsBytesSync());
  final names = archive.map((e) => e.name.replaceAll('\\', '/')).toList();
  expect(
    names.any(
      (n) =>
          n == BackupPackageHelper.dbEntryName ||
          n.endsWith('/${BackupPackageHelper.dbEntryName}') ||
          n.endsWith('.db'),
    ),
    isTrue,
    reason: 'zip must include database',
  );
  expect(
    names.any((n) => n.contains(BackupPackageHelper.imagesFolderInZip)),
    isTrue,
    reason: 'zip must include product_images',
  );
  expect(
    names.any((n) => n.contains(BackupPackageHelper.brandFolderInZip)),
    isTrue,
    reason: 'zip must include brand',
  );
}

Future<void> _seedPhoneDb(String path) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) async {
        await _createMinimalSchema(db);
      },
    ),
  );
  try {
    await db.insert('products', {
      'id': 'prod-phone-new',
      'barcode': 'E7-PHONE-NEW',
      'name': 'Phone New Widget',
      'stock': 10,
      'price': 15.0,
      'imagePath': 'phone_sku_photo.png',
      'imagesJson': 'phone_sku_photo.png',
    });
    await db.insert('products', {
      'id': 'prod-phone-shared',
      'barcode': 'E7-SHARED',
      'name': 'Shared Widget (phone edit)',
      'stock': 7,
      'price': 42.5,
      'imagePath': 'phone_sku_photo.png',
      'imagesJson': 'phone_sku_photo.png',
    });
    await db.insert('sale_invoices', {
      'id': 'sale-phone-only-e7',
      'paymentMethod': 'cash',
      'totalAmount': 99.0,
      'date': DateTime.now().toIso8601String(),
      'userId': 'phone-user',
      'status': 'completed',
    });
  } finally {
    await db.close();
  }
}

Future<void> _seedPcDb(String path, {required String saleId}) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) async {
        await _createMinimalSchema(db);
      },
    ),
  );
  try {
    await db.insert('products', {
      'id': 'prod-pc-shared',
      'barcode': 'E7-SHARED',
      'name': 'Shared Widget (pc old)',
      'stock': 3,
      'price': 10.0,
      'imagePath': 'pc_old_photo.png',
      'imagesJson': 'pc_old_photo.png',
    });
    await db.insert('products', {
      'id': 'prod-pc-only',
      'barcode': 'E7-PC-ONLY',
      'name': 'PC Only Item',
      'stock': 2,
      'price': 5.0,
    });
    await db.insert('sale_invoices', {
      'id': saleId,
      'paymentMethod': 'cash',
      'totalAmount': 55.0,
      'date': DateTime.now().toIso8601String(),
      'userId': 'pc-user',
      'status': 'completed',
    });
    await db.insert('sale_invoice_items', {
      'invoiceId': saleId,
      'productId': 'prod-pc-shared',
      'productName': 'Shared Widget (pc old)',
      'quantity': 1,
      'purchasePrice': 4.0,
      'salePrice': 10.0,
    });
  } finally {
    await db.close();
  }
}

Future<void> _createMinimalSchema(Database db) async {
  await db.execute('''
    CREATE TABLE products (
      id TEXT PRIMARY KEY,
      barcode TEXT UNIQUE,
      name TEXT,
      categoryId TEXT,
      categoryName TEXT,
      summary TEXT,
      size TEXT,
      stock INTEGER DEFAULT 0,
      currentWac REAL DEFAULT 0.0,
      price REAL DEFAULT 0.0,
      wholesalePrice REAL DEFAULT 0.0,
      wholesalerPrice REAL DEFAULT 0.0,
      imagePath TEXT,
      imagesJson TEXT,
      lowStockThreshold INTEGER DEFAULT 5,
      unitsPerPack INTEGER DEFAULT 1,
      trackLots INTEGER DEFAULT 0,
      reorderPoint INTEGER,
      reorderQty INTEGER
    )
  ''');
  await db.execute('''
    CREATE TABLE sale_invoices (
      id TEXT PRIMARY KEY,
      customerId TEXT,
      customerName TEXT,
      paymentMethod TEXT,
      totalAmount REAL,
      totalAmountUsd REAL DEFAULT 0.0,
      totalAmountIqd REAL DEFAULT 0.0,
      discount REAL DEFAULT 0.0,
      discountUsd REAL DEFAULT 0.0,
      discountIqd REAL DEFAULT 0.0,
      amountPaid REAL,
      amountPaidUsd REAL DEFAULT 0.0,
      amountPaidIqd REAL DEFAULT 0.0,
      changeDue REAL,
      changeDueUsd REAL DEFAULT 0.0,
      changeDueIqd REAL DEFAULT 0.0,
      date TEXT,
      userId TEXT,
      status TEXT,
      accountantNotes TEXT
    )
  ''');
  await db.execute('''
    CREATE TABLE sale_invoice_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoiceId TEXT,
      productId TEXT,
      productName TEXT,
      quantity INTEGER,
      purchasePrice REAL,
      purchasePriceUsd REAL DEFAULT 0.0,
      purchasePriceIqd REAL DEFAULT 0.0,
      salePrice REAL,
      salePriceUsd REAL DEFAULT 0.0,
      salePriceIqd REAL DEFAULT 0.0,
      wacAtSale REAL DEFAULT 0.0,
      selectedImagePath TEXT,
      FOREIGN KEY (invoiceId) REFERENCES sale_invoices (id) ON DELETE CASCADE
    )
  ''');
}

/// Minimal valid 1×1 PNG.
Uint8List _tinyPng() {
  return Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  ));
}
