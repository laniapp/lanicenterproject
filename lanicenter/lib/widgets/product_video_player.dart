// File: lib/widgets/product_video_player.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:video_player/video_player.dart';

/// Silent looping product clip — no YouTube/Chewie chrome.
/// [url] may be an absolute http(s) URL or a signed `/uploads/...` path.
class ProductVideoPlayer extends StatefulWidget {
  const ProductVideoPlayer({
    super.key,
    required this.url,
    this.aspectRatio = 16 / 9,
    this.borderRadius = 12,
    this.autoplay = true,
    this.onDuration,
    this.onTap,
    this.showFullscreenHint = false,
    this.onError,
  });

  final String url;
  final double aspectRatio;
  final double borderRadius;
  final bool autoplay;
  final ValueChanged<Duration>? onDuration;
  final VoidCallback? onTap;
  final bool showFullscreenHint;
  final VoidCallback? onError;

  @override
  State<ProductVideoPlayer> createState() => _ProductVideoPlayerState();
}

class _ProductVideoPlayerState extends State<ProductVideoPlayer> {
  VideoPlayerController? _controller;
  Object? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init(widget.url);
  }

  @override
  void didUpdateWidget(covariant ProductVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _disposeController();
      _init(widget.url);
    }
  }

  /// Resolve relative `/uploads/...` against the public API origin.
  String _absolutize(String raw) {
    final url = raw.trim();
    if (url.isEmpty) return '';
    final lower = url.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return url;
    }
    try {
      final base = Uri.parse(ApiConstants.baseUrl);
      final origin =
          '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}';
      if (url.startsWith('/')) return '$origin$url';
      return '$origin/$url';
    } catch (_) {
      return url;
    }
  }

  Future<void> _init(String rawUrl) async {
    final url = _absolutize(rawUrl);
    if (url.isEmpty) {
      _fail('empty');
      return;
    }
    final lower = url.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      _fail('unsupported video url');
      return;
    }
    setState(() {
      _error = null;
      _ready = false;
    });
    try {
      final headers = networkImageHeadersFor(url);
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(url),
        httpHeaders: headers.isEmpty ? const <String, String>{} : headers,
      );
      _controller = controller;
      void onValue() {
        if (!mounted || _controller != controller) return;
        if (controller.value.hasError) {
          _fail(controller.value.errorDescription ?? 'video error');
        }
      }

      controller.addListener(onValue);
      await controller.initialize().timeout(const Duration(seconds: 20));
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (widget.autoplay) {
        await controller.play();
      }
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      if (controller.value.hasError) {
        _fail(controller.value.errorDescription ?? 'video error');
        return;
      }
      widget.onDuration?.call(controller.value.duration);
      setState(() => _ready = true);
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    if (_error != null) return;
    widget.onError?.call();
    setState(() {
      _error = e;
      _ready = false;
    });
  }

  void _retry() {
    _disposeController();
    setState(() {
      _error = null;
      _ready = false;
    });
    _init(widget.url);
  }

  void _disposeController() {
    final c = _controller;
    _controller = null;
    c?.dispose();
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = () {
      if (_error != null) {
        return ColoredBox(
          color: LaniOcean.ink.withValues(alpha: 0.54),
          child: Center(
            child: LaniTapScale(
              onTap: _retry,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    FLucideIcons.circleAlert,
                    color: LaniOcean.onPrimary.withValues(alpha: 0.9),
                    size: 36,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap to retry',
                    style: TextStyle(
                      color: LaniOcean.onPrimary.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (!_ready || _controller == null) {
        return Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: FCircularProgress(),
          ),
        );
      }
      final c = _controller!;
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: c.value.size.width,
          height: c.value.size.height,
          child: VideoPlayer(c),
        ),
      );
    }();

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AspectRatio(
        aspectRatio: _ready &&
                _controller != null &&
                _controller!.value.aspectRatio > 0
            ? _controller!.value.aspectRatio
            : widget.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (widget.onTap != null && _error == null)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                ),
              ),
            if (widget.showFullscreenHint &&
                widget.onTap != null &&
                _error == null)
              Positioned(
                right: 8,
                bottom: 8,
                child: IgnorePointer(
                  child: Icon(
                    FLucideIcons.maximize,
                    color: Theme.of(context).colorScheme.onPrimary,
                    size: 28,
                    shadows: [
                      Shadow(
                        color: LaniOcean.ink.withValues(alpha: 0.54),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
