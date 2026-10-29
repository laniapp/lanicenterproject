import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_image_quality.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_telemetry.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Portrait A4-ish company document capture (camera preferred; gallery allowed).
Future<Uint8List?> openKycDocumentCapture(
  BuildContext context, {
  required String titleKey,
  required String kind,
}) {
  return laniNavigatorPush<Uint8List>(
    context,
    fullscreenDialog: true,
    page: KycDocumentCaptureScreen(titleKey: titleKey, kind: kind),
  );
}

class KycDocumentCaptureScreen extends ConsumerStatefulWidget {
  const KycDocumentCaptureScreen({
    super.key,
    required this.titleKey,
    required this.kind,
  });

  final String titleKey;
  final String kind;

  @override
  ConsumerState<KycDocumentCaptureScreen> createState() =>
      _KycDocumentCaptureScreenState();
}

class _KycDocumentCaptureScreenState
    extends ConsumerState<KycDocumentCaptureScreen> {
  CameraController? _camera;
  bool _ready = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    kycLog('kyc_capture_start', extras: {'kind': widget.kind});
    _init();
  }

  @override
  void dispose() {
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _error = 'id_scan_no_camera');
        return;
      }
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.max,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _camera = c;
        _ready = true;
      });
    } catch (_) {
      setState(() => _error = 'id_scan_camera_error');
    }
  }

  Future<void> _accept(Uint8List bytes) async {
    final strings = ref.read(stringsProvider);
    final q = assessKycImage(bytes, kind: KycCaptureKind.companyDoc);
    if (!q.passed) {
      kycLog('kyc_capture_fail_quality', extras: {
        'kind': widget.kind,
        'fail': q.fail?.name ?? '',
      });
      if (mounted) ApiErrors.showMessage(context, strings.tr(q.messageKey));
      return;
    }
    kycLog('kyc_capture_success', extras: {'kind': widget.kind});
    if (mounted) Navigator.of(context).pop(bytes);
  }

  Future<void> _shoot() async {
    final cam = _camera;
    final strings = ref.read(stringsProvider);
    if (_busy || cam == null || !cam.value.isInitialized) return;
    setState(() => _busy = true);
    try {
      HapticFeedback.mediumImpact();
      final shot = await cam.takePicture();
      await _accept(await File(shot.path).readAsBytes());
    } catch (_) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('id_scan_capture_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gallery() async {
    final strings = ref.read(stringsProvider);
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
        maxWidth: 2400,
      );
      if (file == null) return;
      await _accept(await File(file.path).readAsBytes());
    } catch (_) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('id_scan_capture_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final cam = _camera;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready && cam != null)
            CameraPreview(cam)
          else
            Center(
              child: _error != null
                  ? Text(
                      strings.tr(_error!),
                      style: const TextStyle(color: Colors.white70),
                    )
                  : const CircularProgressIndicator(color: Colors.white),
            ),
          IgnorePointer(child: CustomPaint(painter: _A4GuidePainter())),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    Expanded(
                      child: Text(
                        strings.tr(widget.titleKey),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const Spacer(),
                Text(
                  strings.tr('kyc_company_scan'),
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: LaniPrimaryButton(
                    label: strings.tr('kyc_retry_capture'),
                    onPress: _busy ? null : _shoot,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: LaniOutlineButton(
                    label: strings.tr('id_scan_gallery'),
                    onPress: _busy ? null : _gallery,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _A4GuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final overlay = Paint()..color = Colors.black.withValues(alpha: 0.5);
    final w = size.width * 0.78;
    final h = w * 1.414; // A4 portrait ratio
    final hole = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.42),
        width: w,
        height: h.clamp(0, size.height * 0.62),
      ),
      const Radius.circular(12),
    );
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(hole)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, overlay);
    canvas.drawRRect(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
