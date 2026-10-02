// File: lib/core/utils/product_insights.dart
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/funnel_analytics.dart';

void trackProductClick(WidgetRef ref, String productId) {
  ref.read(catalogServiceProvider).recordInsight(productId, 'click');
}

void trackProductView(WidgetRef ref, String productId) {
  ref.read(catalogServiceProvider).recordInsight(productId, 'view');
  unawaited(FunnelAnalytics.instance.productView(productId));
}

void trackAddToCartInsight(WidgetRef ref, String productId) {
  ref.read(catalogServiceProvider).recordInsight(productId, 'add_to_cart');
  unawaited(FunnelAnalytics.instance.addToCart(productId));
}
