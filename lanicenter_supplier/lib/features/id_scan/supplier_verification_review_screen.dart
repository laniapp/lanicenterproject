import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/id_scan/id_card_scanner_screen.dart';
import 'package:lanicenter_supplier/features/id_scan/id_corner_editor_screen.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_service.dart';
import 'package:lanicenter_supplier/features/id_scan/supplier_verification_bundle.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_selfie_capture_screen.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

Future<SupplierVerificationBundle?> openSupplierVerificationReview(
  BuildContext context, {
  required SupplierVerificationBundle initial,
  IdScanCardMode mode = IdScanCardMode.nationalId,
}) {
  return laniNavigatorPush<SupplierVerificationBundle>(
    context,
    fullscreenDialog: true,
    rootNavigator: true,
    page: SupplierVerificationReviewScreen(initial: initial, mode: mode),
  );
}

class SupplierVerificationReviewScreen extends ConsumerStatefulWidget {
  const SupplierVerificationReviewScreen({
    super.key,
    required this.initial,
    this.mode = IdScanCardMode.nationalId,
  });

  final SupplierVerificationBundle initial;
  final IdScanCardMode mode;

  @override
  ConsumerState<SupplierVerificationReviewScreen> createState() =>
      _SupplierVerificationReviewScreenState();
}

class _SupplierVerificationReviewScreenState
    extends ConsumerState<SupplierVerificationReviewScreen> {
  late Uint8List _front;
  late Uint8List _back;
  late Uint8List _selfie;

  @override
  void initState() {
    super.initState();
    _front = widget.initial.idFrontBytes;
    _back = widget.initial.idBackBytes;
    _selfie = widget.initial.selfieBytes;
  }

  Future<void> _editCard({required bool isFront}) async {
    final strings = ref.read(stringsProvider);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.crop, color: Colors.white),
                title: Text(
                  strings.tr('id_scan_recrop'),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(ctx, 'crop'),
              ),
              ListTile(
                leading: const Icon(Icons.rotate_90_degrees_ccw, color: Colors.white),
                title: Text(
                  strings.tr('id_scan_rotate_90'),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(ctx, 'rotate'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: Colors.white),
                title: Text(
                  strings.tr('id_scan_retake'),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(ctx, 'retake'),
              ),
              if (!isFront)
                ListTile(
                  leading: const Icon(Icons.remove_circle_outline, color: Colors.white70),
                  title: Text(
                    strings.tr('id_scan_skip_back'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  onTap: () => Navigator.pop(ctx, 'clear_back'),
                ),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;

    if (choice == 'clear_back') {
      setState(() => _back = Uint8List(0));
      return;
    }

    if (choice == 'rotate') {
      final src = isFront ? _front : _back;
      if (src.isEmpty) return;
      final rotated = await _rotate90(src);
      setState(() {
        if (isFront) {
          _front = rotated;
        } else {
          _back = rotated;
        }
      });
      return;
    }

    if (choice == 'crop') {
      final src = isFront ? _front : (_back.isEmpty ? null : _back);
      if (src == null || src.isEmpty) return;
      final edited = await openIdCornerEditor(
        context,
        rawBytes: src,
        title: strings.tr(
          isFront ? 'id_scan_title_front' : 'id_scan_title_back',
        ),
      );
      if (!mounted || edited == null) return;
      setState(() {
        if (isFront) {
          _front = edited;
        } else {
          _back = edited;
        }
      });
      return;
    }

    if (choice == 'retake') {
      final photos = await openIdCardScanner(
        context,
        mode: widget.mode,
        skipReview: true,
        allowSkipBack: true,
        cameraOnly: true,
        strictQuality: true,
      );
      if (!mounted || photos == null) return;
      setState(() {
        _front = photos.frontBytes;
        _back = photos.backBytes;
      });
    }
  }

  Future<void> _editSelfie() async {
    final strings = ref.read(stringsProvider);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.rotate_90_degrees_ccw, color: Colors.white),
                title: Text(
                  strings.tr('id_scan_rotate_90'),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(ctx, 'rotate'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_front, color: Colors.white),
                title: Text(
                  strings.tr('id_scan_retake'),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(ctx, 'retake'),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    if (choice == 'rotate') {
      final rotated = await _rotate90(_selfie);
      setState(() => _selfie = rotated);
      return;
    }
    if (choice == 'retake') {
      final bytes = await openKycSelfieCapture(context);
      if (!mounted || bytes == null) return;
      setState(() => _selfie = bytes);
    }
  }

  Future<Uint8List> _rotate90(Uint8List bytes) async {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    final out = img.copyRotate(decoded, angle: 90);
    return Uint8List.fromList(img.encodeJpg(out, quality: 92));
  }

  void _confirm() {
    if (_front.isEmpty || _selfie.isEmpty) return;
    Navigator.of(context).pop(
      SupplierVerificationBundle(
        idFrontBytes: _front,
        idBackBytes: _back,
        selfieBytes: _selfie,
        ocrNationalIdHint: widget.initial.ocrNationalIdHint,
        captureSource: widget.initial.captureSource,
        clientQuality: widget.initial.clientQuality,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(strings.tr('verify_review_title')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Text(
            strings.tr('verify_review_subtitle'),
            style: TextStyle(color: LaniColors.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 16),
          _PreviewCard(
            title: strings.tr('verify_card_id_front'),
            bytes: _front,
            onTap: () => _editCard(isFront: true),
          ),
          const SizedBox(height: 12),
          _PreviewCard(
            title: strings.tr('verify_card_id_back'),
            bytes: _back.isEmpty ? null : _back,
            emptyLabel: strings.tr('id_scan_skip_back'),
            onTap: () => _editCard(isFront: false),
          ),
          const SizedBox(height: 12),
          _PreviewCard(
            title: strings.tr('verify_card_selfie'),
            bytes: _selfie,
            portrait: true,
            onTap: _editSelfie,
          ),
          const SizedBox(height: 24),
          LaniPrimaryButton(
            label: strings.tr('verify_confirm_attach'),
            onPress: _front.isNotEmpty && _selfie.isNotEmpty ? _confirm : null,
          ),
        ],
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.title,
    required this.onTap,
    this.bytes,
    this.emptyLabel,
    this.portrait = false,
  });

  final String title;
  final Uint8List? bytes;
  final String? emptyLabel;
  final bool portrait;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LaniSpringTap(
      onTap: onTap,
      child: LaniPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Icon(Icons.edit_outlined, size: 18, color: LaniColors.primary),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: portrait ? 3 / 4 : kIdCardAspect,
                child: bytes == null || bytes!.isEmpty
                    ? ColoredBox(
                        color: Colors.black12,
                        child: Center(
                          child: Text(
                            emptyLabel ?? '—',
                            style: TextStyle(color: LaniColors.textSecondary),
                          ),
                        ),
                      )
                    : Image.memory(bytes!, fit: BoxFit.cover),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
