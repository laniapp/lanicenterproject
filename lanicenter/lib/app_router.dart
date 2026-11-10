// File: lib/app_router.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/screens/addresses_screen.dart';
import 'package:lanicenter/screens/cart_screen.dart';
import 'package:lanicenter/screens/categories_screen.dart';
import 'package:lanicenter/screens/category_browse_screen.dart';
import 'package:lanicenter/screens/checkout_screen.dart';
import 'package:lanicenter/screens/deals_screen.dart';
import 'package:lanicenter/screens/following_screen.dart';
import 'package:lanicenter/screens/home_screen.dart';
import 'package:lanicenter/screens/legal_screen.dart';
import 'package:lanicenter/screens/loyalty_screen.dart';
import 'package:lanicenter/screens/not_found_screen.dart';
import 'package:lanicenter/screens/notifications_screen.dart';
import 'package:lanicenter/screens/order_detail_screen.dart';
import 'package:lanicenter/screens/orders_screen.dart';
import 'package:lanicenter/screens/product_detail_screen.dart';
import 'package:lanicenter/screens/edit_profile_screen.dart';
import 'package:lanicenter/screens/liquid_glass_lab_screen.dart';
import 'package:lanicenter/screens/profile_screen.dart';
import 'package:lanicenter/screens/report_bug_screen.dart';
import 'package:lanicenter/screens/settings_screen.dart';
import 'package:lanicenter/screens/support_chat_screen.dart';
import 'package:lanicenter/screens/wallet_screen.dart';
import 'package:lanicenter/screens/shell_screen.dart';
import 'package:lanicenter/screens/search_screen.dart';
import 'package:lanicenter/screens/ai_assistant_screen.dart';
import 'package:lanicenter/screens/supplier_screen.dart';
import 'package:lanicenter/screens/wishlist_screen.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter/widgets/auth_required_gate.dart';
import 'package:lanicenter/widgets/lani_system_back.dart';
import 'package:lanicenter/services/funnel_analytics.dart';
import 'package:lanicenter/services/pending_navigation.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

/// Pushed pages: PopScope blocks Activity finish; shell owns exit confirm.
CustomTransitionPage<void> _push(
  GoRouterState state, {
  required Widget child,
  String fallback = '/',
  bool backSwipe = true,
}) {
  return laniPushPage(
    key: state.pageKey,
    backSwipe: backSwipe,
    child: LaniSystemBack(
      fallbackLocation: fallback,
      child: child,
    ),
  );
}

