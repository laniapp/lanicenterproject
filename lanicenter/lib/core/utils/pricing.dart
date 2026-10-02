// File: lib/core/utils/pricing.dart
import 'package:lanicenter/models/product.dart';

/// Mirrors website/admin Alibaba-style MOQ pricing.
class PriceTier {
  const PriceTier({
    required this.tier,
    required this.minQty,
    required this.unitPrice,
  });

  final String tier;
  final int minQty;
  final double unitPrice;

  factory PriceTier.fromJson(Map<String, dynamic> json) {
    return PriceTier(
      tier: json['tier']?.toString() ?? 'retail',
      minQty: (json['minQty'] is num)
          ? (json['minQty'] as num).toInt()
          : int.tryParse('${json['minQty']}') ?? 1,
      unitPrice: (json['unitPrice'] is num)
          ? (json['unitPrice'] as num).toDouble()
          : double.tryParse('${json['unitPrice']}') ?? 0,
    );
  }
}

class ResolvedPrice {
  const ResolvedPrice({
    required this.tier,
    required this.minQty,
    required this.unitPrice,
  });

  final String tier;
  final int minQty;
  final double unitPrice;
}

class Pricing {
  Pricing._();

  static String _normalizeTierName(String raw, int index) {
    switch (raw) {
      case 'retail':
      case 'wholesale':
      case 'divider':
        return raw;
      default:
        if (index == 0) return 'retail';
        if (index == 1) return 'wholesale';
        return 'divider';
    }
  }

  static List<PriceTier> tiersFor(Product p) {
    if (p.priceTiers.isNotEmpty) {
      return [
        for (var i = 0; i < p.priceTiers.length; i++)
          PriceTier(
            tier: _normalizeTierName(p.priceTiers[i].tier, i),
            minQty: p.priceTiers[i].minQty,
            unitPrice: p.priceTiers[i].unitPrice,
          ),
      ];
    }
    final tiers = <PriceTier>[
      PriceTier(tier: 'retail', minQty: 1, unitPrice: p.price),
    ];
    if (p.wholesalePrice != null && p.wholesalePrice! > 0) {
      tiers.add(PriceTier(
        tier: 'wholesale',
        minQty: p.wholesaleMoq < 1 ? 1 : p.wholesaleMoq,
        unitPrice: p.wholesalePrice!,
      ));
    }
    if (p.dividerPrice != null && p.dividerPrice! > 0) {
      tiers.add(PriceTier(
        tier: 'divider',
        minQty: p.dividerMoq < 1 ? 1 : p.dividerMoq,
        unitPrice: p.dividerPrice!,
      ));
    }
    tiers.sort((a, b) => a.minQty.compareTo(b.minQty));
    return tiers;
  }

  static ResolvedPrice resolve(Product p, int qty) {
    final q = qty < 1 ? 1 : qty;
    final tiers = tiersFor(p);
    var chosen = tiers.first;
    for (final t in tiers) {
      if (q >= t.minQty) chosen = t;
    }
    return ResolvedPrice(
      tier: chosen.tier,
      minQty: chosen.minQty,
      unitPrice: chosen.unitPrice,
    );
  }

  static double lineTotal(Product p, int qty) {
    final q = qty < 0 ? 0 : qty;
    if (q == 0) return 0;
    return resolve(p, q).unitPrice * q;
  }

  static double savingsVsRetail(Product p, int qty) {
    final q = qty < 0 ? 0 : qty;
    if (q == 0) return 0;
    final unit = resolve(p, q).unitPrice;
    return ((p.price - unit) * q).clamp(0, double.infinity);
  }
}
