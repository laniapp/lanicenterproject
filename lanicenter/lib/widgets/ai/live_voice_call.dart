import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/services/voice_capture.dart';

enum _LivePhase { listening, thinking, speaking }

/// A voice call inside Ask Lani. She listens, answers with feeling, and
/// the buyer can cut her off by tapping the circle.
class LiveVoiceCall extends StatefulWidget {
  const LiveVoiceCall({
    super.key,
    required this.listenLabel,
    required this.thinkLabel,
    required this.speakLabel,
    required this.endLabel,
    required this.interruptLabel,
    required this.transcribe,
    required this.onTurn,
    required this.onInterrupt,
  });

  final String listenLabel;
  final String thinkLabel;
  final String speakLabel;
  final String endLabel;
  final String interruptLabel;
  final Future<String> Function(Uint8List wav) transcribe;
  final Future<void> Function(String text) onTurn;
  final Future<void> Function() onInterrupt;

  @override
  State<LiveVoiceCall> createState() => _LiveVoiceCallState();
}

class _LiveVoiceCallState extends State<LiveVoiceCall>
    with SingleTickerProviderStateMixin {
  final _mic = VoiceCapture();
  late final AnimationController _pulse;
  _LivePhase _phase = _LivePhase.listening;
  String _line = '';
  bool _open = true;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    unawaited(_loop());
  }

  Future<void> _loop() async {
    while (mounted && _open) {
      setState(() => _phase = _LivePhase.listening);
      final wav = await _mic.untilPause(alive: () => mounted && _open);
      if (!mounted || !_open) return;
      if (wav == null) continue;
      setState(() => _phase = _LivePhase.thinking);
      String text = '';
      try {
        text = await widget.transcribe(wav);
      } catch (_) {
        text = '';
      }
      if (!mounted || !_open || text.isEmpty) continue;
      setState(() {
        _line = text;
        _phase = _LivePhase.speaking;
      });
      try {
        await widget.onTurn(text);
      } catch (_) {}
    }
  }

  Future<void> _hangUp() async {
    _open = false;
    await _mic.dispose();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _tapOrb() async {
    if (_phase != _LivePhase.speaking) return;
    await widget.onInterrupt();
    setState(() => _phase = _LivePhase.listening);
  }

  @override
  void dispose() {
    _open = false;
    _pulse.dispose();
    unawaited(_mic.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = switch (_phase) {
      _LivePhase.listening => widget.listenLabel,
      _LivePhase.thinking => widget.thinkLabel,
      _LivePhase.speaking => widget.speakLabel,
    };
    return Material(
      color: LaniColors.canvasOf(context),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            children: [
              Text(
                'Lani',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                  color: scheme.onSurface,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => unawaited(_tapOrb()),
                child: SizedBox(
                  width: 220,
                  height: 220,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) {
                      final t = Curves.easeInOut.transform(_pulse.value);
                      final core = _phase == _LivePhase.speaking ? 148.0 : 128.0;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          for (var ring = 2; ring >= 1; ring--)
                            Container(
                              width: core + 28 * ring + 22 * t,
                              height: core + 28 * ring + 22 * t,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: scheme.primary.withValues(
                                  alpha: (0.16 - 0.05 * ring) * (0.55 + 0.45 * (1 - t)),
                                ),
                              ),
                            ),
                          Container(
                            width: core + 8 * t,
                            height: core + 8 * t,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: scheme.primary,
                            ),
                            child: Icon(
                              _phase == _LivePhase.listening
                                  ? FLucideIcons.mic
                                  : FLucideIcons.volume2,
                              color: scheme.onPrimary,
                              size: 42,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                status,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: scheme.onSurface,
                ),
              ),
              if (_phase == _LivePhase.speaking) ...[
                const SizedBox(height: 6),
                Text(
                  widget.interruptLabel,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                ),
              ],
              if (_line.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  _line,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 15,
                    height: 1.4,
                  ),
                ),
              ],
              const Spacer(),
              LaniPrimaryButton(
                label: widget.endLabel,
                onPress: () => unawaited(_hangUp()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
