import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/brand/lani_brand_intro.dart';
import 'package:lani_design/src/motion/lani_lottie.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/spacing.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';
import 'package:lani_design/src/text_style.dart';

/// Shared loading / error / empty states (Forui + Ocean).
class LaniLoadingBody extends StatelessWidget {
  const LaniLoadingBody({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LaniSpace.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LaniMarkLoader(),
            if (message != null) ...[
              const SizedBox(height: LaniSpace.lg),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: laniInheritTextStyle(
                  context,
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class LaniErrorBody extends StatelessWidget {
  const LaniErrorBody({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LaniSpace.xxl),
        child: LaniFadeRise(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FLucideIcons.circleAlert,
                size: 48,
                color: colors.destructive,
              ),
              const SizedBox(height: LaniSpace.md),
              Text(
                message,
                textAlign: TextAlign.center,
                style: laniInheritTextStyle(
                  context,
                  color: colors.mutedForeground,
                  height: 1.4,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: LaniSpace.lg),
                LaniSpringButton(
                  label: retryLabel,
                  onPress: onRetry,
                  expand: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class LaniEmptyBody extends StatelessWidget {
  const LaniEmptyBody({
    super.key,
    required this.message,
    this.icon = FLucideIcons.inbox,
    this.lottie,
    this.lottieSize = 140,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final LaniLottieAsset? lottie;
  final double lottieSize;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LaniSpace.xxxl),
        child: LaniPopIn(
          duration: LaniMotion.dramatic,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (lottie != null)
                LaniLottie(asset: lottie!, size: lottieSize)
              else
                Icon(
                  icon,
                  size: 56,
                  color: colors.mutedForeground.withValues(alpha: 0.7),
                ),
              const SizedBox(height: LaniSpace.lg),
              Text(
                message,
                textAlign: TextAlign.center,
                style: laniInheritTextStyle(
                  context,
                  color: colors.mutedForeground,
                  height: 1.45,
                  fontSize: 15,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: LaniSpace.xl),
                LaniSpringButton(
                  label: actionLabel!,
                  onPress: onAction,
                  expand: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
