// File: lib/widgets/mockup_brand_header.dart
export 'package:lanicenter/widgets/brand_logo.dart'
    show LaniBrandLockup, MockupBrandLockup, BrandMark, BrandWordmark;

import 'package:flutter/material.dart';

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
    final theme = Theme.of(context);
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
                const Spacer(),
                ?trailing,
              ],
            ),
          if (showBrand) const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.start,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              ),
              if (!showBrand && trailing != null) ...[
                const SizedBox(width: 8),
                ?trailing,
              ],
            ],
          ),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// @deprecated Use [LaniPageHeader].
typedef MockupPageHeader = LaniPageHeader;
