import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:video_player/video_player.dart';

/// Silent looping product clip — no YouTube/Chewie chrome.
/// [url] may be an http(s) URL or a local filesystem path.
class ProductVideoPlayer extends StatefulWidget {
  const ProductVideoPlayer({
    super.key,
    required this.url,
    this.aspectRatio = 16 / 9,
    this.borderRadius = 12,
    this.onDuration,
  });

  final String url;
  final double aspectRatio;
  final double borderRadius;
  final ValueChanged<Duration>? onDuration;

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

  bool _isNetwork(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  Future<void> _init(String rawUrl) async {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      setState(() {
        _error = 'empty';
        _ready = false;
      });
      return;
    }
    setState(() {
      _error = null;
      _ready = false;
    });
    try {
      final VideoPlayerController controller;
      if (_isNetwork(url)) {
        controller = VideoPlayerController.networkUrl(Uri.parse(url));
      } else {
        controller = VideoPlayerController.file(File(url));
      }
      _controller = controller;
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      await controller.play();
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      widget.onDuration?.call(controller.value.duration);
      setState(() => _ready = true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _ready = false;
      });
    }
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
          color: LaniColors.background,
          child: Center(
            child: Icon(
              FLucideIcons.videoOff,
              color: LaniColors.textSecondary,
              size: 36,
            ),
          ),
        );
      }
      if (!_ready || _controller == null) {
        return ColoredBox(
          color: LaniColors.background,
          child: const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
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
        child: child,
      ),
    );
  }
}
