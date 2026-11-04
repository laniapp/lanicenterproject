import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/widgets/admin_hover.dart';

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
        const SizedBox(height: 12),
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
              borderRadius: BorderRadius.circular(LaniSpace.radiusSm),
              boxShadow: LaniSurfaces.elevationSoft,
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
            final cols = w >= 760
                ? 4
                : w >= 480
                    ? 2
                    : 1;
            const gap = 12.0;
            final tileW =
                ((w - gap * (cols - 1)) / cols).floorToDouble().clamp(0.0, w);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < tiles.length; i++)
                  SizedBox(
                    width: tileW,
                    child: LaniFadeRise(
                      delay: Duration(milliseconds: 28 * i.clamp(0, 10)),
                      child: _AttentionTile(data: tiles[i]),
                    ),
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
    return AdminHover(
      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
      idleColor: Colors.transparent,
      hoverColor: Colors.transparent,
      scaleOnHover: 1.02,
      liftOnHover: 2,
      child: LaniSpringTap(
        onTap: data.onTap,
        child: DecoratedBox(
          decoration: LaniSurfaces.card(
            selected: hot,
            color: LaniSurfaces.fillOf(context),
          ),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: hot
                      ? Colors.white.withValues(alpha: 0.7)
                      : colors.mutedForeground.withValues(alpha: 0.1),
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
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.mutedForeground,
                            height: 1.35,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${data.count}',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            height: 1,
                            color: colors.foreground,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ),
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
      ),
    );
  }
}
