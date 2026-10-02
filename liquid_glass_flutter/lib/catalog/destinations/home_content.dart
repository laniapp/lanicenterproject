import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/catalog_destination.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';

/// Exact layout/copy of Kyant `HomeContent`.
class HomeContent extends StatelessWidget {
  const HomeContent({super.key, required this.onNavigate});

  final ValueChanged<CatalogDestination> onNavigate;

  @override
  Widget build(BuildContext context) {
    final contentColor = catalogContentColor(context);

    return Scaffold(
      backgroundColor:
          catalogIsLight(context) ? Colors.white : const Color(0xFF121212),
      body: ListView(
        padding: EdgeInsets.only(
          top: MediaQuery.paddingOf(context).top,
          bottom: MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 4),
            child: Text(
              'Liquid Glass',
              style: TextStyle(
                color: contentColor,
                fontSize: 34,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Text(
              'Apple-style liquid glass · Kyant Backdrop',
              style: TextStyle(
                color: contentColor.withValues(alpha: 0.45),
                fontSize: 15,
              ),
            ),
          ),
          const _Subtitle('Liquid glass components'),
          _Item(onNavigate, CatalogDestination.buttons, 'Buttons'),
          _Item(onNavigate, CatalogDestination.toggle, 'Toggle'),
          _Item(onNavigate, CatalogDestination.slider, 'Slider'),
          _Item(onNavigate, CatalogDestination.bottomTabs, 'Bottom tabs'),
          _Item(onNavigate, CatalogDestination.dialog, 'Dialog'),
          const _Subtitle('System UIs'),
          _Item(onNavigate, CatalogDestination.lockScreen, 'Lock screen'),
          _Item(onNavigate, CatalogDestination.controlCenter, 'Control center'),
          _Item(onNavigate, CatalogDestination.magnifier, 'Magnifier'),
          _Item(onNavigate, CatalogDestination.music, 'Music'),
          const _Subtitle('Adjust & experiments'),
          _Item(
            onNavigate,
            CatalogDestination.glassPlayground,
            'Glass settings',
          ),
          _Item(
            onNavigate,
            CatalogDestination.adaptiveLuminanceGlass,
            'Adaptive luminance glass',
          ),
          _Item(
            onNavigate,
            CatalogDestination.progressiveBlur,
            'Progressive blur',
          ),
          _Item(
            onNavigate,
            CatalogDestination.scrollContainer,
            'Scroll container',
          ),
          _Item(
            onNavigate,
            CatalogDestination.lazyScrollContainer,
            'Lazy scroll container',
          ),
        ],
      ),
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF007AFF),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.onNavigate, this.destination, this.label);
  final ValueChanged<CatalogDestination> onNavigate;
  final CatalogDestination destination;
  final String label;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onNavigate(destination),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: TextStyle(
              color: catalogContentColor(context),
              fontSize: 17,
            ),
          ),
        ),
      ),
    );
  }
}
