import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/buyer.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/providers/connectivity_provider.dart';
import 'package:lanicenter/screens/cart_screen.dart';
import 'package:lanicenter/screens/categories_screen.dart';
import 'package:lanicenter/screens/category_browse_screen.dart';
import 'package:lanicenter/screens/checkout_screen.dart';
import 'package:lanicenter/screens/deals_screen.dart';
import 'package:lanicenter/screens/home_screen.dart';
import 'package:lanicenter/screens/orders_screen.dart';
import 'package:lanicenter/screens/product_detail_screen.dart';
import 'package:lanicenter/screens/profile_screen.dart';
import 'package:lanicenter/screens/search_screen.dart';
import 'package:lanicenter/screens/settings_screen.dart';
import 'package:lanicenter/screens/wishlist_screen.dart';
import 'package:lanicenter/services/auth_service.dart';
import 'package:lanicenter/widgets/ai/ask_lani_suggest.dart';
import 'package:lanicenter/widgets/filter_bottom_sheet.dart';
import 'package:lanicenter/widgets/home/deals_rail.dart';
import 'package:lanicenter/widgets/home/hero_banners.dart';
import 'package:lanicenter/widgets/home/shop_search_row.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

class _Guest extends Fake implements AuthService {
  @override
  Future<Buyer?> loadCachedProfile() async => null;

  @override
  Future<Buyer?> me() async => null;
}

// Exercise the real service and providers, without sending network requests.
class _Store extends Fake implements ApiClient {
  _Store({this.respond}) {
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) async {
      try {
        final result = await respond?.call(request);
        handler.resolve(Response<Object>(
          requestOptions: request,
          statusCode: 200,
          data: result ?? (request.path == ApiConstants.categories ? [] : <String, Object>{}),
        ));
      } catch (error) {
        handler.reject(DioException(requestOptions: request, error: error));
      }
    }));
  }

  final Future<Object?> Function(RequestOptions)? respond;

  @override
  final dio = Dio();
}

