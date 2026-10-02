// File: lib/providers/core_providers.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/core/network/token_storage.dart';
import 'package:lanicenter/services/auth_service.dart';
import 'package:lanicenter/services/buyer_profile_cache.dart';
import 'package:lanicenter/services/cart_service.dart';
import 'package:lanicenter/services/catalog_service.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:lanicenter/services/funnel_analytics.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final buyerProfileCacheProvider = Provider<BuyerProfileCache>(
  (ref) => BuyerProfileCache(),
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  late final ApiClient client;
  client = ApiClient(
    tokenStorage: storage,
    onRefresh: () async {
      final auth = AuthService(apiClient: client, tokenStorage: storage);
      return auth.refresh();
    },
  );
  Telemetry.instance.attachDio(client.dio);
  FunnelAnalytics.instance.attachDio(client.dio);
  return client;
});

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(
    apiClient: ref.watch(apiClientProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
    profileCache: ref.watch(buyerProfileCacheProvider),
  );
});

final catalogServiceProvider = Provider<CatalogService>((ref) {
  return CatalogService(ref.watch(apiClientProvider));
});

final cartServiceProvider = Provider<CartService>((ref) {
  return CartService(ref.watch(apiClientProvider));
});
