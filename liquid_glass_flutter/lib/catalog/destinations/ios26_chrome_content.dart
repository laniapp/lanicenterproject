import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// iOS 26 chrome — liquid_glass_widgets Impeller **premium** refraction.
/// adaptive_platform_ui layout ideas; Android looks like iOS.
class Ios26ChromeContent extends StatefulWidget {
  const Ios26ChromeContent({super.key, this.onOpenCatalog});

  final VoidCallback? onOpenCatalog;

  @override
  State<Ios26ChromeContent> createState() => _Ios26ChromeContentState();
}

class _Ios26ChromeContentState extends State<Ios26ChromeContent> {
  int _tab = 0;
  bool _wifi = true;

  static const _q = GlassQuality.premium;

  static final _tabs = [
    GlassTab(
      icon: const Icon(CupertinoIcons.house),
      activeIcon: const Icon(CupertinoIcons.house_fill),
      label: 'Home',
      glowColor: const Color(0xFF0088FF),
    ),
    GlassTab(
      icon: const Icon(CupertinoIcons.search),
      label: 'Search',
      glowColor: const Color(0xFF0088FF),
    ),
    GlassTab(
      icon: const Icon(CupertinoIcons.heart),
      activeIcon: const Icon(CupertinoIcons.heart_fill),
      label: 'Saved',
      glowColor: const Color(0xFFFF2D55),
    ),
    GlassTab(
      icon: const Icon(CupertinoIcons.person),
      activeIcon: const Icon(CupertinoIcons.person_fill),
      label: 'Profile',
      glowColor: const Color(0xFF34C759),
    ),
  ];

  static const _titles = ['Home', 'Search', 'Saved', 'Profile'];

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final btnW = MediaQuery.sizeOf(context).width - 40;

    return GlassAdaptiveScope(
      minQuality: GlassQuality.premium,
      maxQuality: GlassQuality.premium,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/system_home_screen_light.webp',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Image.asset(
              'assets/wallpaper_light.webp',
              fit: BoxFit.cover,
            ),
          ),

          Positioned.fill(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, top + 72, 20, bottom + 110),
              children: [
                Text(
                  _titles[_tab],
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    decoration: TextDecoration.none,
                    shadows: [Shadow(blurRadius: 10, color: Colors.black54)],
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'iOS 26 Liquid Glass · Impeller premium\nAndroid = same look as iOS',
                  style: TextStyle(
                    color: Color(0xF0FFFFFF),
                    fontSize: 15,
                    decoration: TextDecoration.none,
                    shadows: [Shadow(blurRadius: 8, color: Colors.black45)],
                  ),
                ),
                const SizedBox(height: 28),
                GlassButton.custom(
                  onTap: () {},
                  quality: _q,
                  useOwnLayer: true,
                  height: 52,
                  width: btnW,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 26),
                  settings: const LiquidGlassSettings(
                    thickness: 30,
                    blur: 10,
                    refractiveIndex: 1.25,
                    lightIntensity: 0.7,
                    chromaticAberration: 0.02,
                    glassColor: Color(0x990088FF),
                  ),
                  child: const Text(
                    'Prominent Glass Button',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                GlassButton.custom(
                  onTap: () {},
                  quality: _q,
                  useOwnLayer: true,
                  height: 52,
                  width: btnW,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 26),
                  settings: const LiquidGlassSettings(
                    thickness: 26,
                    blur: 12,
                    refractiveIndex: 1.22,
                    lightIntensity: 0.6,
                    glassColor: Color(0x38FFFFFF),
                  ),
                  child: const Text(
                    'Tinted Glass Button',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                GlassContainer(
                  useOwnLayer: true,
                  quality: _q,
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const LiquidRoundedSuperellipse(borderRadius: 16),
                  settings: const LiquidGlassSettings(
                    thickness: 24,
                    blur: 12,
                    refractiveIndex: 1.2,
                    lightIntensity: 0.65,
                    glassColor: Color(0x22FFFFFF),
                  ),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.wifi, color: Colors.white),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Wi‑Fi',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            decoration: TextDecoration.none,
                            shadows: [
                              Shadow(blurRadius: 4, color: Colors.black38),
                            ],
                          ),
                        ),
                      ),
                      GlassSwitch(
                        value: _wifi,
                        onChanged: (v) => setState(() => _wifi = v),
                        quality: _q,
                        useOwnLayer: true,
                        activeColor: const Color(0xFF34C759),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GlassContainer(
                  useOwnLayer: true,
                  quality: _q,
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const LiquidRoundedSuperellipse(borderRadius: 16),
                  settings: const LiquidGlassSettings(
                    thickness: 24,
                    blur: 12,
                    refractiveIndex: 1.2,
                    lightIntensity: 0.65,
                    glassColor: Color(0x22FFFFFF),
                  ),
                  child: const Row(
                    children: [
                      Icon(CupertinoIcons.speaker_2_fill, color: Colors.white),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Volume · Liquid Glass row',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            decoration: TextDecoration.none,
                            shadows: [
                              Shadow(blurRadius: 4, color: Colors.black38),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // iOS 26 nav: separate glass capsules (not one milky bar).
          Positioned(
            top: top + 8,
            left: 16,
            child: GlassButton(
              icon: const Icon(CupertinoIcons.chevron_back),
              onTap: () => widget.onOpenCatalog?.call(),
              quality: _q,
              useOwnLayer: true,
              width: 44,
              height: 44,
              stretch: 0.1,
              iconColor: const Color(0xFF0088FF),
              settings: const LiquidGlassSettings(
                thickness: 28,
                blur: 12,
                refractiveIndex: 1.22,
                lightIntensity: 0.7,
                glassColor: Color(0x40FFFFFF),
              ),
            ),
          ),
          Positioned(
            top: top + 14,
            left: 0,
            right: 0,
            child: const IgnorePointer(
              child: Text(
                'Liquid Glass',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                  shadows: [
                    Shadow(blurRadius: 6, color: Color(0x66FFFFFF)),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: top + 8,
            right: 16,
            child: GlassButtonGroup.icons(
              quality: _q,
              useOwnLayer: true,
              borderRadius: 22,
              settings: const LiquidGlassSettings(
                thickness: 28,
                blur: 12,
                refractiveIndex: 1.22,
                lightIntensity: 0.7,
                glassColor: Color(0x40FFFFFF),
              ),
              items: [
                GlassButtonGroupItem(
                  icon: const Icon(CupertinoIcons.square_list),
                  onTap: () => widget.onOpenCatalog?.call(),
                ),
                GlassButtonGroupItem(
                  icon: const Icon(CupertinoIcons.gear),
                  onTap: () {},
                ),
              ],
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: GlassTabBar.bottom(
              tabs: _tabs,
              selectedIndex: _tab,
              onTabSelected: (i) => setState(() => _tab = i),
              quality: _q,
              backgroundQuality: _q,
              enableBlend: true,
              magnification: 1.15,
              verticalPadding: 10,
              selectedIconColor: const Color(0xFF0088FF),
              selectedLabelColor: const Color(0xFF0088FF),
              unselectedIconColor: Colors.black54,
              unselectedLabelColor: Colors.black54,
              indicatorColor: const Color(0x55FFFFFF),
            ),
          ),
        ],
      ),
    );
  }
}
