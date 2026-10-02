// File: lib/widgets/secure_checkout_scope.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Blocks screenshots / screen recordings (Android `FLAG_SECURE`).
///
/// Use only on wallet-payment sheets (FIB / FastPay PAN). Do **not** wrap the
/// COD checkout or address/map screens — that paints the recorder black for
/// 10–16s and looks like a freeze in QA video.
///
/// Debug builds leave capture enabled so QA can still record the pay flow;
/// release and profile builds always protect the PAN entry screen.
const bool kBlockScreenshots = !kDebugMode;

class SecureCheckoutScope extends StatefulWidget {
  const SecureCheckoutScope({super.key, required this.child});

  final Widget child;

  @override
  State<SecureCheckoutScope> createState() => _SecureCheckoutScopeState();
}

class _SecureCheckoutScopeState extends State<SecureCheckoutScope> {
  static const _channel = MethodChannel('lanicenter/secure_flag');

  @override
  void initState() {
    super.initState();
    if (kBlockScreenshots) {
      _setSecure(true);
    } else {
      // Ensure any prior FLAG_SECURE is cleared so bug screenshots work.
      _setSecure(false);
    }
  }

  @override
  void dispose() {
    if (kBlockScreenshots) _setSecure(false);
    super.dispose();
  }

  Future<void> _setSecure(bool enabled) async {
    try {
      await _channel.invokeMethod('setSecure', enabled);
    } catch (e) {
      // Platform channel optional — ignore on unsupported hosts.
      debugPrint('[secure-checkout] setSecure failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
