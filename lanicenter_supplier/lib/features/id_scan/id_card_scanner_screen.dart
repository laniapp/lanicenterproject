import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/features/id_scan/id_corner_editor_screen.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_review_sheet.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_image_quality.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

const _kIdAspect = 85.60 / 53.98;
const _kFrameFrac = 0.86;

enum IdScanCardMode { nationalId, residence }

/// Capture cropped front + back ID card photos (no field OCR).
///
/// When [skipReview] is true, pops [IdCardPhotos] immediately after the back
/// (or skipped-back) capture — used by [openSupplierVerificationScanner].
Future<IdCardPhotos?> openIdCardScanner(
  BuildContext context, {
  IdScanCardMode mode = IdScanCardMode.nationalId,
  bool skipReview = false,
  bool allowSkipBack = false,
  bool cameraOnly = true,
  bool strictQuality = true,
}) {
  return laniNavigatorPush<IdCardPhotos>(
    context,
    fullscreenDialog: true,
    page: IdCardScannerScreen(
      mode: mode,
      skipReview: skipReview,
      allowSkipBack: allowSkipBack,
      cameraOnly: cameraOnly,
      strictQuality: strictQuality,
    ),
  );
}

enum _CaptureSide { front, back }

class IdCardScannerScreen extends ConsumerStatefulWidget {
  const IdCardScannerScreen({
    super.key,
    this.mode = IdScanCardMode.nationalId,
    this.skipReview = false,
    this.allowSkipBack = false,
    this.cameraOnly = true,
    this.strictQuality = true,
  });

  final IdScanCardMode mode;
  final bool skipReview;
  final bool allowSkipBack;

  /// KYC path disables gallery import.
  final bool cameraOnly;

  /// Hard reject blur/low-res in corner editor.
  final bool strictQuality;

  @override
  ConsumerState<IdCardScannerScreen> createState() =>
      _IdCardScannerScreenState();
}

