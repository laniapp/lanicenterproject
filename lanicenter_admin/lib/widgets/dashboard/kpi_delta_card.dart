import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/widgets/admin_hover.dart';

class KpiDeltaCard extends StatelessWidget {
  const KpiDeltaCard({
    super.key,
    required this.label,
    required this.value,
    this.deltaPct,
    this.onTap,
  });

  final String label;
  final String value;
  final double? deltaPct;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.theme.colors;
    final d = deltaPct;
    final up = d != null && d > 0.05;
    final down = d != null && d < -0.05;
    final deltaColor = up
        ? LaniOcean.success
        : down
            ? colors.destructive
            : colors.mutedForeground;

    return AdminHover(
      enabled: onTap != null,
      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
      idleColor: Colors.transparent,
      hoverColor: Colors.transparent,
      scaleOnHover: 1.02,
      liftOnHover: 2,
      child: LaniSpringTap(
        onTap: onTap,
        child: DecoratedBox(
          decoration: LaniSurfaces.card(color: LaniSurfaces.fillOf(context)),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.mutedForeground,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.2,
                  color: colors.foreground,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (d != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      up
                          ? FLucideIcons.trendingUp
                          : down
                              ? FLucideIcons.trendingDown
                              : FLucideIcons.minus,
                      size: 16,
                      color: deltaColor,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${d >= 0 ? '+' : ''}${d.toStringAsFixed(1)}%',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: deltaColor,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}
