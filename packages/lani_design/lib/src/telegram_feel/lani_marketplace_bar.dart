import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/glass/lani_glass.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/telegram_feel/lani_tg_feel.dart';
import 'package:lani_design/src/tokens.dart';

/// Sticky marketplace header — Ocean canvas chrome (matches page + nav).
class LaniMarketplaceBar extends StatelessWidget {
  const LaniMarketplaceBar({
    super.key,
    required this.searchHint,
    required this.onSearchTap,
    this.leading,
    this.actions = const [],
    this.toolbarHeight = 48,
    this.searchHeight = 44,
  });

  final String searchHint;
  final VoidCallback onSearchTap;
  final Widget? leading;
  final List<Widget> actions;
  final double toolbarHeight;
  final double searchHeight;

  double get totalHeight => toolbarHeight + searchHeight + 14;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: LaniOcean.canvas,
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: toolbarHeight,
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    if (leading != null)
                      Expanded(child: leading!)
                    else
                      const Spacer(),
                    ...actions.map(
                      (w) => IconTheme(
                        data: const IconThemeData(
                          color: LaniOcean.ink,
                          size: 22,
                        ),
                        child: w,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: LaniSpringTap(
                  onTap: onSearchTap,
                  child: LaniGlassSurface(
                    borderRadius: BorderRadius.circular(999),
                    tint: LaniOcean.surface2,
                    specular: false,
                    enabled: false,
                    padding: EdgeInsets.zero,
                    child: SizedBox(
                      height: searchHeight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: [
                            Icon(
                              FLucideIcons.search,
                              size: 18,
                              color: LaniOcean.muted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                searchHint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color:
                                      LaniOcean.muted.withValues(alpha: 0.95),
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: LaniOcean.primary,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: LaniSurfaces.elevationSoft,
                              ),
                              child: const Icon(
                                FLucideIcons.search,
                                size: 16,
                                color: LaniOcean.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flash / deals strip header — marketplace urgency without third-party branding.
class LaniFlashStripHeader extends StatelessWidget {
  const LaniFlashStripHeader({
    super.key,
    required this.title,
    this.trailing,
    this.icon = FLucideIcons.flame,
  });

  final String title;
  final Widget? trailing;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return LaniFadeRise(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              LaniOcean.danger.withValues(alpha: 0.12),
              LaniOcean.primary.withValues(alpha: 0.08),
            ],
          ),
          borderRadius: BorderRadius.circular(LaniGlass.radiusSm),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: Row(
          children: [
            Icon(icon, color: LaniOcean.danger, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  letterSpacing: -0.2,
                  color: LaniOcean.ink,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
