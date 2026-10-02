import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/services/product_image_decode.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

typedef ProductImageBgRemover = Future<Uint8List> Function(Uint8List bytes);

/// Full-screen product photo editor. Returns edited JPEG bytes, or null if cancelled.
Future<Uint8List?> openProductImageEditor(
  BuildContext context, {
  required Uint8List bytes,
  required AppStrings strings,
  ProductImageBgRemover? removeBackground,
}) async {
  Uint8List prepared;
  try {
    prepared = await ProductImageDecode.prepareForEditor(bytes);
  } catch (_) {
    if (context.mounted) {
      showLaniErrorToast(
        context,
        strings.tr('image_editor_decode_failed'),
      );
    }
    return null;
  }

  if (!context.mounted) return null;

  return laniNavigatorPush<Uint8List>(
    context,
    rootNavigator: true,
    fullscreenDialog: true,
    page: ProductImageEditorScreen(
      bytes: prepared,
      strings: strings,
      removeBackground: removeBackground,
    ),
  );
}

class ProductImageEditorScreen extends StatefulWidget {
  const ProductImageEditorScreen({
    super.key,
    required this.bytes,
    required this.strings,
    this.removeBackground,
  });

  final Uint8List bytes;
  final AppStrings strings;
  final ProductImageBgRemover? removeBackground;

  @override
  State<ProductImageEditorScreen> createState() =>
      _ProductImageEditorScreenState();
}

class _ProductImageEditorScreenState extends State<ProductImageEditorScreen> {
  late Uint8List _bytes = widget.bytes;
  GlobalKey<ProImageEditorState> _editorKey = GlobalKey<ProImageEditorState>();
  int _editorEpoch = 0;
  bool _busy = false;
  bool _removingBg = false;

  Future<void> _onRemoveBackground() async {
    final remover = widget.removeBackground;
    if (remover == null || _busy || _removingBg) return;

    setState(() {
      _removingBg = true;
      _busy = true;
    });

    try {
      var source = _bytes;
      final editor = _editorKey.currentState;
      if (editor != null) {
        final captured = await editor.captureEditorImage();
        if (captured.isNotEmpty) source = captured;
      }

      final prepared = await ProductImageDecode.prepareForEditor(
        source,
        maxEdge: 1600,
        quality: 88,
      );
      final cleaned = await remover(prepared);
      if (!mounted) return;
      setState(() {
        _bytes = cleaned;
        _editorKey = GlobalKey<ProImageEditorState>();
        _editorEpoch++;
      });
      showLaniToast(
        context,
        title: widget.strings.tr('image_editor_remove_bg_done'),
        duration: const Duration(seconds: 2),
      );
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(
        context,
        widget.strings.tr('image_editor_remove_bg_failed'),
      );
    } finally {
      if (mounted) {
        setState(() {
          _removingBg = false;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canRemoveBg = widget.removeBackground != null;

    return Scaffold(
      backgroundColor: const Color(0xFF0B1220),
      body: Stack(
        fit: StackFit.expand,
        children: [
          KeyedSubtree(
            key: ValueKey<int>(_editorEpoch),
            child: ProImageEditor.memory(
              _bytes,
              key: _editorKey,
              callbacks: ProImageEditorCallbacks(
                onImageEditingComplete: (Uint8List edited) async {
                  if (!mounted) return;
                  setState(() => _busy = true);
                  Navigator.of(context).pop(edited);
                },
                onCloseEditor: (EditorMode mode) {
                  if (_busy) return;
                  Navigator.of(context).maybePop();
                },
              ),
            ),
          ),
          if (_busy)
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.35),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Colors.white),
                    if (_removingBg) ...[
                      const SizedBox(height: 14),
                      Text(
                        widget.strings.tr('image_editor_remove_bg_busy'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    Flexible(
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            widget.strings.tr('image_editor_title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (canRemoveBg) ...[
                      const SizedBox(width: 8),
                      Material(
                        color: LaniSupplier.primary,
                        borderRadius: BorderRadius.circular(10),
                        child: LaniSpringTap(
                          onTap: _removingBg ? null : _onRemoveBackground,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  FLucideIcons.sparkles,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  widget.strings.tr('image_editor_remove_bg'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
