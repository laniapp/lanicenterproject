// File: lib/widgets/auth_required_gate.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

/// Blocks a route until the buyer is signed in (e.g. /checkout).
class AuthRequiredGate extends ConsumerStatefulWidget {
  const AuthRequiredGate({
    super.key,
    required this.child,
    required this.reasonKey,
    this.fallbackLocation = '/cart',
  });

  final Widget child;
  final String reasonKey;
  final String fallbackLocation;

  @override
  ConsumerState<AuthRequiredGate> createState() => _AuthRequiredGateState();
}

class _AuthRequiredGateState extends ConsumerState<AuthRequiredGate> {
  bool _prompted = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureAuth());
  }

  Future<void> _ensureAuth() async {
    if (!mounted || _prompted || _busy) return;
    if (ref.read(authProvider).isAuthenticated) return;
    _prompted = true;
    setState(() => _busy = true);
    final s = ref.read(stringsProvider);
    final ok = await requireAuth(context, ref, reason: s.tr(widget.reasonKey));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(widget.fallbackLocation);
      }
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final s = ref.watch(stringsProvider);
    if (auth.loading && auth.buyer == null) {
      return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: const PageSkeleton(),
      );
    }
    if (auth.isAuthenticated) {
      return widget.child;
    }
    // Show reason + retry instead of a blank loader while signed out.
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: LaniErrorBody(
        message: s.tr(widget.reasonKey),
        retryLabel: s.tr('sign_in'),
        onRetry: () {
          _prompted = false;
          _ensureAuth();
        },
      ),
    );
  }
}
