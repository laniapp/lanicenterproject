import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Source marketplace badge with brand mark + localized label.
class SourceStoreBadge extends StatelessWidget {
  const SourceStoreBadge({
    super.key,
    required this.label,
    this.store,
    this.compact = false,
  });

  final String label;
  final String? store;
  final bool compact;

  static String? labelFor(
    String? store,
    String Function(String key) tr,
  ) {
    final v = (store ?? '').trim().toUpperCase();
    if (v.isEmpty) return null;
    return switch (v) {
      'AMAZON' => tr('from_store_amazon'),
      'EBAY' => tr('from_store_ebay'),
      'ALIEXPRESS' => tr('from_store_aliexpress'),
      'DHGATE' => tr('from_store_dhgate'),
      'ALIBABA' => tr('from_store_alibaba'),
      'PRINTFUL' => tr('from_store_printful'),
      'CJ' => tr('from_store_cj'),
      'OTHER' => tr('from_store_other'),
      _ => tr('from_store_other'),
    };
  }

  Color get _markColor {
    final v = (store ?? '').trim().toUpperCase();
    return switch (v) {
      'AMAZON' => const Color(0xFFFF9900),
      'EBAY' => const Color(0xFFE53238),
      'ALIEXPRESS' => const Color(0xFFE62E04),
      'ALIBABA' => const Color(0xFFFF6A00),
      _ => LaniColors.primary,
    };
  }

  String get _markLetter {
    final v = (store ?? '').trim().toUpperCase();
    return switch (v) {
      'AMAZON' => 'a',
      'EBAY' => 'e',
      'ALIEXPRESS' => 'A',
      'ALIBABA' => 'A',
      'DHGATE' => 'D',
      _ => '•',
    };
  }

  @override
  Widget build(BuildContext context) {
    if (label.trim().isEmpty) return const SizedBox.shrink();
    final h = compact ? 22.0 : 28.0;
    return Container(
      height: h,
      padding: EdgeInsetsDirectional.only(
        start: 4,
        end: compact ? 8 : 10,
      ),
      decoration: LaniSurfaces.chipM3(Theme.of(context).colorScheme),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 18 : 22,
            height: compact ? 18 : 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _markColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Text(
              _markLetter,
              style: TextStyle(
                color: _markColor,
                fontWeight: FontWeight.w900,
                fontSize: compact ? 11 : 13,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 11 : 12,
            ),
          ),
        ],
      ),
    );
  }
}
