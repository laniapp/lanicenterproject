import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:video_player/video_player.dart';

class VideoClipRange {
  const VideoClipRange({required this.startSec, required this.durationSec});

  final double startSec;
  final double durationSec;

  double get endSec => startSec + durationSec;
}

/// CapCut-style timeline: drag start handle, end handle, or the whole window.
/// Clip length is between [minClipSec] and [maxClipSec] (default 1–10s).
class VideoClipTrimmer extends StatefulWidget {
  const VideoClipTrimmer({
    super.key,
    required this.filePath,
    required this.startSec,
    required this.durationSec,
    required this.onChanged,
    this.maxClipSec = 10,
    this.minClipSec = 1,
    this.enabled = true,
    this.height = 68,
    this.hintText,
  });

  final String filePath;
  final double startSec;
  final double durationSec;
  final ValueChanged<VideoClipRange> onChanged;
  final double maxClipSec;
  final double minClipSec;
  final bool enabled;
  final double height;
  final String? hintText;

  @override
  State<VideoClipTrimmer> createState() => _VideoClipTrimmerState();
}

class _VideoClipTrimmerState extends State<VideoClipTrimmer> {
  static const _handleW = 20.0;
  static const _frameCount = 16;

  VideoPlayerController? _player;
  double _totalSec = 0;
  bool _ready = false;
  Object? _error;
  int _dragKind = 0; // 0 none, 1 start, 2 end, 3 move
  double _dragOriginStart = 0;
  double _dragOriginDur = 0;
  double _dragOriginDx = 0;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void didUpdateWidget(covariant VideoClipTrimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) {
      _disposePlayer();
      _boot();
      return;
    }
    if ((oldWidget.startSec - widget.startSec).abs() > 0.05 ||
        (oldWidget.durationSec - widget.durationSec).abs() > 0.05) {
      unawaited(_seekToWindowStart());
    }
  }

  @override
  void dispose() {
    _disposePlayer();
    super.dispose();
  }

  void _disposePlayer() {
    final p = _player;
    _player = null;
    p?.removeListener(_onTick);
    p?.dispose();
  }

  Future<void> _boot() async {
    setState(() {
      _ready = false;
      _error = null;
      _totalSec = 0;
    });
    try {
      final player = VideoPlayerController.file(File(widget.filePath));
      _player = player;
      await player.initialize();
      await player.setVolume(0);
      await player.setLooping(false);
      if (!mounted || _player != player) {
        await player.dispose();
        return;
      }
      final total = player.value.duration.inMilliseconds / 1000.0;
      _totalSec = total <= 0 ? 0 : total;
      player.addListener(_onTick);
      setState(() => _ready = true);
      _normalizeAndNotify(force: true);
      await player.play();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _ready = false;
      });
    }
  }

  void _onTick() {
    final p = _player;
    if (p == null || !p.value.isInitialized) return;
    final pos = p.value.position.inMilliseconds / 1000.0;
    final end = widget.startSec + widget.durationSec;
    if (pos >= end - 0.04 || pos < widget.startSec - 0.12) {
      unawaited(_seekToWindowStart());
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _seekToWindowStart() async {
    final p = _player;
    if (p == null || !p.value.isInitialized) return;
    await p.seekTo(
      Duration(milliseconds: (widget.startSec * 1000).round()),
    );
    if (!p.value.isPlaying) await p.play();
  }

  void _normalizeAndNotify({bool force = false}) {
    if (_totalSec <= 0) return;
    final maxClip = widget.maxClipSec.clamp(widget.minClipSec, _totalSec);
    final minClip = widget.minClipSec.clamp(0.5, maxClip);
    var dur = widget.durationSec;
    var start = widget.startSec;
    if (dur < minClip || dur > maxClip || force) {
      dur = dur.clamp(minClip, maxClip);
    }
    if (start < 0) start = 0;
    if (start + dur > _totalSec) {
      start = (_totalSec - dur).clamp(0.0, _totalSec);
    }
    if (!force &&
        (start - widget.startSec).abs() < 0.001 &&
        (dur - widget.durationSec).abs() < 0.001) {
      return;
    }
    widget.onChanged(VideoClipRange(startSec: start, durationSec: dur));
  }

  String _fmt(double sec) {
    final s = sec < 0 ? 0.0 : sec;
    final whole = s.floor();
    final frac = ((s - whole) * 10).round().clamp(0, 9);
    final m = whole ~/ 60;
    final r = whole % 60;
    if (m > 0) {
      return '$m:${r.toString().padLeft(2, '0')}.$frac';
    }
    return '$r.${frac}s';
  }

  void _onDragStart(DragStartDetails d, double trackW) {
    if (!widget.enabled || trackW <= 0 || _totalSec <= 0) return;
    final x = d.localPosition.dx.clamp(0.0, trackW);
    final startPx = (widget.startSec / _totalSec) * trackW;
    final endPx =
        ((widget.startSec + widget.durationSec) / _totalSec) * trackW;
    HapticFeedback.selectionClick();
    if ((x - startPx).abs() <= _handleW) {
      _dragKind = 1;
    } else if ((x - endPx).abs() <= _handleW) {
      _dragKind = 2;
    } else if (x >= startPx && x <= endPx) {
      _dragKind = 3;
    } else {
      _dragKind = 3;
      final half = widget.durationSec / 2;
      var start = (x / trackW) * _totalSec - half;
      start = start.clamp(0.0, _totalSec - widget.durationSec);
      widget.onChanged(
        VideoClipRange(startSec: start, durationSec: widget.durationSec),
      );
    }
    _dragOriginStart = widget.startSec;
    _dragOriginDur = widget.durationSec;
    _dragOriginDx = x;
  }

  void _onDragUpdate(DragUpdateDetails d, double trackW) {
    if (_dragKind == 0 || trackW <= 0 || _totalSec <= 0) return;
    final x = d.localPosition.dx.clamp(0.0, trackW);
    final maxClip = widget.maxClipSec.clamp(widget.minClipSec, _totalSec);
    final minClip = widget.minClipSec.clamp(0.5, maxClip);
    final dxSec = ((x - _dragOriginDx) / trackW) * _totalSec;

    if (_dragKind == 1) {
      final end = _dragOriginStart + _dragOriginDur;
      var start = (_dragOriginStart + dxSec).clamp(0.0, end - minClip);
      var dur = end - start;
      if (dur > maxClip) {
        start = end - maxClip;
        dur = maxClip;
      }
      widget.onChanged(VideoClipRange(startSec: start, durationSec: dur));
    } else if (_dragKind == 2) {
      var end = (_dragOriginStart + _dragOriginDur + dxSec)
          .clamp(_dragOriginStart + minClip, _totalSec);
      var dur = end - _dragOriginStart;
      if (dur > maxClip) {
        end = _dragOriginStart + maxClip;
        dur = maxClip;
      }
      widget.onChanged(
        VideoClipRange(startSec: _dragOriginStart, durationSec: dur),
      );
    } else if (_dragKind == 3) {
      var start = _dragOriginStart + dxSec;
      start = start.clamp(0.0, _totalSec - _dragOriginDur);
      widget.onChanged(
        VideoClipRange(startSec: start, durationSec: _dragOriginDur),
      );
    }
  }

  void _onDragEnd(DragEndDetails _) {
    if (_dragKind != 0) HapticFeedback.lightImpact();
    _dragKind = 0;
    unawaited(_seekToWindowStart());
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Container(
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(FLucideIcons.videoOff, color: Colors.white54),
      );
    }
    if (!_ready || _player == null) {
      return Container(
        height: 180,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: Colors.white70,
          ),
        ),
      );
    }

    final player = _player!;
    final start = widget.startSec.clamp(0.0, _totalSec);
    final dur = widget.durationSec.clamp(
      widget.minClipSec,
      widget.maxClipSec.clamp(widget.minClipSec, _totalSec),
    );
    final end = (start + dur).clamp(0.0, _totalSec);
    final playhead = player.value.position.inMilliseconds / 1000.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: player.value.aspectRatio > 0
                ? player.value.aspectRatio
                : 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: const Color(0xFF0B1220),
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: player.value.size.width,
                      height: player.value.size.height,
                      child: VideoPlayer(player),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: _OverlayLabel(
                    text: '${_fmt(start)} – ${_fmt(end)}  ·  ${_fmt(dur)}',
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: _OverlayLabel(
                    text: 'max ${widget.maxClipSec.toStringAsFixed(0)}s',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final trackW = constraints.maxWidth;
            final left = _totalSec <= 0 ? 0.0 : (start / _totalSec) * trackW;
            final right = _totalSec <= 0 ? trackW : (end / _totalSec) * trackW;
            final selW = (right - left).clamp(_handleW * 2, trackW);
            final headX = _totalSec <= 0
                ? 0.0
                : (playhead.clamp(start, end) / _totalSec) * trackW;

            return Column(
              children: [
                Row(
                  children: [
                    Text(
                      _fmt(0),
                      style: TextStyle(
                        fontSize: 11,
                        color: LaniColors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _fmt(_totalSec),
                      style: TextStyle(
                        fontSize: 11,
                        color: LaniColors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (d) => _onDragStart(d, trackW),
                  onHorizontalDragUpdate: (d) => _onDragUpdate(d, trackW),
                  onHorizontalDragEnd: _onDragEnd,
                  child: SizedBox(
                    height: widget.height + 10,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 5,
                          bottom: 5,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: CustomPaint(
                              painter: _FilmstripPainter(
                                frameCount: _frameCount,
                                primary: LaniColors.primary,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          width: left.clamp(0.0, trackW),
                          top: 5,
                          bottom: 5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.58),
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: right.clamp(0.0, trackW),
                          right: 0,
                          top: 5,
                          bottom: 5,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.58),
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: left,
                          width: selW,
                          top: 0,
                          bottom: 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: LaniColors.primary,
                                width: 2.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: LaniColors.primary.withValues(
                                    alpha: 0.38,
                                  ),
                                  blurRadius: 12,
                                  spreadRadius: 0.4,
                                ),
                              ],
                            ),
                            child: const Row(
                              children: [
                                _Handle(isStart: true),
                                Expanded(child: SizedBox.expand()),
                                _Handle(isStart: false),
                              ],
                            ),
                          ),
                        ),
                        // Playhead inside selection
                        Positioned(
                          left: headX - 1,
                          top: 2,
                          bottom: 2,
                          child: Container(
                            width: 2,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(99),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x88000000),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.hintText ??
                      'Drag handles to set start & end · drag middle to move',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: LaniColors.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FilmstripPainter extends CustomPainter {
  _FilmstripPainter({required this.frameCount, required this.primary});

  final int frameCount;
  final Color primary;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRect(Offset.zero & size, bg);

    final cellW = size.width / frameCount;
    for (var i = 0; i < frameCount; i++) {
      final t = i / math.max(1, frameCount - 1);
      final rect = Rect.fromLTWH(i * cellW, 0, cellW, size.height);
      final fill = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF1E293B), primary.withValues(alpha: 0.35), t)!,
            Color.lerp(const Color(0xFF334155), const Color(0xFF0F172A), t)!,
          ],
        ).createShader(rect);
      canvas.drawRect(rect, fill);

      // Sprocket holes
      final hole = Paint()..color = const Color(0xFF020617);
      final cx = rect.left + 4;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, 7), width: 4, height: 6),
          const Radius.circular(1),
        ),
        hole,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, size.height - 7),
            width: 4,
            height: 6,
          ),
          const Radius.circular(1),
        ),
        hole,
      );

      // Divider
      final div = Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(rect.right, 0),
        Offset(rect.right, size.height),
        div,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FilmstripPainter oldDelegate) =>
      oldDelegate.frameCount != frameCount || oldDelegate.primary != primary;
}

class _Handle extends StatelessWidget {
  const _Handle({required this.isStart});

  final bool isStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      decoration: BoxDecoration(
        color: LaniColors.primary,
        borderRadius: BorderRadius.horizontal(
          left: isStart ? const Radius.circular(12) : Radius.zero,
          right: isStart ? Radius.zero : const Radius.circular(12),
        ),
      ),
      child: Center(
        child: Container(
          width: 3.5,
          height: 26,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ),
    );
  }
}

/// Dark media overlay label (trim handles) — not a storefront chip kit.
class _OverlayLabel extends StatelessWidget {
  const _OverlayLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
