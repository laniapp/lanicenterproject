// File: lib/widgets/home/stores_section.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/widgets/app_network_image.dart';

class StoresSection extends StatelessWidget {
  const StoresSection({
    super.key,
    required this.stores,
    required this.padding,
    required this.title,
    required this.lang,
    required this.onTap,
    this.mapLabel,
    this.onOpenMap,
  });

  final List<StoreBranch> stores;
  final double padding;
  final String title;
  final AppLang lang;
  final ValueChanged<StoreBranch> onTap;
  final String? mapLabel;
  final VoidCallback? onOpenMap;

  @override
  Widget build(BuildContext context) {
    final hasCoords = stores.any((s) => s.geoPoint != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 14, padding, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (hasCoords && onOpenMap != null)
                LaniSpringTap(
                  onTap: onOpenMap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          FLucideIcons.map,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          mapLabel ?? 'Map',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 88,
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: padding),
            scrollDirection: Axis.horizontal,
            itemCount: stores.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final store = stores[i];
              return LaniTapScale(
                onTap: () => onTap(store),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
                  child: DecoratedBox(
                    decoration: LaniSurfaces.cardM3(
                      Theme.of(context).colorScheme,
                    ).copyWith(
                      boxShadow: null,
                      borderRadius: BorderRadius.circular(LaniSpace.radiusMd),
                    ),
                    child: SizedBox(
                      width: 220,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 72,
                            height: double.infinity,
                            child: store.image != null
                                ? AppNetworkImage(
                                    url: store.image,
                                    fit: BoxFit.cover,
                                    height: double.infinity,
                                    width: 72,
                                  )
                                : ColoredBox(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                                  ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    store.localizedName(lang),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    store.address,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: Icon(
                              FLucideIcons.map,
                              size: 18,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
