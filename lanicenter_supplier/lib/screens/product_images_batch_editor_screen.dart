import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/screens/product_image_editor_screen.dart';
import 'package:lanicenter_supplier/services/product_image_decode.dart';

/// Review / edit multiple product photos before attaching them to the item.
///
/// Large preview of the active photo + clickable thumbnails. Per-photo:
/// crop/adjust (full editor), rotate 90°, remove. Confirm returns remaining
/// JPEG bytes in order.
Future<List<Uint8List>?> openProductImagesBatchEditor(
  BuildContext context, {
  required List<Uint8List> images,
  required AppStrings strings,
  ProductImageBgRemover? removeBackground,
}) async {
  if (images.isEmpty) return null;

  final prepared = <Uint8List>[];
  for (final raw in images) {
    try {
      prepared.add(await ProductImageDecode.prepareForEditor(raw));
    } catch (_) {
      // Skip undecodable frames; keep going with the rest.
    }
  }
  if (prepared.isEmpty) {
    if (context.mounted) {
      showLaniErrorToast(
        context,
        strings.tr('image_editor_decode_failed'),
      );
    }
    return null;
  }
  if (!context.mounted) return null;

  return laniNavigatorPush<List<Uint8List>>(
    context,
    rootNavigator: true,
    fullscreenDialog: true,
    page: ProductImagesBatchEditorScreen(
      initialImages: prepared,
      strings: strings,
      removeBackground: removeBackground,
    ),
  );
}

class ProductImagesBatchEditorScreen extends StatefulWidget {
  const ProductImagesBatchEditorScreen({
    super.key,
    required this.initialImages,
    required this.strings,
    this.removeBackground,
  });

  final List<Uint8List> initialImages;
  final AppStrings strings;
  final ProductImageBgRemover? removeBackground;

  @override
  State<ProductImagesBatchEditorScreen> createState() =>
      _ProductImagesBatchEditorScreenState();
}

class _ProductImagesBatchEditorScreenState
    extends State<ProductImagesBatchEditorScreen> {
  final List<Uint8List> _images = [];
  int _active = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _images.addAll(widget.initialImages);
    if (_active >= _images.length) _active = 0;
  }

  void _select(int index) {
    if (index < 0 || index >= _images.length || index == _active) return;
    setState(() => _active = index);
  }

  Future<void> _editActive() async {
    if (_busy || _images.isEmpty) return;
    setState(() => _busy = true);
    try {
      final edited = await openProductImageEditor(
        context,
        bytes: _images[_active],
        strings: widget.strings,
        removeBackground: widget.removeBackground,
      );
      if (!mounted || edited == null) return;
      setState(() => _images[_active] = edited);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotateActive() async {
    if (_busy || _images.isEmpty) return;
    setState(() => _busy = true);
    try {
      final rotated = await _rotateJpeg90(_images[_active]);
      if (!mounted) return;
      setState(() => _images[_active] = rotated);
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(
        context,
        widget.strings.tr('image_editor_decode_failed'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _removeActive() {
    if (_busy || _images.isEmpty) return;
    setState(() {
      _images.removeAt(_active);
      if (_images.isEmpty) {
        _active = 0;
      } else if (_active >= _images.length) {
        _active = _images.length - 1;
      }
    });
  }

  void _confirm() {
    if (_busy) return;
    if (_images.isEmpty) {
      Navigator.of(context).pop(<Uint8List>[]);
      return;
    }
    Navigator.of(context).pop(List<Uint8List>.from(_images));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final hasImages = _images.isNotEmpty;
    final activeBytes = hasImages ? _images[_active] : null;

    return Scaffold(
      backgroundColor: LaniColors.background,
      appBar: AppBar(
        title: Text(s.tr('images_edit_batch_title')),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : _confirm,
            child: Text(
              s.tr('images_edit_batch_confirm'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: LaniColors.primary,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  hasImages
                      ? s
                          .tr('images_edit_batch_count')
                          .replaceAll('{current}', '${_active + 1}')
                          .replaceAll('{total}', '${_images.length}')
                      : s.tr('images_edit_batch_empty'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LaniColors.textSecondary,
                      ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: LaniColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: LaniColors.border),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (activeBytes != null)
                          InteractiveViewer(
                            minScale: 1,
                            maxScale: 4,
                            child: Center(
                              child: Image.memory(
                                activeBytes,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                              ),
                            ),
                          )
                        else
                          Center(
                            child: Text(
                              s.tr('images_edit_batch_empty'),
                              style: TextStyle(color: LaniColors.textSecondary),
                            ),
                          ),
                        if (_busy)
                          ColoredBox(
                            color: Colors.black.withValues(alpha: 0.28),
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: _BatchActionButton(
                      icon: FLucideIcons.crop,
                      label: s.tr('images_edit_batch_crop'),
                      onTap: hasImages && !_busy ? _editActive : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _BatchActionButton(
                      icon: FLucideIcons.rotateCw,
                      label: s.tr('images_edit_batch_rotate'),
                      onTap: hasImages && !_busy ? _rotateActive : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _BatchActionButton(
                      icon: FLucideIcons.trash2,
                      label: s.tr('images_edit_batch_remove'),
                      danger: true,
                      onTap: hasImages && !_busy ? _removeActive : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 88,
              child: hasImages
                  ? ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _images.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final selected = index == _active;
                        return LaniSpringTap(
                          enabled: !_busy,
                          onTap: () => _select(index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? LaniColors.primary
                                    : LaniColors.border,
                                width: selected ? 2.5 : 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                _images[index],
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : const SizedBox.shrink(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: LaniPrimaryButton(
                label: s.tr('images_edit_batch_confirm'),
                onPress: _busy ? null : _confirm,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchActionButton extends StatelessWidget {
  const _BatchActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = danger ? LaniColors.danger : LaniColors.text;
    return Material(
      color: LaniColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: LaniColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: fg),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<Uint8List> _rotateJpeg90(Uint8List bytes) async {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw StateError('Could not decode image for rotate');
  }
  final rotated = img.copyRotate(decoded, angle: 90);
  return Uint8List.fromList(img.encodeJpg(rotated, quality: 90));
}
