// File: lib/widgets/home/collections_section.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/network_image_headers.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/discovery.dart';

class CollectionsSection extends StatelessWidget {
  const CollectionsSection({
    super.key,
    required this.collections,
    required this.padding,
    required this.strings,
    required this.lang,
    required this.onTap,
  });

  final List<CollectionCard> collections;
  final double padding;
  final AsyncValue<AppStrings> strings;
  final AppLang lang;
  final ValueChanged<CollectionCard> onTap;

  @override
  Widget build(BuildContext context) {
    if (collections.isEmpty) return const SizedBox.shrink();
    final title = lang.usesSoraniProductFields
        ? strings.tr('section_collections_ckb_title')
        : strings.tr('section_collections');
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 20, padding, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          ...[
            for (var i = 0; i < collections.length; i++)
              LaniPopIn(
                delay: Duration(milliseconds: 60 + i * 70),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: LaniTapScale(
                    onTap: () => onTap(collections[i]),
                    child: DecoratedBox(
                      decoration: LaniSurfaces.mediaShell(),
                      child: ClipRRect(
                        borderRadius: LaniSurfaces.radius,
                        child: Container(
                      height: 140,
                      decoration: BoxDecoration(
                        image: collections[i].image != null
                            ? DecorationImage(
                                image: CachedNetworkImageProvider(
                                  collections[i].image!,
                                  headers: networkImageHeadersFor(
                                    collections[i].image,
                                  ),
                                ),
                                fit: BoxFit.cover,
                              )
                            : null,
                        gradient: LinearGradient(
                          colors: [
                            LaniColors.primary,
                            LaniColors.primarySoft.withValues(alpha: 0.85),
                          ],
                        ),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              LaniOcean.ink.withValues(alpha: 0.65),
                              LaniOcean.ink.withValues(alpha: 0),
                            ],
                          ),
                        ),
                        padding: const EdgeInsets.all(18),
                        alignment: AlignmentDirectional.bottomStart,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              collections[i].localizedTitle(lang),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                              ),
                            ),
                            Text(
                              collections[i].subtitle,
                              style: TextStyle(
                                color: LaniOcean.onPrimary.withValues(alpha: 0.85),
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
              ),
          ],
        ],
      ),
    );
  }
}
