import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_image_quality.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_telemetry.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

Future<Uint8List?> openKycSelfieCapture(BuildContext context) {
  return laniNavigatorPush<Uint8List>(
    context,
    fullscreenDialog: true,
    page: const KycSelfieCaptureScreen(),
  );
}

class KycSelfieCaptureScreen extends ConsumerStatefulWidget {
  const KycSelfieCaptureScreen({super.key});

  @override
  ConsumerState<KycSelfieCaptureScreen> createState() =>
      _KycSelfieCaptureScreenState();
}

class _KycSelfieCaptureScreenState extends ConsumerState<KycSelfieCaptureScreen> {
  CameraController? _camera;
  bool _ready = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    kycLog('kyc_capture_start', extras: {'kind': 'SELFIE_WITH_ID'});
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
      // Plan: rear camera default for selfie-with-ID.
      final cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        cam,
        ResolutionPreset.high,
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

  Future<void> _shoot() async {
    final cam = _camera;
    final strings = ref.read(stringsProvider);
    if (_busy || cam == null || !cam.value.isInitialized) return;
    setState(() => _busy = true);
    try {
      HapticFeedback.mediumImpact();
      final shot = await cam.takePicture();
      final bytes = await File(shot.path).readAsBytes();
      final q = assessKycImage(bytes, kind: KycCaptureKind.selfie);
      if (!q.passed) {
        kycLog('kyc_capture_fail_quality', extras: {
          'kind': 'SELFIE_WITH_ID',
          'fail': q.fail?.name ?? '',
        });
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr(q.messageKey));
        }
        return;
      }
      kycLog('kyc_capture_success', extras: {'kind': 'SELFIE_WITH_ID'});
      if (mounted) Navigator.of(context).pop(Uint8List.fromList(bytes));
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
          IgnorePointer(
            child: CustomPaint(painter: _SelfieGuidePainter()),
          ),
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
                        strings.tr('kyc_doc_selfie'),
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    strings.tr('kyc_selfie_guide'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, height: 1.35),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    strings.tr('kyc_selfie_trust'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                  child: LaniPrimaryButton(
                    label: strings.tr('kyc_retry_capture'),
                    onPress: _busy ? null : _shoot,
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

class _SelfieGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final overlay = Paint()..color = Colors.black.withValues(alpha: 0.45);
    final hole = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.38),
        width: size.width * 0.72,
        height: size.height * 0.42,
      ),
      const Radius.circular(28),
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
        ..strokeWidth = 2.5
        ..color = LaniColors.primary,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
