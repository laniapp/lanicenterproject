// File: lib/widgets/state_views.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';

/// Buyer aliases → [LaniErrorBody] / [LaniEmptyBody] / soft skeletons.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.message,
    this.onRetry,
    required this.retryLabel,
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return LaniErrorBody(
      message: message,
      onRetry: onRetry,
      retryLabel: retryLabel,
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
  });

  final String message;
  final IconData icon;
  final LaniLottieAsset? lottie;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return LaniEmptyBody(
      message: message,
      icon: icon,
      lottie: lottie,
      actionLabel: actionLabel,
      onAction: onAction,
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
