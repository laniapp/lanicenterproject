import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/widgets/native_glass/liquid_glass_channel.dart';

/// Spike: hosts a SwiftUI `.glassEffect` (or frost fallback) inside Flutter.
class NativeGlassSpike extends StatefulWidget {
  const NativeGlassSpike({
    super.key,
    this.label = 'Liquid Glass',
    this.onTap,
    this.height = 48,
  });

  final String label;
  final VoidCallback? onTap;
  final double height;

  @override
  State<NativeGlassSpike> createState() => _NativeGlassSpikeState();
}

class _NativeGlassSpikeState extends State<NativeGlassSpike> {
  MethodChannel? _viewChannel;

  @override
  Widget build(BuildContext context) {
    if (!LiquidGlassChannel.isIos) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: widget.height,
      child: UiKitView(
        viewType: 'com.lanicenter.app/glass_spike',
        creationParams: {'label': widget.label},
        creationParamsCodec: const StandardMessageCodec(),
        gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
          Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
        },
        onPlatformViewCreated: (id) {
          _viewChannel = MethodChannel(
            'com.lanicenter.app/liquid_glass_spike_$id',
          );
          _viewChannel!.setMethodCallHandler((call) async {
            if (call.method == 'onTap') widget.onTap?.call();
            return null;
          });
        },
      ),
    );
  }
}
