// File: lib/widgets/home/suppliers_section.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/screens/supplier_screen.dart' show storefrontMediaUrl;
import 'package:lanicenter/widgets/shimmer_box.dart';

class SuppliersSection extends StatelessWidget {
  const SuppliersSection({
    super.key,
    required this.suppliers,
    required this.padding,
    required this.title,
    required this.selectedBrand,
    required this.onOpenSupplier,
    required this.onClear,
    required this.allLabel,
    required this.lang,
    required this.countLabel,
  });

  final List<SupplierCard> suppliers;
  final double padding;
  final String title;
  final String? selectedBrand;
  final ValueChanged<SupplierCard> onOpenSupplier;
  final VoidCallback onClear;
  final String allLabel;
  final AppLang lang;
  final String Function(int count) countLabel;

  @override
  Widget build(BuildContext context) {
    if (suppliers.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 16, padding, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              LaniSpringTap(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onClear();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    allLabel,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 176,
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: padding),
            scrollDirection: Axis.horizontal,
            itemCount: suppliers.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final sup = suppliers[i];
              final selected = selectedBrand == sup.id;
              final count = sup.productCount;
              return _SupplierCardTile(
                name: sup.localizedName(lang),
                image: _resolveStoreLogo(sup.image),
                productCount: count,
                productsLabel: countLabel(count),
                selected: selected,
                onTap: () {
                  HapticFeedback.mediumImpact();
                  onOpenSupplier(sup);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Default brand logos are hosted on app.*, not api.* — rewrite stale API URLs.
String _resolveStoreLogo(String? raw) {
  var url = storefrontMediaUrl(raw);
  if (url.isEmpty) {
    return 'https://lanicenter.com/default-store-logo-LM.png';
  }
  final lower = url.toLowerCase();
  if (lower.contains('default-store-logo') &&
      lower.contains('api.lanicenter.com')) {
    url = url.replaceFirst(
      RegExp(r'https?://api\.lanicenter\.com', caseSensitive: false),
      'https://lanicenter.com',
    );
  }
  return url;
}

class _SupplierCardTile extends StatelessWidget {
  const _SupplierCardTile({
    required this.name,
    required this.image,
    required this.productCount,
    required this.selected,
    required this.onTap,
    required this.productsLabel,
  });

  final String name;
  final String image;
  final int productCount;
  final bool selected;
  final VoidCallback onTap;
  final String productsLabel;

  String get _initial {
    final t = name.trim();
    if (t.isEmpty) return 'ل';
    return String.fromCharCode(t.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final imageHeaders = networkImageHeadersFor(image);
    return LaniFadeRise(
      duration: LaniMotion.normal,
      offset: 0.02,
      child: LaniSpringTap(
      onTap: onTap,
      child: SizedBox(
        width: 148,
        // Clip + fill share radiusMd — mismatched ClipRRect(radiusXl) painted
        // white crescent corners on the soft blue header (Honor regression).
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
          child: DecoratedBox(
            decoration: LaniSurfaces.cardM3(
              Theme.of(context).colorScheme,
              selected: selected,
            ).copyWith(
              // Shadow outside clip looks wrong; soft fill only inside tile.
              boxShadow: null,
              borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 5,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: CachedNetworkImage(
                      imageUrl: image,
                      httpHeaders: imageHeaders.isEmpty ? null : imageHeaders,
                      fit: BoxFit.cover,
                      fadeInDuration: const Duration(milliseconds: 520),
                      fadeOutDuration: const Duration(milliseconds: 180),
                      fadeInCurve: Curves.easeOutCubic,
                      placeholder: (_, _) =>
                          const ShimmerBox(height: double.infinity),
                      errorWidget: (_, _, _) => _LetterAvatar(letter: _initial),
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            height: 1.25,
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          productsLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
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
    ),
    );
  }
}

class _LetterAvatar extends StatelessWidget {
  const _LetterAvatar({required this.letter});

  final String letter;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: LaniColors.primary.withValues(alpha: 0.12),
      child: Center(
        child: Text(
          letter,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 28,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