GoRouter createRouter() {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    redirect: (context, state) {
      unawaited(FunnelAnalytics.instance.captureAttribution(state.uri));
      unawaited(PendingNavigation.saveFromUri(state.uri));
      return null;
    },
    errorPageBuilder: (context, state) => _push(
      state,
      child: const NotFoundScreen(),
    ),
    routes: [
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        // BackButtonListener must live under Router (not MaterialApp.builder).
        builder: (context, state, child) => LaniRootBackGuard(
          child: ShellScreen(child: child),
        ),
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            pageBuilder: (context, state) => laniShellPage(
              key: state.pageKey,
              name: 'home',
              child: const HomeScreen(),
            ),
          ),
          GoRoute(
            path: '/categories',
            name: 'categories',
            pageBuilder: (context, state) => laniShellPage(
              key: state.pageKey,
              name: 'categories',
              child: const CategoriesScreen(),
            ),
          ),
          GoRoute(
            path: '/cart',
            name: 'cart',
            pageBuilder: (context, state) => laniShellPage(
              key: state.pageKey,
              name: 'cart',
              child: const CartScreen(),
            ),
          ),
          GoRoute(
            path: '/deals',
            name: 'deals',
            pageBuilder: (context, state) => laniShellPage(
              key: state.pageKey,
              name: 'deals',
              child: const DealsScreen(),
            ),
          ),
          // Classified bottom-tab Favorites (shell root). Shop Profile opens
          // /favorites on the root navigator so Profile stays underneath.
          GoRoute(
            path: '/wishlist',
            name: 'wishlist',
            pageBuilder: (context, state) => laniShellPage(
              key: state.pageKey,
              name: 'wishlist',
              child: const WishlistScreen(),
            ),
          ),
          GoRoute(
            path: '/profile',
            name: 'profile',
            pageBuilder: (context, state) => laniShellPage(
              key: state.pageKey,
              name: 'profile',
              child: const ProfileScreen(),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/favorites',
        name: 'favorites',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => laniPushPage(
          key: state.pageKey,
          child: const WishlistScreen(),
        ),
      ),
      GoRoute(
        path: '/search',
        name: 'search',
        parentNavigatorKey: rootNavigatorKey,
        // Search owns PopScope (clears query on leave) — still never exits.
        pageBuilder: (context, state) => laniPushPage(
          key: state.pageKey,
          child: SearchScreen(
            initialQuery: state.uri.queryParameters['q'],
          ),
        ),
      ),
      GoRoute(
        path: '/ai',
        name: 'ai-assistant',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          child: const AuthRequiredGate(
            reasonKey: 'ai_assistant_login_required',
            fallbackLocation: '/',
            child: AiAssistantScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/browse',
        name: 'browse',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          child: CategoryBrowseScreen(
            categoryId: state.uri.queryParameters['categoryId'],
            categoryName: state.uri.queryParameters['name'],
          ),
        ),
      ),
      GoRoute(
        path: '/product/:id',
        name: 'product',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          child: ProductDetailScreen(
            productId: state.pathParameters['id']!,
            initialVariantId: state.uri.queryParameters['variant'],
          ),
        ),
      ),
      GoRoute(
        path: '/supplier/:id',
        name: 'supplier',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          child: SupplierScreen(supplierId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/following',
        name: 'following',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const FollowingScreen(),
        ),
      ),
      GoRoute(
        path: '/loyalty',
        name: 'loyalty',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const LoyaltyScreen(),
        ),
      ),
      GoRoute(
        path: '/checkout',
        name: 'checkout',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/cart',
          child: const AuthRequiredGate(
            reasonKey: 'auth_checkout',
            fallbackLocation: '/cart',
            child: CheckoutScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/wallet',
        name: 'wallet',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const AuthRequiredGate(
            reasonKey: 'auth_orders',
            fallbackLocation: '/profile',
            child: WalletScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/orders',
        name: 'orders',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const AuthRequiredGate(
            reasonKey: 'auth_orders',
            fallbackLocation: '/profile',
            child: OrdersScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/orders/:id',
        name: 'orderDetail',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/orders',
          child: AuthRequiredGate(
            reasonKey: 'auth_orders',
            fallbackLocation: '/profile',
            child: OrderDetailScreen(orderId: state.pathParameters['id']!),
          ),
        ),
      ),
      GoRoute(
        path: '/legal',
        name: 'legal',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/settings',
          child: const LegalScreen(),
        ),
      ),
      GoRoute(
        path: '/profile/edit',
        name: 'editProfile',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const AuthRequiredGate(
            reasonKey: 'auth_profile',
            fallbackLocation: '/profile',
            child: EditProfileScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/liquid-lab',
        name: 'liquidLab',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const GlassLabScreen(),
        ),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const SettingsScreen(),
        ),
      ),
      GoRoute(
        path: '/report-bug',
        name: 'report-bug',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final q = state.uri.queryParameters;
          return _push(
            state,
            fallback: '/settings',
            child: AuthRequiredGate(
              reasonKey: 'auth_profile',
              fallbackLocation: '/settings',
              child: ReportBugScreen(
                initialCategory: q['category'],
                initialErrorKey: q['errorKey'],
                initialMessage: q['message'],
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const AuthRequiredGate(
            reasonKey: 'auth_profile',
            fallbackLocation: '/profile',
            child: NotificationsScreen(),
          ),
        ),
      ),
      GoRoute(
        path: '/support',
        redirect: (context, state) => '/support/chat',
      ),
      GoRoute(
        path: '/support/chat',
        name: 'support-chat',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) {
          final q = state.uri.queryParameters;
          return _push(
            state,
            fallback: '/profile',
            child: SupportChatScreen(
              orderId: q['orderId'],
              source: q['source'],
            ),
          );
        },
      ),
      GoRoute(
        path: '/addresses',
        name: 'addresses',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _push(
          state,
          fallback: '/profile',
          child: const AuthRequiredGate(
            reasonKey: 'auth_profile',
            fallbackLocation: '/profile',
            child: AddressesScreen(),
          ),
        ),
      ),
    ],
  );
}
