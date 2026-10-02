// File: lib/widgets/mockup_brand_header.dart
export 'package:lanicenter/widgets/brand_logo.dart'
    show LaniBrandLockup, MockupBrandLockup, BrandMark, BrandWordmark;

import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/brand_logo.dart';

/// Standard page header: optional brand lockup + large title + subtitle.
class LaniPageHeader extends StatelessWidget {
  const LaniPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.showBrand = false,
    this.centerBrand = false,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 8),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool showBrand;
  final bool centerBrand;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showBrand)
            Row(
              children: [
                if (centerBrand) const Spacer(),
                const LaniBrandLockup(),
                if (centerBrand) ...[
                  const Spacer(),
                  ?trailing,
                ] else ...[
                  const Spacer(),
                  ?trailing,
                ],
              ],
            ),
          if (showBrand) const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.start,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 28,
              letterSpacing: -0.5,
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.15,
            ),
          ),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// @deprecated Use [LaniPageHeader].
typedef MockupPageHeader = LaniPageHeader;
