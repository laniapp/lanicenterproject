import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  var _ready = false;
  var _leaving = false;
  String? _dest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
    Future<void>.delayed(const Duration(seconds: 12), () {
      if (!mounted) return;
      _dest ??= '/login';
      _leave();
    });
  }

  void _pick() {
    final status = ref.read(authProvider).status;
    if (status == AuthStatus.authenticated) {
      _dest = '/';
    } else if (status == AuthStatus.unauthenticated) {
      _dest = '/login';
    }
    _leave();
  }

  void _leave() {
    if (!_ready || _dest == null || _leaving || !mounted) return;
    _leaving = true;
    setState(() {});
    Future<void>.delayed(const Duration(milliseconds: 460), () {
      if (!mounted || _dest == null) return;
      context.go(_dest!);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (_, next) {
      if (next.status == AuthStatus.authenticated) {
        _dest = '/';
      } else if (next.status == AuthStatus.unauthenticated) {
        _dest = '/login';
      }
      _leave();
    });
    return Scaffold(
      backgroundColor: LaniColors.surface,
      body: Center(
        child: LaniBrandIntro(
          brand: LaniAppBrand.supplier,
          color: LaniSupplier.primary,
          height: 84,
          outro: _leaving,
          onReady: () {
            _ready = true;
            _leave();
          },
        ),
      ),
    );
  }
}
