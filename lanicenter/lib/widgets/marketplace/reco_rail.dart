import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// "You may also like" rail on PDP.
class RecoRail extends ConsumerStatefulWidget {
  const RecoRail({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<RecoRail> createState() => _RecoRailState();
}

class _RecoRailState extends ConsumerState<RecoRail> {
  List<Product> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await MarketplaceApi(
        ref.read(apiClientProvider).dio,
      ).recoRail(productId: widget.productId);
      final raw = data['items'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _items = raw
            .whereType<Map>()
            .map((e) => Product.fromMini(Map<String, dynamic>.from(e)))
            .where((p) => p.id.isNotEmpty)
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _addToCart(Product product) async {
    final s = ref.read(stringsProvider);
    try {
      final full =
          await ref.read(catalogServiceProvider).fetchProduct(product.id);
      if (!mounted) return;
      if (full.variants.length > 1) {
        await showVariationsQuantitySheet(context, product: full);
        return;
      }
      await ref.read(cartProvider.notifier).add(
            full,
            variantId: full.findVariant()?.id,
          );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showLaniToast(context, title: s.tr('added_to_cart_short'));
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    if (_loading || _items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(
          s.tr('reco_rail_title'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 240,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final p = _items[i];
              return SizedBox(
                width: 150,
                child: ProductCard(
                  product: p,
                  displayName: p.localizedName(lang),
                  enableHero: false,
                  onTap: () => context.push('/product/${p.id}'),
                  onAddToCart: () => _addToCart(p),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
