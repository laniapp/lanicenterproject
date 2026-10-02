import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/widgets/iraq_flag_bytes.dart';
import 'package:lanicenter/widgets/kurdistan_flag_bytes.dart';
import 'package:lanicenter/widgets/us_flag_bytes.dart';

/// Uniform painted flags — never mix emoji + images.
class LanguageFlag extends StatelessWidget {
  const LanguageFlag(this.lang, {super.key, this.size = 22});

  final AppLang lang;
  final double size;

  @override
  Widget build(BuildContext context) {
    switch (lang) {
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.kmr:
      case AppLang.hac:
        return NationFlag.kurdistan(size: size);
      case AppLang.ar:
        return NationFlag.iraq(size: size);
      case AppLang.en:
        return NationFlag.uk(size: size);
    }
  }
}

enum _FlagKind { paint, iraq, kurdistan, us }

/// ISO / regional flag plate (same rounded style everywhere).
class NationFlag extends StatelessWidget {
  const NationFlag._({
    this.painter,
    this.kind = _FlagKind.paint,
    this.size = 22,
  }) : assert(painter != null || kind != _FlagKind.paint);

  /// Official Iraq flag (user-provided PNG with Kufic Takbir).
  factory NationFlag.iraq({double size = 22}) =>
      NationFlag._(kind: _FlagKind.iraq, size: size);

  factory NationFlag.kurdistan({double size = 22}) =>
      NationFlag._(kind: _FlagKind.kurdistan, size: size);

  factory NationFlag.uk({double size = 22}) =>
      NationFlag._(painter: const _UkFlagPainter(), size: size);

  factory NationFlag.iso(String? iso, {double size = 22}) {
    final code = (iso ?? '').toUpperCase();
    return switch (code) {
      'IQ' => NationFlag.iraq(size: size),
      'GB' || 'UK' => NationFlag.uk(size: size),
      'US' => NationFlag._(kind: _FlagKind.us, size: size),
      'TR' => NationFlag._(painter: const _TrFlagPainter(), size: size),
      'AE' => NationFlag._(painter: const _AeFlagPainter(), size: size),
      'SA' => NationFlag._(painter: const _SaFlagPainter(), size: size),
      'IR' => NationFlag._(painter: const _IrFlagPainter(), size: size),
      'SY' => NationFlag._(painter: const _SyFlagPainter(), size: size),
      'JO' => NationFlag._(painter: const _JoFlagPainter(), size: size),
      'EG' => NationFlag._(painter: const _EgFlagPainter(), size: size),
      'DE' => NationFlag._(painter: const _DeFlagPainter(), size: size),
      'FR' => NationFlag._(painter: const _FrFlagPainter(), size: size),
      _ => NationFlag._(painter: _IsoFallbackPainter(code), size: size),
    };
  }

  final CustomPainter? painter;
  final _FlagKind kind;
  final double size;

  Uint8List? get _bytes => switch (kind) {
        _FlagKind.iraq => kIraqFlagPng,
        _FlagKind.kurdistan => kKurdistanFlagPng,
        _FlagKind.us => kUsFlagPng,
        _FlagKind.paint => null,
      };

  @override
  Widget build(BuildContext context) {
    final h = size * 0.72;
    final bytes = _bytes;
    final Widget child = bytes != null
        ? Image.memory(
            bytes,
            width: size,
            height: h,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          )
        : CustomPaint(painter: painter);
    // Flags must never mirror under RTL ambient Directionality.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          width: size,
          height: h,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0x22000000), width: 0.5),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

void _stripeH(Canvas c, Size s, List<Color> colors) {
  final h = s.height / colors.length;
  for (var i = 0; i < colors.length; i++) {
    c.drawRect(
      Rect.fromLTWH(0, h * i, s.width, h + 0.5),
      Paint()..color = colors[i],
    );
  }
}

