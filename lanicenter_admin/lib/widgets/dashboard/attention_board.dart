import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

class AttentionBoard extends StatelessWidget {
  const AttentionBoard({
    super.key,
    required this.title,
    required this.tiles,
    this.errorMessage,
    this.loading = false,
  });

  final String title;
  final List<AttentionTileData> tiles;
  final String? errorMessage;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.foreground,
              ),
        ),
        const SizedBox(height: 10),
        if (loading)
          SizedBox(
            height: 2,
            child: ColoredBox(
              color: LaniStaff.primary.withValues(alpha: 0.35),
            ),
          ),
        if (errorMessage != null) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.destructive.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                errorMessage!,
                style: TextStyle(color: colors.destructive, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            final cols = w >= 1100
                ? 4
                : w >= 800
                    ? 3
                    : w >= 520
                        ? 2
                        : 1;
            const gap = 10.0;
            final tileW =
                ((w - gap * (cols - 1)) / cols).floorToDouble().clamp(0.0, w);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final t in tiles)
                  SizedBox(
                    width: tileW,
                    child: _AttentionTile(data: t),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class AttentionTileData {
  const AttentionTileData({
    required this.label,
    required this.count,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final VoidCallback onTap;
}

class _AttentionTile extends StatelessWidget {
  const _AttentionTile({required this.data});

  final AttentionTileData data;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final hot = data.count > 0;
    final accent = hot ? LaniStaff.primary : colors.mutedForeground;
    // Match LaniPanel radiusMd — radiusLg ClipRRect was cutting icons/corners.
    const radius = LaniSpace.radiusMd;
    return LaniPanel(
      padding: EdgeInsets.zero,
      child: LaniSpringTap(
        onTap: data.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: hot ? LaniStaff.primary : colors.border,
                  child: const SizedBox(width: 3),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    child: Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: hot
                                ? LaniStaff.primarySoft
                                : colors.mutedForeground
                                    .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(data.icon, size: 20, color: accent),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                data.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colors.mutedForeground,
                                      height: 1.25,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${data.count}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                      height: 1,
                                      color: colors.foreground,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? FLucideIcons.chevronLeft
                              : FLucideIcons.chevronRight,
                          color: colors.mutedForeground,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