// Ahem's fixed-width squares do not exercise Arabic shaping or real line breaks.
Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<Object?>;
  for (final entry in manifest.whereType<Map<String, Object?>>()) {
    final family = entry['family'] as String;
    if (!family.startsWith('packages/lani_design/') &&
        !family.contains('ForuiLucide')) {
      continue;
    }
    final loader = FontLoader(family);
    for (final face in (entry['fonts'] as List<Object?>).whereType<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(face['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _frame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

final _strings = <AppStrings>[];

Map<String, Object> _item(String id) => {
  'id': id,
  'sku': id,
  'name': 'Chair',
  'nameEn': 'Chair',
  'price': 50000,
  'compareAtPrice': 60000,
  'discountPercent': 16,
  'inStock': true,
  'stockTotal': 40,
};

void _phoneTest(String description, WidgetTesterCallback body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      if (autoUpdateGoldenFiles) {
        await tester.pump(const Duration(seconds: 8));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}

Future<ProviderContainer> _show(
  WidgetTester tester, {
  Widget? page,
  AppLang lang = AppLang.ckb,
  Size size = const Size(320, 568),
  double scale = 1.35,
  bool online = true,
  bool reducedMotion = true,
  _Store? store,
  List<Map<String, Object>> deals = const [],
  Map<String, Object> prefs = const {},
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({'sysLang': lang.code, ...prefs});
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (call) async => call.method == 'initialize' ? true : null,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
  tester.view.viewPadding = tester.view.padding;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(overrides: [
    stringsProvider.overrideWith((_) => _strings.firstWhere((s) => s.lang == lang)),
    apiClientProvider.overrideWithValue(store ?? _Store()),
    authServiceProvider.overrideWithValue(_Guest()),
    connectivityOnlineProvider.overrideWith((_) => Stream.value(online)),
    chromeProvider.overrideWith((_) async => const {}),
    monetizationProvider.overrideWith((_) async => const {}),
    dealsProvider.overrideWith((_) async => {'products': deals}),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  final font = LaniUiFont.defaultForLang(lang.code);
  final theme = AppTheme.lightFor(rtl: lang.isRtl, fontFamily: font.packageFamily);
  Widget builder(BuildContext context, Widget? child) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reducedMotion,
        textScaler: TextScaler.linear(scale),
      ),
      child: LaniAppShell(
        forceTouch: true,
        fontFamily: font.packageFamily,
        child: Directionality(
          textDirection: lang.direction,
          child: BuyerContentTheme(child: child ?? const SizedBox.shrink()),
        ),
      ),
    );
  }

  final GoRouter? router = page == null ? createRouter() : null;
  if (router != null) addTearDown(router.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: router == null
        ? MaterialApp(debugShowCheckedModeBanner: false, theme: theme, builder: builder, home: page)
        : MaterialApp.router(
            debugShowCheckedModeBanner: false, theme: theme, builder: builder, routerConfig: router,
          ),
  ));
  await _frame(tester);
  return container;
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!autoUpdateGoldenFiles) return;
  // Force-update health check starts a Dio timer after the first frames.
  await tester.pump(const Duration(seconds: 1));
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(Uri.file('/tmp/lani-buyer-after-$name.png')),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    MacOSFlutterLocalNotificationsPlugin.registerWith();
    await _loadFonts();
    for (final lang in [AppLang.ckb, AppLang.en, AppLang.ar, AppLang.bad]) {
      _strings.add(await AppStrings.load(lang));
    }
  });

  _phoneTest('buyer tabs keep a single navigator and reachable header actions', (tester) async {
    final container = await _show(tester, size: const Size(390, 844), scale: 1);
    final s = container.read(stringsProvider);
    expect(find.byType(HomeScreen), findsOneWidget);
    await _shot(tester, 'home');
    Future<void> tab(String key) async {
      await tester.tap(find.descendant(of: find.byType(LaniFabNav), matching: find.text(s.tr(key))));
      await _frame(tester);
      expect(tester.takeException(), isNull);
    }
    await tab('nav_profile_ib');
    expect(find.byType(ProfileScreen), findsOneWidget);
    await _shot(tester, 'profile');
    await tab('nav_home_ib');
    await tab('nav_categories_ib');
    expect(find.byType(CategoriesScreen), findsOneWidget);
    await _shot(tester, 'categories');
    expect(find.byTooltip(s.tr('search')), findsOneWidget);
    await tester.tap(find.byTooltip(s.tr('search')));
    await _frame(tester);
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.byType(LaniFabNav), findsNothing);
    await _shot(tester, 'search');
    await tester.binding.handlePopRoute();
    await _frame(tester);
    await tab('nav_deals');
    expect(find.byType(DealsScreen), findsOneWidget);
    expect(find.byTooltip(s.tr('search')), findsOneWidget);
    await _shot(tester, 'deals');
    await tester.tap(find.byTooltip(s.tr('cart_title')));
    await _frame(tester);
    expect(find.byType(CartScreen), findsOneWidget);
    expect(find.text(s.tr('browse_products')).hitTestable(), findsOneWidget);
    await _shot(tester, 'cart');
  });

  _phoneTest('narrow English home keeps Ask Lani and search readable', (tester) async {
    final container = await _show(tester, lang: AppLang.en);
    final s = container.read(stringsProvider);
    expect(find.byType(ShopSearchRow), findsOneWidget);
    expect(find.byType(AskLaniSuggest), findsOneWidget);
    expect(find.text(s.tr('ask_suggest_home')), findsOneWidget);
    expect(find.text(s.tr('home_items_empty')), findsOneWidget);
    final categories = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(LaniFabNav),
        matching: find.text(s.tr('nav_categories')),
      ),
    );
    expect(categories.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
    await _shot(tester, 'en');
  });

  _phoneTest('Home collapses around search and reopens after scrolling', (tester) async {
    final store = _Store(respond: (request) async {
      if (request.path != ApiConstants.products || request.queryParameters.containsKey('maxPrice')) return null;
      return {
        'items': [for (var i = 0; i < 12; i++) _item('SKU$i')],
        'total': 12,
      };
    });
    await _show(tester, store: store);
    expect(find.byType(ProductCard), findsWidgets);
    final feed = find.descendant(of: find.byType(HomeScreen), matching: find.byType(CustomScrollView));
    await tester.drag(feed.first, const Offset(0, -280));
    await _frame(tester);
    expect(find.byType(AskLaniSuggest), findsNothing);
    expect(find.byType(ShopSearchRow).hitTestable(), findsOneWidget);
    await tester.drag(feed.first, const Offset(0, 420));
    await _frame(tester);
    expect(find.byType(AskLaniSuggest).hitTestable(), findsOneWidget);
  });

  _phoneTest('an interrupted catalog load is not an empty shop', (tester) async {
    var attempts = 0;
    final store = _Store(respond: (request) async {
      if (request.path != ApiConstants.products || request.queryParameters.containsKey('maxPrice')) return null;
      if (++attempts == 1) throw StateError('unavailable');
      return {'items': [_item('SKU1')], 'total': 1};
    });
    final container = await _show(tester, page: const HomeScreen(), store: store);
    final s = container.read(stringsProvider);
    expect(find.text(s.tr('home_items_empty')), findsNothing);
    final retry = find.text(s.tr('retry'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await _frame(tester);
    expect(find.byType(ProductCard), findsOneWidget);
  });

  _phoneTest('a late page cannot replace the newly filtered catalog', (tester) async {
    final pending = Completer<Object>();
    final store = _Store(respond: (request) async {
      if (request.path != ApiConstants.products) return null;
      if (request.queryParameters['page'] == 2) return pending.future;
      final filtered = request.queryParameters.containsKey('brand');
      return {
        'items': [_item(filtered ? 'SKU3' : 'SKU1')],
        'totalPages': filtered ? 1 : 2,
        'total': filtered ? 1 : 2,
      };
    });
    final container = await _show(tester, page: const CategoryBrowseScreen(), store: store);
    final loading = container.read(catalogFeedProvider.notifier).loadMore();
    await tester.pump();
    container.read(filterProvider.notifier).setBrand('Lani');
    await _frame(tester);
    final catalog = container.read(catalogFeedProvider).requireValue;
    expect(catalog.items.single.id, 'SKU3');
    pending.complete({'items': [_item('SKU2')], 'page': 2, 'totalPages': 2});
    await _frame(tester);
    await loading;
    expect(container.read(catalogFeedProvider).requireValue.items.map((p) => p.id), ['SKU3']);
  });

  _phoneTest('Deals shows returned offers without a made-up deadline', (tester) async {
    final container = await _show(tester, page: const DealsScreen(), deals: [_item('SKU1')]);
    expect(find.byType(ProductCard), findsOneWidget);
    expect(find.text(container.read(stringsProvider).tr('deals_ends_in')), findsNothing);
  });

  _phoneTest('English price sort fits and opens filters on a narrow phone', (tester) async {
    final container = await _show(tester, lang: AppLang.en, page: const CategoryBrowseScreen());
    container.read(filterProvider.notifier).setSort('price_desc');
    await _frame(tester);
    final s = container.read(stringsProvider);
    await tester.tap(find.text(s.tr('filters')));
    await _frame(tester);
    expect(find.byType(FilterBottomSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _shot(tester, 'filters');
  });

  _phoneTest('narrow offline home keeps retry clear of the dock', (tester) async {
    final container = await _show(tester, online: false);
    final retry = find.text(container.read(stringsProvider).tr('retry'));
    await tester.ensureVisible(retry);
    await _frame(tester);
    expect(retry.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(retry).dy, lessThan(tester.getTopLeft(find.byType(LaniFabNav)).dy));
    final s = container.read(stringsProvider);
    for (final key in ['nav_home_ib', 'nav_categories_ib', 'nav_deals', 'nav_cart_ib', 'nav_profile_ib']) {
      final label = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byType(LaniFabNav), matching: find.text(s.tr(key))),
      );
      expect(label.didExceedMaxLines, isFalse, reason: key);
    }
    await _shot(tester, 'offline');
  });

  _phoneTest('reduced motion disables the skeleton sweep', (tester) async {
    await _show(tester, page: const Scaffold(body: ShimmerBox()));
    expect(find.byType(Shimmer), findsNothing);
  });

  _phoneTest('cart items and checkout remain reachable above the dock', (tester) async {
    final container = await _show(tester, page: const CartScreen(), prefs: {
      'lani_guest_cart_v2': jsonEncode([{'product': _item('SKU1'), 'quantity': 2}]),
    });
    final s = container.read(stringsProvider);
    expect(find.text('Chair'), findsOneWidget);
    expect(find.text(s.tr('checkout_complete')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  _phoneTest('checkout keyboard leaves room for the address field', (tester) async {
    await _show(tester, page: const CheckoutScreen());
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await _frame(tester);
    expect(tester.getSize(find.byType(PageView)).height, greaterThanOrEqualTo(100));
    expect(tester.takeException(), isNull);
  });

  _phoneTest('product actions clear the notch exactly once', (tester) async {
    final container = await _show(tester, page: const ProductDetailScreen(productId: 'SKU1'), overrides: [
      productDetailProvider('SKU1').overrideWith((_) async => Product.fromJson(_item('SKU1'))),
    ]);
    final back = find.byTooltip(container.read(stringsProvider).tr('back'));
    expect(tester.getTopLeft(back).dy, 32);
    expect(tester.takeException(), isNull);
  });

  _phoneTest('orders can load on a short phone without overflowing', (tester) async {
    final pending = Completer<List<Map<String, Object?>>>();
    final container = await _show(tester, page: const OrdersScreen(), overrides: [
      ordersProvider.overrideWith((_) => pending.future),
    ]);
    expect(find.byType(ShimmerBox), findsWidgets);
    await _shot(tester, 'orders');
    pending.complete([]);
    await _frame(tester);
    expect(find.text(container.read(stringsProvider).tr('orders_empty')), findsOneWidget);
  });

  _phoneTest('a search failure offers retry instead of stale results with keyboard open', (tester) async {
    var attempts = 0;
    final container = await _show(tester, page: const SearchScreen(), store: _Store(
      respond: (request) async {
        if (request.path != ApiConstants.aiSearch) return null;
        if (++attempts == 1) throw StateError('offline');
        return {'productIds': <String>[], 'mode': 'empty', 'suggestions': ['desk']};
      },
    ));
    final s = container.read(stringsProvider);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.enterText(find.byType(EditableText), 'desk');
    await _frame(tester);
    expect(find.byType(AppErrorView), findsOneWidget);
    final retry = find.text(s.tr('retry'));
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await _frame(tester);
    expect(attempts, 2);
    expect(find.text(s.tr('no_search_results')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final page in <Widget>[
    const CategoryBrowseScreen(categoryName: 'Furniture'),
    const CartScreen(),
    const WishlistScreen(),
    const ProfileScreen(),
    const SettingsScreen(),
    const CheckoutScreen(),
  ]) {
    _phoneTest('${page.runtimeType} supports larger RTL type on a small phone', (tester) async {
      final container = await _show(tester, page: page);
      expect(find.byType(page.runtimeType), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (page is ProfileScreen) {
        final signIn = tester.renderObject<RenderParagraph>(
          find.text(container.read(stringsProvider).tr('sign_in')),
        );
        expect(signIn.didExceedMaxLines, isFalse);
      }
      await _shot(tester, '${page.runtimeType}');
    });
  }

  _phoneTest('unavailable product retains back and retry actions', (tester) async {
    final container = await _show(tester, page: const ProductDetailScreen(productId: 'missing'), overrides: [
      productDetailProvider('missing').overrideWith((_) async => throw StateError('missing')),
    ]);
    final s = container.read(stringsProvider);
    expect(find.text(s.tr('retry')), findsOneWidget);
    expect(find.byTooltip(s.tr('back')), findsOneWidget);
  });
}
