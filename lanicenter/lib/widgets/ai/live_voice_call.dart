import 'dart:async';
import 'dart:math' as math;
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
  final Future<String> Function(String text) onTurn;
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
      if (!mounted || !_open) return;
      if (text.isEmpty) {
        setState(() => _line = 'نەمبیست، دووبارە بڵێ گیان.');
        continue;
      }
      setState(() {
        _line = text;
        _phase = _LivePhase.speaking;
      });
      var said = '';
      try {
        said = await widget.onTurn(text);
      } catch (_) {}
      if (!mounted || !_open) return;
      if (said.trim().isNotEmpty) setState(() => _line = said.trim());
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
                  width: 260,
                  height: 260,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, _) {
                      final t = Curves.easeInOut.transform(_pulse.value);
                      final energy = switch (_phase) {
                        _LivePhase.listening => _mic.level.clamp(0.08, 1.0),
                        _LivePhase.thinking => 0.2 + 0.16 * t,
                        _LivePhase.speaking => 0.42 + 0.5 * t,
                      };
                      final core = 118 + 22 * energy;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          for (var ring = 3; ring >= 1; ring--)
                            Container(
                              width: core + ring * (26 + 18 * energy) + 10 * t,
                              height: core + ring * (26 + 18 * energy) + 10 * t,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: scheme.primary.withValues(
                                  alpha: (0.18 - 0.04 * ring) * (0.45 + energy),
                                ),
                              ),
                            ),
                          Container(
                            width: core,
                            height: core,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: scheme.primary,
                            ),
                            child: Center(
                              child: _VoiceBars(
                                color: scheme.onPrimary,
                                energy: energy,
                                phase: t,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
              AnimatedSwitcher(
                duration: LaniMotion.fast,
                switchInCurve: LaniMotion.easeOut,
                switchOutCurve: Curves.easeInCubic,
                child: Text(
                  status,
                  key: ValueKey(status),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: scheme.onSurface,
                  ),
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
                AnimatedSwitcher(
                  duration: LaniMotion.fast,
                  child: Text(
                    _line,
                    key: ValueKey(_line),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 15,
                      height: 1.4,
                    ),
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

class _VoiceBars extends StatelessWidget {
  const _VoiceBars({
    required this.color,
    required this.energy,
    required this.phase,
  });

  final Color color;
  final double energy;
  final double phase;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < 5; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(99),
              ),
              child: SizedBox(
                width: 5,
                height: 8 +
                    34 *
                        energy *
                        (0.35 +
                            0.65 *
                                (0.5 +
                                    0.5 *
                                        math.sin(
                                          phase * math.pi * 2 + i * 0.85,
                                        ))),
              ),
            ),
          ),
      ],
    );
  }
}
