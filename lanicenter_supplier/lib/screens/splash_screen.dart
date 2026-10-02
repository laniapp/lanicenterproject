import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/brand_logo.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go());
    // Failsafe: never stay on splash if auth bootstrap stalls.
    Future<void>.delayed(const Duration(seconds: 12), () {
      if (!mounted) return;
      if (ref.read(authProvider).status == AuthStatus.unknown) {
        context.go('/login');
      }
    });
  }

  void _go() {
    final status = ref.read(authProvider).status;
    if (status == AuthStatus.authenticated) {
      context.go('/');
    } else if (status == AuthStatus.unauthenticated) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (_, next) {
      if (next.status == AuthStatus.authenticated) {
        context.go('/');
      } else if (next.status == AuthStatus.unauthenticated) {
        context.go('/login');
      }
    });
    return Scaffold(
      backgroundColor: LaniColors.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 96, asAppIcon: true),
            const SizedBox(height: 18),
            const BrandWordmark(height: 36, maxWidth: 200),
            const SizedBox(height: 28),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: LaniColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