class _IdCardScannerScreenState extends ConsumerState<IdCardScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _camera;
  bool _ready = false;
  bool _busy = false;
  bool _torch = false;
  String? _error;
  _CaptureSide _side = _CaptureSide.front;
  Uint8List? _frontBytes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cam = _camera;
    if (cam == null || !cam.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      cam.dispose();
      _camera = null;
      _ready = false;
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _error = null;
      _ready = false;
    });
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
      final controller = CameraController(
        back,
        ResolutionPreset.max,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      try {
        await controller.setFocusMode(FocusMode.auto);
        await controller.setExposureMode(ExposureMode.auto);
        await controller.setFocusPoint(const Offset(0.5, 0.45));
        await controller.setExposurePoint(const Offset(0.5, 0.45));
      } catch (_) {}
      setState(() {
        _camera = controller;
        _ready = true;
      });
    } catch (_) {
      setState(() => _error = 'id_scan_camera_error');
    }
  }

  Future<void> _toggleTorch() async {
    final cam = _camera;
    if (cam == null || !cam.value.isInitialized) return;
    try {
      _torch = !_torch;
      await cam.setFlashMode(_torch ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _capture() async {
    final cam = _camera;
    final strings = ref.read(stringsProvider);
    if (_busy || cam == null || !cam.value.isInitialized) return;
    setState(() => _busy = true);
    try {
      HapticFeedback.mediumImpact();
      try {
        await cam.setFocusPoint(const Offset(0.5, 0.45));
        await cam.setExposurePoint(const Offset(0.5, 0.45));
        await Future<void>.delayed(const Duration(milliseconds: 180));
      } catch (_) {}
      final shot = await cam.takePicture();
      await _processPath(shot.path);
    } catch (_) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('id_scan_capture_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fromGallery() async {
    if (widget.cameraOnly) return;
    final strings = ref.read(stringsProvider);
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 95,
        maxWidth: 2400,
      );
      if (file == null) return;
      await _processPath(file.path);
    } catch (_) {
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('id_scan_capture_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _processPath(String path) async {
    final strings = ref.read(stringsProvider);
    final raw = await File(path).readAsBytes();
    if (!mounted) return;
    if (raw.isEmpty) {
      ApiErrors.showMessage(context, strings.tr('id_scan_capture_failed'));
      return;
    }

    // Quality guard on the raw capture before corner edit.
    final q = assessKycImage(raw, kind: KycCaptureKind.idCard);
    if (!q.passed) {
      ApiErrors.showMessage(context, strings.tr(q.messageKey));
      if (widget.strictQuality) return;
    }

    final sideTitle = _side == _CaptureSide.front
        ? strings.tr('id_scan_title_front')
        : strings.tr('id_scan_title_back');
    final flattened = await openIdCornerEditor(
      context,
      rawBytes: raw,
      title: sideTitle,
      strictQuality: widget.strictQuality,
    );
    if (!mounted || flattened == null || flattened.isEmpty) return;

    if (_side == _CaptureSide.front) {
      setState(() {
        _frontBytes = flattened;
        _side = _CaptureSide.back;
      });
      HapticFeedback.selectionClick();
      return;
    }

    final front = _frontBytes;
    if (front == null || front.isEmpty) {
      setState(() => _side = _CaptureSide.front);
      return;
    }

    await _finish(IdCardPhotos(frontBytes: front, backBytes: flattened));
  }

  Future<void> _skipBack() async {
    final front = _frontBytes;
    if (front == null || front.isEmpty) return;
    await _finish(IdCardPhotos(frontBytes: front, backBytes: Uint8List(0)));
  }

  Future<void> _finish(IdCardPhotos photos) async {
    if (widget.skipReview) {
      if (mounted) Navigator.of(context).pop(photos);
      return;
    }
    final confirmed = await showIdCardReviewSheet(context, photos);
    if (confirmed != null && mounted) {
      Navigator.of(context).pop(confirmed);
    } else if (mounted) {
      setState(() {
        _frontBytes = null;
        _side = _CaptureSide.front;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final cam = _camera;
    final isFront = _side == _CaptureSide.front;
    final residence = widget.mode == IdScanCardMode.residence;
    final title = residence
        ? (isFront
            ? strings.tr('kyc_doc_res_front')
            : strings.tr('kyc_doc_res_back'))
        : (isFront
            ? strings.tr('id_scan_title_front')
            : strings.tr('id_scan_title_back'));
    final hint = isFront
        ? strings.tr('id_scan_hint_front')
        : strings.tr('id_scan_hint_back');

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready && cam != null)
            _CameraPreviewCover(controller: cam)
          else
            Center(
              child: _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        strings.tr(_error!),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    )
                  : const CircularProgressIndicator(color: Colors.white),
            ),
          const _IdFrameOverlay(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _ready ? _toggleTorch : null,
                        icon: Icon(
                          _torch ? Icons.flash_on : Icons.flash_off,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _StepPills(
                  side: _side,
                  frontLabel: strings.tr('id_scan_side_front'),
                  backLabel: strings.tr('id_scan_side_back'),
                ),
                if (_frontBytes != null && !isFront)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 88,
                        height: 56,
                        child: Image.memory(_frontBytes!, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    strings.tr('id_scan_place_in_frame'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.35,
                      shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      if (!widget.cameraOnly)
                        _RoundAction(
                          icon: Icons.photo_library_outlined,
                          label: strings.tr('id_scan_gallery'),
                          onTap: _busy ? null : _fromGallery,
                        ),
                      GestureDetector(
                        onTap: _busy || !_ready ? null : _capture,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 4),
                            color: _busy
                                ? Colors.white24
                                : LaniColors.primary.withValues(alpha: 0.95),
                          ),
                          child: _busy
                              ? const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.camera_alt_outlined,
                                  color: Colors.white,
                                  size: 32,
                                ),
                        ),
                      ),
                      if (!isFront)
                        _RoundAction(
                          icon: Icons.undo,
                          label: strings.tr('id_scan_retake_front'),
                          onTap: _busy
                              ? null
                              : () => setState(() {
                                    _frontBytes = null;
                                    _side = _CaptureSide.front;
                                  }),
                        )
                      else
                        const SizedBox(width: 64),
                    ],
                  ),
                ),
                if (!isFront && widget.allowSkipBack)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: TextButton(
                      onPressed: _busy ? null : _skipBack,
                      child: Text(
                        strings.tr('id_scan_skip_back'),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

class _StepPills extends StatelessWidget {
  const _StepPills({
    required this.side,
    required this.frontLabel,
    required this.backLabel,
  });

  final _CaptureSide side;
  final String frontLabel;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    Widget pill(String label, bool active) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? LaniColors.primary : Colors.white12,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: active ? LaniColors.primary : Colors.white24,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            fontSize: 12,
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        pill(frontLabel, side == _CaptureSide.front),
        const SizedBox(width: 8),
        const Icon(Icons.arrow_forward, color: Colors.white54, size: 16),
        const SizedBox(width: 8),
        pill(backLabel, side == _CaptureSide.back),
      ],
    );
  }
}

class _CameraPreviewCover extends StatelessWidget {
  const _CameraPreviewCover({required this.controller});

  final CameraController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) {
      return const ColoredBox(color: Colors.black);
    }
    final size = MediaQuery.sizeOf(context);
    var scale = size.aspectRatio * controller.value.aspectRatio;
    if (scale < 1) scale = 1 / scale;

    return ColoredBox(
      color: Colors.black,
      child: ClipRect(
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.center,
          child: Center(child: CameraPreview(controller)),
        ),
      ),
    );
  }
}

class _IdFrameOverlay extends StatelessWidget {
  const _IdFrameOverlay();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth * _kFrameFrac;
        final h = w / _kIdAspect;
        final left = (constraints.maxWidth - w) / 2;
        final top = (constraints.maxHeight - h) / 2 - 24;
        final frame = Rect.fromLTWH(left, top, w, h);
        return CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: _FramePainter(frame),
        );
      },
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.frame);

  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.58);
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(
        RRect.fromRectAndRadius(frame, const Radius.circular(16)),
      )
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, dim);

    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, const Radius.circular(16)),
      border,
    );

    // Soft glow under corner brackets.
    final glow = Paint()
      ..color = LaniColors.primary.withValues(alpha: 0.45)
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final corner = Paint()
      ..color = LaniColors.primary
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 28.0;
    final r = frame;
    void bracket(Offset a, Offset b, Offset c) {
      canvas.drawLine(a, b, glow);
      canvas.drawLine(b, c, glow);
      canvas.drawLine(a, b, corner);
      canvas.drawLine(b, c, corner);
    }

    bracket(r.topLeft + const Offset(0, len), r.topLeft, r.topLeft + const Offset(len, 0));
    bracket(r.topRight + const Offset(0, len), r.topRight, r.topRight + const Offset(-len, 0));
    bracket(
      r.bottomLeft + const Offset(0, -len),
      r.bottomLeft,
      r.bottomLeft + const Offset(len, 0),
    );
    bracket(
      r.bottomRight + const Offset(0, -len),
      r.bottomRight,
      r.bottomRight + const Offset(-len, 0),
    );
  }

  @override
  bool shouldRepaint(covariant _FramePainter oldDelegate) =>
      oldDelegate.frame != frame;
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(40),
        child: SizedBox(
          width: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white12,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: Icon(icon, color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
