import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/app_paths.dart';
import 'package:path/path.dart' as p;

/// Shops upgrading from pre-Lani `sana_center` must keep seeing catalog/photos.
void main() {
  test('pre-Lani folder constant is retained for upgrade compat', () {
    expect(AppPaths.currentAppFolder, 'lanicenter_pos');
    expect(AppPaths.preLaniAppFolder, 'sana_center');
    expect(AppPaths.preLaniAppFolder, isNot(AppPaths.currentAppFolder));
  });

  test('resolveImageSync finds basename under legacyImagesDir', () {
    final tmp = Directory.systemTemp.createTempSync('lani_legacy_img_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    final legacyDir = Directory(p.join(tmp.path, 'sana_center', 'product_images'))
      ..createSync(recursive: true);
    final currentDir =
        Directory(p.join(tmp.path, 'lanicenter_pos', 'product_images'))
          ..createSync(recursive: true);

    final photo = File(p.join(legacyDir.path, 'sku-photo.jpg'))
      ..writeAsStringSync('fake');

    expect(
      AppPaths.resolveImageSync(
        'sku-photo.jpg',
        imagesDir: currentDir.path,
        legacyImagesDir: legacyDir.path,
      ),
      photo.path,
    );
  });
}
