import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/id_scan/id_perspective.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_face_gate.dart';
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
  bool _frontLens = true;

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
      // Prefer front camera for guided selfie; fall back to rear.
      final cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cams.first,
        ),
      );
      _frontLens = cam.lensDirection == CameraLensDirection.front;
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
      var bytes = await File(shot.path).readAsBytes();
      // Front-camera previews are mirrored for UX; file bytes are already
      // true orientation on most devices. Do NOT flip horizontally so text/ID
      // held beside the face stays readable (anti-mirroring).
      bytes = await prepareSelfiePortrait(bytes);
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
      final face = await KycFaceGate.assessSelfie(bytes);
      if (!face.passed) {
        kycLog('kyc_capture_fail_face', extras: {
          'kind': 'SELFIE_WITH_ID',
          'fail': face.fail.name,
        });
        if (mounted) {
          ApiErrors.showMessage(context, strings.tr(face.messageKey));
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
            // Mirror preview only for front lens comfort; capture stays true.
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(_frontLens ? -1.0 : 1.0, 1, 1),
              child: CameraPreview(cam),
            )
          else
            Center(
              child: _error != null
                  ? Text(
                      strings.tr(_error!),
                      style: const TextStyle(color: Colors.white70),
                    )
                  : const CircularProgressIndicator(color: Colors.white),
            ),
          const IgnorePointer(child: CustomPaint(painter: _SelfieOvalPainter())),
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
                    strings.tr('kyc_selfie_center_oval'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    strings.tr('kyc_face_pre_shutter'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    strings.tr('kyc_selfie_guide'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, height: 1.35),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    strings.tr('kyc_selfie_trust'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white60,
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

class _SelfieOvalPainter extends CustomPainter {
  const _SelfieOvalPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.40),
      width: size.width * 0.70,
      height: size.height * 0.46,
    );
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addOval(oval)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.52),
    );
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = LaniColors.primary,
    );
    // Soft corner glow.
    canvas.drawOval(
      oval.inflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = LaniColors.primary.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
