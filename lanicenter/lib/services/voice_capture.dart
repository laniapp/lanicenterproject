import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Mic clips as 16 kHz PCM WAV for Giggy. Echo cancel stays on.
class VoiceCapture {
  VoiceCapture() : _rec = AudioRecorder();

  final AudioRecorder _rec;
  bool _closed = false;
  String? _path;
  StreamSubscription<Amplitude>? _amps;
  bool _heard = false;
  DateTime _quietSince = DateTime.now();

  /// 0 is silence, 1 is a loud voice. The live call reads this every frame.
  double level = 0;

  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final dir = await getTemporaryDirectory();
    _path =
        '${dir.path}/lani-mic-${DateTime.now().microsecondsSinceEpoch}.wav';
    _heard = false;
    _quietSince = DateTime.now();
    await _rec.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
        echoCancel: true,
        noiseSuppress: true,
      ),
      path: _path!,
    );
    await _amps?.cancel();
    _amps = _rec.onAmplitudeChanged(const Duration(milliseconds: 80)).listen((
      amp,
    ) {
      final loud = ((amp.current + 46) / 36).clamp(0.0, 1.0);
      level = level * 0.45 + loud * 0.55;
      if (amp.current > -32) {
        _heard = true;
        _quietSince = DateTime.now();
      }
    });
    return true;
  }

  /// One spoken turn. Returns null when nobody talked, or the call ended.
  Future<Uint8List?> untilPause({
    required bool Function() alive,
    Duration max = const Duration(seconds: 18),
    Duration silence = const Duration(milliseconds: 420),
  }) async {
    final ok = await start();
    if (!ok) return null;
    final started = DateTime.now();
    while (alive()) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final elapsed = DateTime.now().difference(started);
      if (elapsed > max) break;
      if (_heard &&
          elapsed > const Duration(milliseconds: 380) &&
          DateTime.now().difference(_quietSince) > silence) {
        break;
      }
      if (!_heard && elapsed > const Duration(seconds: 8)) break;
    }
    final bytes = await stop();
    if (!alive() || !_heard || bytes == null || bytes.length < 16000) {
      return null;
    }
    return bytes;
  }

  Future<Uint8List?> stop() async {
    await _amps?.cancel();
    _amps = null;
    String? path;
    try {
      path = await _rec.stop();
    } catch (_) {
      path = _path;
    }
    final file = File(path ?? _path ?? '');
    if (!file.existsSync()) return null;
    return file.readAsBytes();
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    await _amps?.cancel();
    if (await _rec.isRecording()) {
      try {
        await _rec.stop();
      } catch (_) {}
    }
    await _rec.dispose();
  }
}
