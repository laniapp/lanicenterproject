import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_admin/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';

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
  }

  String _homePath() {
    const startPath = String.fromEnvironment('START_PATH');
    if (startPath.startsWith('/')) return startPath;
    return QaSmokeLaunch.takePendingRoute() ?? '/';
  }

  void _go() {
    final status = ref.read(authProvider).status;
    if (status == AuthStatus.authenticated) {
      context.go(_homePath());
    } else if (status == AuthStatus.unauthenticated) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (_, next) {
      if (next.status == AuthStatus.authenticated) {
        context.go(_homePath());
      } else if (next.status == AuthStatus.unauthenticated) {
        context.go('/login');
      }
    });
    final strings = ref.watch(stringsProvider);
    return FScaffold(
      childPad: false,
      child: Container(
        color: LaniColors.canvas,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LaniBrandMark(
                size: 72,
                brand: LaniAppBrand.staff,
                color: LaniStaff.primary,
              ),
              const SizedBox(height: 16),
              Text(
                strings.tr('loading'),
                style: TextStyle(color: LaniColors.muted),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 28,
                height: 28,
                child: FCircularProgress(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