void _stripeV(Canvas c, Size s, List<Color> colors) {
  final w = s.width / colors.length;
  for (var i = 0; i < colors.length; i++) {
    c.drawRect(
      Rect.fromLTWH(w * i, 0, w + 0.5, s.height),
      Paint()..color = colors[i],
    );
  }
}

class _UkFlagPainter extends CustomPainter {
  const _UkFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF012169));
    final w = size.width;
    final h = size.height;
    final white = Paint()
      ..color = Colors.white
      ..strokeWidth = h * 0.22
      ..style = PaintingStyle.stroke;
    final red = Paint()
      ..color = const Color(0xFFC8102E)
      ..strokeWidth = h * 0.12
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset.zero, Offset(w, h), white);
    canvas.drawLine(Offset(w, 0), Offset(0, h), white);
    canvas.drawLine(Offset.zero, Offset(w, h), red);
    canvas.drawLine(Offset(w, 0), Offset(0, h), red);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w / 2, h / 2), width: w * 0.22, height: h),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w / 2, h / 2), width: w, height: h * 0.28),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w / 2, h / 2), width: w * 0.14, height: h),
      Paint()..color = const Color(0xFFC8102E),
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(w / 2, h / 2), width: w, height: h * 0.16),
      Paint()..color = const Color(0xFFC8102E),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TrFlagPainter extends CustomPainter {
  const _TrFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE30A17));
    canvas.drawCircle(
      Offset(size.width * 0.42, size.height / 2),
      size.height * 0.28,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(size.width * 0.48, size.height / 2),
      size.height * 0.22,
      Paint()..color = const Color(0xFFE30A17),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AeFlagPainter extends CustomPainter {
  const _AeFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeH(canvas, size, const [
      Color(0xFF00732F),
      Color(0xFFFFFFFF),
      Color(0xFF000000),
    ]);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * 0.28, size.height),
      Paint()..color = const Color(0xFFFF0000),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SaFlagPainter extends CustomPainter {
  const _SaFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF006C35));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height * 0.42),
          width: size.width * 0.55,
          height: size.height * 0.18,
        ),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _IrFlagPainter extends CustomPainter {
  const _IrFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeH(canvas, size, const [
      Color(0xFF239F40),
      Color(0xFFFFFFFF),
      Color(0xFFDA0000),
    ]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SyFlagPainter extends CustomPainter {
  const _SyFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeH(canvas, size, const [
      Color(0xFFCE1126),
      Color(0xFFFFFFFF),
      Color(0xFF000000),
    ]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _JoFlagPainter extends CustomPainter {
  const _JoFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeH(canvas, size, const [
      Color(0xFF000000),
      Color(0xFFFFFFFF),
      Color(0xFF007A3D),
    ]);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.35, size.height / 2)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFCE1126));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EgFlagPainter extends CustomPainter {
  const _EgFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeH(canvas, size, const [
      Color(0xFFE31837),
      Color(0xFFFFFFFF),
      Color(0xFF000000),
    ]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DeFlagPainter extends CustomPainter {
  const _DeFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeH(canvas, size, const [
      Color(0xFF000000),
      Color(0xFFDD0000),
      Color(0xFFFFCE00),
    ]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FrFlagPainter extends CustomPainter {
  const _FrFlagPainter();
  @override
  void paint(Canvas canvas, Size size) {
    _stripeV(canvas, size, const [
      Color(0xFF002395),
      Color(0xFFFFFFFF),
      Color(0xFFED2939),
    ]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _IsoFallbackPainter extends CustomPainter {
  const _IsoFallbackPainter(this.iso);
  final String iso;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF334155));
    final tp = TextPainter(
      text: TextSpan(
        text: iso.isEmpty ? '?' : iso,
        style: TextStyle(
          // Painter has no BuildContext — keep light glyph on slate fallback.
          color: const Color(0xFFFFFFFF),
          fontSize: size.height * 0.42,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _IsoFallbackPainter oldDelegate) =>
      oldDelegate.iso != iso;
}
