// File: lib/widgets/lani_system_back.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/lani_dialog.dart';

/// Force Android to deliver back to Flutter.
///
/// Required for [FlutterFragmentActivity] + go_router [ShellRoute]: the default
/// [NavigationNotification.canHandlePop] often becomes `false`, so the OS
/// finishes the Activity (Honor / Huawei especially) without calling Dart.
bool laniForceFrameworkHandlesBack(NavigationNotification notification) {
  switch (WidgetsBinding.instance.lifecycleState) {
    case null:
    case AppLifecycleState.detached:
    case AppLifecycleState.inactive:
      return true;
    case AppLifecycleState.resumed:
    case AppLifecycleState.hidden:
    case AppLifecycleState.paused:
      SystemNavigator.setFrameworkHandlesBack(true);
      return true;
  }
}

/// Global Android / gesture back — lives under the [Router] (ShellRoute).
///
/// Uses [BackButtonListener] + [PopScope] so both classic and predictive-back
/// paths hit Dart. Never exits except Home → confirm.
class LaniRootBackGuard extends ConsumerStatefulWidget {
  const LaniRootBackGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LaniRootBackGuard> createState() => _LaniRootBackGuardState();
}

class _LaniRootBackGuardState extends ConsumerState<LaniRootBackGuard> {
  bool _exitPromptOpen = false;
  bool _handling = false;

  Future<bool> _onBack() async {
    if (_handling) return true;
    _handling = true;
    try {
      await handleLaniAndroidBack(
        context: context,
        ref: ref,
        exitPromptOpen: _exitPromptOpen,
        setExitPromptOpen: (v) => _exitPromptOpen = v,
      );
    } catch (_) {
      // Never red-screen / kill from the back handler.
    } finally {
      _handling = false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return BackButtonListener(
      onBackButtonPressed: _onBack,
      child: PopScope(
        // Blocks Activity finish when this shell route is what Android peeks.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          unawaited(_onBack());
        },
        child: widget.child,
      ),
    );
  }
}

/// Shared back policy used by shell + pushed pages.
Future<void> handleLaniAndroidBack({
  required BuildContext context,
  required WidgetRef ref,
  required bool exitPromptOpen,
  required void Function(bool) setExitPromptOpen,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();

  final rootNav = rootNavigatorKey.currentState;
  if (rootNav != null && rootNav.canPop()) {
    await rootNav.maybePop();
    return;
  }

  final router = GoRouter.maybeOf(context);
  if (router == null) return;

  if (router.canPop()) {
    router.pop();
    return;
  }

  final path = currentLaniPath(router);

  if (!isLaniHomePath(path)) {
    if (path.startsWith('/search')) {
      try {
        ref.read(filterProvider.notifier).setQuery('');
      } catch (_) {}
    }
    router.go('/');
    return;
  }

  if (exitPromptOpen) return;
  setExitPromptOpen(true);
  try {
    final dialogContext = rootNavigatorKey.currentContext ?? context;
    if (!dialogContext.mounted) return;
    final s = ref.read(stringsProvider).asData?.value;
    if (s == null) return;
    final ok = await showLaniConfirmDialog(
      dialogContext,
      title: s.t('exit_app_title'),
      message: s.t('exit_app_body'),
      confirmLabel: s.t('exit_app_confirm'),
      cancelLabel: s.t('cancel'),
      destructive: true,
    );
    if (ok == true) {
      await SystemNavigator.pop();
    }
  } finally {
    setExitPromptOpen(false);
  }
}

String currentLaniPath(GoRouter router) {
  try {
    final matched = router.state.matchedLocation.trim();
    if (matched.isNotEmpty) return matched;
    return router.state.uri.path;
  } catch (_) {
    try {
      return router.routeInformationProvider.value.uri.path;
    } catch (_) {
      return '/';
    }
  }
}

bool isLaniHomePath(String location) {
  final raw = Uri.tryParse(location)?.path ?? location;
  final p = raw.startsWith('/') ? raw : '/$raw';
  return p == '/' || p.isEmpty;
}

/// Every pushed page: never let Android finish the Activity from here.
class LaniSystemBack extends StatelessWidget {
  const LaniSystemBack({
    super.key,
    required this.child,
    this.fallbackLocation = '/',
  });

  final Widget child;
  final String fallbackLocation;

  void _handle(BuildContext context) {
    // Prefer go_router. Navigator.pop hits this same PopScope(canPop: false)
    // and no-ops, which left nested headers (Loyalty, etc.) stuck.
    if (context.canPop()) {
      context.pop();
      return;
    }
    final dest =
        fallbackLocation.trim().isEmpty ? '/' : fallbackLocation.trim();
    context.go(dest);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handle(context);
      },
      child: child,
    );
  }
}
