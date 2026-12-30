// File: lib/widgets/state_views.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

/// Keep the action centered in the visible area, and reachable when text grows.
/// In a sliver the parent already scrolls, so don't create a nested viewport.
class _StateViewport extends StatelessWidget {
  const _StateViewport({required this.child, required this.bottomInset});

  final Widget child;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.hasBoundedHeight
            ? Center(child: SingleChildScrollView(primary: false, child: child))
            : child,
      ),
    );
  }
}

/// Buyer aliases → [LaniErrorBody] / [LaniEmptyBody] / soft skeletons.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.message,
    this.onRetry,
    required this.retryLabel,
    this.bottomInset = 0,
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return _StateViewport(
      bottomInset: bottomInset,
      child: LaniErrorBody(
        message: message,
        onRetry: onRetry,
        retryLabel: retryLabel,
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.icon = FLucideIcons.inbox,
    this.lottie,
    this.actionLabel,
    this.onAction,
    this.bottomInset = 0,
  });

  final String message;
  final IconData icon;
  final LaniLottieAsset? lottie;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return _StateViewport(
      bottomInset: bottomInset,
      child: LaniEmptyBody(
        message: message,
        icon: icon,
        lottie: LaniMotion.reduced(context) ? null : lottie,
        lottieSize: MediaQuery.sizeOf(context).height < 640 ? 88 : 120,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }
}

/// Soft page skeleton — never a centered spinner wipe.
class LoadingScaffold extends StatelessWidget {
  const LoadingScaffold({super.key, this.message});

  /// Kept for call-site compat; skeletons don't show message text.
  final String? message;

  @override
  Widget build(BuildContext context) {
    return const PageSkeleton();
  }
}
