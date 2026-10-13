import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../helpers/app_paths.dart';

/// Resolves portable product image refs (basename or absolute) for display.
class ProductImage extends StatefulWidget {
  final String? storedPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;

  const ProductImage({
    super.key,
    required this.storedPath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  @override
  State<ProductImage> createState() => _ProductImageState();
}

class _ProductImageState extends State<ProductImage> {
  static String? _cachedImagesDir;
  static String? _cachedLegacyDir;

  String? _resolved;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant ProductImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storedPath != widget.storedPath) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    _cachedImagesDir ??= await AppPaths.productImagesDir();
    if (_cachedLegacyDir == null) {
      try {
        if (Platform.isWindows) {
          final appData = Platform.environment['APPDATA'];
          if (appData != null && appData.isNotEmpty) {
            _cachedLegacyDir =
                p.join(appData, AppPaths.preLaniAppFolder, 'product_images');
          }
        }
        if (_cachedLegacyDir == null) {
          final docs = await getApplicationDocumentsDirectory();
          _cachedLegacyDir =
              p.join(docs.path, AppPaths.preLaniAppFolder, 'product_images');
        }
      } catch (_) {}
    }
    final path = AppPaths.resolveImageSync(
      widget.storedPath,
      imagesDir: _cachedImagesDir,
      legacyImagesDir: _cachedLegacyDir,
    );
    if (!mounted) return;
    setState(() => _resolved = path);
  }

  @override
  Widget build(BuildContext context) {
    final path = _resolved;
    final fallback = widget.placeholder ??
        Icon(Icons.broken_image_outlined, size: (widget.width ?? 40) * 0.45);

    if (path == null || !File(path).existsSync()) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: Center(child: fallback),
      );
    }

    return Image.file(
      File(path),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (_, __, ___) => SizedBox(
        width: widget.width,
        height: widget.height,
        child: Center(child: fallback),
      ),
    );
  }
}
