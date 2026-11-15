// File: lib/widgets/home/shop_search_row.dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/bug_report_sheet.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_icon_button.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_search.dart';

/// Search field + notification bell with live typewriter placeholder.
class ShopSearchRow extends ConsumerWidget {
  const ShopSearchRow({super.key, this.padding = 12, this.showChat = false});

  final double padding;
  final bool showChat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final leaves = flattenLeafCategories(cats)
        .map((c) => c.localizedName(lang).trim())
        .where((n) => n.length >= 2)
        .take(8)
        .toList();

    final prefix = s.softMin('search_type_prefix', 'بگەڕێ بۆ ');
    final suggestions = <String>[
      s.softMin('search_type_products', 'بەرھەم، براند…'),
      s.softMin('search_type_phone', 'مۆبایل و تابلێت'),
      s.softMin('search_type_laptop', 'لابتۆپ'),
      s.softMin('search_type_fashion', 'جل و بەرگ'),
      s.softMin('search_type_home', 'ماڵ و چێشتخانە'),
      s.softMin('search_type_sku', 'SKU یان کۆد'),
      ...leaves,
    ];
    final seen = <String>{};
    final unique = [
      for (final x in suggestions)
        if (x.trim().isNotEmpty && seen.add(x.trim())) x.trim(),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 4, padding, 8),
      // Search at start (right in RTL / left in LTR); actions at end.
      child: Row(
        children: [
          Expanded(
            child: NativeGlassSearchField(
              placeholder: unique.isEmpty
                  ? s.tr('search_hint_products')
                  : '$prefix${unique.first}',
              onTap: () => context.push('/search'),
              fallback: LaniLiquidPress(
                onTap: () => context.push('/search'),
                child: _SearchFieldChrome(
                  child: SizedBox(
                    height: 48,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          Icon(
                            FLucideIcons.search,
                            size: 20,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _LiveSearchTypewriter(
                              prefix: prefix,
                              suggestions: unique.isEmpty
                                  ? [s.tr('search_hint_products')]
                                  : unique,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: s.tr('report_bug_title'),
            child: NativeGlassIconButton(
              icon: FLucideIcons.bug,
              iconWidget: const BrandMark(size: 28, asAppIcon: true),
              size: 48,
              onTap: () => showBugReportSheet(context),
            ),
          ),
          const SizedBox(width: 8),
          NativeGlassIconButton(
            icon: FLucideIcons.bell,
            symbol: 'bell.fill',
            size: 48,
            onTap: () => context.push('/notifications'),
          ),
          if (showChat) ...[
            const SizedBox(width: 8),
            NativeGlassIconButton(
              icon: FLucideIcons.messageCircle,
              symbol: 'message.fill',
              size: 48,
              onTap: () => context.push('/support'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fixed prefix + animated suggestion (type → hold → delete → next).
class _LiveSearchTypewriter extends StatefulWidget {
  const _LiveSearchTypewriter({
    required this.prefix,
    required this.suggestions,
  });

  final String prefix;
  final List<String> suggestions;

  @override
  State<_LiveSearchTypewriter> createState() => _LiveSearchTypewriterState();
}

class _LiveSearchTypewriterState extends State<_LiveSearchTypewriter>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _accumMs = 0;

  int _index = 0;
  int _chars = 0;
  bool _deleting = false;
  double _pauseMs = 0;
  bool _cursorOn = true;
  double _cursorMs = 0;

  static const _typeMs = 55.0;
  static const _deleteMs = 32.0;
  static const _holdMs = 1600.0;
  static const _gapMs = 280.0;

  String get _current {
    final list = widget.suggestions;
    if (list.isEmpty) return '';
    return list[_index % list.length];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  @override
  void didUpdateWidget(covariant _LiveSearchTypewriter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suggestions.join('|') != widget.suggestions.join('|')) {
      _index = 0;
      _chars = 0;
      _deleting = false;
      _pauseMs = 0;
      _accumMs = 0;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = (_last == Duration.zero)
        ? 16.0
        : (elapsed - _last).inMilliseconds.toDouble().clamp(0, 50);
    _last = elapsed;
    _accumMs += dt;
    _cursorMs += dt;

    var dirty = false;
    if (_cursorMs >= 420) {
      _cursorMs = 0;
      _cursorOn = !_cursorOn;
      dirty = true;
    }

    if (_pauseMs > 0) {
      _pauseMs -= dt;
      if (dirty && mounted) setState(() {});
      return;
    }

    final word = _current;
    if (word.isEmpty) {
      if (dirty && mounted) setState(() {});
      return;
    }

    final len = word.characters.length;
    final beforeChars = _chars;
    final beforeDeleting = _deleting;
    final beforeIndex = _index;

    if (!_deleting) {
      if (_chars < len) {
        while (_accumMs >= _typeMs && _chars < len) {
          _accumMs -= _typeMs;
          _chars++;
        }
        if (_chars >= len) {
          _pauseMs = _holdMs;
          _accumMs = 0;
        }
      } else {
        // Hold finished → erase suggestion, then advance.
        _deleting = true;
        _accumMs = 0;
      }
    } else {
      while (_accumMs >= _deleteMs && _chars > 0) {
        _accumMs -= _deleteMs;
        _chars--;
      }
      if (_chars <= 0) {
        _deleting = false;
        _index = (_index + 1) % widget.suggestions.length;
        _pauseMs = _gapMs;
        _accumMs = 0;
      }
    }

    dirty =
        dirty ||
        beforeChars != _chars ||
        beforeDeleting != _deleting ||
        beforeIndex != _index;
    if (dirty && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final word = _current;
    final shown = word.isEmpty
        ? ''
        : word.characters
              .take(_chars.clamp(0, word.characters.length))
              .toString();

    return Text.rich(
      TextSpan(
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: LaniColors.textMuted.withValues(alpha: 0.95),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        children: [
          TextSpan(text: widget.prefix),
          TextSpan(
            text: shown,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
            ),
          ),
          TextSpan(
            text: _cursorOn ? '|' : ' ',
            style: TextStyle(
              color: LaniColors.primary.withValues(alpha: _cursorOn ? 1 : 0.15),
              fontWeight: FontWeight.w800,
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
              fontFamilyFallback: Theme.of(
                context,
              ).textTheme.bodyMedium?.fontFamilyFallback,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.start,
    );
  }
}

/// Search pill — Fresnel Apple glass → solid Lani (WNM glass is dock-only).
class _SearchFieldChrome extends StatelessWidget {
  const _SearchFieldChrome({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (LaniAppleGlass.paneAllowed(context)) {
      return LaniAppleGlassPane(
        borderRadius: LaniAppleGlass.capsule,
        interactive: true,
        child: child,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(999),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: child,
    );
  }
}
